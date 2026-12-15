/**
 * The office side of the YouPI pilot: what is waiting, the kill switch, and bank reconciliation.
 * Registered inside the admin routes under /money-hub, so only people who handle payments reach it.
 */
import { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { PaymentStatus } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { requireAuth, requirePermission } from '../middleware/auth.middleware.js';
import { dailyReport, importStatement } from '../services/youpi-reconciliation.service.js';
import {
  YOUPI_FLAG, YOUPI_ORDER_PREFIX, YOUPI_SESSION_MINUTES,
  isYoupiPilot, observerState, youpiBlockedReason, youpiUsedTodayPaise
} from '../services/youpi.service.js';

const fail = (reply: FastifyReply, status: number, code: string, message: string) =>
  reply.status(status).send({ success: false, error: { code, message } });

export function registerYoupiAdminRoutes(fastify: FastifyInstance, db: () => any) {
  const base = '/api/v1/admin/money-hub/youpi';
  const guard = { preHandler: [requireAuth, requirePermission('payments:refund')] };

  fastify.get(`${base}/overview`, guard, async (_request, reply) => {
    const prisma = db();
    const env = getEnv();
    const [observer, used, blocked, open] = await Promise.all([
      observerState(prisma),
      youpiUsedTodayPaise(prisma),
      youpiBlockedReason(prisma),
      // Waiting, or closed in the last two days in case the money arrived late
      prisma.payment.findMany({
        where: {
          gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX },
          status: { in: [PaymentStatus.CREATED, PaymentStatus.FAILED] },
          createdAt: { gt: new Date(Date.now() - 48 * 60 * 60 * 1000) }
        },
        include: { booking: { select: { bookingReference: true } } },
        orderBy: { createdAt: 'desc' },
        take: 100
      })
    ]);
    const switched = new Set((await prisma.auditLog.findMany({
      where: { action: 'PAYMENT_SWITCHED_TO_CASH', entityId: { in: open.map((p: any) => p.bookingId) } },
      select: { entityId: true }
    })).map((a: any) => a.entityId));
    return reply.send({
      success: true,
      data: {
        blockedReason: blocked,
        pilot: isYoupiPilot(),
        observerSilent: isYoupiPilot() && observer.silent,
        lastHeartbeatAt: observer.lastSeenAt,
        usedTodayPaise: Number(used),
        dailyCapPaise: env.YOUPI_DAILY_CAP_PAISE,
        perBookingCapPaise: env.YOUPI_MAX_PAISE,
        pending: open.map((p: any) => ({
          paymentId: p.id,
          bookingReference: p.booking.bookingReference,
          amountPaise: Number(p.amountPaise),
          createdAt: p.createdAt,
          switchedToCash: switched.has(p.bookingId),
          expired: p.status === PaymentStatus.FAILED || Date.now() - p.createdAt.getTime() > YOUPI_SESSION_MINUTES * 60000
        }))
      }
    });
  });

  // Off only: switching YouPI back on is a deliberate step in App Control
  fastify.post(`${base}/kill-switch`, guard, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = db();
    await prisma.$transaction([
      prisma.featureFlag.upsert({
        where: { key: YOUPI_FLAG },
        create: { key: YOUPI_FLAG, enabled: false, label: 'YouPI UPI (pilot)', category: 'PAYMENT', updatedBy: request.user!.userId },
        update: { enabled: false, updatedBy: request.user!.userId }
      }),
      prisma.auditLog.create({ data: { actorId: request.user!.userId, action: 'YOUPI_KILL_SWITCH', entityType: 'FeatureFlag' } })
    ]);
    return reply.send({ success: true, data: { enabled: false } });
  });

  fastify.post(`${base}/statement`, guard, async (request: FastifyRequest, reply: FastifyReply) => {
    const parsed = z.object({ csv: z.string().min(1).max(900_000) }).safeParse(request.body);
    if (!parsed.success) return fail(reply, 400, 'VALIDATION_ERROR', 'Send the bank statement as CSV text.');
    const prisma = db();
    let result;
    try {
      result = await importStatement(prisma, parsed.data.csv, request.user!.userId);
    } catch (error) {
      if (error instanceof Error && error.message === 'NO_HEADER') {
        return fail(reply, 400, 'NO_HEADER', 'No header row with a date and an amount (or credit) column was found.');
      }
      throw error;
    }
    await prisma.auditLog.create({
      data: { actorId: request.user!.userId, action: 'YOUPI_STATEMENT_UPLOADED', entityType: 'YoupiStatement', newState: { added: result.added, matched: result.matched } }
    });
    return reply.send({ success: true, data: result });
  });

  fastify.get(`${base}/report`, guard, async (request: FastifyRequest, reply: FastifyReply) => {
    const date = (request.query as { date?: string }).date ?? new Date(Date.now() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || Number.isNaN(Date.parse(date))) return fail(reply, 400, 'VALIDATION_ERROR', 'date must be YYYY-MM-DD.');
    return reply.send({ success: true, data: await dailyReport(db(), date) });
  });
}
