import { wasReopened } from './booking-admin-guard.service.js';
import { isOutcomeUnknown, markRefundUnknown } from './refund-outcome.js';
import { recordCashLateFee } from './late-fee.service.js';
import { BookingStatus, Prisma, PrismaClient } from '@prisma/client';
import { isYoupiPayment, oweUpiRefund } from './youpi.service.js';
import { reverseCouponForBooking } from '../controllers/coupon.controller.js';
import { transitionBookingStatus } from './booking-state.service.js';
import { getPaymentGateway } from './razorpay.service.js';
import { deterministicUuid } from '../utils/crypto.js';

export interface RefundContext {
  bookingId: string;
  actorUserId: string;
  reason: string;
  /** Audit prefix and ledger wording; a cancellation's unless given. */
  auditPrefix?: string;
  ledgerLabel?: string;
  /** A re-check of an unconfirmed refund: nothing the gateway says short of success may mark it FAILED. */
  recheck?: boolean;
}

export interface PendingRefund {
  id: string;
  amountPaise: bigint;
  paymentId: string;
  gatewayPaymentId: string;
  isFull: boolean;
}

const auditRefund = (db: Prisma.TransactionClient | PrismaClient, ctx: RefundContext, action: string, entityId: string, details: Prisma.InputJsonObject) =>
  db.auditLog.create({
    data: { actorId: ctx.actorUserId, action, entityType: 'PaymentRefund', entityId, newState: { bookingId: ctx.bookingId, ...details } }
  });

/** Reserves refunds of a booking's online payments, less `feePaise`. Call inside the cancellation's transaction. */
export async function reserveRefunds(
  tx: Prisma.TransactionClient,
  ctx: RefundContext,
  opts: { feePaise?: bigint; exceptPaymentId?: string } = {}
): Promise<PendingRefund[]> {
  if (typeof (tx as any).payment?.findMany !== 'function') return [];
  const payments = await tx.payment.findMany({
    where: { bookingId: ctx.bookingId, status: 'CAPTURED' },
    include: { refunds: true, booking: { select: { customerId: true } } },
    orderBy: { amountPaise: 'desc' }
  });
  const pending: PendingRefund[] = [];
  let feeLeft = opts.feePaise ?? 0n;
  for (const payment of payments) {
    if (payment.id === opts.exceptPaymentId) continue;
    const active = payment.refunds.filter((r) => r.status === 'PROCESSED' || r.status === 'PENDING');
    const available = payment.amountPaise - active.reduce((sum, r) => sum + r.amountPaise, 0n);
    const kept = feeLeft < available ? feeLeft : available;
    feeLeft -= kept;
    const amountPaise = available - kept;
    if (amountPaise <= 0n) continue;
    if (isYoupiPayment(payment)) {
      // YouPI money went straight into our bank account: no gateway to refund through
      await auditRefund(tx, ctx, 'BOOKING_CANCELLATION_REFUND_REQUIRED', payment.id, { amountPaise: Number(amountPaise), method: 'MANUAL_BANK_TRANSFER' });
      await oweUpiRefund(tx, ctx.bookingId, amountPaise, `UPI payment to return by bank transfer: ${ctx.reason}`, ctx.actorUserId ?? null);
      continue;
    }
    if (!payment.gatewayPaymentId || active.some((r) => r.status === 'PENDING')) {
      // Cannot be refunded automatically: leave a clear trail for admin
      await auditRefund(tx, ctx, 'BOOKING_CANCELLATION_REFUND_REQUIRED', payment.id, { amountPaise: Number(amountPaise) });
      continue;
    }
    const refund = await tx.paymentRefund.create({
      data: {
        paymentId: payment.id, bookingId: ctx.bookingId, customerId: payment.booking.customerId,
        amountPaise, reason: ctx.reason, status: 'PENDING'
      }
    });
    pending.push({ id: refund.id, amountPaise, paymentId: payment.id, gatewayPaymentId: payment.gatewayPaymentId, isFull: kept === 0n });
  }
  return pending;
}

/**
 * Sends reserved refunds to the gateway and returns the amount refunded. One the gateway rejects
 * is saved as FAILED, which the admin dashboard counts, rather than being lost.
 */
export async function sendRefunds(prisma: PrismaClient, ctx: RefundContext, pending: PendingRefund[]): Promise<bigint> {
  let refundedPaise = 0n;
  for (const refund of pending) {
    let gatewayRefundId: string;
    try {
      ({ gatewayRefundId } = await getPaymentGateway().createRefund(refund.gatewayPaymentId, refund.amountPaise, ctx.reason, refund.id));
    } catch (err) {
      const failureReason = err instanceof Error ? err.message : 'Payment gateway refund failed';
      if (ctx.recheck || isOutcomeUnknown(err)) {
        await markRefundUnknown(prisma, refund.id, failureReason);
        await auditRefund(prisma, ctx, `${ctx.auditPrefix ?? 'BOOKING_CANCELLATION_REFUND'}_UNCONFIRMED`, refund.id, { reason: failureReason });
        continue;
      }
      const failed = await prisma.paymentRefund.updateMany({
        where: { id: refund.id, status: 'PENDING' },
        data: { status: 'FAILED', failureReason }
      });
      if (failed.count === 0) continue; // The gateway's webhook has since confirmed it
      await auditRefund(prisma, ctx, `${ctx.auditPrefix ?? 'BOOKING_CANCELLATION_REFUND'}_FAILED`, refund.id, { reason: failureReason });
      continue;
    }
    await prisma.$transaction(async (tx) => {
      // The update takes the row lock, so of two confirmations only the first writes the ledger entry
      await tx.paymentRefund.update({ where: { id: refund.id }, data: { status: 'PROCESSED', gatewayRefundId, failureReason: null } });
      const booked = await tx.financialLedger.findFirst?.({ where: { bookingId: ctx.bookingId, description: { contains: `Refund ID: ${gatewayRefundId})` } } });
      if (booked) return;
      if (refund.isFull) await tx.payment.update({ where: { id: refund.paymentId }, data: { status: 'REFUNDED' } });
      await tx.financialLedger.create({
        data: {
          bookingId: ctx.bookingId, accountType: 'CUSTOMER_PAYMENT', entryType: 'DEBIT', amountPaise: refund.amountPaise,
          description: `${ctx.ledgerLabel ?? 'Automated Refund on Cancellation'} (Refund ID: ${gatewayRefundId}): ${ctx.reason}`
        }
      });
      await auditRefund(tx, ctx, `${ctx.auditPrefix ?? 'BOOKING_CANCELLATION_REFUND'}_PROCESSED`, refund.id, { gatewayRefundId });
    });
    refundedPaise += refund.amountPaise;
  }
  return refundedPaise;
}

/** `unknown` outranks `failed`, which outranks `sent`: the answer is the one that still needs a person. */
export async function cancellationRefundStatus(
  prisma: any, bookingId: string, refundIds: string[], feePaise: bigint = 0n
): Promise<'none' | 'sent' | 'unknown' | 'failed'> {
  const rows: Array<{ status: string }> = await prisma.paymentRefund?.findMany?.({
    where: { bookingId, OR: [{ id: { in: refundIds } }, { status: 'PENDING' }] },
    select: { status: true }
  }) ?? [];
  const has = (status: string) => rows.some((row) => row.status === status);
  if (has('PENDING')) return 'unknown';
  if (has('FAILED')) return 'failed';
  // Money taken online, above the fee, that no refund has returned: a UPI refund owed by bank transfer,
  // a payment the gateway cannot refund, or a reopened job. Someone has to check it
  const paid: any[] = await prisma.payment?.findMany?.({
    where: { bookingId, status: { in: ['CAPTURED', 'REFUNDED'] } }, include: { refunds: true }
  }) ?? [];
  const unrefunded = paid.reduce((left, payment) => left + payment.amountPaise - (payment.refunds ?? [])
    .filter((refund: any) => refund.status === 'PROCESSED')
    .reduce((sum: bigint, refund: any) => sum + refund.amountPaise, 0n), 0n);
  if (unrefunded > feePaise) return 'unknown';
  return has('PROCESSED') ? 'sent' : 'none';
}

/**
 * Cancels a booking and refunds its online payments, less `feePaise`.
 * `cancelled` is false when someone else had already cancelled the booking.
 */
export async function cancelBookingWithRefund(
  prisma: PrismaClient,
  opts: RefundContext & {
    feePaise?: bigint;
    /** False leaves online payments alone (an admin's explicit choice). */
    refund?: boolean;
    /** Extra writes that must commit together with the cancellation. */
    inTransaction?: (tx: Prisma.TransactionClient) => Promise<void>;
  }
) {
  const { bookingId, actorUserId, reason } = opts;
  // A finished job that was reopened is never refunded by the cancel itself
  const refund = opts.refund !== false && !(await wasReopened(prisma, bookingId));
  let cancelled = false;
  let pending: PendingRefund[] = [];
  const booking = await transitionBookingStatus(
    prisma, bookingId, BookingStatus.CANCELLED, actorUserId, reason,
    async (tx) => {
      cancelled = true;
      if (refund) pending = await reserveRefunds(tx, opts, { feePaise: opts.feePaise });
      if (typeof (tx as any).cashCollection?.updateMany === 'function') {
        await tx.cashCollection.updateMany({ where: { bookingId, status: 'PENDING_CONFIRMATION' }, data: { status: 'CANCELLED' } });
      }
      if (typeof (tx as any).couponRedemption?.findFirst === 'function') await reverseCouponForBooking(tx, bookingId);
      await opts.inTransaction?.(tx);
    }
  );
  const refundedPaise = await sendRefunds(prisma, opts, pending);
  return { cancelled, booking, refundedPaise, refundIds: pending.map((refund) => refund.id) };
}

export const NO_SHOW_WAIT_MINUTES = 10;
export const NO_SHOW_MIN_ATTEMPTS = 2;
const NO_SHOW_COMPENSATION_PAISE = 15000n;

const RESCHEDULE_ACTIONS = ['CUSTOMER_BOOKING_RESCHEDULED', 'ADMIN_BOOKING_RESCHEDULED', 'BOOKING_RESCHEDULED'];

/** This worker's recorded arrival for the current slot; a reschedule makes an earlier one meaningless. */
export async function findArrival(prisma: any, bookingId: string, workerUserId: string) {
  const arrival = await prisma.auditLog.findFirst({
    where: { entityId: bookingId, actorId: workerUserId, action: 'WORKER_ARRIVED' },
    orderBy: { createdAt: 'desc' }
  });
  if (!arrival) return null;
  const rescheduled = await prisma.auditLog.findFirst({
    where: { entityId: bookingId, action: { in: RESCHEDULE_ACTIONS } },
    orderBy: { createdAt: 'desc' }
  });
  const isStale = RESCHEDULE_ACTIONS.includes(rescheduled?.action) && rescheduled.createdAt > arrival.createdAt;
  return isStale ? null : arrival;
}

/** What the server itself has recorded about a worker waiting for an absent customer. */
export async function getNoShowEvidence(
  prisma: any,
  booking: { id: string; scheduledStartTime?: Date | null },
  workerUserId: string
) {
  const arrival = await findArrival(prisma, booking.id, workerUserId);
  if (!arrival) return { arrivedAt: null, waitingSince: null, waitOver: false, isLocationVerified: false, attempts: 0 };
  const attempts: unknown[] = typeof prisma.auditLog.findMany === 'function'
    ? await prisma.auditLog.findMany({
        where: { entityId: booking.id, action: 'NO_SHOW_CONTACT_ATTEMPT', actorId: workerUserId, createdAt: { gte: arrival.createdAt } }
      })
    : [];
  const arrivedAt = new Date(arrival.createdAt);
  // A customer is not late before their slot begins
  const slotStart = booking.scheduledStartTime ? new Date(booking.scheduledStartTime) : arrivedAt;
  const waitingSince = slotStart > arrivedAt ? slotStart : arrivedAt;
  return {
    arrivedAt,
    waitingSince,
    waitOver: Date.now() - waitingSince.getTime() >= NO_SHOW_WAIT_MINUTES * 60_000,
    isLocationVerified: typeof arrival.newState?.distanceMeters === 'number' && arrival.newState.flaggedForReview !== true,
    attempts: attempts.length
  };
}

type NoShowResult =
  | { ok: true; ledgerId: string; booking: { id: string; status: BookingStatus } }
  | { ok: false; status: number; code: string; message: string };

/** Cancels for an absent customer (refund less the cancellation fee) and pays the worker for the visit. */
export async function resolveNoShow(prisma: PrismaClient, booking: any, workerUserId: string): Promise<NoShowResult> {
  const fail = (status: number, code: string, message: string): NoShowResult => ({ ok: false, status, code, message });

  const ledgerId = deterministicUuid('noshow', booking.id);
  const alreadyPaid = await prisma.financialLedger.findUnique({ where: { id: ledgerId } });
  if (alreadyPaid) return fail(409, 'ALREADY_RESOLVED', 'Compensation has already been credited for this booking.');
  if (booking.status !== BookingStatus.ASSIGNED && booking.status !== BookingStatus.WORKER_EN_ROUTE) {
    return fail(400, 'INVALID_BOOKING_STATUS', 'Customer no-show can only be reported before the job starts.');
  }

  // Judge by what the server recorded, never by what the app claims
  const evidence = await getNoShowEvidence(prisma, booking, workerUserId);
  if (!evidence.arrivedAt) return fail(400, 'ARRIVAL_NOT_MARKED', 'Mark your arrival first.');
  if (!evidence.isLocationVerified) {
    return fail(400, 'ARRIVAL_NOT_VERIFIED', 'Your arrival location could not be verified. Please contact FixKaro support.');
  }
  if (!evidence.waitOver) {
    return fail(400, 'WAIT_NOT_OVER', `Wait ${NO_SHOW_WAIT_MINUTES} minutes after arriving, or after the slot starts.`);
  }
  if (evidence.attempts < NO_SHOW_MIN_ATTEMPTS) {
    return fail(400, 'MIN_ATTEMPTS_NOT_MET', `At least ${NO_SHOW_MIN_ATTEMPTS} contact attempts are required after arriving.`);
  }

  const { cancelled, booking: updated } = await cancelBookingWithRefund(prisma, {
    bookingId: booking.id,
    actorUserId: workerUserId,
    reason: 'Customer no-show',
    feePaise: BigInt(booking.cancellationFeePaise ?? 0),
    inTransaction: async (tx) => {
      await recordCashLateFee(tx, booking, BigInt(booking.cancellationFeePaise ?? 0));
      await tx.financialLedger.create({
        data: {
          id: ledgerId,
          bookingId: booking.id,
          accountType: 'WORKER_EARNING',
          entryType: 'CREDIT',
          amountPaise: NO_SHOW_COMPENSATION_PAISE,
          description: `Customer no-show visiting compensation for job #${booking.id} [noshow:${booking.id}]`
        }
      });
    }
  });
  return cancelled ? { ok: true, ledgerId, booking: updated } : fail(409, 'ALREADY_RESOLVED', 'This booking was already cancelled.');
}
