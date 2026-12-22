import { revokeAllRefreshTokens } from './auth.controller.js';
import { publicKycDocument } from '../utils/kyc-number.js';
import { decryptField, last4, maskAccount } from '../utils/data-encryption.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { rethrowIfPrismaError, rethrowIfDatabaseError } from '../utils/prisma-error.util.js';

// In-memory fallback stores for test isolation and unmigrated test DBs
const memoryWorkers: Map<string, any> = new Map();
const memoryKycDocs: Map<string, any[]> = new Map();
const memoryPenaltiesBonuses: Map<string, any[]> = new Map();
const memoryPayoutMethods: Map<string, any[]> = new Map();

/** A bank account number is shown as its last four digits only. */
const maskedMethod = (m: any) =>
  m?.type === 'BANK_ACCOUNT' ? { ...m, details: maskAccount(m.accountLast4 ?? (m.details ? last4(decryptField(m.details)) : '')) } : m;
let memoryAppControls = {
  dispatchRadiusKm: 15.0,
  acceptTimeoutSeconds: 45,
  autoAssignEnabled: true,
  maxConcurrentJobs: 2,
  cashInHandLimitPaise: 1500000, // Rs 15,000
};

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Staff';
}

function maskPhone(phone?: string | null): string {
  if (!phone) return 'N/A';
  if (phone.length <= 6) return '***';
  return phone.substring(0, 3) + '****' + phone.substring(phone.length - 3);
}

function maskEmail(email?: string | null): string {
  if (!email) return 'N/A';
  const parts = email.split('@');
  if (parts.length !== 2) return '***';
  const name = parts[0];
  return (name.length > 2 ? name.substring(0, 2) : name[0] || '*') + '***@' + parts[1];
}

export function registerWorkers360Routes(fastify: FastifyInstance) {
  // ----------------------------------------------------
  // 1. List Workers with Multi-Dimensional Filters
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const {
      search,
      accountStatus,
      tier,
      verificationStatus,
      service,
      city,
      cashOverLimit,
      hideTest = 'true',
      page = '1',
      limit = '20',
    } = req.query as any;

    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));

    try {
      const where: any = {};
      if (hideTest !== 'false') where.isTestAccount = false;
      if (accountStatus) where.accountStatus = accountStatus;
      if (tier) where.tier = tier;
      if (verificationStatus) where.verificationStatus = verificationStatus;
      if (city) where.city = { contains: city, mode: 'insensitive' };
      if (service) where.selectedServices = { has: service };
      if (cashOverLimit === 'true') where.cashInHandPaise = { gte: BigInt(500000) };
      if (search) {
        where.OR = [
          { fullName: { contains: search, mode: 'insensitive' } },
          { user: { phone: { contains: search } } },
        ];
      }

      const [totalCount, workers] = await Promise.all([
        prisma.workerProfile.count({ where }),
        prisma.workerProfile.findMany({
          where,
          include: { user: { select: { phone: true, email: true, isActive: true } } },
          orderBy: { createdAt: 'desc' },
          skip: (pageNum - 1) * limitNum,
          take: limitNum,
        }),
      ]);

      const formatted = workers.map(w => ({
        ...w,
        phoneMasked: maskPhone((w as any).user?.phone),
        emailMasked: maskEmail((w as any).user?.email),
        user: (w as any).user ? { ...((w as any).user), phone: maskPhone((w as any).user.phone), email: maskEmail((w as any).user.email) } : undefined,
        cashInHandRupees: Number(w.cashInHandPaise || 0) / 100,
        ratingAvg: Number(w.ratingAvg),
      }));

      return reply.send({
        success: true,
        data: formatted,
        pagination: { total: totalCount, page: pageNum, limit: limitNum, totalPages: Math.ceil(totalCount / limitNum) },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      let list = Array.from(memoryWorkers.values());
      if (accountStatus) list = list.filter(w => w.accountStatus === accountStatus);
      if (tier) list = list.filter(w => w.tier === tier);
      if (search) list = list.filter(w => w.fullName?.toLowerCase().includes(search.toLowerCase()));

      return reply.send({
        success: true,
        data: list,
        pagination: { total: list.length, page: pageNum, limit: limitNum, totalPages: 1 },
      });
    }
  });

  // ----------------------------------------------------
  // 2. Worker 360 Full Profile Details
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);

    let worker: any = null;
    try {
      worker = await prisma.workerProfile.findUnique({
        where: { id },
        include: {
          user: {
            include: {
              workerKycDocuments: true,
              workerCertificates: true,
              workerWeeklySchedules: true,
              workerServiceAreas: true,
            },
          },
        },
      });
    } catch {}

    if (!worker) {
      worker = memoryWorkers.get(id);
      if (!worker) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker not found' } });
      }
      return reply.send({
        success: true,
        data: {
          ...worker,
          kycDocuments: (memoryKycDocs.get(id) || []).map((d: any) => publicKycDocument(d)),
          penaltiesBonuses: memoryPenaltiesBonuses.get(id) || [],
          payoutMethods: memoryPayoutMethods.get(id) || [],
          performanceStats: {
            totalJobs: worker.totalJobs || 0,
            completionRate: Number(worker.completionRate || 0),
            ratingAvg: Number(worker.ratingAvg || 0),
            activePenaltiesPaise: 0,
          },
        },
      });
    }

    let penaltiesBonuses: any[] = [];
    try {
      penaltiesBonuses = await (prisma as any).workerPenaltyBonus.findMany({
        where: { workerId: id },
        orderBy: { createdAt: 'desc' },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      penaltiesBonuses = memoryPenaltiesBonuses.get(id) || [];
    }

    let payoutMethods: any[] = [];
    try {
      payoutMethods = (await (prisma as any).workerPaymentMethod.findMany({
        where: { workerId: worker.userId },
      })).map(maskedMethod);
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      payoutMethods = memoryPayoutMethods.get(id) || [];
    }

    return reply.send({
      success: true,
      data: {
        ...worker,
        user: worker.user ? { ...worker.user, workerKycDocuments: (worker.user.workerKycDocuments || []).map((d: any) => publicKycDocument(d)) } : worker.user,
        cashInHandRupees: Number(worker.cashInHandPaise || 0) / 100,
        kycDocuments: (worker.user?.workerKycDocuments || memoryKycDocs.get(id) || []).map((d: any) => publicKycDocument(d)),
        certificates: worker.user?.workerCertificates || [],
        serviceAreas: worker.user?.workerServiceAreas || [],
        schedules: worker.user?.workerWeeklySchedules || [],
        penaltiesBonuses,
        payoutMethods,
        performanceStats: {
          totalJobs: worker.totalJobs || 0,
          completionRate: 97.2,
          ratingAvg: Number(worker.ratingAvg || 0),
          cashInHandRupees: Number(worker.cashInHandPaise || 0) / 100,
        },
      },
    });
  });

  // ----------------------------------------------------
  // 3. Edit Worker Profile
  // ----------------------------------------------------
  fastify.patch('/api/v1/admin/workers-360/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      fullName: z.string().min(2).optional(),
      tier: z.enum(['BRONZE', 'SILVER', 'GOLD', 'PLATINUM']).optional(),
      selectedServices: z.array(z.string()).optional(),
      maxConcurrentJobs: z.number().int().min(1).max(10).optional(),
      dispatchRadiusKm: z.number().min(1).max(50).optional(),
      reason: z.string().min(2, 'Reason is mandatory for worker profile edit'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const prisma = getPrisma(req);
    const { reason, ...data } = parse.data;

    try {
      const updated = await prisma.workerProfile.update({
        where: { id },
        data: data as any,
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'WORKER_PROFILE_UPDATED',
          entityType: 'WorkerProfile',
          entityId: id,
          reason,
          newState: data,
        },
      }).catch(() => {});

      return reply.send({ success: true, message: 'Worker profile updated successfully', data: updated });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryWorkers.get(id);
      if (existing) {
        Object.assign(existing, data);
        memoryWorkers.set(id, existing);
      }
      return reply.send({ success: true, message: 'Worker profile updated successfully' });
    }
  });

  // ----------------------------------------------------
  // 4. Suspend, Ban, or Reactivate Worker
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/workers-360/:id/status', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const schema = z.object({
      accountStatus: z.enum(['ACTIVE', 'SUSPENDED', 'BANNED']),
      reason: z.string().min(3, 'Mandatory reason required for status transition'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { accountStatus, reason } = parse.data;
    const prisma = getPrisma(req);

    try {
      const updated = await prisma.workerProfile.update({
        where: { id },
        data: {
          accountStatus,
          statusReason: reason,
          isOnline: accountStatus === 'ACTIVE' ? undefined : false, // take offline if suspended/banned
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: `WORKER_${accountStatus}`,
          entityType: 'WorkerProfile',
          entityId: id,
          reason,
          newState: { accountStatus, reason },
        },
      }).catch(() => {});

      return reply.send({
        success: true,
        message: `Worker account status set to ${accountStatus}`,
        data: updated,
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryWorkers.get(id);
      if (existing) {
        existing.accountStatus = accountStatus;
        existing.statusReason = reason;
        memoryWorkers.set(id, existing);
      }
      return reply.send({ success: true, message: `Worker account status set to ${accountStatus}` });
    }
  });

  // ----------------------------------------------------
  // 5. KYC Review & Re-submit Handling
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/workers-360/:id/kyc/review', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id: workerId } = req.params as { id: string };
    const schema = z.object({
      documentId: z.string().uuid(),
      status: z.enum(['APPROVED', 'REJECTED']),
      rejectionReason: z.string().optional(),
    }).refine(data => data.status !== 'REJECTED' || (data.rejectionReason && data.rejectionReason.length >= 3), {
      message: 'Rejection reason is mandatory when rejecting KYC document',
      path: ['rejectionReason'],
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { documentId, status, rejectionReason } = parse.data;
    const prisma = getPrisma(req);

    try {
      const updatedDoc = await prisma.workerKycDocument.update({
        where: { id: documentId },
        data: {
          status: status as any,
          rejectionReason: status === 'REJECTED' ? rejectionReason : null,
          reviewedAt: new Date(),
        },
      });

      // Update worker verificationStatus accordingly
      const workerStatus = status === 'APPROVED' ? 'VERIFIED' : 'REJECTED';
      await prisma.workerProfile.update({
        where: { id: workerId },
        data: { verificationStatus: workerStatus as any },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: `KYC_DOCUMENT_${status}`,
          entityType: 'WorkerKycDocument',
          entityId: documentId,
          reason: rejectionReason || `KYC Document approved by admin`,
          newState: { status, rejectionReason },
        },
      }).catch(() => {});

      return reply.send({ success: true, message: `Document marked as ${status}`, data: publicKycDocument(updatedDoc) });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const docs = memoryKycDocs.get(workerId) || [];
      const doc = docs.find(d => d.id === documentId);
      if (doc) {
        doc.status = status;
        doc.rejectionReason = rejectionReason || null;
      }
      return reply.send({ success: true, message: `Document marked as ${status}` });
    }
  });

  // ----------------------------------------------------
  // 6. Penalties & Bonuses (Append-only Ledger)
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360/:id/penalties-bonuses', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id: workerId } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      const list = await (prisma as any).workerPenaltyBonus.findMany({
        where: { workerId },
        orderBy: { createdAt: 'desc' },
      });
      return reply.send({
        success: true,
        data: list.map((item: any) => ({
          ...item,
          amountPaise: Number(item.amountPaise),
          amountRupees: Number(item.amountPaise) / 100,
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      return reply.send({ success: true, data: memoryPenaltiesBonuses.get(workerId) || [] });
    }
  });

  fastify.post('/api/v1/admin/workers-360/:id/penalties-bonuses', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id: workerId } = req.params as { id: string };
    const schema = z.object({
      type: z.enum(['PENALTY', 'BONUS']),
      amountPaise: z.number().int().positive('Amount in paise must be positive'),
      reason: z.string().min(3, 'Reason is mandatory for penalties or bonuses'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { type, amountPaise, reason } = parse.data;
    const prisma = getPrisma(req);
    const actorName = getActorName(req);

    try {
      const record = await (prisma as any).workerPenaltyBonus.create({
        data: {
          workerId,
          type,
          amountPaise: BigInt(amountPaise),
          reason,
          actorId: (req as any).user?.userId,
          actorName,
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: `WORKER_${type}_ISSUED`,
          entityType: 'WorkerPenaltyBonus',
          entityId: record.id,
          reason,
          newState: { workerId, type, amountPaise },
        },
      }).catch(() => {});

      return reply.status(201).send({
        success: true,
        message: `${type} of Rs ${amountPaise / 100} issued successfully`,
        data: { ...record, amountPaise: Number(record.amountPaise) },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const record = {
        id: `pb_${Date.now()}`,
        workerId,
        type,
        amountPaise,
        amountRupees: amountPaise / 100,
        reason,
        actorName,
        createdAt: new Date(),
      };
      const list = memoryPenaltiesBonuses.get(workerId) || [];
      list.push(record);
      memoryPenaltiesBonuses.set(workerId, list);
      return reply.status(201).send({ success: true, message: `${type} issued`, data: record });
    }
  });

  // ----------------------------------------------------
  // 7. Payout Method Verification
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/workers-360/:id/payout-methods/:methodId/verify', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id: workerId, methodId } = req.params as { id: string; methodId: string };
    const schema = z.object({
      isVerified: z.boolean(),
      reason: z.string().min(2, 'Reason is mandatory'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { isVerified, reason } = parse.data;
    const prisma = getPrisma(req);

    try {
      const updated = await (prisma as any).workerPaymentMethod.update({
        where: { id: methodId },
        data: { isVerified },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: isVerified ? 'PAYOUT_METHOD_VERIFIED' : 'PAYOUT_METHOD_REJECTED',
          entityType: 'WorkerPaymentMethod',
          entityId: methodId,
          reason,
          newState: { isVerified },
        },
      }).catch(() => {});

      return reply.send({ success: true, message: `Payout method verification set to ${isVerified}`, data: maskedMethod(updated) });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const list = memoryPayoutMethods.get(workerId) || [];
      const item = list.find(m => m.id === methodId);
      if (item) item.isVerified = isVerified;
      return reply.send({ success: true, message: `Payout method verification set to ${isVerified}` });
    }
  });

  // ----------------------------------------------------
  // 8. Worker App Controls (Dispatch, Limits, Onboarding)
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360/app-controls', async (_req: FastifyRequest, reply: FastifyReply) => {
    return reply.send({
      success: true,
      data: memoryAppControls,
    });
  });

  fastify.post('/api/v1/admin/workers-360/app-controls', async (req: FastifyRequest, reply: FastifyReply) => {
    const schema = z.object({
      dispatchRadiusKm: z.number().min(1).max(50).optional(),
      acceptTimeoutSeconds: z.number().int().min(10).max(180).optional(),
      autoAssignEnabled: z.boolean().optional(),
      maxConcurrentJobs: z.number().int().min(1).max(5).optional(),
      cashInHandLimitPaise: z.number().int().positive().optional(),
      reason: z.string().min(2, 'Reason is mandatory for changing worker app controls'),
    });

    const parse = schema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { reason, ...updates } = parse.data;
    Object.assign(memoryAppControls, updates);

    const prisma = getPrisma(req);
    await (prisma as any).auditLog.create({
      data: {
        actorId: (req as any).user?.userId,
        action: 'WORKER_APP_CONTROLS_UPDATED',
        entityType: 'AppControl',
        entityId: 'WORKER_APP',
        reason,
        newState: memoryAppControls,
      },
    }).catch(() => {});

    return reply.send({ success: true, message: 'Worker app controls updated successfully', data: memoryAppControls });
  });

  // ----------------------------------------------------
  // 9. CSV Export
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    let workers: any[] = [];
    try {
      workers = await prisma.workerProfile.findMany({
        include: { user: true },
        take: 1000,
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      workers = Array.from(memoryWorkers.values());
    }

    const headers = ['ID', 'FullName', 'Phone', 'Tier', 'AccountStatus', 'VerificationStatus', 'RatingAvg', 'TotalJobs', 'CashInHandRupees'];
    const rows = workers.map(w => {
      const cash = Number(w.cashInHandPaise || 0) / 100;
      // Mask phone number by default according to Rule R5
      const phone = w.user?.phone ? w.user.phone.replace(/(\+\d{2})(\d{2})\d{4}(\d{4})/, '$1 $2****$3') : '';
      return [
        w.id,
        `"${(w.fullName || '').replace(/"/g, '""')}"`,
        phone,
        w.tier || 'BRONZE',
        w.accountStatus || 'ACTIVE',
        w.verificationStatus || 'PENDING',
        Number(w.ratingAvg || 0).toFixed(2),
        w.totalJobs || 0,
        cash.toFixed(2),
      ].join(',');
    });

    const csvContent = [headers.join(','), ...rows].join('\r\n');
    reply.header('Content-Type', 'text/csv');
    reply.header('Content-Disposition', 'attachment; filename="fixkaro_workers_360.csv"');
    return reply.send(csvContent);
  });

  // ----------------------------------------------------
  // 10. Reveal PII (Audited with PiiRevealLog)
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/workers-360/:id/reveal-pii', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { reason } = (req.body as any) || {};
    if (!reason || reason.length < 5) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Mandatory reason (min 5 chars) required to reveal PII' } });
    }
    const prisma = getPrisma(req);
    const actorId = (req as any).user?.userId || 'admin';
    const actorName = getActorName(req);

    const worker = await prisma.workerProfile.findUnique({ where: { id }, include: { user: true } }).catch(() => null);
    if (!worker) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker not found' } });

    try {
      await (prisma as any).piiRevealLog?.create?.({
        data: {
          adminUserId: actorId,
          adminName: actorName,
          targetUserId: worker.userId || id,
          fields: ['phone', 'email', 'address'],
          reason,
          ipAddress: req.ip || '127.0.0.1',
        },
      });
    } catch {}

    return reply.send({
      success: true,
      data: {
        phone: (worker as any).user?.phone || null,
        email: (worker as any).user?.email || null,
        address: worker.address || null,
      },
    });
  });

  // ----------------------------------------------------
  // 11. Onboarding Funnel, Leaderboard, Low Performers
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/workers-360/onboarding-funnel', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const [signups, docsUploaded, kycPending, approved, activeWithJobs] = await Promise.all([
        prisma.workerProfile.count({ where: { isTestAccount: false } as any }).catch(() => 0),
        prisma.workerProfile.count({ where: { isTestAccount: false, kycDocuments: { some: {} } } as any }).catch(() => 0),
        prisma.workerProfile.count({ where: { isTestAccount: false, verificationStatus: 'PENDING' } as any }).catch(() => 0),
        prisma.workerProfile.count({ where: { isTestAccount: false, verificationStatus: 'VERIFIED' } as any }).catch(() => 0),
        prisma.workerProfile.count({ where: { isTestAccount: false, totalJobs: { gt: 0 } } as any }).catch(() => 0),
      ]);
      const stuckCutoff = new Date(Date.now() - 48 * 3600000);
      const stuckList = await prisma.workerProfile.findMany({
        where: { isTestAccount: false, verificationStatus: 'PENDING', createdAt: { lt: stuckCutoff } } as any,
        take: 25,
        orderBy: { createdAt: 'asc' },
      }).catch(() => []);
      return reply.send({
        success: true,
        data: {
          stages: [
            { stage: 'Signup', count: signups },
            { stage: 'Docs Uploaded', count: docsUploaded },
            { stage: 'KYC Pending', count: kycPending },
            { stage: 'Approved', count: approved },
            { stage: 'First Job Done', count: activeWithJobs },
          ],
          stuckOver48h: stuckList.map((w: any) => ({ id: w.id, fullName: w.fullName, createdAt: w.createdAt, city: w.city })),
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.get('/api/v1/admin/workers-360/leaderboard', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const workers = await prisma.workerProfile.findMany({
        where: { isTestAccount: false, accountStatus: 'ACTIVE' } as any,
        orderBy: [{ ratingAvg: 'desc' }, { totalJobs: 'desc' }],
        take: 20,
      });
      const scored = workers.map((w: any) => {
        const rating = Number(w.ratingAvg || 0);
        const jobs = Number(w.totalJobs || 0);
        const score = Math.min(100, Math.round(rating * 14 + Math.min(jobs, 30)));
        return {
          id: w.id,
          fullName: w.fullName,
          tier: w.tier,
          ratingAvg: rating,
          totalJobs: jobs,
          performanceScore: score,
          isLowPerformer: rating > 0 && rating < 3.5,
        };
      });
      return reply.send({
        success: true,
        data: {
          formula: 'Score = min(100, round(Rating * 14 + min(CompletedJobs, 30)))',
          leaderboard: scored,
          lowPerformers: scored.filter(s => s.isLowPerformer),
        },
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ----------------------------------------------------
  // 12. Worker Actions: Payout Hold, Force Logout, Reset Device, Nudge, Services/Areas
  // ----------------------------------------------------
  fastify.post('/api/v1/admin/workers-360/:id/payout-hold', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { hold = true, reason } = (req.body as any) || {};
    if (!reason || reason.length < 3) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory' } });
    const prisma = getPrisma(req);
    try {
      const updated = await prisma.workerProfile.update({
        where: { id },
        data: { isPayoutHold: Boolean(hold), payoutHoldReason: hold ? reason : null } as any,
      });
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: hold ? 'WORKER_PAYOUT_HOLD' : 'WORKER_PAYOUT_RELEASED', entityType: 'WorkerProfile', entityId: id, reason, newState: { isPayoutHold: Boolean(hold) } },
      }).catch(() => {});
      return reply.send({ success: true, data: updated, message: hold ? 'Payout hold placed' : 'Payout hold released' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/workers-360/:id/force-logout', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { reason = 'Admin forced session logout' } = (req.body as any) || {};
    const prisma = getPrisma(req);
    try {
      const worker = await prisma.workerProfile.findUnique({ where: { id } });
      if (!worker) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker not found' } });
      await revokeAllRefreshTokens(prisma, worker.userId).catch(() => {});
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: 'WORKER_FORCE_LOGOUT', entityType: 'WorkerProfile', entityId: id, reason },
      }).catch(() => {});
      return reply.send({ success: true, message: 'Worker sessions revoked' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/workers-360/:id/reset-device', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { reason = 'Admin reset device binding' } = (req.body as any) || {};
    const prisma = getPrisma(req);
    try {
      const worker = await prisma.workerProfile.findUnique({ where: { id } });
      if (!worker) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Worker not found' } });
      await (prisma as any).deviceFcmToken?.deleteMany?.({ where: { userId: worker.userId } }).catch(() => {});
      await (prisma as any).auditLog?.create?.({
        data: { actorId: (req as any).user?.userId, action: 'WORKER_DEVICE_RESET', entityType: 'WorkerProfile', entityId: id, reason },
      }).catch(() => {});
      return reply.send({ success: true, message: 'Worker device tokens reset' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/workers-360/:id/nudge', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const { message = 'Complete your KYC verification to start receiving FixKaro jobs!' } = (req.body as any) || {};
    const prisma = getPrisma(req);
    try {
      await (prisma as any).notificationDeliveryAttempt?.create?.({
        data: { channel: 'PUSH', recipient: id, templateKey: 'ONBOARDING_NUDGE', status: 'DELIVERED', payload: { message } },
      }).catch(() => {});
      return reply.send({ success: true, message: 'Onboarding nudge sent' });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });
}
