import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient, BookingStatus, PaymentStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { confirmPaidBooking, getPrisma, isPaidInCash } from './payment.controller.js';
import { notifyBookingStatus, transitionBookingStatus } from '../services/booking-state.service.js';
import { notifyEligibleWorkers } from '../services/worker-dispatch.service.js';
import { PAID_ONLINE_STATUSES } from '../services/worker-balance.service.js';
import { checkOperationalGate } from '../services/feature-flag.service.js';
import { enforcePaymentRules } from './b17-app-control-extended.controller.js';
import { deterministicUuid } from '../utils/crypto.js';
import {
  YOUPI_FAILED_EVENTS,
  YOUPI_ORDER_PREFIX,
  YOUPI_SUCCESS_EVENTS,
  YOUPI_SESSION_MINUTES,
  createYoupiSession,
  isYoupiPayment,
  isYoupiPilot,
  oweUpiRefund,
  recordObserverHeartbeat,
  youpiBlockedReason,
  youpiUsedTodayPaise,
  normaliseUtr,
  normaliseVpa,
  pickUniqueAmountPaise,
  verifyYoupiWebhook,
  youpiUnavailableReason
} from '../services/youpi.service.js';

const sessionExpired = (createdAt: Date) => Date.now() - createdAt.getTime() > YOUPI_SESSION_MINUTES * 60000;

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

async function audit(db: PrismaClient | Prisma.TransactionClient, action: string, entityId: string, actorId: string | null, state: Record<string, unknown>) {
  await db.auditLog.create({ data: { actorId, action, entityType: 'Payment', entityId, newState: state as Prisma.InputJsonValue } });
}

/** The amount still owed, the same way the Razorpay flow works it out. */
function amountDue(booking: { totalPaise: bigint; payments: { status: PaymentStatus; amountPaise: bigint }[] }): bigint {
  const paid = booking.payments
    .filter((p) => p.status === PaymentStatus.CAPTURED || p.status === PaymentStatus.REFUNDED)
    .reduce((sum, p) => sum + BigInt(p.amountPaise), 0n);
  return BigInt(booking.totalPaise) - paid;
}

type CaptureOutcome = 'CAPTURED' | 'ALREADY_CAPTURED' | 'REPLAYED_UTR' | 'NOT_OPEN' | 'CASH_PENDING';

/**
 * Marks a YouPI payment paid with its UTR and confirms the booking, exactly once. Returns how it
 * went so the caller can answer. A UTR may pay only one payment, ever. A closed session is only
 * reopened when `allowClosed` (an admin who saw late money arrive).
 */
async function capture(
  prisma: PrismaClient,
  paymentId: string,
  utr: string,
  evidence: Record<string, unknown>,
  actorId: string | null,
  opts: { allowClosed?: boolean; cashNotTaken?: boolean } = {}
): Promise<CaptureOutcome> {
  let outcome: CaptureOutcome = 'CAPTURED';
  let bookingId = '';
  let confirmedNow = false;
  await prisma.$transaction(async (tx) => {
    const payment = await tx.payment.findUniqueOrThrow({ where: { id: paymentId } });
    bookingId = payment.bookingId;
    // Two bookings are locked separately, so the UTR needs a lock of its own
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${'youpi_utr_' + utr}))`;
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${payment.bookingId}::uuid FOR UPDATE`;
    const live = await tx.payment.findUniqueOrThrow({ where: { id: paymentId } });
    if (live.status === PaymentStatus.CAPTURED || live.status === PaymentStatus.REFUNDED) {
      outcome = 'ALREADY_CAPTURED';
      // A second credit on one session is money to send back, so someone has to see it
      if (live.gatewayPaymentId !== utr) await audit(tx, 'YOUPI_DUPLICATE_PAYMENT', paymentId, actorId, { utr, paidWith: live.gatewayPaymentId, ...evidence });
      return;
    }
    if (!opts.allowClosed && live.status !== PaymentStatus.CREATED) {
      outcome = 'NOT_OPEN';
      return;
    }
    const used = await tx.payment.findFirst({ where: { gatewayPaymentId: utr, id: { not: paymentId } } });
    // A UTR already refunded from the bank statement cannot pay a booking as well
    const line = await tx.youpiStatementLine.findUnique({ where: { utr } });
    const refunded = line?.paymentId ? await tx.cashRefund.findUnique({ where: { id: line.paymentId } }) : null;
    if (refunded) {
      outcome = 'REPLAYED_UTR';
      await audit(tx, 'YOUPI_REPLAYED_UTR_REJECTED', paymentId, actorId, { utr, refundedAs: refunded.id, ...evidence });
      return;
    }
    // Switched to cash and the job is done: only a person knows whether the cash has changed hands
    const cash = await tx.cashCollection.findUnique({ where: { bookingId: payment.bookingId } });
    if (cash?.status === 'PENDING_CONFIRMATION' && !opts.cashNotTaken
      && (await tx.auditLog.count({ where: { entityId: payment.bookingId, action: 'PAYMENT_SWITCHED_TO_CASH' } }))) {
      outcome = 'CASH_PENDING';
      return;
    }
    if (used) {
      outcome = 'REPLAYED_UTR';
      await audit(tx, 'YOUPI_REPLAYED_UTR_REJECTED', paymentId, actorId, { utr, alreadyUsedBy: used.id, ...evidence });
      return;
    }
    await tx.payment.update({ where: { id: paymentId }, data: { status: PaymentStatus.CAPTURED, gatewayPaymentId: utr } });
    await tx.paymentEvent.create({
      data: { paymentId, eventType: 'YOUPI_CAPTURED', payload: { utr, ...evidence } as Prisma.InputJsonValue, idempotencyKey: `youpi_captured_${paymentId}` }
    });
    await tx.financialLedger.create({
      data: {
        id: deterministicUuid('payment_capture', paymentId),
        bookingId: payment.bookingId,
        accountType: LedgerAccountType.CUSTOMER_PAYMENT,
        entryType: LedgerEntryType.CREDIT,
        amountPaise: payment.amountPaise,
        description: `UPI payment (YouPI), UTR ${utr}`
      }
    });
    await audit(tx, 'YOUPI_PAYMENT_CAPTURED', paymentId, actorId, { utr, ...evidence });
    confirmedNow = (await confirmPaidBooking(tx, payment.bookingId, paymentId, actorId ?? undefined, 'YouPI UPI payment')) !== null;
    const booking = await tx.booking.findUniqueOrThrow({ where: { id: payment.bookingId } });
    if (booking.status === BookingStatus.CANCELLED) {
      confirmedNow = false;
      await oweUpiRefund(tx, booking.id, payment.amountPaise, 'UPI payment arrived after the booking was cancelled', actorId);
    } else {
      // Paid more than the bill, by another online payment or by cash. The unique paise (under Rs 1) do not count
      const online = await tx.payment.aggregate({
        where: { bookingId: booking.id, status: { in: PAID_ONLINE_STATUSES } }, _sum: { amountPaise: true }
      });
      const paidCash = await tx.cashCollection.findUnique({ where: { bookingId: booking.id } });
      const over = BigInt(online._sum.amountPaise ?? 0) + BigInt(paidCash?.status === 'CONFIRMED' ? paidCash.amountPaise : 0) - booking.totalPaise;
      if (over > 99n) {
        await oweUpiRefund(tx, booking.id, over < payment.amountPaise ? over : payment.amountPaise, 'Paid more than the bill: UPI money to return', actorId);
      }
    }
  });
  if (confirmedNow) void notifyEligibleWorkers(prisma, bookingId);
  return outcome;
}

const createSchema = z.object({ bookingId: z.string().uuid() });

/** POST /api/v1/payments/youpi/create-order: a UPI payment with a unique amount for one booking. */
export async function createYoupiOrderHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  // Off (flag, production, live database or no config) looks exactly like the method not existing
  const unavailable = await youpiUnavailableReason(prisma);
  if (unavailable) return fail(reply, 404, 'PAYMENT_METHOD_UNAVAILABLE', 'This payment method is not available.', request.id);

  const gate = await checkOperationalGate(prisma, 'PAYMENTS');
  if (!gate.allowed) return fail(reply, 503, gate.code ?? 'PAYMENTS_SUSPENDED', gate.reason ?? 'Online payments are paused.', request.id);

  const parsed = createSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'bookingId is required.', request.id);

  const booking = await prisma.booking.findUnique({
    where: { id: parsed.data.bookingId },
    include: { payments: true, customer: { select: { userId: true } } }
  });
  if (!booking || booking.customer.userId !== request.user!.userId) {
    return fail(reply, 404, 'NOT_FOUND', 'Booking not found.', request.id);
  }
  if (booking.status === BookingStatus.CANCELLED) {
    return fail(reply, 400, 'BOOKING_ALREADY_CANCELLED', 'This booking is cancelled.', request.id);
  }
  const due = amountDue(booking);
  if (due <= 0n || (await isPaidInCash(prisma, booking.id))) {
    return fail(reply, 400, 'ALREADY_PAID', 'This booking has already been paid.', request.id);
  }
  if (due + 99n > BigInt(getEnv().YOUPI_MAX_PAISE)) {
    return fail(reply, 400, 'AMOUNT_ABOVE_SANDBOX_LIMIT', 'This amount is above the UPI limit per booking. Please pay cash.', request.id);
  }

  // The job is done and the professional is waiting for cash: taking UPI too would charge twice
  const cashRow = await prisma.cashCollection.findUnique({ where: { bookingId: booking.id } });
  if (cashRow?.status === 'PENDING_CONFIRMATION') {
    return fail(reply, 400, 'CASH_DUE', 'Please pay the professional in cash for this booking.', request.id);
  }

  // One open YouPI payment per booking: reuse it while fresh, retire it once timed out
  const cutoff = new Date(Date.now() - YOUPI_SESSION_MINUTES * 60000);
  const open = booking.payments.find((p) => isYoupiPayment(p) && p.status === PaymentStatus.CREATED);
  if (open && open.createdAt > cutoff && BigInt(open.amountPaise) > due && BigInt(open.amountPaise) - due < 100n) {
    const created = await prisma.paymentEvent.findFirst({ where: { paymentId: open.id, eventType: 'YOUPI_SESSION_CREATED' } });
    return reply.status(200).send({ success: true, data: payload(open.id, BigInt(open.amountPaise), due, created?.payload) });
  }
  if (open) {
    // Only while still unpaid: a confirmation landing right now must not be overwritten
    const retired = await prisma.payment.updateMany({ where: { id: open.id, status: PaymentStatus.CREATED }, data: { status: PaymentStatus.FAILED } });
    if (retired.count === 0) return fail(reply, 409, 'TRY_AGAIN', 'Your payment has just changed. Please check the booking.', request.id);
    await audit(prisma, 'YOUPI_SESSION_TIMED_OUT', open.id, request.user!.userId, { createdAt: open.createdAt.toISOString() });
  }

  // Pick the amount and save the payment under one lock, so two customers never get the same amount
  const paymentId = crypto.randomUUID();
  const amount = await prisma.$transaction(async (tx) => {
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('youpi_unique_amount'))`;
    // A second tap racing this one: only one open payment per booking
    const raced = await tx.payment.findFirst({
      where: { bookingId: booking.id, status: PaymentStatus.CREATED, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX }, createdAt: { gt: cutoff } }
    });
    if (raced) return { reuse: raced };
    const unique = await pickUniqueAmountPaise(tx as unknown as PrismaClient, due);
    if (unique === null) return null;
    // Under the same lock, so two requests cannot both fit under the day's limit
    if ((await youpiUsedTodayPaise(tx)) + unique > BigInt(getEnv().YOUPI_DAILY_CAP_PAISE)) return 'DAILY_LIMIT' as const;
    await tx.payment.create({
      data: { id: paymentId, bookingId: booking.id, gatewayOrderId: `${YOUPI_ORDER_PREFIX}${paymentId}`, amountPaise: unique, status: PaymentStatus.CREATED }
    });
    return unique;
  });
  if (amount === 'DAILY_LIMIT') return fail(reply, 409, 'DAILY_LIMIT_REACHED', 'UPI is full for today. Please pay cash.', request.id);
  if (amount === null) return fail(reply, 409, 'TRY_AGAIN', 'Too many UPI payments are open. Please try again in a few minutes.', request.id);
  if (typeof amount === 'object') {
    const created = await prisma.paymentEvent.findFirst({ where: { paymentId: amount.reuse.id, eventType: 'YOUPI_SESSION_CREATED' } });
    return reply.status(200).send({ success: true, data: payload(amount.reuse.id, BigInt(amount.reuse.amountPaise), due, created?.payload) });
  }

  let session;
  try {
    session = await createYoupiSession(paymentId, amount, `FixKaro booking ${booking.bookingReference}`);
  } catch (err) {
    await prisma.payment.updateMany({ where: { id: paymentId, status: PaymentStatus.CREATED }, data: { status: PaymentStatus.FAILED } });
    await audit(prisma, 'YOUPI_SESSION_FAILED', paymentId, request.user!.userId, { reason: err instanceof Error ? err.message : 'unknown' });
    return fail(reply, 502, 'GATEWAY_ERROR', 'UPI payment could not be started.', request.id);
  }
  const evidence = { youpiPaymentId: session.paymentId, checkoutUrl: session.checkoutUrl ?? null, status: session.status };
  await prisma.paymentEvent.create({
    data: { paymentId, eventType: 'YOUPI_SESSION_CREATED', payload: evidence, idempotencyKey: `youpi_created_${paymentId}` }
  });
  if ([BookingStatus.CREATED, BookingStatus.PAYMENT_FAILED].includes(booking.status as any)) {
    await transitionBookingStatus(prisma, booking.id, BookingStatus.PENDING_PAYMENT, request.user!.userId);
  }
  return reply.status(201).send({ success: true, data: payload(paymentId, amount, due, evidence) });
}

function payload(paymentId: string, amount: bigint, due: bigint, evidence: unknown) {
  const e = (evidence ?? {}) as Record<string, unknown>;
  return {
    paymentId,
    amountPaise: Number(amount),
    amountDuePaise: Number(due),
    uniquePaise: Number(amount - due),
    checkoutUrl: typeof e.checkoutUrl === 'string' ? e.checkoutUrl : null,
    expiresInMinutes: YOUPI_SESSION_MINUTES
  };
}

/** Results that end a delivery; anything else (switched off, wrong amount, no UTR) may be retried. */
const FINAL_OUTCOMES = new Set(['CAPTURED', 'ALREADY_CAPTURED', 'REPLAYED_UTR', 'PAYMENT_FAILED', 'RECORDED', 'LATE_PAYMENT_REVIEW']);

/** POST /api/v1/payments/youpi/webhook: YouPI's signed result for one payment session. */
export async function youpiWebhookHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const rawBody: string = (request as any).rawBody || JSON.stringify(request.body ?? {});
  const headers = request.headers as Record<string, string | undefined>;
  if (!verifyYoupiWebhook(rawBody, headers['x-gateway-timestamp'], headers['x-gateway-signature-v2'])) {
    return fail(reply, 401, 'INVALID_SIGNATURE', 'Webhook signature is invalid or too old.', request.id);
  }
  const body = (request.body ?? {}) as Record<string, unknown>;
  const event = String(body.event ?? '');
  const deliveryId = String(body.deliveryId ?? '');
  const orderId = String(body.orderId ?? '');
  if (!deliveryId || !orderId) return fail(reply, 400, 'INVALID_PAYLOAD', 'deliveryId and orderId are required.', request.id);

  const payment = await prisma.payment.findUnique({ where: { gatewayOrderId: `${YOUPI_ORDER_PREFIX}${orderId}` } });
  if (!payment) return fail(reply, 404, 'NOT_FOUND', 'Unknown payment.', request.id);

  // The same delivery twice (YouPI retries) is answered once, but only once it was fully handled:
  // a delivery that failed, or arrived while switched off, can still be retried
  const key = `youpi_delivery_${deliveryId}`;
  if (await prisma.paymentEvent.findUnique({ where: { idempotencyKey: key } })) {
    return reply.status(200).send({ success: true, data: { outcome: 'DUPLICATE_DELIVERY' } });
  }
  const answer = async (outcome: string) => {
    if (FINAL_OUTCOMES.has(outcome)) {
      await prisma.paymentEvent
        .create({ data: { paymentId: payment.id, eventType: `YOUPI_${event}`.slice(0, 50), payload: { ...body, outcome } as Prisma.InputJsonValue, idempotencyKey: key } })
        .catch((err: { code?: string }) => { if (err.code !== 'P2002') throw err; });
    }
    return reply.status(200).send({ success: true, data: { outcome } });
  };

  if (YOUPI_FAILED_EVENTS.has(event)) {
    // The status is checked by the write itself: a success being recorded at this moment wins
    await prisma.payment.updateMany({ where: { id: payment.id, status: PaymentStatus.CREATED }, data: { status: PaymentStatus.FAILED } });
    return answer('PAYMENT_FAILED');
  }
  if (!YOUPI_SUCCESS_EVENTS.has(event)) return answer('RECORDED'); // e.g. MANUAL_REVIEW: an admin enters the UTR

  // The kill switch also stops automatic confirmation; an admin can still confirm by UTR
  if (await youpiBlockedReason(prisma)) {
    await audit(prisma, 'YOUPI_WEBHOOK_IGNORED_DISABLED', payment.id, null, { event });
    return answer('IGNORED_DISABLED');
  }
  if (payment.status === PaymentStatus.FAILED || (payment.status === PaymentStatus.CREATED && sessionExpired(payment.createdAt))) {
    // Paid after the session timed out: the money is in our account, so an admin decides
    await audit(prisma, 'YOUPI_LATE_PAYMENT_REVIEW', payment.id, null, { event, amountPaise: body.amountPaise ?? null, utr: body.utr ?? null });
    return answer('LATE_PAYMENT_REVIEW');
  }
  if (String(body.amountPaise ?? '') !== String(payment.amountPaise)) {
    await audit(prisma, 'YOUPI_AMOUNT_MISMATCH', payment.id, null, { expected: Number(payment.amountPaise), received: body.amountPaise ?? null });
    return answer('AMOUNT_MISMATCH');
  }
  const utr = normaliseUtr(body.utr);
  if (!utr) {
    await audit(prisma, 'YOUPI_MISSING_UTR', payment.id, null, { event });
    return answer('MISSING_UTR');
  }
  const outcome = await capture(prisma, payment.id, utr, { source: 'OBSERVER', event, youpiPaymentId: body.paymentId ?? null }, null);
  return answer(outcome === 'NOT_OPEN' || outcome === 'CASH_PENDING' ? 'LATE_PAYMENT_REVIEW' : outcome);
}

const confirmSchema = z.object({
  utr: z.string(),
  payerVpa: z.string(),
  amountPaise: z.number().int().positive(),
  /** Money that arrived after the session closed; the admin has to say so. */
  acceptLate: z.boolean().default(false),
  /** For a booking switched to cash whose job is done: the professional says no cash changed hands. */
  cashNotTaken: z.boolean().default(false)
});

/** POST /api/v1/admin/payments/youpi/:paymentId/confirm: an admin saw the credit in the bank app. */
export async function adminConfirmYoupiPaymentHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const reason = await youpiBlockedReason(prisma);
  // Admin may confirm while the flag is off (money already arrived), never in an unapproved environment
  if (reason && reason !== 'FLAG_OFF') return fail(reply, 404, 'PAYMENT_METHOD_UNAVAILABLE', 'This payment method is not available.', request.id);
  const { paymentId } = request.params as { paymentId: string };
  const parsed = confirmSchema.safeParse(request.body);
  const utr = parsed.success ? normaliseUtr(parsed.data.utr) : null;
  const payerVpa = parsed.success ? normaliseVpa(parsed.data.payerVpa) : null;
  if (!utr || !payerVpa || !parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'A valid UTR, amount and payer UPI ID are required.', request.id);

  const payment = await prisma.payment.findUnique({ where: { id: paymentId } });
  if (!payment || !isYoupiPayment(payment)) return fail(reply, 404, 'NOT_FOUND', 'Unknown UPI payment.', request.id);
  const { amountPaise, acceptLate, cashNotTaken } = parsed.data;
  if (BigInt(amountPaise) !== payment.amountPaise) {
    await audit(prisma, 'YOUPI_AMOUNT_MISMATCH', payment.id, request.user!.userId, { expected: Number(payment.amountPaise), received: amountPaise });
    return fail(reply, 409, 'AMOUNT_MISMATCH', 'The amount received is not the amount this payment asked for.', request.id);
  }
  const late = payment.status === PaymentStatus.FAILED || (payment.status === PaymentStatus.CREATED && sessionExpired(payment.createdAt));
  const expired = () => fail(reply, 409, 'SESSION_EXPIRED', 'This payment session has expired. Tick "late payment" if the money is in the bank.', request.id);
  if (late && !acceptLate) return expired();
  const outcome = await capture(prisma, payment.id, utr, { source: 'ADMIN', payerVpa, adminId: request.user!.userId, late }, request.user!.userId, { allowClosed: acceptLate, cashNotTaken });
  if (outcome === 'NOT_OPEN') return expired();
  if (outcome === 'CASH_PENDING') {
    return fail(reply, 409, 'CASH_PENDING', 'This booking was switched to cash. Ask the professional: if cash was taken, confirm the cash first; if not, say so.', request.id);
  }
  if (outcome === 'REPLAYED_UTR') return fail(reply, 409, 'REPLAYED_UTR', 'This UTR has already paid another booking.', request.id);
  return reply.status(200).send({ success: true, data: { outcome } });
}

/** POST /api/v1/payments/youpi/heartbeat: the observer host says it is watching the bank, signed like a webhook. */
export async function youpiHeartbeatHandler(request: FastifyRequest, reply: FastifyReply) {
  const rawBody: string = (request as any).rawBody || JSON.stringify(request.body ?? {});
  const headers = request.headers as Record<string, string | undefined>;
  const signed = verifyYoupiWebhook(rawBody, headers['x-gateway-timestamp'], headers['x-gateway-signature-v2']);
  if (!signed || (request.body as { type?: string } | undefined)?.type !== 'HEARTBEAT') {
    return fail(reply, 401, 'INVALID_SIGNATURE', 'Heartbeat signature is invalid or too old.', request.id);
  }
  // The signed time, not now, so a repeated request cannot keep a dead observer looking alive
  await recordObserverHeartbeat(getPrisma(request), new Date(Math.min(Date.now(), Number(headers['x-gateway-timestamp']))));
  return reply.status(200).send({ success: true });
}

/** GET /api/v1/public/youpi-status?amountPaise=: whether to offer YouPI, and what to tell the customer. */
export async function youpiStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const env = getEnv();
  const amount = BigInt(Math.max(0, Math.floor(Number((request.query as { amountPaise?: string }).amountPaise) || 0)));
  let available = !(await youpiUnavailableReason(prisma)) && (await checkOperationalGate(prisma, 'PAYMENTS')).allowed;
  if (available && amount > 0n) {
    available = amount + 99n <= BigInt(env.YOUPI_MAX_PAISE) && (await youpiUsedTodayPaise(prisma)) + amount <= BigInt(env.YOUPI_DAILY_CAP_PAISE);
  }
  reply.header('Cache-Control', 'no-store');
  return reply.send({
    success: true,
    data: available
      ? { available, pilot: isYoupiPilot(), merchantVpa: env.YOUPI_MERCHANT_VPA ?? null, perBookingCapPaise: env.YOUPI_MAX_PAISE, sessionMinutes: YOUPI_SESSION_MINUTES }
      : { available }
  });
}

/** POST /api/v1/payments/youpi/switch-to-cash: give up on UPI and pay the professional in cash. */
export async function switchToCashHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const parsed = createSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'bookingId is required.', request.id);
  const userId = request.user!.userId;
  const booking = await prisma.booking.findUnique({
    where: { id: parsed.data.bookingId },
    include: { payments: true, customer: { select: { userId: true } } }
  });
  if (!booking || booking.customer.userId !== userId) return fail(reply, 404, 'NOT_FOUND', 'Booking not found.', request.id);
  if (booking.payments.some((p) => p.status === PaymentStatus.CAPTURED)) {
    return fail(reply, 409, 'ALREADY_PAID', 'This booking has already been paid.', request.id);
  }
  const unpaid: BookingStatus[] = [BookingStatus.CREATED, BookingStatus.PENDING_PAYMENT, BookingStatus.PAYMENT_FAILED];
  const waiting = unpaid.includes(booking.status);
  if (!waiting && booking.status !== BookingStatus.CONFIRMED) {
    return fail(reply, 400, 'INVALID_BOOKING_STATE', 'This booking can no longer be changed.', request.id);
  }
  if (waiting) {
    if (booking.scheduledStartTime.getTime() < Date.now()) return fail(reply, 400, 'PAST_DATE_NOT_ALLOWED', 'That time has passed. Please book again.', request.id);
    // An expired payment gave the coupon back, so the discounted price is no longer on offer
    if (booking.status === BookingStatus.PAYMENT_FAILED && booking.discountPaise > 0n) {
      return fail(reply, 400, 'COUPON_RELEASED', 'The offer on this booking has lapsed. Please book again.', request.id);
    }
    const gate = await checkOperationalGate(prisma, 'COD');
    if (!gate.allowed) return fail(reply, 503, gate.code ?? 'COD_SUSPENDED', gate.reason ?? 'Cash is not available.', request.id);
    const rule = await enforcePaymentRules(prisma, { appId: 'CUSTOMER_APP', paymentMethod: 'COD', amountRupees: Number(booking.totalPaise) / 100 });
    if (!rule.allowed) return fail(reply, 400, rule.code ?? 'PAYMENT_RULE_VIOLATION', rule.message ?? 'Cash is not available for this booking.', request.id);
  }

  // Everything is decided again under the booking's lock: a payment confirmed while this was being
  // asked for wins, even though it leaves the booking already CONFIRMED
  let outcome: 'SWITCHED' | 'ALREADY_PAID' | 'ALREADY_CASH' | 'INVALID';
  let dispatched: Awaited<ReturnType<typeof transitionBookingStatus>> | null = null;
  outcome = await prisma.$transaction(async (tx) => {
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${booking.id}::uuid FOR UPDATE`;
    if (await tx.payment.count({ where: { bookingId: booking.id, status: PaymentStatus.CAPTURED } })) return 'ALREADY_PAID' as const;
    const live = await tx.booking.findUniqueOrThrow({ where: { id: booking.id } });
    if (live.status !== BookingStatus.CONFIRMED && !unpaid.includes(live.status)) return 'INVALID' as const;
    await tx.payment.updateMany({
      where: { bookingId: booking.id, status: PaymentStatus.CREATED, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } },
      data: { status: PaymentStatus.FAILED }
    });
    await tx.auditLog.create({ data: { actorId: userId, action: 'PAYMENT_SWITCHED_TO_CASH', entityType: 'Booking', entityId: booking.id } });
    if (live.status === BookingStatus.CONFIRMED) return 'ALREADY_CASH' as const;
    dispatched = await transitionBookingStatus(tx, booking.id, BookingStatus.CONFIRMED, userId, 'Customer chose to pay cash');
    return 'SWITCHED' as const;
  });
  if (outcome === 'ALREADY_PAID') return fail(reply, 409, 'ALREADY_PAID', 'This booking has already been paid.', request.id);
  if (outcome === 'INVALID') return fail(reply, 400, 'INVALID_BOOKING_STATE', 'This booking can no longer be changed.', request.id);
  if (outcome === 'SWITCHED') {
    if (dispatched) void notifyBookingStatus(prisma, dispatched, booking.id, BookingStatus.CONFIRMED);
    void notifyEligibleWorkers(prisma, booking.id);
  }
  return reply.send({ success: true, data: { bookingId: booking.id, paymentMethod: 'COD' } });
}
