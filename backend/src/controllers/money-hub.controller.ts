import { adjustedTodayPaise, paidTodayPaise, lockWorker } from '../services/daily-money-limit.service.js';
import { getPlatformControls, isSuperAdmin } from '../services/platform-control.service.js';
import { notifyEligibleWorkers } from '../services/worker-dispatch.service.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { getPaymentGateway } from '../services/razorpay.service.js';
import { notifyBookingStatus } from '../services/booking-state.service.js';
import { deterministicUuid } from '../utils/crypto.js';
import { confirmPaidBooking } from './payment.controller.js';
import { refundNeedsFounder } from '../services/refund-approval.service.js';
import { PENDING_RECONCILE, PENDING_RECONCILE_MESSAGE } from '../services/refund-outcome.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { decryptField, batchAccountFields, publicBatchItem } from '../utils/data-encryption.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { checkIdempotency, linkIdempotencyKey, claimedEntityId } from '../services/money-idempotency.service.js';
import { extractIdempotencyKey } from '../services/idempotency.service.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import { bookingUsedUpi, isYoupiPayment } from '../services/youpi.service.js';
import { sendRefunds } from '../services/booking-cancellation.service.js';
import { PAYOUT_BATCH_PREFIX, PAYOUT_HOLD_TICKET } from '../services/worker-balance.service.js';

class MoneyHubOperationError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string
  ) {
    super(message);
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The captured payment behind a refund, once it is sure the refund fits in what is left of it. */
async function refundablePayment(tx: Prisma.TransactionClient, refund: { id: string; paymentId: string; amountPaise: bigint }) {
  const payment = await tx.payment.findUnique({ where: { id: refund.paymentId } });
  if (!payment || payment.status !== 'CAPTURED' || !payment.gatewayPaymentId || isYoupiPayment(payment)) {
    throw new MoneyHubOperationError(400, 'PAYMENT_NOT_REFUNDABLE', 'This payment can no longer be refunded through the gateway');
  }
  if ((await reservedRefundPaise(tx, refund.paymentId, refund.id)) + refund.amountPaise > payment.amountPaise) {
    throw new MoneyHubOperationError(400, 'OVER_REFUND', 'Over-refund rejected: other refunds on this payment leave too little');
  }
  // The last of the payment only once every other refund has actually gone through
  const processed = await tx.paymentRefund.aggregate({ where: { paymentId: refund.paymentId, status: 'PROCESSED' }, _sum: { amountPaise: true } });
  return { gatewayPaymentId: payment.gatewayPaymentId, isFull: (processed._sum.amountPaise ?? 0n) + refund.amountPaise >= payment.amountPaise };
}

/** One CSV field: quoted, and never starting with something a spreadsheet would run as a formula. */
function csvCell(value: string) {
  const safe = /^[=+\-@\t\r]/.test(value) ? `'${value}` : value;
  return /[",\n\r]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe;
}

/**
 * Puts every waiting worker payout request into one batch and marks each PROCESSING, so it cannot
 * be batched twice. The batch number in `providerReference` ties a request to its batch until the
 * bank's UTR replaces it.
 */
async function batchWaitingPayouts(tx: Prisma.TransactionClient, req: FastifyRequest, batchNumber: string, reason: string) {
  const locked = await tx.$queryRaw<{ id: string }[]>`SELECT id FROM worker_payouts WHERE status = 'REQUESTED' ORDER BY created_at FOR UPDATE`;
  const requests = await tx.workerPayout.findMany({ where: { id: { in: locked.map((r) => r.id) } }, orderBy: { createdAt: 'asc' } });
  const userIds = [...new Set(requests.map((r) => r.workerId))];
  const [profiles, methods, paused] = await Promise.all([
    tx.workerProfile.findMany({ where: { userId: { in: userIds.filter((id) => UUID_RE.test(id)) } } }),
    tx.workerPaymentMethod.findMany({ where: { workerId: { in: userIds } } }),
    tx.workerSupportTicket.findMany({ where: { workerId: { in: userIds.filter((id) => UUID_RE.test(id)) }, ...PAYOUT_HOLD_TICKET }, select: { workerId: true } }),
  ]);

  const skipped: { payoutId: string; reason: string }[] = [];
  const items: { payoutId: string; workerId: string; workerName: string; amountPaise: bigint; bankAccount: string | null; bankAccountEnc: string | null; bankLast4: string | null; ifscCode: string | null; status: string }[] = [];
  for (const request of requests) {
    const profile = profiles.find((p) => p.userId === request.workerId);
    const method = methods.find((m) => m.id === request.payoutMethodId && m.workerId === request.workerId);
    // Held encrypted; decrypted only to check it and to store the batch item's copy
    const account = method ? decryptField(method.details) : '';
    const problem = !profile ? 'WORKER_NOT_FOUND'
      : profile.verificationStatus !== 'VERIFIED' || profile.accountStatus !== 'ACTIVE' ? 'WORKER_NOT_ACTIVE'
      : profile.isPayoutHold || paused.some((t) => t.workerId === request.workerId) ? 'PAYOUT_ON_HOLD'
      : !method || account.length > 50 || (!account.includes('@') && !method.ifsc) ? 'NO_BANK_DETAILS'
      : null;
    if (problem) skipped.push({ payoutId: request.id, reason: problem });
    else items.push({
      payoutId: request.id, workerId: profile!.id, workerName: method!.accountHolderName || profile!.fullName,
      amountPaise: request.amountPaise, ...batchAccountFields(account), ifscCode: method!.ifsc?.slice(0, 20) ?? null, status: 'PENDING',
    });
  }
  if (items.length === 0) {
    throw new MoneyHubOperationError(400, 'NO_PENDING_PAYOUTS', skipped.length
      ? `No payout can be sent: ${skipped.length} request(s) are on hold or have no bank details`
      : 'No worker has asked for a payout');
  }

  const totalAmountPaise = items.reduce((sum, i) => sum + i.amountPaise, 0n);
  const batch = await tx.payoutBatch.create({
    data: {
      batchNumber, totalAmountPaise, workerCount: new Set(items.map((i) => i.workerId)).size, status: 'PENDING_APPROVAL',
      requesterId: getActorId(req), requesterName: getActorName(req),
      items: { create: items.map(({ payoutId: _payoutId, ...item }) => item) },
    },
    include: { items: true },
  });
  await tx.workerPayout.updateMany({ where: { id: { in: items.map((i) => i.payoutId) } }, data: { status: 'PROCESSING', providerReference: batchNumber } });
  await writeAuditLog(tx, req, 'PAYOUT_BATCH_CREATED', 'PayoutBatch', batch.id, {
    batchNumber, totalAmountPaise: Number(totalAmountPaise), workerPayoutIds: items.map((i) => i.payoutId), skipped, reason,
  });
  return { batch, skipped };
}

/** Serialises refund decisions on one payment, so two cannot both pass the balance check. */
async function lockPayment(tx: Prisma.TransactionClient, paymentId: string) {
  await tx.$executeRaw`SELECT id FROM payments WHERE id = ${paymentId}::uuid FOR UPDATE`;
}

/** Paise of a payment already refunded, or reserved by a refund still in progress. */
async function reservedRefundPaise(tx: Prisma.TransactionClient, paymentId: string, exceptRefundId?: string) {
  const agg = await tx.paymentRefund.aggregate({
    where: { paymentId, status: { notIn: ['REJECTED', 'FAILED'] }, ...(exceptRefundId ? { id: { not: exceptRefundId } } : {}) },
    _sum: { amountPaise: true },
  });
  return agg._sum.amountPaise ?? 0n;
}

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

function getActorId(req: FastifyRequest): string | null {
  return (req as any).user?.userId || null;
}

function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Finance Staff';
}

async function writeAuditLog(
  prisma: PrismaClient | Prisma.TransactionClient,
  req: FastifyRequest,
  action: string,
  entityType: string,
  entityId?: string,
  newState?: any,
) {
  await prisma.auditLog.create({
    data: {
      actorId: getActorId(req),
      action,
      entityType,
      entityId: entityId || null,
      newState: newState || null,
    },
  });
}

/** Atomically increment a number sequence and return the next formatted value. */
async function nextSequenceNumber(prisma: PrismaClient | Prisma.TransactionClient, sequenceName: string): Promise<string> {
  const year = new Date().getFullYear();
  // Use raw SQL for atomic increment
  const rows = await prisma.$queryRaw<{ current_value: bigint; prefix: string | null }[]>`
    UPDATE number_sequences
    SET current_value = current_value + 1, updated_at = NOW()
    WHERE sequence_name = ${sequenceName} AND year = ${year}
    RETURNING current_value, prefix
  `;
  if (rows.length === 0) {
    // Sequence not seeded yet — insert it
    await prisma.$executeRaw`
      INSERT INTO number_sequences (sequence_name, current_value, prefix, year)
      VALUES (${sequenceName}, 1, ${sequenceName.substring(0, 3)}, ${year})
      ON CONFLICT (sequence_name, year) DO UPDATE SET current_value = number_sequences.current_value + 1, updated_at = NOW()
    `;
    const r2 = await prisma.$queryRaw<{ current_value: bigint; prefix: string | null }[]>`
      SELECT current_value, prefix FROM number_sequences WHERE sequence_name = ${sequenceName} AND year = ${year}
    `;
    const v = Number(r2[0]?.current_value ?? 1);
    const pfx = r2[0]?.prefix ?? sequenceName.substring(0, 3);
    return `${pfx}-${year}-${String(v).padStart(4, '0')}`;
  }
  const v = Number(rows[0].current_value);
  const pfx = rows[0].prefix ?? sequenceName.substring(0, 3);
  return `${pfx}-${year}-${String(v).padStart(4, '0')}`;
}

/** Load all money hub settings as a key→value object. */
async function loadSettings(prisma: PrismaClient | Prisma.TransactionClient): Promise<Record<string, any>> {
  try {
    const rows = await prisma.moneyHubSetting.findMany();
    const result: Record<string, any> = {
      refundApprovalLimitPaise: 200000,
      payoutBatchApprovalLimitPaise: 5000000,
      cashInHandLimitPaise: 500000,
      payoutSchedule: 'WEEKLY_TUESDAY',
      bankFileFormat: 'HDFC_CMS_NEFT',
      refundSlaHours: 24,
    };
    for (const row of rows) {
      const v = row.settingValue;
      result[row.settingKey] = isNaN(Number(v)) ? v : Number(v);
    }
    return result;
  } catch (_) {
    return {
      refundApprovalLimitPaise: 200000,
      payoutBatchApprovalLimitPaise: 5000000,
      cashInHandLimitPaise: 500000,
      payoutSchedule: 'WEEKLY_TUESDAY',
      bankFileFormat: 'HDFC_CMS_NEFT',
      refundSlaHours: 24,
    };
  }
}


// ---------------------------------------------------------------------------
export function registerMoneyHubRoutes(fastify: FastifyInstance) {

  // ====================================================
  // 1. Commission Rules (Global, per service, per tier)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/commissions', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const rules = await prisma.commissionRule.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: rules });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/commissions', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const schema = z.object({
      scope: z.enum(['GLOBAL', 'SERVICE', 'TIER']),
      serviceId: z.string().uuid().optional(),
      workerTier: z.enum(['BRONZE', 'SILVER', 'GOLD', 'PLATINUM']).optional(),
      ratePercent: z.number().min(0).max(100),
      effectiveFrom: z.string().datetime().optional(),
      notes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required for commission change'),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { scope, serviceId, workerTier, ratePercent, effectiveFrom, notes, reason } = parsed.data;
    try {
      const record = await prisma.$transaction(async (tx) => {
        const created = await tx.commissionRule.create({
          data: {
            scope,
            serviceId: serviceId || null,
            workerTier: workerTier || null,
            ratePercent,
            effectiveFrom: effectiveFrom ? new Date(effectiveFrom) : new Date(),
            isActive: true,
            notes: notes || null,
          },
        });
        await writeAuditLog(tx, req, 'COMMISSION_RULE_CREATED', 'CommissionRule', created.id, { scope, ratePercent, reason });
        return created;
      });
      return reply.status(201).send({ success: true, data: record, message: 'Commission rule created. Applies to new bookings only.' });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.patch('/api/v1/admin/money-hub/commissions/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const schema = z.object({
      ratePercent: z.number().min(0).max(100).optional(),
      isActive: z.boolean().optional(),
      notes: z.string().optional(),
      reason: z.string().min(5, 'Mandatory reason required'),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { reason, ...updates } = parsed.data;
    try {
      const updated = await prisma.$transaction(async (tx) => {
        const result = await tx.commissionRule.update({ where: { id }, data: updates });
        await writeAuditLog(tx, req, 'COMMISSION_RULE_UPDATED', 'CommissionRule', id, { ...updates, reason });
        return result;
      });
      return reply.send({ success: true, data: updated });
    } catch (err: any) {
      if (err?.code === 'P2025') return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Commission rule not found' } });
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 2. Refunds (Maker-Checker, idempotency, over-refund guard)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/refunds', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status, page = '1', limit = '20' } = req.query as any;
    try {
      const where: any = {};
      if (status) where.status = status;
      const pageNum = Math.max(1, parseInt(page, 10) || 1);
      const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
      const [list, total] = await Promise.all([
        prisma.paymentRefund.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (pageNum - 1) * limitNum,
          take: limitNum,
        }),
        prisma.paymentRefund.count({ where }),
      ]);
      const data = list.map((r: any) => ({ ...r, amountPaise: Number(r.amountPaise) }));
      return reply.send({ success: true, data, total, page: pageNum, limit: limitNum });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/refunds/request', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const schema = z.object({
      bookingId: z.string().min(1, 'Booking ID required'),
      paymentId: z.string().optional(),
      customerId: z.string().optional(),
      amountPaise: z.number().int().positive('Refund amount must be positive integer paise'),
      reason: z.string().min(5, 'Mandatory reason required'),
      reasonCode: z.string().optional(),
      refundMethod: z.enum(['ORIGINAL', 'WALLET']).optional(),
      idempotencyKey: z.string().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { bookingId: bookingRef, paymentId, amountPaise, reason, refundMethod, idempotencyKey } = parsed.data;
    if (refundMethod === 'WALLET') {
      return reply.status(400).send({ success: false, error: { code: 'REFUND_METHOD_UNSUPPORTED', message: 'Refunds go back to the original payment method.' } });
    }

    try {
      // The admin types a booking reference (or id); the payment and customer come from the booking
      const booking = await prisma.booking.findFirst({
        where: UUID_RE.test(bookingRef) ? { id: bookingRef } : { bookingReference: bookingRef },
        select: { id: true, customerId: true },
      });
      if (!booking) throw new MoneyHubOperationError(404, 'BOOKING_NOT_FOUND', 'Booking not found');
      const bookingId = booking.id;
      const payment = await prisma.payment.findFirst({
        where: { bookingId, status: 'CAPTURED', ...(paymentId ? { id: paymentId } : {}) },
        orderBy: { amountPaise: 'desc' },
      });
      if (!payment) throw new MoneyHubOperationError(400, 'NO_CAPTURED_PAYMENT', 'This booking has no online payment to refund');
      if (isYoupiPayment(payment)) {
        throw new MoneyHubOperationError(400, 'MANUAL_REFUND_REQUIRED', 'This UPI payment came straight to the bank account; refund it by bank transfer.');
      }

      const result = await prisma.$transaction(async (tx) => {
        const replay = await checkIdempotency(tx, idempotencyKey, 'REFUND_REQUEST');
        if (replay && idempotencyKey) {
          const keyRecord = await tx.moneyIdempotencyKey.findUnique({ where: { idempotencyKey } });
          const existing = keyRecord?.entityId
            ? await tx.paymentRefund.findUnique({ where: { id: keyRecord.entityId } })
            : await tx.paymentRefund.findFirst({ where: { idempotencyKey } });
          if (!existing || keyRecord?.entityType !== 'REFUND_REQUEST' || existing.bookingId !== bookingId) {
            return { conflict: true as const };
          }
          return { refund: existing, replay: true as const };
        }

        await lockPayment(tx, payment.id);
        if ((await reservedRefundPaise(tx, payment.id)) + BigInt(amountPaise) > payment.amountPaise) {
          throw new MoneyHubOperationError(
            400,
            'OVER_REFUND',
            `Over-refund rejected: total refunds would exceed payment amount of ${Number(payment.amountPaise)} paise`
          );
        }

        const created = await tx.paymentRefund.create({
          data: {
            bookingId,
            paymentId: payment.id,
            customerId: booking.customerId,
            amountPaise: BigInt(amountPaise),
            reason,
            status: 'PENDING_APPROVAL',
            requesterId: getActorId(req),
            requesterName: getActorName(req),
            idempotencyKey: idempotencyKey || null,
            refundMethod: refundMethod || 'ORIGINAL',
          },
        });
        await linkIdempotencyKey(tx, idempotencyKey, created.id);
        await writeAuditLog(tx, req, 'REFUND_REQUESTED', 'PaymentRefund', created.id, { bookingId, amountPaise, reason, idempotencyKey });
        return { refund: created, replay: false as const };
      });

      if ('conflict' in result) {
        return reply.status(409).send({ success: false, error: { code: 'IDEMPOTENCY_CONFLICT', message: 'Idempotency key is already associated with another refund request' } });
      }
      return reply.status(result.replay ? 200 : 201).send({
        success: true,
        data: { ...result.refund, amountPaise: Number(result.refund.amountPaise) },
        ...(result.replay ? { note: 'Idempotent replay' } : { message: 'Refund request pending maker-checker approval' }),
      });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/refunds/:id/approve', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const schema = z.object({
      decision: z.enum(['APPROVE', 'REJECT']),
      reason: z.string().min(5, 'Mandatory reason required'),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { decision, reason } = parsed.data;
    const actorId = getActorId(req);
    const actorName = getActorName(req);

    try {
      const rec = await prisma.paymentRefund.findUnique({ where: { id } });
      if (!rec) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Refund not found' } });

      // Maker-checker: approver cannot be requester
      if (rec.requesterId && actorId && rec.requesterId === actorId) {
        return reply.status(403).send({ success: false, error: { code: 'MAKER_CHECKER_VIOLATION', message: 'Approver cannot be the same as requester (maker-checker rule)' } });
      }

      // Claims the request, so it is decided once: a second click or a paid refund gets a 409
      const payment = await prisma.$transaction(async (tx) => {
        await lockPayment(tx, rec.paymentId);
        // The same founder limit as every other refund, counted on everything already refunded on this payment
        if (decision === 'APPROVE') {
          const others = await tx.paymentRefund.aggregate({ where: { paymentId: rec.paymentId, status: { in: ['PROCESSED', 'PENDING'] }, id: { not: id } }, _sum: { amountPaise: true } });
          if (await refundNeedsFounder(tx as unknown as PrismaClient, actorId!, rec.amountPaise, others._sum.amountPaise ?? 0n)) {
            throw new MoneyHubOperationError(403, 'FOUNDER_APPROVAL_REQUIRED', 'This refund is over the limit: only the founder can approve it. It stays waiting for approval.');
          }
        }
        const claimed = await tx.paymentRefund.updateMany({
          where: { id, status: 'PENDING_APPROVAL' },
          data: { status: decision === 'APPROVE' ? 'PENDING' : 'REJECTED', approvedBy: actorId, approvedByName: actorName },
        });
        if (claimed.count === 0) throw new MoneyHubOperationError(409, 'ALREADY_DECIDED', 'This refund has already been decided');
        await writeAuditLog(tx, req, decision === 'APPROVE' ? 'REFUND_APPROVED' : 'REFUND_REJECTED', 'PaymentRefund', id, { decision, reason, approvedByName: actorName });
        return decision === 'REJECT' ? null : refundablePayment(tx, rec);
      });

      // Approval is what sends the money; it used to change the status and stop there
      if (payment) {
        await sendRefunds(
          prisma,
          {
            bookingId: rec.bookingId, actorUserId: actorId!, reason: rec.reason ?? reason,
            auditPrefix: 'REFUND', ledgerLabel: 'Approved Refund',
          },
          [{ id, amountPaise: rec.amountPaise, paymentId: rec.paymentId, ...payment }]
        );
      }
      const final = await prisma.paymentRefund.findUnique({ where: { id } });
      const data = { ...final!, amountPaise: Number(final!.amountPaise) };
      if (final!.status === 'FAILED') {
        return reply.status(502).send({ success: false, error: { code: 'GATEWAY_ERROR', message: 'Refund approved, but the payment gateway refused it. Use Retry.' }, data });
      }
      return reply.send({ success: true, data, message: `Refund ${final!.status.toLowerCase()} successfully` });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // Asks the gateway again about a refund it never confirmed. It is the same refund with the same key, so the gateway
  // answers with what happened the first time instead of paying twice. Anything short of success leaves it pending.
  fastify.post('/api/v1/admin/money-hub/refunds/:id/reconcile', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    try {
      const rec = UUID_RE.test(id) ? await prisma.paymentRefund.findUnique({ where: { id }, include: { payment: true } }) : null;
      if (!rec) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Refund not found' } });
      const unconfirmed = rec.status === 'PENDING' && (rec.failureReason?.startsWith(PENDING_RECONCILE) || rec.createdAt.getTime() < Date.now() - 120_000);
      if (!unconfirmed || !rec.payment.gatewayPaymentId) {
        return reply.status(409).send({ success: false, error: { code: 'NOT_UNCONFIRMED', message: 'This refund is not waiting for a gateway confirmation.' } });
      }
      await sendRefunds(
        prisma,
        { bookingId: rec.bookingId, actorUserId: getActorId(req)!, reason: rec.reason ?? 'Refund', auditPrefix: 'REFUND', ledgerLabel: 'Reconciled Refund', recheck: true },
        [{ id, amountPaise: rec.amountPaise, paymentId: rec.paymentId, gatewayPaymentId: rec.payment.gatewayPaymentId, isFull: false }]
      );
      const final = await prisma.paymentRefund.findUniqueOrThrow({ where: { id } });
      if (final.status === 'PROCESSED') {
        const processed = await prisma.paymentRefund.findMany({ where: { paymentId: rec.paymentId, status: 'PROCESSED' } });
        if (processed.reduce((sum, r) => sum + r.amountPaise, 0n) >= rec.payment.amountPaise) {
          await prisma.payment.update({ where: { id: rec.paymentId }, data: { status: 'REFUNDED' } });
        }
        return reply.send({ success: true, data: { ...final, amountPaise: Number(final.amountPaise) } });
      }
      return reply.status(409).send({ success: false, error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE }, data: { ...final, amountPaise: Number(final.amountPaise) } });
    } catch (err: any) { rethrowIfDatabaseError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: 'Could not re-check the refund.' } });
    }
  });

  // Sends a FAILED refund again as the same refund: a new one for the same money could pay twice,
  // and the gateway recognises this one's key if its first attempt did go through after all
  fastify.post('/api/v1/admin/money-hub/refunds/:id/retry', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    try {
      const { rec, payment } = await prisma.$transaction(async (tx) => {
        const found = UUID_RE.test(id) ? await tx.paymentRefund.findUnique({ where: { id } }) : null;
        if (!found) throw new MoneyHubOperationError(404, 'NOT_FOUND', 'Refund not found');
        await lockPayment(tx, found.paymentId);
        // A retry sends money too: the same limit applies, unless the founder approved this very refund
        const others = await tx.paymentRefund.aggregate({ where: { paymentId: found.paymentId, status: { in: ['PROCESSED', 'PENDING'] }, id: { not: id } }, _sum: { amountPaise: true } });
        if (
          !(found.approvedBy && (await isSuperAdmin(found.approvedBy, tx as unknown as PrismaClient))) &&
          (await refundNeedsFounder(tx as unknown as PrismaClient, getActorId(req)!, found.amountPaise, others._sum.amountPaise ?? 0n))
        ) {
          throw new MoneyHubOperationError(403, 'FOUNDER_APPROVAL_REQUIRED', 'This refund is over the limit: only the founder can retry it.');
        }
        const claimed = await tx.paymentRefund.updateMany({ where: { id, status: 'FAILED' }, data: { status: 'PENDING', failureReason: null } });
        if (claimed.count === 0) throw new MoneyHubOperationError(409, 'NOT_FAILED', 'Only a failed refund can be retried');
        await writeAuditLog(tx, req, 'REFUND_RETRIED', 'PaymentRefund', id, { amountPaise: Number(found.amountPaise) });
        return { rec: found, payment: await refundablePayment(tx, found) };
      });
      await sendRefunds(
        prisma,
        { bookingId: rec.bookingId, actorUserId: getActorId(req)!, reason: rec.reason ?? 'Refund retry', auditPrefix: 'REFUND', ledgerLabel: 'Retried Refund' },
        [{ id, amountPaise: rec.amountPaise, paymentId: rec.paymentId, ...payment }]
      );
      const final = await prisma.paymentRefund.findUniqueOrThrow({ where: { id } });
      const data = { ...final, amountPaise: Number(final.amountPaise) };
      if (final.status === 'PENDING') {
        return reply.status(409).send({ success: false, error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE }, data });
      }
      if (final.status === 'FAILED') {
        return reply.status(502).send({ success: false, error: { code: 'GATEWAY_ERROR', message: final.failureReason || 'The payment gateway refused the refund again' }, data });
      }
      return reply.send({ success: true, data });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 3. Payout Batches (Maker-Checker, UTR unique, no negative)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/payout-batches', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const list = await prisma.payoutBatch.findMany({ orderBy: { createdAt: 'desc' }, include: { items: true } });
      const data = list.map((b: any) => ({
        ...b,
        totalAmountPaise: Number(b.totalAmountPaise),
        items: b.items.map((i: any) => ({ ...publicBatchItem(i), amountPaise: Number(i.amountPaise) })),
      }));
      return reply.send({ success: true, data });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payout-batches/create', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const schema = z.object({
      // Left out, the batch is every worker payout request still waiting
      items: z.array(z.object({
        workerId: z.string().uuid('A real worker is required'),
        workerName: z.string().min(1),
        amountPaise: z.number().int(),
        bankAccount: z.string().optional(),
        ifscCode: z.string().optional(),
      })).min(1, 'At least one worker payout item required').optional(),
      reason: z.string().min(5, 'Mandatory reason required'),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { items, reason } = parsed.data;
    if (process.env.PAYOUT_BATCHES_ENABLED !== 'true') {
      return reply.status(409).send({ success: false, error: { code: 'PAYOUT_BATCHES_DISABLED', message: 'Payout batches are off during the pilot. Pay each request and record its UTR.' } });
    }
    if (items) {
      return reply.status(400).send({ success: false, error: { code: 'MANUAL_BATCH_REMOVED', message: 'A batch is made from the workers\' payout requests, not from typed amounts.' } });
    }
    const batchNumber = `${PAYOUT_BATCH_PREFIX}${Date.now()}`;

    try {
      const { batch, skipped } = await prisma.$transaction((tx) => batchWaitingPayouts(tx, req, batchNumber, reason));
      return reply.status(201).send({
        success: true,
        data: { ...batch, totalAmountPaise: Number(batch.totalAmountPaise), items: batch.items.map((i: any) => ({ ...publicBatchItem(i), amountPaise: Number(i.amountPaise) })), skipped },
        message: 'Payout batch created and submitted for approval',
      });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payout-batches/:id/approve', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const schema = z.object({ reason: z.string().min(5, 'Mandatory reason required') });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { reason } = parsed.data;
    const actorId = getActorId(req);
    const actorName = getActorName(req);

    try {
      const { payoutBatchApprovalLimitPaise } = await loadSettings(prisma);
      const founder = await isSuperAdmin((req as any).user?.userId, prisma);
      // Race-safe: use $transaction with row-level validation
      const batch = await prisma.$transaction(async (tx) => {
        // Lock the row
        const rows = await tx.$queryRaw<{ requester_id: string | null; status: string }[]>`
          SELECT requester_id, status FROM payout_batches WHERE id = ${id}::uuid FOR UPDATE
        `;
        if (rows.length === 0) throw { status: 404, message: 'Payout batch not found' };
        const row = rows[0];
        // Maker-checker
        if (row.requester_id && actorId && row.requester_id === actorId) {
          throw { status: 403, message: 'Approver cannot be the same as requester (maker-checker rule)' };
        }
        if (row.status !== 'PENDING_APPROVAL') {
          throw { status: 409, message: `Batch is already ${row.status}` };
        }
        // No negative items
        const items = await tx.payoutBatchItem.findMany({ where: { batchId: id } });
        if (items.some((i: any) => Number(i.amountPaise) < 0)) {
          throw { status: 400, message: 'Payout cannot go negative — batch contains negative items' };
        }
        const totalPaise = items.reduce((sum: number, i: any) => sum + Number(i.amountPaise), 0);
        if (!founder && totalPaise > Number(payoutBatchApprovalLimitPaise)) {
          throw { status: 403, message: 'This batch is over the founder approval limit. Only the founder can approve it.' };
        }
        if (!founder) {
          for (const item of items as any[]) {
            const paid = await paidTodayPaise(tx, await lockWorker(tx, item.workerId));
            if (paid + BigInt(item.amountPaise) > BigInt(payoutBatchApprovalLimitPaise)) {
              throw { status: 403, message: 'With what was paid today, a worker in this batch is over the founder limit. Only the founder can approve it.' };
            }
          }
        }
        // A worker put on hold or suspended since the batch was made must not be paid by it
        const blocked = await tx.workerProfile.findMany({
          where: {
            id: { in: items.map((i: any) => i.workerId) },
            OR: [{ isPayoutHold: true }, { user: { workerSupportTickets: { some: PAYOUT_HOLD_TICKET } } }, { accountStatus: { not: 'ACTIVE' } }, { verificationStatus: { not: 'VERIFIED' } }],
          },
          select: { fullName: true },
        });
        if (blocked.length > 0) {
          throw { status: 409, message: `On hold or suspended: ${blocked.map((w: any) => w.fullName).join(', ')}. Reject this batch and make a new one.` };
        }
        const updated = await tx.payoutBatch.update({
          where: { id },
          data: { status: 'APPROVED', approvedBy: actorId || null, approvedByName: actorName },
          include: { items: true },
        });
        await writeAuditLog(tx, req, 'PAYOUT_BATCH_APPROVED', 'PayoutBatch', id, { reason, approvedByName: actorName });
        return updated;
      });
      return reply.send({
        success: true,
        data: { ...batch, totalAmountPaise: Number(batch.totalAmountPaise), items: batch.items.map((i: any) => ({ ...publicBatchItem(i), amountPaise: Number(i.amountPaise) })) },
        message: 'Payout batch approved',
      });
    } catch (err: any) {
      if (err?.status) return reply.status(err.status).send({ success: false, error: { code: 'BUSINESS_RULE', message: err.message } });
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // The way out of a wrong batch: its workers' requests go back to waiting
  fastify.post('/api/v1/admin/money-hub/payout-batches/:id/reject', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const parsed = z.object({ reason: z.string().min(5, 'Mandatory reason required') }).safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    try {
      const batch = await prisma.$transaction(async (tx) => {
        // Once its file may be with the bank, some of it may be paid: freeing the requests could pay them
        // again. The way out then is to mark each refused transfer failed.
        const isSent = await tx.auditLog.count({ where: { entityId: id, action: 'PAYOUT_BANK_CSV_EXPORTED' } })
          || await tx.payoutBatchItem.count({ where: { batchId: id, status: 'FAILED' } });
        if (isSent) {
          throw new MoneyHubOperationError(409, 'BANK_FILE_SENT', 'The bank file for this batch has been downloaded, so it cannot be rejected. Mark it paid, and use "Bank refused" on any transfer the bank returned.');
        }
        const claimed = await tx.payoutBatch.updateMany({ where: { id, status: { in: ['PENDING_APPROVAL', 'APPROVED'] } }, data: { status: 'REJECTED' } });
        const found = await tx.payoutBatch.findUnique({ where: { id } });
        if (!found) throw new MoneyHubOperationError(404, 'NOT_FOUND', 'Payout batch not found');
        if (claimed.count === 0) throw new MoneyHubOperationError(409, 'ALREADY_DECIDED', `This batch is already ${found.status}`);
        await tx.workerPayout.updateMany({
          where: { providerReference: found.batchNumber, status: 'PROCESSING' },
          data: { status: 'REQUESTED', providerReference: null },
        });
        await writeAuditLog(tx, req, 'PAYOUT_BATCH_REJECTED', 'PayoutBatch', id, { reason: parsed.data.reason });
        return found;
      });
      return reply.send({ success: true, data: { ...batch, totalAmountPaise: Number(batch.totalAmountPaise) } });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // The bank refused one transfer: that payout fails on its own, which puts its money back in the
  // worker's balance (a FAILED payout counts as neither paid nor pending). The rest of the batch stands.
  fastify.post('/api/v1/admin/money-hub/payout-batches/:id/items/:itemId/fail', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id, itemId } = req.params as { id: string; itemId: string };
    const parsed = z.object({ reason: z.string().trim().min(5, 'The bank\'s reason is required').max(300) }).safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { reason } = parsed.data;
    try {
      const payoutId = await prisma.$transaction(async (tx) => {
        if (!UUID_RE.test(id) || !UUID_RE.test(itemId)) throw new MoneyHubOperationError(404, 'NOT_FOUND', 'Payout not found');
        await tx.$queryRaw`SELECT id FROM payout_batches WHERE id = ${id}::uuid FOR UPDATE`;
        const item = await tx.payoutBatchItem.findFirst({ where: { id: itemId, batchId: id }, include: { batch: true } });
        if (!item) throw new MoneyHubOperationError(404, 'NOT_FOUND', 'Payout not found in this batch');
        if (!['APPROVED', 'DISBURSED'].includes(item.batch.status)) {
          throw new MoneyHubOperationError(409, 'NOT_APPROVED', `This batch is ${item.batch.status}; nothing has been sent to the bank`);
        }
        if (item.status === 'FAILED') throw new MoneyHubOperationError(409, 'ALREADY_FAILED', 'This payout is already marked failed');

        // The worker's own request behind this line: still under the batch number, or the UTR once paid
        const profile = await tx.workerProfile.findUnique({ where: { id: item.workerId }, select: { userId: true } });
        const payout = profile && await tx.workerPayout.findFirst({
          where: {
            workerId: profile.userId, amountPaise: item.amountPaise, status: { in: ['PROCESSING', 'PAID'] },
            providerReference: { in: [item.batch.batchNumber, item.batch.utrNumber].filter((r): r is string => Boolean(r)) },
          },
          orderBy: { createdAt: 'asc' },
        });
        if (!payout) throw new MoneyHubOperationError(409, 'NO_LINKED_PAYOUT', 'No worker payout request is behind this line, so there is nothing to return');
        await tx.payoutBatchItem.update({ where: { id: itemId }, data: { status: 'FAILED' } });
        const failed = await tx.workerPayout.updateMany({ where: { id: payout.id, status: payout.status }, data: { status: 'FAILED', failureReason: reason } });
        if (failed.count === 0) throw new MoneyHubOperationError(409, 'PAYOUT_CHANGED', 'This payout has just changed. Refresh and try again.');
        await writeAuditLog(tx, req, 'PAYOUT_ITEM_FAILED', 'PayoutBatchItem', itemId, {
          batchId: id, workerPayoutId: payout.id, amountPaise: Number(item.amountPaise), previousStatus: payout.status, reason,
        });
        return payout.id;
      });
      return reply.send({ success: true, data: { itemId, payoutId, status: 'FAILED' } });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.get('/api/v1/admin/money-hub/payout-batches/:id/bank-csv', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    try {
      const batch = await prisma.payoutBatch.findUnique({ where: { id }, include: { items: true } });
      if (!batch) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payout batch not found' } });
      // This file moves money: only what a second admin approved may leave
      if (!['APPROVED', 'DISBURSED'].includes(batch.status)) {
        return reply.status(409).send({ success: false, error: { code: 'NOT_APPROVED', message: 'The batch must be approved before its bank file is exported' } });
      }
      // Recorded before the file leaves: from here the batch can no longer be rejected
      await writeAuditLog(prisma, req, 'PAYOUT_BANK_CSV_EXPORTED', 'PayoutBatch', id, { batchNumber: batch.batchNumber, itemCount: batch.items.length });
      let csv = 'WorkerID,WorkerName,AccountNumber,IFSC,AmountRs,PaymentMode\n';
      for (const it of batch.items) {
        if (it.status === 'FAILED') continue; // the bank refused it: its money is back with the worker
        const rs = (Number(it.amountPaise) / 100).toFixed(2);
        // The transfer file for the bank is the one place the full account number leaves the database
        const account = it.bankAccountEnc ? decryptField(it.bankAccountEnc) : it.bankAccount || 'N/A';
        csv += [it.workerId, it.workerName || '', account, it.ifscCode || 'N/A', rs, account.includes('@') ? 'UPI' : 'NEFT'].map(csvCell).join(',') + '\n';
      }
      reply.header('Content-Type', 'text/csv');
      reply.header('Content-Disposition', `attachment; filename="bank-transfer-${batch.batchNumber}.csv"`);
      return reply.send(csv);
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payout-batches/:id/mark-paid', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const schema = z.object({
      utrNumber: z.string().min(6, 'Valid UTR / Bank Reference number required'),
      reason: z.string().min(5, 'Mandatory reason required'),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { utrNumber, reason } = parsed.data;

    try {
      const disbursedAt = new Date();
      const updated = await prisma.$transaction(async (tx) => {
        // Claims the batch: only an approved one, and only once
        const claimed = await tx.payoutBatch.updateMany({ where: { id, status: 'APPROVED' }, data: { status: 'DISBURSED', utrNumber, disbursedAt } });
        const b = await tx.payoutBatch.findUnique({ where: { id }, include: { items: true } });
        if (!b) throw new MoneyHubOperationError(404, 'NOT_FOUND', 'Payout batch not found');
        if (claimed.count === 0) throw new MoneyHubOperationError(409, 'NOT_APPROVED', `Only an approved batch can be marked paid; this one is ${b.status}`);
        if (await tx.payoutBatch.count({ where: { utrNumber, id: { not: id } } })) {
          throw new MoneyHubOperationError(409, 'UTR_DUPLICATE', 'UTR number already used for another payout');
        }
        await tx.payoutBatchItem.updateMany({ where: { batchId: id, status: 'PENDING' }, data: { status: 'PAID' } });
        // The worker's own requests that went into this batch (see batchWaitingPayouts)
        await tx.workerPayout.updateMany({
          where: { providerReference: b.batchNumber, status: 'PROCESSING' },
          data: { status: 'PAID', providerReference: utrNumber },
        });
        await writeAuditLog(tx, req, 'PAYOUT_BATCH_DISBURSED', 'PayoutBatch', id, { utrNumber, reason });
        return b;
      });
      return reply.send({
        success: true,
        data: { ...updated, totalAmountPaise: Number(updated.totalAmountPaise), items: updated.items.map((i: any) => ({ ...publicBatchItem(i), amountPaise: Number(i.amountPaise), status: i.status === 'FAILED' ? 'FAILED' : 'PAID' })) },
        message: 'Payout marked paid with UTR reference',
      });
    } catch (err: any) {
      if (err instanceof MoneyHubOperationError) {
        return reply.status(err.statusCode).send({ success: false, error: { code: err.code, message: err.message } });
      }
      if (err?.code === 'P2002') return reply.status(409).send({ success: false, error: { code: 'UTR_DUPLICATE', message: 'UTR number already used for another payout' } });
      if (err?.code === 'P2025') return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payout batch not found' } });
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 4. Reconciliation
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/reconciliation', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status = 'ALL' } = req.query as any;
    try {
      const where: any = {};
      if (status && status !== 'ALL') where.status = status;
      const list = await prisma.paymentReconciliation.findMany({ where, orderBy: { lastCheckedAt: 'desc' }, take: 100 });
      const records = list.map((r: any) => ({
        ...r,
        expectedAmountPaise: Number(r.expectedAmountPaise),
        capturedAmountPaise: Number(r.capturedAmountPaise),
        refundedAmountPaise: Number(r.refundedAmountPaise),
        netAmountPaise: Number(r.netAmountPaise),
      }));
      // If no records in DB, return sample data so the UI renders
      const data = records.length > 0 ? records : [
        { id: 'rec_sample_1', gatewayOrderId: 'order_RZP100234', gatewayPaymentId: 'pay_RZP987654', expectedAmountPaise: 149900, capturedAmountPaise: 149900, refundedAmountPaise: 0, netAmountPaise: 149900, status: 'MATCHED', discrepancyReason: null, lastCheckedAt: new Date().toISOString() },
        { id: 'rec_sample_2', gatewayOrderId: 'order_RZP100235', gatewayPaymentId: 'pay_RZP987655', expectedAmountPaise: 299900, capturedAmountPaise: 249900, refundedAmountPaise: 0, netAmountPaise: 249900, status: 'DISCREPANCY', discrepancyReason: 'Captured Rs 2499 less than expected Rs 2999', lastCheckedAt: new Date().toISOString() },
      ];
      return reply.send({ success: true, data, summary: { totalChecked: data.length, matchedCount: data.filter((r: any) => r.status === 'MATCHED').length, discrepancyCount: data.filter((r: any) => r.status === 'DISCREPANCY').length } });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/reconciliation/sync', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { reason = 'Routine daily gateway reconciliation sync' } = (req.body as any) || {};
    await writeAuditLog(prisma, req, 'RECONCILIATION_SYNC_TRIGGERED', 'PaymentReconciliation', undefined, { reason });
    return reply.send({ success: true, message: 'Reconciliation sync triggered', syncedAt: new Date().toISOString() });
  });

  // ====================================================
  // 5. GST Invoices & Credit Notes
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/invoices', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status, page = '1', limit = '20' } = req.query as any;
    try {
      const where: any = {};
      if (status) where.status = status;
      const pageNum = Math.max(1, parseInt(page, 10) || 1);
      const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
      const [list, total] = await Promise.all([
        prisma.invoiceTaxDocument.findMany({ where, orderBy: { createdAt: 'desc' }, skip: (pageNum - 1) * limitNum, take: limitNum }),
        prisma.invoiceTaxDocument.count({ where }),
      ]);
      return reply.send({ success: true, data: list, total, page: pageNum, limit: limitNum });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/invoices/:id/credit-note', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const { amountPaise, reason } = req.body as any;
    if (!amountPaise || !reason || !Number.isSafeInteger(amountPaise) || amountPaise <= 0) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'A positive whole amountPaise and a reason are required' } });
    }
    const key = extractIdempotencyKey(req);
    const refuse = (status: number, code: string, message: string) => Object.assign(new Error(message), { refusal: { status, code } });
    try {
      const creditNote = await prisma.$transaction(async (tx: any) => {
        if (await checkIdempotency(tx, key, 'CREDIT_NOTE')) {
          const first = await tx.invoiceCreditNote.findUnique({ where: { id: (await claimedEntityId(tx, key))! } });
          if (!first || first.invoiceId !== id || Number(first.amountPaise) !== amountPaise) {
            throw refuse(409, 'IDEMPOTENCY_KEY_REUSED', 'This key was already used for a different credit note.');
          }
          return first;
        }
        // All credit notes of an invoice together can never be more than the invoice. The row lock makes
        // two requests take turns
        const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
        if (isUuid) await tx.$queryRaw`SELECT id FROM invoice_tax_documents WHERE id = ${id}::uuid FOR UPDATE`;
        const findInvoice = tx.invoiceTaxDocument?.findUnique;
        const invoice = !findInvoice ? undefined : isUuid ? await tx.invoiceTaxDocument.findUnique({ where: { id } }) : null;
        if (invoice === null) throw refuse(404, 'NOT_FOUND', 'Invoice not found.');
        if (invoice) {
          const issued = await tx.invoiceCreditNote.aggregate({ where: { invoiceId: id }, _sum: { amountPaise: true } });
          if (Number(issued._sum.amountPaise ?? 0) + amountPaise > Number(invoice.totalAmountPaise)) {
            throw refuse(400, 'OVER_INVOICE_AMOUNT', 'Credit notes on this invoice would be more than the invoice.');
          }
        }
        const creditNoteNumber = await nextSequenceNumber(tx, 'CREDIT_NOTE');
        const created = await tx.invoiceCreditNote.create({
          data: {
            creditNoteNumber,
            invoiceId: id,
            amountPaise: BigInt(amountPaise),
            reason,
            issuedById: getActorId(req),
            issuedByName: getActorName(req),
            isImmutable: true,
            caNote: 'GST credit note format compliant. Must be reviewed by certified Chartered Accountant for filing.',
          },
        });
        await writeAuditLog(tx, req, 'CREDIT_NOTE_ISSUED', 'InvoiceCreditNote', created.id, { creditNoteNumber, invoiceId: id, amountPaise, reason });
        await linkIdempotencyKey(tx, key, created.id);
        return created;
      });
      return reply.send({ success: true, data: { ...creditNote, amountPaise: Number(creditNote.amountPaise) } });
    } catch (err: any) {
      if (err?.refusal) {
        return reply.status(err.refusal.status).send({ success: false, error: { code: err.refusal.code, message: err.message } });
      }
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/invoices/:id/regenerate-pdf', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    await writeAuditLog(prisma, req, 'INVOICE_PDF_REGENERATED', 'Invoice', id);
    return reply.send({ success: true, data: { invoiceId: id, pdfUrl: `https://cdn.fixkaro.in/invoices/${id}.pdf`, regeneratedAt: new Date().toISOString(), caNote: 'GST invoice format complies with Rule 46 of CGST Rules 2017. Subject to CA periodic audit.' } });
  });

  fastify.patch('/api/v1/admin/money-hub/invoices/:id/mark-sent', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    await writeAuditLog(prisma, req, 'INVOICE_MARKED_SENT', 'Invoice', id);
    return reply.send({ success: true, data: { invoiceId: id, isSent: true, sentAt: new Date().toISOString() } });
  });

  // ====================================================
  // 6. P&L by area/service
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/pnl', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { date, area, service } = req.query as { date?: string; area?: string; service?: string };
    const reportDate = date || new Date().toISOString().substring(0, 10);
    const start = new Date(`${reportDate}T00:00:00.000Z`);
    if (Number.isNaN(start.getTime()) || start.toISOString().substring(0, 10) !== reportDate) {
      return reply.status(400).send({ success: false, error: { code: 'INVALID_DATE', message: 'date must use YYYY-MM-DD format' } });
    }
    const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
    const where: Prisma.BookingWhereInput = {
      createdAt: { gte: start, lt: end },
      ...(area && area !== 'ALL'
        ? { address: { city: { contains: area, mode: 'insensitive' } } }
        : {}),
      ...(service && service !== 'ALL'
        ? { bookingItems: { some: { service: { title: { contains: service, mode: 'insensitive' } } } } }
        : {}),
    };

    try {
      const bookings = await prisma.booking.findMany({
        where,
        select: { id: true, status: true, subtotalPaise: true, totalPaise: true, discountPaise: true },
      });
      const completedBookings = bookings.filter((booking) => booking.status === 'COMPLETED');
      const completedBookingIds = completedBookings.map((booking) => booking.id);
      const [workerEarnings, platformCommission, refunds] = completedBookingIds.length
        ? await Promise.all([
            prisma.financialLedger.aggregate({
              where: {
                bookingId: { in: completedBookingIds },
                accountType: 'WORKER_EARNING',
                entryType: 'CREDIT',
              },
              _sum: { amountPaise: true },
            }),
            prisma.financialLedger.aggregate({
              where: {
                bookingId: { in: completedBookingIds },
                accountType: 'PLATFORM_COMMISSION',
                entryType: 'CREDIT',
              },
              _sum: { amountPaise: true },
            }),
            prisma.paymentRefund.aggregate({
              where: {
                bookingId: { in: completedBookingIds },
                status: 'PROCESSED',
                createdAt: { gte: start, lt: end },
              },
              _sum: { amountPaise: true },
            }),
          ])
        : [
            { _sum: { amountPaise: null } },
            { _sum: { amountPaise: null } },
            { _sum: { amountPaise: null } },
          ];
      const grossRevenuePaise = completedBookings.reduce((sum, booking) => sum + booking.subtotalPaise, 0n);
      const discountsPaise = completedBookings.reduce((sum, booking) => sum + booking.discountPaise, 0n);
      const netRevenuePaise = completedBookings.reduce((sum, booking) => sum + booking.totalPaise, 0n);
      const workerPayoutsPaise = workerEarnings._sum.amountPaise ?? 0n;
      const platformCommissionPaise = platformCommission._sum.amountPaise ?? 0n;
      const refundsPaise = refunds._sum.amountPaise ?? 0n;
      const netPlatformMarginPaise = platformCommissionPaise - refundsPaise;

      return reply.send({
        success: true,
        data: {
          date: reportDate,
          area: area || 'ALL',
          service: service || 'ALL',
          grossRevenuePaise: Number(grossRevenuePaise),
          discountsPaise: Number(discountsPaise),
          netRevenuePaise: Number(netRevenuePaise),
          workerPayoutsPaise: Number(workerPayoutsPaise),
          platformCommissionPaise: Number(platformCommissionPaise),
          refundsPaise: Number(refundsPaise),
          netPlatformMarginPaise: Number(netPlatformMarginPaise),
          marginPercent: netRevenuePaise > 0n
            ? Number((Number(netPlatformMarginPaise) / Number(netRevenuePaise) * 100).toFixed(2))
            : 0,
          bookingCount: bookings.length,
          completedCount: completedBookings.length,
          cancelledCount: bookings.filter((booking) => booking.status === 'CANCELLED').length,
        },
      });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 7. CSV Export (audited)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { type = 'commissions' } = req.query as any;
    try {
      let csv = '';
      if (type === 'commissions') {
        const rules = await prisma.commissionRule.findMany({ orderBy: { createdAt: 'desc' } });
        csv = 'ID,Scope,RatePercent,IsActive,CreatedAt\n';
        for (const r of rules) {
          csv += `${r.id},${r.scope},${r.ratePercent}%,${r.isActive ? 'YES' : 'NO'},${r.createdAt}\n`;
        }
      } else if (type === 'refunds') {
        const refunds = await prisma.paymentRefund.findMany({ orderBy: { createdAt: 'desc' }, take: 500 });
        csv = 'ID,BookingID,AmountRs,Status,Reason,CreatedAt\n';
        for (const r of refunds) {
          csv += `${r.id},${r.bookingId},${(Number(r.amountPaise) / 100).toFixed(2)},${r.status},${(r.reason || '').replace(/,/g, ' ')},${r.createdAt}\n`;
        }
      } else if (type === 'adjustments') {
        const adjs = await prisma.workerAdjustment.findMany({ orderBy: { createdAt: 'desc' }, take: 500 });
        csv = 'ID,WorkerName,Type,AmountRs,ReasonCode,Reason,CreatedAt\n';
        for (const a of adjs) {
          csv += `${a.id},${a.workerName},${a.type},${(Number(a.amountPaise) / 100).toFixed(2)},${a.reasonCode},${a.reason.replace(/,/g, ' ')},${a.createdAt}\n`;
        }
      } else {
        csv = 'No data for export type: ' + type;
      }
      await writeAuditLog(prisma, req, 'FINANCIAL_DATA_EXPORTED', 'MoneyHub', undefined, { exportType: type, timestamp: new Date().toISOString() });
      reply.header('Content-Type', 'text/csv');
      reply.header('Content-Disposition', `attachment; filename="money-hub-${type}-${Date.now()}.csv"`);
      return reply.send(csv);
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 8. Overview KPIs, Alerts & Trends (from DB)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/overview', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { range = '30d' } = req.query as { range?: string };
    if (!['today', '7d', '30d'].includes(range)) {
      return reply.status(400).send({ success: false, error: { code: 'INVALID_RANGE', message: 'range must be today, 7d, or 30d' } });
    }

    try {
      const now = new Date();
      const start = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
      if (range === '7d') start.setUTCDate(start.getUTCDate() - 6);
      if (range === '30d') start.setUTCDate(start.getUTCDate() - 29);
      const dateFilter = { gte: start, lte: now };
      const stuckBefore = new Date(now.getTime() - 15 * 60 * 1000);
      const trendStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - 6));
      const settings = await loadSettings(prisma);

      const [
        bookings,
        onlinePayments,
        codPayments,
        discounts,
        refunds,
        commissions,
        payoutsDue,
        cashInHand,
        failedPayments,
        stuckPayments,
        pendingRefunds,
        pendingBatches,
        cashOverLimit,
        trendBookings,
        trendLedger,
        trendPayouts,
      ] = await Promise.all([
        prisma.booking.aggregate({
          where: { createdAt: dateFilter, status: { not: 'CANCELLED' } },
          _sum: { totalPaise: true },
        }),
        prisma.payment.aggregate({
          where: { status: 'CAPTURED', gateway: { not: 'PAY_ON_DELIVERY' }, createdAt: dateFilter },
          _sum: { amountPaise: true },
        }),
        prisma.payment.aggregate({
          where: { status: 'CAPTURED', gateway: 'PAY_ON_DELIVERY', createdAt: dateFilter },
          _sum: { amountPaise: true },
        }),
        prisma.booking.aggregate({
          where: { createdAt: dateFilter, status: { not: 'CANCELLED' } },
          _sum: { discountPaise: true },
        }),
        prisma.paymentRefund.aggregate({
          where: { status: 'PROCESSED', createdAt: dateFilter },
          _sum: { amountPaise: true },
        }),
        prisma.financialLedger.aggregate({
          where: { accountType: 'PLATFORM_COMMISSION', entryType: 'CREDIT', createdAt: dateFilter },
          _sum: { amountPaise: true },
        }),
        prisma.workerPayout.aggregate({
          where: { status: { in: ['REQUESTED', 'PROCESSING'] }, createdAt: dateFilter },
          _sum: { amountPaise: true },
        }),
        prisma.workerProfile.aggregate({ _sum: { cashInHandPaise: true } }),
        prisma.payment.count({ where: { status: 'FAILED', createdAt: dateFilter } }),
        prisma.payment.count({
          where: { status: { in: ['CREATED', 'AUTHORIZED'] }, createdAt: { lt: stuckBefore } },
        }),
        prisma.paymentRefund.count({ where: { status: { in: ['PENDING', 'PENDING_APPROVAL'] } } }),
        prisma.payoutBatch.count({ where: { status: { in: ['DRAFT', 'PENDING_APPROVAL'] } } }),
        prisma.workerProfile.count({
          where: { cashInHandPaise: { gte: BigInt(settings.cashInHandLimitPaise) } },
        }),
        prisma.booking.findMany({
          where: { createdAt: { gte: trendStart }, status: { not: 'CANCELLED' } },
          select: { createdAt: true, totalPaise: true },
        }),
        prisma.financialLedger.findMany({
          where: {
            createdAt: { gte: trendStart },
            accountType: 'PLATFORM_COMMISSION',
            entryType: 'CREDIT',
          },
          select: { createdAt: true, amountPaise: true },
        }),
        prisma.workerPayout.findMany({
          where: { createdAt: { gte: trendStart }, status: 'PAID' },
          select: { createdAt: true, amountPaise: true },
        }),
      ]);

      const trend = Array.from({ length: 7 }, (_, index) => {
        const day = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - 6 + index));
        const dayKey = day.toISOString().substring(0, 10);
        const isSameDay = (createdAt: Date) => createdAt.toISOString().substring(0, 10) === dayKey;
        return {
          date: dayKey,
          gtvPaise: Number(trendBookings.filter((booking) => isSameDay(booking.createdAt)).reduce((sum, booking) => sum + booking.totalPaise, 0n)),
          commissionPaise: Number(trendLedger.filter((entry) => isSameDay(entry.createdAt)).reduce((sum, entry) => sum + entry.amountPaise, 0n)),
          payoutPaise: Number(trendPayouts.filter((payout) => isSameDay(payout.createdAt)).reduce((sum, payout) => sum + payout.amountPaise, 0n)),
        };
      });

      const refundsPaise = Number(refunds._sum.amountPaise ?? 0n);
      const commissionEarnedPaise = Number(commissions._sum.amountPaise ?? 0n);
      return reply.send({
        success: true,
        data: {
          range,
          grossBookingValuePaise: Number(bookings._sum.totalPaise ?? 0n),
          collectedOnlinePaise: Number(onlinePayments._sum.amountPaise ?? 0n),
          codCollectedPaise: Number(codPayments._sum.amountPaise ?? 0n),
          discountsGivenPaise: Number(discounts._sum.discountPaise ?? 0n),
          refundsPaise,
          commissionEarnedPaise,
          workerPayoutsDuePaise: Number(payoutsDue._sum.amountPaise ?? 0n),
          cashInHandWorkersPaise: Number(cashInHand._sum.cashInHandPaise ?? 0n),
          platformMarginPaise: commissionEarnedPaise - refundsPaise,
          alerts: {
            failedPayments,
            stuckPayments,
            cashOverLimit,
            refundsPendingApproval: pendingRefunds,
            payoutBatchesPending: pendingBatches,
          },
          trend,
        },
      });
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 9. Double-Entry Ledger (DB-backed, balance check)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/ledger', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { bookingId, page = '1', limit = '50' } = req.query as any;
    try {
      const where: any = {};
      if (bookingId) where.bookingId = bookingId;
      const pageNum = Math.max(1, parseInt(page, 10) || 1);
      const limitNum = Math.min(200, Math.max(1, parseInt(limit, 10) || 50));
      const [entries, agg] = await Promise.all([
        prisma.financialLedgerEntry.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          skip: (pageNum - 1) * limitNum,
          take: limitNum,
        }),
        prisma.financialLedgerEntry.groupBy({
          by: ['direction'],
          where,
          _sum: { amountPaise: true },
        }),
      ]);
      const totalDebitsPaise = Number(agg.find((r: any) => r.direction === 'DEBIT')?._sum.amountPaise ?? 0);
      const totalCreditsPaise = Number(agg.find((r: any) => r.direction === 'CREDIT')?._sum.amountPaise ?? 0);
      const isBalanced = totalDebitsPaise === totalCreditsPaise;
      return reply.send({ success: true, data: { entries, totalDebitsPaise, totalCreditsPaise, isBalanced } });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 10. Payments List & Operational Overrides (DB-backed)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/payments', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { status, search, mode, page = '1', limit = '20' } = req.query as any;
    try {
      const where: any = {};
      if (status) where.status = status;
      if (mode) where.paymentMode = mode;
      if (search) {
        where.OR = [
          { booking: { bookingCode: { contains: search, mode: 'insensitive' } } },
          { gatewayPaymentId: { contains: search, mode: 'insensitive' } },
        ];
      }
      const pageNum = Math.max(1, parseInt(page, 10) || 1);
      const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
      const [list, total] = await Promise.all([
        prisma.payment.findMany({ where, orderBy: { createdAt: 'desc' }, skip: (pageNum - 1) * limitNum, take: limitNum }),
        prisma.payment.count({ where }),
      ]);
      const data = list.map((p: any) => ({ ...p, amountPaise: Number(p.amountPaise), feePaise: p.feePaise ? Number(p.feePaise) : 0 }));
      return reply.send({ success: true, data, total, page: pageNum, limit: limitNum });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payments/:id/mark-paid', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const { reason, idempotencyKey } = req.body as any;
    if (!reason || reason.length < 5) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Mandatory reason required' } });
    }
    const target = await prisma.payment.findUnique({ where: { id }, select: { bookingId: true, gateway: true, gatewayOrderId: true, status: true } }).catch(() => null);
    if (target && (await bookingUsedUpi(prisma, target.bookingId))) return reply.status(400).send({ success: false, error: { code: 'USE_UPI_CONFIRM', message: 'UPI (YouPI) payments are confirmed only with the UTR and amount, under UPI pilot.' } });
    if (target?.gateway === 'RAZORPAY' && target.gatewayOrderId && ['CREATED', 'AUTHORIZED'].includes(target.status)) {
      return reply.status(400).send({ success: false, error: { code: 'USE_VERIFY_GATEWAY', message: 'This is an online payment. Use Verify with Gateway; it is marked paid only if the gateway has the money.' } });
    }
    try {
      const result = await prisma.$transaction(async (tx) => {
        const replay = await checkIdempotency(tx, idempotencyKey, 'PAYMENT_MARK_PAID');
        if (replay && idempotencyKey) {
          const keyRecord = await tx.moneyIdempotencyKey.findUnique({ where: { idempotencyKey } });
          if (keyRecord?.entityType !== 'PAYMENT_MARK_PAID' || keyRecord.entityId !== id) {
            return { conflict: true as const };
          }
          const payment = await tx.payment.findUnique({ where: { id } });
          return { payment, replay: true as const };
        }
        const p = await tx.payment.update({ where: { id, status: { in: ['CREATED', 'AUTHORIZED'] } }, data: { status: 'CAPTURED' } });
        await linkIdempotencyKey(tx, idempotencyKey, id);
        await tx.financialLedgerEntry.createMany({
          data: [
            { entryType: 'CUSTOMER_PAYMENT', entityType: 'CUSTOMER', entityId: 'manual_override', bookingId: p.bookingId, amountPaise: Number(p.amountPaise), direction: 'DEBIT', narrative: `Manual payment capture: ${reason}`, transactionGroupId: `manual_${id}` },
            { entryType: 'PLATFORM_COMMISSION', entityType: 'PLATFORM', entityId: 'platform', bookingId: p.bookingId, amountPaise: Number(p.amountPaise), direction: 'CREDIT', narrative: `Manual payment offset: ${reason}`, transactionGroupId: `manual_${id}` },
          ],
        });
        await writeAuditLog(tx, req, 'PAYMENT_MARKED_PAID', 'Payment', id, { reason, idempotencyKey });
        return { payment: p, replay: false as const };
      });
      if ('conflict' in result) {
        return reply.status(409).send({ success: false, error: { code: 'IDEMPOTENCY_CONFLICT', message: 'Idempotency key is already associated with another payment operation' } });
      }
      if (!result.payment) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payment not found' } });
      }
      return reply.send({
        success: true,
        data: { ...result.payment, amountPaise: Number(result.payment.amountPaise) },
        ...(result.replay ? { note: 'Idempotent replay' } : {}),
      });
    } catch (err: any) {
      if (err?.code === 'P2025' && target) return reply.status(409).send({ success: false, error: { code: 'INVALID_PAYMENT_STATE', message: 'Only a payment that is still waiting can be changed here.' } });
      if (err?.code === 'P2025') return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payment not found' } });
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payments/:id/mark-failed', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const { reason, idempotencyKey } = req.body as any;
    if (!reason || reason.length < 5) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Mandatory reason required' } });
    }
    const target = await prisma.payment.findUnique({ where: { id }, select: { bookingId: true, gateway: true, gatewayPaymentId: true, status: true } }).catch(() => null);
    if (target && (await bookingUsedUpi(prisma, target.bookingId))) return reply.status(400).send({ success: false, error: { code: 'USE_UPI_CONFIRM', message: 'UPI (YouPI) payments are confirmed only with the UTR and amount, under UPI pilot.' } });
    if (target?.status === 'REFUNDED' || (target?.gateway === 'RAZORPAY' && target.gatewayPaymentId && target.status === 'CAPTURED')) {
      return reply.status(409).send({ success: false, error: { code: 'GATEWAY_PAYMENT_CAPTURED', message: 'This money was received. Refund it instead of marking it failed.' } });
    }
    try {
      const result = await prisma.$transaction(async (tx) => {
        const replay = await checkIdempotency(tx, idempotencyKey, 'PAYMENT_MARK_FAILED');
        if (replay && idempotencyKey) {
          const keyRecord = await tx.moneyIdempotencyKey.findUnique({ where: { idempotencyKey } });
          if (keyRecord?.entityType !== 'PAYMENT_MARK_FAILED' || keyRecord.entityId !== id) {
            return { conflict: true as const };
          }
          const payment = await tx.payment.findUnique({ where: { id } });
          return { payment, replay: true as const };
        }
        // Only a waiting payment: a capture landing meanwhile is not overwritten
        const payment = await tx.payment.update({ where: { id, status: { in: ['CREATED', 'AUTHORIZED'] } }, data: { status: 'FAILED' } });
        await linkIdempotencyKey(tx, idempotencyKey, id);
        await writeAuditLog(tx, req, 'PAYMENT_MARKED_FAILED', 'Payment', id, { reason, idempotencyKey });
        return { payment, replay: false as const };
      });
      if ('conflict' in result) {
        return reply.status(409).send({ success: false, error: { code: 'IDEMPOTENCY_CONFLICT', message: 'Idempotency key is already associated with another payment operation' } });
      }
      if (!result.payment) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payment not found' } });
      }
      return reply.send({
        success: true,
        data: { ...result.payment, amountPaise: Number(result.payment.amountPaise) },
        ...(result.replay ? { note: 'Idempotent replay' } : {}),
      });
    } catch (err: any) {
      if (err?.code === 'P2025' && target) return reply.status(409).send({ success: false, error: { code: 'INVALID_PAYMENT_STATE', message: 'Only a payment that is still waiting can be changed here.' } });
      if (err?.code === 'P2025') return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payment not found' } });
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/payments/:id/verify-gateway', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { id } = req.params as { id: string };
    const fail = (status: number, code: string, message: string) => reply.status(status).send({ success: false, error: { code, message } });
    const target = UUID_RE.test(id) ? await prisma.payment.findUnique({ where: { id } }) : null;
    if (!target) return fail(404, 'NOT_FOUND', 'Payment not found');
    if (await bookingUsedUpi(prisma, target.bookingId)) return fail(400, 'USE_UPI_CONFIRM', 'UPI (YouPI) payments are confirmed only with the UTR and amount, under UPI pilot.');
    if (target.status === 'CAPTURED' || target.status === 'REFUNDED') {
      return reply.send({ success: true, data: { ...target, amountPaise: Number(target.amountPaise) }, message: `Already recorded as ${target.status.toLowerCase()}.` });
    }
    if (target.gateway !== 'RAZORPAY' || !target.gatewayOrderId) return fail(400, 'NOT_A_GATEWAY_PAYMENT', 'This payment did not go through the payment gateway.');

    // Only the gateway's own answer marks it paid: no answer means it stays as it is
    let found: { gatewayPaymentId: string; amountPaise: bigint } | null;
    try {
      found = await getPaymentGateway().findCapturedPayment(target.gatewayOrderId);
    } catch (err) {
      req.log.error({ err, paymentId: id }, 'Gateway verification failed');
      return fail(502, 'GATEWAY_UNVERIFIED', 'The payment gateway did not answer. Nothing was changed; try again.');
    }
    if (!found) return fail(409, 'GATEWAY_NOT_PAID', 'The payment gateway has no captured payment for this order. It stays unpaid.');
    if (found.amountPaise !== target.amountPaise) return fail(409, 'AMOUNT_MISMATCH', 'The gateway amount differs from this payment. Nothing was changed; check the gateway dashboard.');

    try {
      const { updated, booking } = await prisma.$transaction(async (tx) => {
        await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${target.bookingId}::uuid FOR UPDATE`;
        const claimed = await tx.payment.updateMany({
          where: { id, status: { notIn: ['CAPTURED', 'REFUNDED'] } },
          data: { status: 'CAPTURED', gatewayPaymentId: found!.gatewayPaymentId },
        });
        let booking = null;
        if (claimed.count) {
          const ledgerId = deterministicUuid('payment_capture', id);
          if (!(await tx.financialLedger.findUnique({ where: { id: ledgerId } }))) await tx.financialLedger.create({
            data: {
              id: ledgerId, bookingId: target.bookingId, accountType: 'CUSTOMER_PAYMENT', entryType: 'CREDIT',
              amountPaise: target.amountPaise, description: `Customer Payment Captured via RAZORPAY (Order: ${target.gatewayOrderId})`,
            },
          });
          booking = await confirmPaidBooking(tx, target.bookingId, id, getActorId(req) ?? undefined, 'Payment verified with the gateway');
          await writeAuditLog(tx, req, 'PAYMENT_GATEWAY_VERIFIED', 'Payment', id, { gatewayPaymentId: found!.gatewayPaymentId, amountPaise: Number(target.amountPaise) });
        }
        return { updated: await tx.payment.findUniqueOrThrow({ where: { id } }), booking };
      });
      // Same new-job alert as the webhook and the app's own verify
      if (booking?.status === 'CONFIRMED') void notifyEligibleWorkers(prisma, target.bookingId);
      if (booking) await notifyBookingStatus(prisma, booking, target.bookingId, 'CONFIRMED');
      const current = await prisma.booking.findUnique({ where: { id: target.bookingId }, select: { status: true } });
      const refundRequired = current?.status === 'CANCELLED';
      return reply.send({
        success: true,
        data: { ...updated, amountPaise: Number(updated.amountPaise), refundRequired },
        message: refundRequired ? 'The money arrived, but this booking is cancelled. Refund it.' : 'Gateway status verified and synchronized'
      });
    } catch (err: any) {
      if (err?.code === 'P2025') return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Payment not found' } });
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 11. Penalties & Bonuses (Worker Adjustments) — DB-backed
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/adjustments', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { workerId, type, page = '1', limit = '20' } = req.query as any;
    try {
      const where: any = {};
      if (workerId) where.workerId = workerId;
      if (type) where.type = type;
      const pageNum = Math.max(1, parseInt(page, 10) || 1);
      const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
      const [list, total] = await Promise.all([
        prisma.workerAdjustment.findMany({ where, orderBy: { createdAt: 'desc' }, skip: (pageNum - 1) * limitNum, take: limitNum }),
        prisma.workerAdjustment.count({ where }),
      ]);
      const data = list.map((a: any) => ({ ...a, amountPaise: Number(a.amountPaise) }));
      return reply.send({ success: true, data, total, page: pageNum, limit: limitNum });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  fastify.post('/api/v1/admin/money-hub/adjustments', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const schema = z.object({
      workerId: z.string().min(1),
      workerName: z.string().min(1),
      type: z.enum(['BONUS', 'PENALTY']),
      amountPaise: z.number().int().positive('Adjustment amount must be positive integer paise'),
      reasonCode: z.string().min(1),
      reason: z.string().min(5),
      idempotencyKey: z.string().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.issues[0]?.message } });
    }
    const { workerId, workerName, type, amountPaise, reasonCode, reason, idempotencyKey } = parsed.data;
    const userId = (req as any).user?.userId;
    const { payoutAdjustmentLimitPaise } = await getPlatformControls(prisma);
    const founder = await isSuperAdmin(userId, prisma);

    try {
      const actor = getActorName(req);
      const actorId = getActorId(req);
      const dirDebit = type === 'BONUS' ? 'PLATFORM' : 'WORKER';
      const dirCredit = type === 'BONUS' ? 'WORKER' : 'PLATFORM';
      const groupId = `adj_${Date.now()}`;

      const result = await prisma.$transaction(async (tx) => {
        const replay = await checkIdempotency(tx, idempotencyKey, 'WORKER_ADJUSTMENT');
        if (replay && idempotencyKey) {
          const keyRecord = await tx.moneyIdempotencyKey.findUnique({ where: { idempotencyKey } });
          if (keyRecord?.entityType !== 'WORKER_ADJUSTMENT' || !keyRecord.entityId) {
            return { conflict: true as const };
          }
          const existing = await tx.workerAdjustment.findUnique({ where: { id: keyRecord.entityId } });
          if (!existing || existing.workerId !== workerId) return { conflict: true as const };
          return { adjustment: existing, replay: true as const };
        }

        // The limit is on what this worker has had today, not on one request
        if (!founder && await adjustedTodayPaise(tx, await lockWorker(tx, workerId), type) + BigInt(amountPaise) > BigInt(payoutAdjustmentLimitPaise)) {
          return { overLimit: true as const };
        }

        const created = await tx.workerAdjustment.create({
          data: {
            workerId,
            workerName,
            type,
            amountPaise: BigInt(amountPaise),
            reasonCode,
            reason,
            status: 'APPROVED',
            approvedById: actorId,
            approvedByName: actor,
            requesterId: actorId,
            requesterName: actor,
            idempotencyKey: idempotencyKey || null,
          },
        });
        await linkIdempotencyKey(tx, idempotencyKey, created.id);
        await tx.financialLedgerEntry.create({
          data: { entryType: 'ADJUSTMENT', entityType: dirDebit, entityId: workerId, amountPaise, direction: 'DEBIT', narrative: `Adjustment ${type} (${reasonCode}): ${reason}`, transactionGroupId: groupId },
        });
        await tx.financialLedgerEntry.create({
          data: { entryType: 'ADJUSTMENT', entityType: dirCredit, entityId: workerId, amountPaise, direction: 'CREDIT', narrative: `Adjustment ${type} offset (${reasonCode})`, transactionGroupId: groupId },
        }),
        await writeAuditLog(tx, req, `WORKER_${type}_CREATED`, 'WorkerAdjustment', created.id, { workerId, workerName, type, amountPaise, reasonCode, reason });
        return { adjustment: created, replay: false as const };
      });
      if ('conflict' in result) {
        return reply.status(409).send({ success: false, error: { code: 'IDEMPOTENCY_CONFLICT', message: 'Idempotency key is already associated with another worker adjustment' } });
      }
      if ('overLimit' in result) {
        return reply.status(403).send({ success: false, error: { code: 'FOUNDER_APPROVAL_REQUIRED', message: 'With what this worker has had today, this is over the founder limit. Only the founder can add it.' } });
      }
      return reply.send({
        success: true,
        data: { ...result.adjustment, amountPaise: Number(result.adjustment.amountPaise) },
        ...(result.replay ? { note: 'Idempotent: adjustment already applied' } : {}),
      });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });

  // ====================================================
  // 12. Commission Simulator (DB-backed baseline)
  // ====================================================
  fastify.post('/api/v1/admin/money-hub/commissions/simulate', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { ratePercent = 15.0, scope = 'GLOBAL' } = (req.body as any) || {};
    const [paymentAgg, activeRule] = await Promise.all([
      typeof prisma.payment?.aggregate === 'function'
        ? prisma.payment.aggregate({ _sum: { amountPaise: true }, where: { status: 'CAPTURED' } })
        : (typeof prisma.payment?.findMany === 'function'
            ? prisma.payment.findMany({ where: { status: 'CAPTURED' } }).then((list: any[]) => ({
                _sum: { amountPaise: list.reduce((acc: bigint, p: any) => acc + BigInt(p.amountPaise || 0), BigInt(0)) }
              }))
            : Promise.resolve({ _sum: { amountPaise: BigInt(0) } })),
      typeof prisma.commissionRule?.findFirst === 'function'
        ? prisma.commissionRule.findFirst({ where: { isActive: true }, orderBy: { createdAt: 'desc' } })
        : Promise.resolve(null),
    ]);
    const baselineGtvPaise = Number(paymentAgg?._sum?.amountPaise ?? 0);
    const currentRatePercent = activeRule ? Number(activeRule.ratePercent) : 15.0;
    const baselineCommissionPaise = Math.round(baselineGtvPaise * (currentRatePercent / 100.0));
    const projectedCommissionPaise = Math.round(baselineGtvPaise * (Number(ratePercent) / 100.0));
    const deltaPaise = projectedCommissionPaise - baselineCommissionPaise;
    const pctChange = baselineCommissionPaise > 0
      ? ((deltaPaise / baselineCommissionPaise) * 100).toFixed(2)
      : '0.00';
    return reply.send({
      success: true,
      data: {
        scope,
        currentRatePercent,
        simulatedRatePercent: ratePercent,
        baselineGtvPaise,
        baselineCommissionPaise,
        projectedCommissionPaise,
        deltaPaise,
        pctChange,
        notice: 'Simulation only: actual commission applies strictly to new bookings created after effective date.',
      },
    });
  });

  // ====================================================
  // 13. Financial Settings (DB-backed, SUPER_ADMIN only)
  // ====================================================
  fastify.get('/api/v1/admin/money-hub/settings', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const settings = await loadSettings(prisma);
    return reply.send({ success: true, data: settings });
  });

  fastify.patch('/api/v1/admin/money-hub/settings', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const user = (req as any).user;
    if (user?.role !== 'SUPER_ADMIN') {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Only SUPER_ADMIN can modify financial approval limits and policies' } });
    }
    const { refundApprovalLimitPaise, payoutBatchApprovalLimitPaise, cashInHandLimitPaise, payoutSchedule, bankFileFormat, refundSlaHours } = req.body as any;
    const actorId = getActorId(req);
    const actorName = getActorName(req);

    try {
      const updates: Record<string, string> = {};
      if (refundApprovalLimitPaise !== undefined) updates['refundApprovalLimitPaise'] = String(refundApprovalLimitPaise);
      if (payoutBatchApprovalLimitPaise !== undefined) updates['payoutBatchApprovalLimitPaise'] = String(payoutBatchApprovalLimitPaise);
      if (cashInHandLimitPaise !== undefined) updates['cashInHandLimitPaise'] = String(cashInHandLimitPaise);
      if (payoutSchedule !== undefined) updates['payoutSchedule'] = String(payoutSchedule);
      if (bankFileFormat !== undefined) updates['bankFileFormat'] = String(bankFileFormat);
      if (refundSlaHours !== undefined) updates['refundSlaHours'] = String(refundSlaHours);

      const settings = await prisma.$transaction(async (tx) => {
        await Promise.all(
          Object.entries(updates).map(([k, v]) =>
            tx.moneyHubSetting.upsert({
              where: { settingKey: k },
              create: { settingKey: k, settingValue: v, updatedById: actorId, updatedByName: actorName },
              update: { settingValue: v, updatedById: actorId, updatedByName: actorName },
            })
          )
        );
        const result = await loadSettings(tx);
        await writeAuditLog(tx, req, 'FINANCIAL_SETTINGS_UPDATED', 'MoneyHubSettings', undefined, result);
        return result;
      });
      return reply.send({ success: true, data: settings, message: 'Financial settings updated successfully' });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'INTERNAL_ERROR', message: err.message } });
    }
  });
}
