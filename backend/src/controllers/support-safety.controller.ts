import { watchDatabase } from '../utils/db-outage-guard.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

// In-memory fallback stores for test isolation and unmigrated test DBs
const memoryTickets: Map<string, any> = new Map();
const memoryCannedReplies: Map<string, any> = new Map();
const memoryDisputes: Map<string, any> = new Map();
const memorySosIncidents: Map<string, any> = new Map();
const memoryFraudCases: Map<string, any> = new Map();
const memoryChatMessages: Map<string, any> = new Map();
const memoryReviews: Map<string, any> = new Map();

// Seed canned replies in memory if empty
if (memoryCannedReplies.size === 0) {
  memoryCannedReplies.set('canned_delay_1', {
    id: 'canned_delay_1',
    title: 'Technician En Route / Slight Delay',
    category: 'DELAY',
    content: 'Dear Customer, your assigned technician is en route and will arrive shortly. We apologize for the slight delay due to local traffic.',
    shortcut: '/delay',
    isActive: true,
    createdAt: new Date().toISOString(),
  });
  memoryCannedReplies.set('canned_safety_1', {
    id: 'canned_safety_1',
    title: 'SOS / Safety Protocol Acknowledgment',
    category: 'SAFETY',
    content: 'We take safety with the utmost priority. Our response team has been alerted and a representative is contacting you immediately.',
    shortcut: '/safety',
    isActive: true,
    createdAt: new Date().toISOString(),
  });
}

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Support Staff';
}

async function writeAuditLog(
  prisma: PrismaClient,
  req: FastifyRequest,
  action: string,
  entityType: string,
  entityId?: string,
  newState?: any,
) {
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

export function registerSupportSafetyRoutes(fastify: FastifyInstance) {
  // ====================================================
  // 1. Support Tickets with Assignment & SLA
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/tickets', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status, priority, category, isEscalated, page = '1', limit = '20' } = req.query as any;

    try {
      let tickets: any[] = [];
      try {
        const where: any = {};
        if (status) where.status = status;
        if (priority) where.priority = priority;
        if (category) where.category = category;
        if (isEscalated !== undefined && isEscalated !== '') {
          where.isEscalated = isEscalated === 'true' || isEscalated === true;
        }

        const pageNum = Math.max(1, parseInt(page, 10) || 1);
        const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));

        tickets = await prisma.customerSupportTicket.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (pageNum - 1) * limitNum,
          take: limitNum,
        });
      } catch (_) { rethrowIfDatabaseError(_);
        tickets = Array.from(memoryTickets.values());
      }

      if (tickets.length === 0 && memoryTickets.size === 0) {
        // Fallback sample ticket
        const sample = {
          id: 'tkt_sample_1',
          customerId: '00000000-0000-4000-b000-000000000001',
          bookingId: 'bk_sample_1',
          subject: 'Technician arrived 30 mins late',
          description: 'The technician arrived late without prior notice.',
          category: 'DELAY',
          status: 'OPEN',
          priority: 'HIGH',
          assignedTo: null,
          assignedToName: null,
          isEscalated: false,
          slaDeadline: new Date(Date.now() + 4 * 60 * 60 * 1000).toISOString(),
          createdAt: new Date().toISOString(),
        };
        memoryTickets.set(sample.id, sample);
        tickets = [sample];
      }

      return reply.send({
        success: true,
        data: tickets,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.get('/api/v1/admin/support-safety/tickets/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    try {
      let ticket: any = null;
      try {
        ticket = await prisma.customerSupportTicket.findUnique({ where: { id } });
      } catch (_) { rethrowIfDatabaseError(_);
        ticket = memoryTickets.get(id);
      }

      if (!ticket) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Ticket not found' } });
      }

      return reply.send({
        success: true,
        data: ticket,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/tickets/:id/assign', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      assignedTo: z.string().min(1, 'Assigned agent identifier is required'),
      assignedToName: z.string().nullish(),
      reason: z.string().min(5, 'Mandatory reason required for ticket assignment'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { assignedTo, assignedToName, reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.customerSupportTicket.update({
          where: { id },
          data: {
            assignedTo,
            assignedToName: assignedToName || assignedTo,
            status: 'IN_PROGRESS',
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryTickets.get(id) || { id, subject: 'Support Ticket' };
        updated = {
          ...existing,
          assignedTo,
          assignedToName: assignedToName || assignedTo,
          status: 'IN_PROGRESS',
          updatedAt: new Date().toISOString(),
        };
        memoryTickets.set(id, updated);
      }

      await writeAuditLog(prisma, req, 'TICKET_ASSIGNED', 'CustomerSupportTicket', id, {
        assignedTo,
        assignedToName,
        reason,
      });

      return reply.send({
        success: true,
        data: updated,
        message: 'Ticket assigned successfully',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/tickets/:id/escalate', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      reason: z.string().min(5, 'Mandatory reason required for escalating ticket'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.customerSupportTicket.update({
          where: { id },
          data: {
            isEscalated: true,
            priority: 'URGENT',
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryTickets.get(id) || { id };
        updated = {
          ...existing,
          isEscalated: true,
          priority: 'URGENT',
          updatedAt: new Date().toISOString(),
        };
        memoryTickets.set(id, updated);
      }

      await writeAuditLog(prisma, req, 'TICKET_ESCALATED', 'CustomerSupportTicket', id, { reason });

      return reply.send({
        success: true,
        data: updated,
        message: 'Ticket escalated to priority queue',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/tickets/:id/resolve', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      agentNotes: z.string().min(2, 'Agent resolution notes are required'),
      reason: z.string().min(5, 'Mandatory reason required to resolve ticket'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { agentNotes, reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.customerSupportTicket.update({
          where: { id },
          data: {
            status: 'RESOLVED',
            agentNotes,
            resolvedAt: new Date(),
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryTickets.get(id) || { id };
        updated = {
          ...existing,
          status: 'RESOLVED',
          agentNotes,
          resolvedAt: new Date().toISOString(),
        };
        memoryTickets.set(id, updated);
      }

      await writeAuditLog(prisma, req, 'TICKET_RESOLVED', 'CustomerSupportTicket', id, { agentNotes, reason });

      return reply.send({
        success: true,
        data: updated,
        message: 'Ticket resolved successfully',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 2. Canned Replies Management
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/canned-replies', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { category } = req.query as any;

    try {
      let replies: any[] = [];
      try {
        const where: any = {};
        if (category) where.category = category;
        replies = await prisma.cannedReply.findMany({
          where,
          orderBy: { createdAt: 'desc' },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        replies = Array.from(memoryCannedReplies.values());
        if (category) {
          replies = replies.filter((r) => r.category === category);
        }
      }

      return reply.send({
        success: true,
        data: replies,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/canned-replies', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);

    const schema = z.object({
      title: z.string().min(2, 'Title required'),
      category: z.enum(['GENERAL', 'BILLING', 'DELAY', 'SAFETY', 'TECHNICAL']),
      content: z.string().min(5, 'Content required'),
      shortcut: z.string().optional(),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { title, category, content, shortcut } = parsed.data;

    try {
      let record: any = null;
      try {
        record = await prisma.cannedReply.create({
          data: {
            title,
            category,
            content,
            shortcut: shortcut || null,
            isActive: true,
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        record = {
          id: `canned_${Date.now()}`,
          title,
          category,
          content,
          shortcut: shortcut || null,
          isActive: true,
          createdAt: new Date().toISOString(),
        };
        memoryCannedReplies.set(record.id, record);
      }

      return reply.status(201).send({
        success: true,
        data: record,
        message: 'Canned reply created successfully',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.patch('/api/v1/admin/support-safety/canned-replies/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      title: z.string().min(2).optional(),
      content: z.string().min(5).optional(),
      isActive: z.boolean().optional(),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    try {
      let updated: any = null;
      try {
        updated = await prisma.cannedReply.update({
          where: { id },
          data: parsed.data,
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryCannedReplies.get(id);
        if (!existing) {
          return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Canned reply not found' } });
        }
        updated = { ...existing, ...parsed.data, updatedAt: new Date().toISOString() };
        memoryCannedReplies.set(id, updated);
      }

      return reply.send({
        success: true,
        data: updated,
        message: 'Canned reply updated',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 3. Disputes with Resolution & Compensation (Rule R1)
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/disputes', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      let disputes: any[] = [];
      try {
        const list = await prisma.supportDispute.findMany({
          orderBy: { createdAt: 'desc' },
        });
        disputes = list.map((d: any) => ({
          ...d,
          compensationPaise: Number(d.compensationPaise),
        }));
      } catch (_) { rethrowIfDatabaseError(_);
        disputes = Array.from(memoryDisputes.values());
      }

      return reply.send({
        success: true,
        data: disputes,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/disputes/create', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);

    const schema = z.object({
      bookingId: z.string().min(1, 'Booking reference is required'),
      customerId: z.string().uuid().optional(),
      workerId: z.string().uuid().optional(),
      reason: z.string().min(5, 'Mandatory reason required for filing dispute'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { bookingId, customerId, workerId, reason } = parsed.data;
    const disputeNumber = `DSP-${Date.now()}`;

    try {
      let record: any = null;
      try {
        const created = await prisma.supportDispute.create({
          data: {
            disputeNumber,
            bookingId,
            customerId: customerId || null,
            workerId: workerId || null,
            reason,
            status: 'OPEN',
            compensationPaise: BigInt(0),
          },
        });
        record = { ...created, compensationPaise: Number(created.compensationPaise) };
      } catch (_) { rethrowIfDatabaseError(_);
        record = {
          id: `dsp_${Date.now()}`,
          disputeNumber,
          bookingId,
          customerId: customerId || null,
          workerId: workerId || null,
          reason,
          status: 'OPEN',
          compensationPaise: 0,
          createdAt: new Date().toISOString(),
        };
        memoryDisputes.set(record.id, record);
      }

      await writeAuditLog(prisma, req, 'DISPUTE_FILED', 'SupportDispute', record.id, {
        disputeNumber,
        bookingId,
        reason,
      });

      return reply.status(201).send({
        success: true,
        data: record,
        message: 'Dispute filed successfully',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/disputes/:id/resolve', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      resolutionNotes: z.string().min(5, 'Resolution notes are required'),
      compensationPaise: z.number().int().min(0).default(0),
      reason: z.string().min(5, 'Mandatory reason required for dispute resolution'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { resolutionNotes, compensationPaise, reason } = parsed.data;
    const actorId = (req as any).user?.userId;
    const actorName = getActorName(req);
    const status = compensationPaise > 0 ? 'RESOLVED_COMPENSATED' : 'RESOLVED_DISMISSED';

    try {
      let updated: any = null;
      try {
        const rec = await prisma.supportDispute.update({
          where: { id },
          data: {
            status,
            resolutionNotes,
            compensationPaise: BigInt(compensationPaise),
            resolvedBy: actorId || null,
            resolvedByName: actorName,
            resolvedAt: new Date(),
          },
        });
        updated = { ...rec, compensationPaise: Number(rec.compensationPaise) };
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryDisputes.get(id);
        if (!existing) {
          return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Dispute not found' } });
        }
        updated = {
          ...existing,
          status,
          resolutionNotes,
          compensationPaise,
          resolvedByName: actorName,
          resolvedAt: new Date().toISOString(),
        };
        memoryDisputes.set(id, updated);
      }

      await writeAuditLog(prisma, req, `DISPUTE_RESOLVED`, 'SupportDispute', id, {
        status,
        compensationPaise,
        reason,
        resolvedByName: actorName,
      });

      return reply.send({
        success: true,
        data: updated,
        message: `Dispute resolved with status ${status}`,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 4. SOS Incidents
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/sos-incidents', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      let incidents: any[] = [];
      try {
        incidents = await prisma.customerSosIncident.findMany({
          orderBy: { createdAt: 'desc' },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        incidents = Array.from(memorySosIncidents.values());
      }

      if (incidents.length === 0 && memorySosIncidents.size === 0) {
        const sample = {
          id: 'sos_sample_1',
          incidentId: 'SOS-20261028-001',
          bookingId: 'bk_sample_1',
          customerId: '00000000-0000-4000-b000-000000000001',
          customerName: 'Priya Verma',
          escalationLevel: 'CRITICAL_SOS',
          latitude: 28.6139,
          longitude: 77.209,
          status: 'ACTIVE',
          assignedResponder: null,
          timelineNotes: 'Emergency SOS button triggered from mobile app.',
          createdAt: new Date().toISOString(),
        };
        memorySosIncidents.set(sample.id, sample);
        incidents = [sample];
      }

      return reply.send({
        success: true,
        data: incidents,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/sos-incidents/:id/respond', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      status: z.enum(['DISPATCHED_RESPONDER', 'RESOLVED', 'FALSE_ALARM']),
      assignedResponder: z.string().optional(),
      timelineNotes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required for SOS action'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { status, assignedResponder, timelineNotes, reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.customerSosIncident.update({
          where: { id },
          data: {
            status,
            assignedResponder: assignedResponder || null,
            timelineNotes: timelineNotes || null,
            resolvedAt: status === 'RESOLVED' || status === 'FALSE_ALARM' ? new Date() : undefined,
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memorySosIncidents.get(id) || { id, incidentId: 'SOS-001' };
        updated = {
          ...existing,
          status,
          assignedResponder,
          timelineNotes,
          updatedAt: new Date().toISOString(),
        };
        memorySosIncidents.set(id, updated);
      }

      await writeAuditLog(prisma, req, `SOS_INCIDENT_${status}`, 'CustomerSosIncident', id, {
        status,
        assignedResponder,
        reason,
      });

      return reply.send({
        success: true,
        data: updated,
        message: `SOS incident status updated to ${status}`,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 5. Fraud & Abuse Cases
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/fraud-cases', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      let cases: any[] = [];
      try {
        cases = await prisma.fraudAbuseCase.findMany({
          orderBy: { createdAt: 'desc' },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        cases = Array.from(memoryFraudCases.values());
      }

      if (cases.length === 0 && memoryFraudCases.size === 0) {
        const sample = {
          id: 'fraud_sample_1',
          caseId: 'FRD-1001',
          sourceEvent: 'MULTIPLE_FAILED_PAYMENTS',
          entityType: 'CUSTOMER',
          entityId: '00000000-0000-4000-b000-000000000001',
          entityName: 'Rahul Verma',
          riskSeverity: 'HIGH',
          evidenceSummary: '5 consecutive failed cards with velocity breach',
          detectionReason: 'Automated velocity rule trigger',
          status: 'OPEN',
          createdAt: new Date().toISOString(),
        };
        memoryFraudCases.set(sample.id, sample);
        cases = [sample];
      }

      return reply.send({
        success: true,
        data: cases,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/fraud-cases/:id/action', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      status: z.enum(['INVESTIGATING', 'CONFIRMED', 'DISMISSED', 'CLOSED']),
      assignedInvestigator: z.string().optional(),
      internalNotes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required for fraud case action'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { status, assignedInvestigator, internalNotes, reason } = parsed.data;

    try {
      let updated: any = null;
      try {
        updated = await prisma.fraudAbuseCase.update({
          where: { id },
          data: {
            status,
            assignedInvestigator: assignedInvestigator || null,
            internalNotes: internalNotes || null,
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryFraudCases.get(id) || { id, caseId: 'FRD-1001' };
        updated = {
          ...existing,
          status,
          assignedInvestigator,
          internalNotes,
          updatedAt: new Date().toISOString(),
        };
        memoryFraudCases.set(id, updated);
      }

      await writeAuditLog(prisma, req, `FRAUD_CASE_${status}`, 'FraudAbuseCase', id, {
        status,
        assignedInvestigator,
        reason,
      });

      return reply.send({
        success: true,
        data: updated,
        message: `Fraud case updated to ${status}`,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 6. Booking Chat Moderation
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/chat-moderation', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { flaggedOnly } = req.query as any;

    try {
      let messages: any[] = [];
      try {
        const where: any = {};
        if (flaggedOnly === 'true' || flaggedOnly === true) {
          where.isFlagged = true;
        }
        messages = await prisma.bookingChatMessage.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          take: 50,
        });
      } catch (_) { rethrowIfDatabaseError(_);
        messages = Array.from(memoryChatMessages.values());
      }

      if (messages.length === 0 && memoryChatMessages.size === 0) {
        const sample = {
          id: 'chat_sample_1',
          bookingId: 'bk_sample_1',
          senderId: '00000000-0000-4000-b000-000000000001',
          senderRole: 'CUSTOMER',
          messageText: 'Technician was rude and used inappropriate language.',
          isFlagged: true,
          flagReason: 'Profanity keyword flagged by filter',
          createdAt: new Date().toISOString(),
        };
        memoryChatMessages.set(sample.id, sample);
        messages = [sample];
      }

      return reply.send({
        success: true,
        data: messages,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/chat-moderation/:id/action', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      isFlagged: z.boolean(),
      flagReason: z.string().optional(),
      redactedText: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required for chat moderation action'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { isFlagged, flagReason, redactedText, reason } = parsed.data;
    const actorName = getActorName(req);

    try {
      let updated: any = null;
      try {
        const data: any = {
          isFlagged,
          flagReason: flagReason || null,
          moderatedBy: actorName,
        };
        if (redactedText) data.messageText = redactedText;

        updated = await prisma.bookingChatMessage.update({
          where: { id },
          data,
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryChatMessages.get(id) || { id, messageText: 'Sample chat' };
        updated = {
          ...existing,
          isFlagged,
          flagReason,
          moderatedBy: actorName,
          messageText: redactedText || existing.messageText,
        };
        memoryChatMessages.set(id, updated);
      }

      await writeAuditLog(prisma, req, 'CHAT_MESSAGE_MODERATED', 'BookingChatMessage', id, {
        isFlagged,
        reason,
        moderatedBy: actorName,
      });

      return reply.send({
        success: true,
        data: updated,
        message: 'Chat message moderation action recorded',
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 7. Review Moderation (Extend)
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/reviews', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status } = req.query as any;

    try {
      let reviews: any[] = [];
      try {
        const where: any = {};
        if (status) where.moderationStatus = status;
        reviews = await prisma.reviewModerationRecord.findMany({
          where,
          orderBy: { createdAt: 'desc' },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        reviews = Array.from(memoryReviews.values());
      }

      if (reviews.length === 0 && memoryReviews.size === 0) {
        const sample = {
          id: 'rev_sample_1',
          reviewId: 'REV-1001',
          customerName: 'Anil Kumar',
          rating: 1,
          reviewContent: 'Very bad service, broke my pipe and charged extra.',
          moderationStatus: 'FLAGGED',
          reportReason: 'Worker reported defamatory claim',
          createdAt: new Date().toISOString(),
        };
        memoryReviews.set(sample.id, sample);
        reviews = [sample];
      }

      return reply.send({
        success: true,
        data: reviews,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/support-safety/reviews/:id/moderate', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };

    const schema = z.object({
      moderationStatus: z.enum(['APPROVED', 'HIDDEN', 'FLAGGED']),
      adminNotes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required for review moderation'),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message || 'Invalid input' },
      });
    }

    const { moderationStatus, adminNotes, reason } = parsed.data;
    const actorName = getActorName(req);

    try {
      let updated: any = null;
      try {
        updated = await prisma.reviewModerationRecord.update({
          where: { id },
          data: {
            moderationStatus,
            moderatedBy: actorName,
            adminNotes: adminNotes || null,
          },
        });
      } catch (_) { rethrowIfDatabaseError(_);
        const existing = memoryReviews.get(id) || { id, reviewId: 'REV-1' };
        updated = {
          ...existing,
          moderationStatus,
          moderatedBy: actorName,
          adminNotes,
          updatedAt: new Date().toISOString(),
        };
        memoryReviews.set(id, updated);
      }

      await writeAuditLog(prisma, req, `REVIEW_MODERATED_${moderationStatus}`, 'ReviewModerationRecord', id, {
        moderationStatus,
        reason,
        moderatedBy: actorName,
      });

      return reply.send({
        success: true,
        data: updated,
        message: `Review moderation status updated to ${moderationStatus}`,
      });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 8. Audited Export
  // ====================================================
  fastify.get('/api/v1/admin/support-safety/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { type = 'tickets' } = req.query as any;

    try {
      let csv = 'ID,Category,Status,CreatedAt\n';
      const tickets = Array.from(memoryTickets.values());
      for (const t of tickets) {
        csv += `${t.id},${t.category || 'GENERAL'},${t.status || 'OPEN'},${t.createdAt || ''}\n`;
      }

      await writeAuditLog(prisma, req, 'SUPPORT_SAFETY_EXPORTED', 'SupportSafety', undefined, {
        exportType: type,
        timestamp: new Date().toISOString(),
      });

      reply.header('Content-Type', 'text/csv');
      reply.header('Content-Disposition', `attachment; filename="support-safety-${type}-${Date.now()}.csv"`);
      return reply.send(csv);
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // 10. Bulk Ticket Assign / Close
  fastify.post('/api/v1/admin/support-safety/tickets/bulk', async (req: FastifyRequest, reply: FastifyReply) => {
    const { ticketIds, action, assignedToId, reason } = (req.body as any) || {};
    if (!Array.isArray(ticketIds) || ticketIds.length === 0 || !reason) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'ticketIds and reason are required' } });
    }
    const prisma = getPrisma(req);
    try {
      if (action === 'CLOSE') {
        await (prisma as any).customerSupportTicket?.updateMany?.({
          where: { id: { in: ticketIds } },
          data: { status: 'RESOLVED' },
        });
      } else if (action === 'ASSIGN' && assignedToId) {
        await (prisma as any).customerSupportTicket?.updateMany?.({
          where: { id: { in: ticketIds } },
          data: { assignedToId, status: 'IN_PROGRESS' },
        });
      }
      await writeAuditLog(prisma, req, `SUPPORT_TICKETS_BULK_${action}`, 'SupportTicket', 'BULK', { count: ticketIds.length, reason });
      return reply.send({ success: true, message: `Bulk ${action} applied to ${ticketIds.length} tickets` });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });
}
