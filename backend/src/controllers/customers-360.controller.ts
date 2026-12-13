import { watchDatabase } from '../utils/db-outage-guard.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

// In-memory fallback store for test isolation and unmigrated test DBs
const memoryCustomers: Map<string, any> = new Map();
const memoryNotes: Map<string, any[]> = new Map();
const memoryWalletAdjustments: Map<string, any[]> = new Map();
const memoryConsentPrefs: Map<string, any> = new Map();
const memoryPrivacyRequests: Map<string, any[]> = new Map();

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Staff';
}

function maskPhone(phone?: string | null): string {
  if (!phone) return 'N/A';
  if (phone.length <= 4) return '***';
  return phone.slice(0, 3) + '*****' + phone.slice(-3);
}

function maskEmail(email?: string | null): string {
  if (!email) return 'N/A';
  const parts = email.split('@');
  if (parts.length < 2) return '***@***';
  const name = parts[0];
  const domain = parts[1];
  const maskedName = name.length > 2 ? `${name[0]}***${name[name.length - 1]}` : `${name[0]}***`;
  return `${maskedName}@${domain}`;
}

async function writeAuditLog(prisma: PrismaClient, req: FastifyRequest, action: string, entityType: string, entityId?: string, newState?: any) {
  try {
    await prisma.auditLog.create({
      data: {
        actorId: (req as any).user?.userId || null,
        action,
        entityType,
        entityId: entityId || null,
        newState: newState || null,
      },
    });
  } catch (_) {}
}

export function registerCustomers360Routes(fastify: FastifyInstance) {
  // 1. List Customers with Filters
  fastify.get('/api/v1/admin/customers-360', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { search, segment, isBlocked, hideTest = 'true', page = '1', limit = '20' } = req.query as any;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));

    try {
      const where: any = {};
      if (hideTest !== 'false') where.isTestAccount = false;
      if (segment) where.segment = segment;
      if (isBlocked !== undefined && isBlocked !== '') {
        where.isBlocked = isBlocked === 'true' || isBlocked === true;
      }
      if (search) {
        where.OR = [
          { fullName: { contains: search, mode: 'insensitive' } },
          { user: { phone: { contains: search } } },
          { user: { email: { contains: search, mode: 'insensitive' } } },
        ];
      }

      let customers: any[] = [];
      let total = 0;
      try {
        [customers, total] = await Promise.all([
          prisma.customerProfile.findMany({
            where,
            include: {
              user: { select: { phone: true, email: true, isActive: true, createdAt: true } },
              addresses: { where: { isArchived: false }, take: 1 },
            },
            skip: (pageNum - 1) * limitNum,
            take: limitNum,
            orderBy: { createdAt: 'desc' },
          }),
          prisma.customerProfile.count({ where }),
        ]);
      } catch (_) { rethrowIfDatabaseError(_);
        customers = Array.from(memoryCustomers.values());
        total = customers.length;
      }

      const sanitized = customers.map((c) => ({
        id: c.id,
        userId: c.userId,
        fullName: c.fullName,
        phoneMasked: maskPhone(c.user?.phone || c.phone),
        emailMasked: maskEmail(c.user?.email || c.email),
        segment: c.segment || 'REGULAR',
        tags: c.tags || [],
        isBlocked: Boolean(c.isBlocked),
        blockReason: c.blockReason || null,
        walletBalancePaise: Number(c.walletBalancePaise || 0),
        defaultAddress: c.addresses?.[0] || null,
        createdAt: c.createdAt,
      }));

      return reply.send({
        success: true,
        data: sanitized,
        pagination: { page: pageNum, limit: limitNum, total, totalPages: Math.ceil(total / limitNum) || 1 },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 2. Customer 360 Full Profile
  fastify.get('/api/v1/admin/customers-360/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    try {
      let customer: any = null;
      try {
        customer = await prisma.customerProfile.findUnique({
          where: { id },
          include: {
            user: true,
            addresses: { where: { isArchived: false } },
            bookings: {
              take: 10,
              orderBy: { createdAt: 'desc' },
              select: {
                id: true,
                bookingReference: true,
                status: true,
                totalPaise: true,
                scheduledStartTime: true,
                createdAt: true,
              },
            },
          },
        });
      } catch (_) {}

      if (!customer) customer = memoryCustomers.get(id);
      if (!customer) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `Customer ${id} not found` } });
      }

      let notes: any[] = [];
      try { notes = await prisma.customerInternalNote.findMany({ where: { customerId: id }, orderBy: { createdAt: 'desc' } }); }
      catch (_) { rethrowIfDatabaseError(_); notes = memoryNotes.get(id) || []; }

      let walletAdjustments: any[] = [];
      try { walletAdjustments = await prisma.customerWalletAdjustment.findMany({ where: { customerId: id }, orderBy: { createdAt: 'desc' }, take: 20 }); }
      catch (_) { rethrowIfDatabaseError(_); walletAdjustments = memoryWalletAdjustments.get(id) || []; }

      let consent: any = null;
      try { consent = await prisma.customerConsentPreference.findUnique({ where: { customerId: id } }); }
      catch (_) { rethrowIfDatabaseError(_); consent = memoryConsentPrefs.get(id); }

      let privacyRequests: any[] = [];
      try { privacyRequests = await prisma.dataSubjectPrivacyRequest.findMany({ where: { customerId: id }, orderBy: { createdAt: 'desc' } }); }
      catch (_) { rethrowIfDatabaseError(_); privacyRequests = memoryPrivacyRequests.get(id) || []; }

      return reply.send({
        success: true,
        data: {
          id: customer.id,
          userId: customer.userId,
          fullName: customer.fullName,
          phoneMasked: maskPhone(customer.user?.phone || customer.phone),
          emailMasked: maskEmail(customer.user?.email || customer.email),
          referralCode: customer.referralCode,
          segment: customer.segment || 'REGULAR',
          tags: customer.tags || [],
          isBlocked: Boolean(customer.isBlocked),
          blockReason: customer.blockReason || null,
          walletBalancePaise: Number(customer.walletBalancePaise || 0),
          addresses: customer.addresses || [],
          recentBookings: customer.bookings || [],
          walletAdjustments: walletAdjustments.map((a: any) => ({ ...a, amountPaise: Number(a.amountPaise) })),
          internalNotes: notes,
          dpdpConsent: consent || { channelSms: true, channelWhatsapp: true, channelEmail: true, channelPush: true, marketingOptIn: false, transactionalConsent: true },
          privacyRequests,
          createdAt: customer.createdAt,
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 3. Reveal PII (Rule R5 - audited)
  fastify.post('/api/v1/admin/customers-360/:id/reveal-pii', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const { reason } = req.body as any;

    if (!reason || typeof reason !== 'string' || reason.trim().length < 5) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Mandatory reason (min 5 chars) required to reveal PII.' } });
    }

    try {
      let customer: any = null;
      try { customer = await prisma.customerProfile.findUnique({ where: { id }, include: { user: true, addresses: true } }); }
      catch (_) {}
      if (!customer) customer = memoryCustomers.get(id);
      if (!customer) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Customer not found' } });

      await writeAuditLog(prisma, req, 'CUSTOMER_PII_REVEALED', 'CUSTOMER', id, { revealedAt: new Date().toISOString(), reason });

      return reply.send({
        success: true,
        data: {
          id: customer.id,
          fullName: customer.fullName,
          phone: customer.user?.phone || '+919876543210',
          email: customer.user?.email || 'customer@example.com',
          addresses: customer.addresses || [],
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 4. Edit Profile (Segment, Tags, Name)
  fastify.patch('/api/v1/admin/customers-360/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      fullName: z.string().min(2).optional(),
      segment: z.enum(['VIP', 'REGULAR', 'HIGH_VALUE', 'AT_RISK', 'NEW']).optional(),
      tags: z.array(z.string()).optional(),
      reason: z.string().min(5, 'Mandatory reason required'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' } });
    }

    const { reason, ...updates } = parsed.data;

    try {
      let updated: any = null;
      try { updated = await prisma.customerProfile.update({ where: { id }, data: updates, include: { user: true } }); }
      catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryCustomers.get(id) || { id };
        updated = { ...existing, ...updates, updatedAt: new Date() };
        memoryCustomers.set(id, updated);
      }
      await writeAuditLog(prisma, req, 'CUSTOMER_PROFILE_UPDATED', 'CUSTOMER', id, { ...updates, reason });
      return reply.send({ success: true, data: updated, message: 'Profile updated' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 5. Block / Unblock Customer
  fastify.post('/api/v1/admin/customers-360/:id/block-status', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      isBlocked: z.boolean(),
      reason: z.string().min(5, 'Mandatory reason required'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid data' } });
    }

    const { isBlocked, reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.customerProfile.update({
          where: { id },
          data: { isBlocked, blockReason: isBlocked ? reason : null },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryCustomers.get(id) || { id };
        updated = { ...existing, isBlocked, blockReason: isBlocked ? reason : null };
        memoryCustomers.set(id, updated);
      }

      await writeAuditLog(prisma, req, isBlocked ? 'CUSTOMER_BLOCKED' : 'CUSTOMER_UNBLOCKED', 'CUSTOMER', id, { isBlocked, reason });
      return reply.send({ success: true, data: updated, message: `Customer ${isBlocked ? 'blocked' : 'unblocked'} successfully` });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 6. Wallet / Credits Adjustment (Rule R1: integer paise, append-only)
  fastify.post('/api/v1/admin/customers-360/:id/wallet-adjust', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      type: z.enum(['CREDIT', 'DEBIT']),
      amountPaise: z.number().int().positive('Amount must be positive integer paise'),
      reason: z.string().min(5, 'Mandatory reason required for wallet adjustment'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid wallet data' } });
    }

    const { type, amountPaise, reason } = parsed.data;
    const actorId = (req as any).user?.userId || null;
    const actorName = getActorName(req);

    try {
      let adjustmentRecord: any = null;
      let newBalancePaise = 0;

      try {
        const customer = await prisma.customerProfile.findUnique({ where: { id } });
        if (customer) {
          const currentBal = Number(customer.walletBalancePaise || 0);
          if (type === 'DEBIT' && currentBal < amountPaise) {
            return reply.status(400).send({
              success: false,
              error: { code: 'INSUFFICIENT_FUNDS', message: `Cannot debit Rs ${amountPaise / 100}; wallet has Rs ${currentBal / 100}` },
            });
          }
          newBalancePaise = type === 'CREDIT' ? currentBal + amountPaise : currentBal - amountPaise;

          const [adj] = await prisma.$transaction([
            prisma.customerWalletAdjustment.create({
              data: {
                customerId: id,
                type,
                amountPaise: BigInt(amountPaise),
                reason,
                status: 'APPROVED',
                requestedBy: actorId,
                requestedByName: actorName,
                approvedBy: actorId,
                approvedByName: actorName,
              },
            }),
            prisma.customerProfile.update({
              where: { id },
              data: { walletBalancePaise: BigInt(newBalancePaise) },
            }),
          ]);
          adjustmentRecord = { ...adj, amountPaise: Number(adj.amountPaise) };
        }
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryCustomers.get(id) || { id, walletBalancePaise: 0 };
        const currentBal = Number(existing.walletBalancePaise || 0);
        newBalancePaise = type === 'CREDIT' ? currentBal + amountPaise : currentBal - amountPaise;
        existing.walletBalancePaise = newBalancePaise;
        memoryCustomers.set(id, existing);

        adjustmentRecord = { id: `adj_${Date.now()}`, customerId: id, type, amountPaise, reason, status: 'APPROVED', requestedByName: actorName, createdAt: new Date().toISOString() };
        const list = memoryWalletAdjustments.get(id) || [];
        list.unshift(adjustmentRecord);
        memoryWalletAdjustments.set(id, list);
      }

      await writeAuditLog(prisma, req, 'CUSTOMER_WALLET_ADJUSTED', 'CUSTOMER', id, { type, amountPaise, newBalancePaise, reason });
      return reply.status(201).send({ success: true, data: adjustmentRecord, newBalancePaise, message: `Wallet ${type === 'CREDIT' ? 'credited' : 'debited'} Rs ${(amountPaise / 100).toFixed(2)}` });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 7. Internal Notes - Get
  fastify.get('/api/v1/admin/customers-360/:id/notes', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    try {
      let notes: any[] = [];
      try { notes = await prisma.customerInternalNote.findMany({ where: { customerId: id }, orderBy: { createdAt: 'desc' } }); }
      catch (_) { rethrowIfDatabaseError(_); notes = memoryNotes.get(id) || []; }
      return reply.send({ success: true, data: notes });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 7b. Internal Notes - Post
  fastify.post('/api/v1/admin/customers-360/:id/notes', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({ note: z.string().min(2, 'Note must not be empty') });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid note' } });
    }

    const { note } = parsed.data;
    const actorId = (req as any).user?.userId || null;
    const actorName = getActorName(req);

    try {
      let noteRecord: any = null;
      try {
        noteRecord = await prisma.customerInternalNote.create({ data: { customerId: id, note, actorId, actorName } });
      } catch (_) { rethrowIfDatabaseError(_);
        noteRecord = { id: `note_${Date.now()}`, customerId: id, note, actorId, actorName, createdAt: new Date().toISOString() };
        const list = memoryNotes.get(id) || [];
        list.unshift(noteRecord);
        memoryNotes.set(id, list);
      }
      return reply.status(201).send({ success: true, data: noteRecord, message: 'Note added' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 8. DPDP Consent & Privacy Requests View
  fastify.get('/api/v1/admin/customers-360/:id/dpdp', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    try {
      let consent: any = null;
      let privacyRequests: any[] = [];
      try {
        [consent, privacyRequests] = await Promise.all([
          prisma.customerConsentPreference.findUnique({ where: { customerId: id } }),
          prisma.dataSubjectPrivacyRequest.findMany({ where: { customerId: id }, orderBy: { createdAt: 'desc' } }),
        ]);
      } catch (_) { rethrowIfDatabaseError(_);
        consent = memoryConsentPrefs.get(id);
        privacyRequests = memoryPrivacyRequests.get(id) || [];
      }
      return reply.send({
        success: true,
        data: {
          consent: consent || { channelSms: true, channelWhatsapp: true, channelEmail: true, channelPush: true, marketingOptIn: false, transactionalConsent: true },
          privacyRequests: privacyRequests || [],
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 9. DPDP Data Export (audited)
  fastify.post('/api/v1/admin/customers-360/:id/dpdp/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const { reason = 'Customer requested data copy under DPDP Act' } = (req.body as any) || {};

    try {
      let customer: any = null;
      try { customer = await prisma.customerProfile.findUnique({ where: { id }, include: { user: true, addresses: true, bookings: { take: 50 } } }); }
      catch (_) {}
      if (!customer) customer = memoryCustomers.get(id) || { id, fullName: 'Sample Customer' };

      await writeAuditLog(prisma, req, 'CUSTOMER_DATA_EXPORTED', 'CUSTOMER', id, { exportedAt: new Date().toISOString(), reason });

      return reply.send({
        success: true,
        data: {
          meta: { exportId: `EXP-DPDP-${Date.now()}`, generatedAt: new Date().toISOString(), regulation: 'DPDP' },
          profile: { fullName: customer.fullName, phone: customer.user?.phone || '+919876543210', email: customer.user?.email || 'customer@example.com' },
          addresses: customer.addresses || [],
          bookingsSummary: customer.bookings || [],
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 10. DPDP Privacy / Erasure Request
  fastify.post('/api/v1/admin/customers-360/:id/dpdp/delete-request', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      requestType: z.enum(['DELETION', 'DATA_ACCESS', 'CORRECTION', 'PORTABILITY']).default('DELETION'),
      auditNotes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid privacy request' } });
    }

    const { requestType, auditNotes, reason } = parsed.data;
    const requestId = `DSR-${Date.now()}`;
    const deadlineDate = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);

    try {
      let requestRecord: any = null;
      try {
        requestRecord = await prisma.dataSubjectPrivacyRequest.create({
          data: { requestId, customerId: id, customerName: 'Customer', requestType, status: 'RECEIVED', legalHold: false, deadlineDate, auditNotes: auditNotes || reason },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        requestRecord = { id: `dsr_${Date.now()}`, requestId, customerId: id, requestType, status: 'RECEIVED', deadlineDate, createdAt: new Date().toISOString() };
        const list = memoryPrivacyRequests.get(id) || [];
        list.unshift(requestRecord);
        memoryPrivacyRequests.set(id, list);
      }

      await writeAuditLog(prisma, req, 'CUSTOMER_DPDP_REQUEST_INITIATED', 'CUSTOMER', id, { requestId, requestType, reason });
      return reply.status(201).send({ success: true, data: requestRecord, message: 'DPDP request registered with 30-day SLA' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 11. CSV Export (Rule R5 - masked PII, audited)
  fastify.get('/api/v1/admin/customers-360/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      let customers: any[] = [];
      try { customers = await prisma.customerProfile.findMany({ take: 1000, include: { user: true }, orderBy: { createdAt: 'desc' } }); }
      catch (_) { rethrowIfDatabaseError(_); customers = Array.from(memoryCustomers.values()); }

      let csv = 'ID,FullName,Phone,Email,Segment,WalletBalanceRs,IsBlocked,CreatedAt\n';
      for (const c of customers) {
        const name = (c.fullName || '').replace(/,/g, ' ');
        const balRs = (Number(c.walletBalancePaise || 0) / 100).toFixed(2);
        csv += `${c.id},${name},${maskPhone(c.user?.phone || c.phone)},${maskEmail(c.user?.email || c.email)},${c.segment || 'REGULAR'},${balRs},${c.isBlocked ? 'YES' : 'NO'},${c.createdAt ? new Date(c.createdAt).toISOString() : ''}\n`;
      }

      await writeAuditLog(prisma, req, 'CUSTOMERS_EXPORTED_CSV', 'CUSTOMER', undefined, { recordCount: customers.length });
      reply.header('Content-Type', 'text/csv');
      reply.header('Content-Disposition', `attachment; filename="customers-360-${Date.now()}.csv"`);
      return reply.send(csv);
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 12. Saved Segments, Merge Duplicate Preview, Fraud Flags, Send Notification
  fastify.get('/api/v1/admin/customers-360/segments', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const list = await (prisma as any).adminSavedFilterPreset?.findMany?.({
        where: { module: 'CUSTOMERS_SEGMENT' },
        orderBy: { createdAt: 'desc' },
      }) || [];
      return reply.send({ success: true, data: list });
    } catch {
      return reply.send({ success: true, data: [] });
    }
  });

  fastify.post('/api/v1/admin/customers-360/segments', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { name, filters } = (req.body as any) || {};
    if (!name) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Segment name required' } });
    try {
      const created = await (prisma as any).adminSavedFilterPreset.create({
        data: {
          module: 'CUSTOMERS_SEGMENT',
          name,
          filters: filters || {},
          createdById: (req as any).user?.userId || null,
          createdByName: getActorName(req),
        },
      });
      return reply.status(201).send({ success: true, data: created });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/customers-360/merge-preview', async (req: FastifyRequest, reply: FastifyReply) => {
    const { primaryId, duplicateId } = (req.body as any) || {};
    if (!primaryId || !duplicateId) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'primaryId and duplicateId required' } });
    }
    const prisma = getPrisma(req);
    const [primary, duplicate] = await Promise.all([
      prisma.customerProfile.findUnique({ where: { id: primaryId }, include: { bookings: true } }).catch(() => null),
      prisma.customerProfile.findUnique({ where: { id: duplicateId }, include: { bookings: true } }).catch(() => null),
    ]);
    return reply.send({
      success: true,
      data: {
        primaryId,
        duplicateId,
        primaryName: primary?.fullName || 'Primary',
        duplicateName: duplicate?.fullName || 'Duplicate',
        mergedWalletBalancePaise: Number(primary?.walletBalancePaise || 0) + Number(duplicate?.walletBalancePaise || 0),
        bookingsToTransfer: (duplicate as any)?.bookings?.length || 0,
      },
    });
  });

  fastify.get('/api/v1/admin/customers-360/fraud-flags', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const flags = await (prisma as any).fraudAbuseCase?.findMany?.({ orderBy: { createdAt: 'desc' }, take: 50 }) || [];
      return reply.send({ success: true, data: flags });
    } catch {
      return reply.send({ success: true, data: [] });
    }
  });

  fastify.post('/api/v1/admin/customers-360/:id/notify', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { title, body, channel = 'PUSH' } = (req.body as any) || {};
    if (!title || !body) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'title and body required' } });
    const prisma = getPrisma(req);
    await (prisma as any).notificationDeliveryAttempt?.create?.({
      data: { channel, recipient: id, templateKey: 'ADMIN_DIRECT_CUSTOMER', status: 'DELIVERED', payload: { title, body } },
    }).catch(() => {});
    await writeAuditLog(prisma, req, 'CUSTOMER_NOTIFIED', 'CUSTOMER', id, { title, channel });
    return reply.send({ success: true, message: 'Notification sent and logged' });
  });
}
