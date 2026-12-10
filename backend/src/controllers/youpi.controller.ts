import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient, BookingStatus, PaymentStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { confirmPaidBooking, getPrisma, isPaidInCash } from './payment.controller.js';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { notifyEligibleWorkers } from '../services/worker-dispatch.service.js';
import { deterministicUuid } from '../utils/crypto.js';
import {
  YOUPI_FAILED_EVENTS,
  YOUPI_ORDER_PREFIX,
  YOUPI_SUCCESS_EVENTS,
  createYoupiSession,
  isYoupiPayment,
  normaliseUtr,
  normaliseVpa,
  pickUniqueAmountPaise,
  verifyYoupiWebhook,
  youpiUnavailableReason
} from '../services/youpi.service.js';

/** An unpaid YouPI session is retired after this long (YouPI's own window is 5 minutes plus queueing). */
export const YOUPI_SESSION_MINUTES = 15;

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

/**
 * Marks a YouPI payment paid with its UTR and confirms the booking, exactly once. Returns how it
 * went so the caller can answer. A UTR may pay only one payment, ever.
 */
async function capture(
  prisma: PrismaClient,
  paymentId: string,
  utr: string,
  evidence: Record<string, unknown>,
  actorId: string | null
): Promise<'CAPTURED' | 'ALREADY_CAPTURED' | 'REPLAYED_UTR'> {
  let outcome: 'CAPTURED' | 'ALREADY_CAPTURED' | 'REPLAYED_UTR' = 'CAPTURED';
  let bookingId = '';
  let confirmedNow = false;
  await prisma.$transaction(async (tx) => {
    const payment = await tx.payment.findUniqueOrThrow({ where: { id: paymentId } });
    bookingId = payment.bookingId;
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${payment.bookingId}::uuid FOR UPDATE`;
    const live = await tx.payment.findUniqueOrThrow({ where: { id: paymentId } });
    if (live.status === PaymentStatus.CAPTURED || live.status === PaymentStatus.REFUNDED) {
      outcome = 'ALREADY_CAPTURED';
      return;
    }
    const used = await tx.payment.findFirst({ where: { gatewayPaymentId: utr, id: { not: paymentId } } });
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
        description: `UPI payment (YouPI sandbox), UTR ${utr}`
      }
    });
    await audit(tx, 'YOUPI_PAYMENT_CAPTURED', paymentId, actorId, { utr, ...evidence });
    confirmedNow = (await confirmPaidBooking(tx, payment.bookingId, paymentId, actorId ?? undefined, 'YouPI UPI payment')) !== null;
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
  if (due > BigInt(getEnv().YOUPI_MAX_PAISE)) {
    return fail(reply, 400, 'AMOUNT_ABOVE_SANDBOX_LIMIT', 'This amount is above the sandbox limit.', request.id);
  }

  // One open YouPI payment per booking: reuse it while fresh, retire it once timed out
  const cutoff = new Date(Date.now() - YOUPI_SESSION_MINUTES * 60000);
  const open = booking.payments.find((p) => isYoupiPayment(p) && p.status === PaymentStatus.CREATED);
  if (open && open.createdAt > cutoff && BigInt(open.amountPaise) > due && BigInt(open.amountPaise) - due < 100n) {
    const created = await prisma.paymentEvent.findFirst({ where: { paymentId: open.id, eventType: 'YOUPI_SESSION_CREATED' } });
    return reply.status(200).send({ success: true, data: payload(open.id, BigInt(open.amountPaise), due, created?.payload) });
  }
  if (open) {
    await prisma.payment.update({ where: { id: open.id }, data: { status: PaymentStatus.FAILED } });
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
    await tx.payment.create({
      data: { id: paymentId, bookingId: booking.id, gatewayOrderId: `${YOUPI_ORDER_PREFIX}${paymentId}`, amountPaise: unique, status: PaymentStatus.CREATED }
    });
    return unique;
  });
  if (amount === null) return fail(reply, 409, 'TRY_AGAIN', 'Too many UPI payments are open. Please try again in a few minutes.', request.id);
  if (typeof amount === 'object') {
    const created = await prisma.paymentEvent.findFirst({ where: { paymentId: amount.reuse.id, eventType: 'YOUPI_SESSION_CREATED' } });
    return reply.status(200).send({ success: true, data: payload(amount.reuse.id, BigInt(amount.reuse.amountPaise), due, created?.payload) });
  }

  let session;
  try {
    session = await createYoupiSession(paymentId, amount, `FixKaro booking ${booking.bookingReference}`);
  } catch (err) {
    await prisma.payment.update({ where: { id: paymentId }, data: { status: PaymentStatus.FAILED } });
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
    if (payment.status === PaymentStatus.CREATED) {
      await prisma.payment.update({ where: { id: payment.id }, data: { status: PaymentStatus.FAILED } });
    }
    return answer('PAYMENT_FAILED');
  }
  if (!YOUPI_SUCCESS_EVENTS.has(event)) return answer('RECORDED'); // e.g. MANUAL_REVIEW: an admin enters the UTR

  // The kill switch also stops automatic confirmation; an admin can still confirm by UTR
  if (await youpiUnavailableReason(prisma)) {
    await audit(prisma, 'YOUPI_WEBHOOK_IGNORED_DISABLED', payment.id, null, { event });
    return answer('IGNORED_DISABLED');
  }
  if (payment.status === PaymentStatus.FAILED) {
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
  return answer(outcome);
}

const confirmSchema = z.object({ utr: z.string(), payerVpa: z.string() });

/** POST /api/v1/admin/payments/youpi/:paymentId/confirm: an admin saw the credit in the bank app. */
export async function adminConfirmYoupiPaymentHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const reason = await youpiUnavailableReason(prisma);
  // Admin may confirm while the flag is off (money already arrived), never outside the sandbox
  if (reason && reason !== 'FLAG_OFF') return fail(reply, 404, 'PAYMENT_METHOD_UNAVAILABLE', 'This payment method is not available.', request.id);
  const { paymentId } = request.params as { paymentId: string };
  const parsed = confirmSchema.safeParse(request.body);
  const utr = parsed.success ? normaliseUtr(parsed.data.utr) : null;
  const payerVpa = parsed.success ? normaliseVpa(parsed.data.payerVpa) : null;
  if (!utr || !payerVpa) return fail(reply, 400, 'INVALID_INPUT', 'A valid UTR and payer UPI ID are required.', request.id);

  const payment = await prisma.payment.findUnique({ where: { id: paymentId } });
  if (!payment || !isYoupiPayment(payment)) return fail(reply, 404, 'NOT_FOUND', 'Unknown UPI payment.', request.id);
  const outcome = await capture(prisma, payment.id, utr, { source: 'ADMIN', payerVpa, adminId: request.user!.userId }, request.user!.userId);
  if (outcome === 'REPLAYED_UTR') return fail(reply, 409, 'REPLAYED_UTR', 'This UTR has already paid another booking.', request.id);
  return reply.status(200).send({ success: true, data: { outcome } });
}
