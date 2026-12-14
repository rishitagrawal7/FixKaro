import crypto from 'node:crypto';
import { PrismaClient, PaymentStatus } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { youpiPilotProblems } from '../utils/production-guard.js';
import { isFeatureEnabled } from './feature-flag.service.js';

/**
 * YouPI-PG: customers pay our UPI ID and YouPI's observers (bank SMS / e-mail) or an admin entering
 * the UTR confirm it. It is not a bank-approved gateway, so it runs only behind its admin flag, and
 * either on a local test database (sandbox) or as a capped pilot the owner has explicitly accepted.
 */
export const YOUPI_FLAG = 'payment_youpi_enabled';
export const YOUPI_ORDER_PREFIX = 'youpi_';
export const YOUPI_SUCCESS_EVENTS = new Set(['OBSERVED_SUCCESS', 'RECONCILED', 'SUCCESS']);
export const YOUPI_FAILED_EVENTS = new Set(['FAILED', 'EXPIRED', 'CANCELLED']);
/** Webhooks older than this are refused, so a captured webhook cannot be replayed later. */
export const YOUPI_WEBHOOK_MAX_AGE_MS = 5 * 60 * 1000;
/** An unpaid YouPI session is retired after this long (YouPI's own window is 5 minutes plus queueing). */
export const YOUPI_SESSION_MINUTES = 15;

export function isYoupiPayment(payment: { gatewayOrderId?: string | null }): boolean {
  return Boolean(payment.gatewayOrderId?.startsWith(YOUPI_ORDER_PREFIX));
}

/** A local test database: on this machine (or CI's service container), named fixkaro_test* or fixkaro_ci. */
export function isLocalTestDatabase(databaseUrl: string | undefined): boolean {
  if (!databaseUrl) return false;
  try {
    const url = new URL(databaseUrl.replace(/^postgres(ql)?:\/\//i, 'http://'));
    const host = url.hostname.toLowerCase();
    const name = url.pathname.replace(/^\//, '').toLowerCase();
    return ['localhost', '127.0.0.1', '::1'].includes(host) && /^fixkaro_(test|ci)(_\w+)?$/.test(name);
  } catch {
    return false;
  }
}

/** Real customers' money: a production server, or the owner's explicit acknowledgement. */
export function isYoupiPilot(): boolean {
  const env = getEnv();
  return env.NODE_ENV === 'production' || env.YOUPI_PILOT_ACK;
}

/**
 * Why a YouPI result may not be acted on, or null. The environment and the kill switch only: money
 * already sent must still be recorded when the observer has gone quiet or the day is full.
 */
export async function youpiBlockedReason(prisma: PrismaClient): Promise<string | null> {
  const env = getEnv();
  if (isYoupiPilot()) {
    if (youpiPilotProblems(env).length) return env.YOUPI_PILOT_ACK ? 'NOT_CONFIGURED' : 'PRODUCTION';
  } else {
    if (!isLocalTestDatabase(env.DATABASE_URL)) return 'NOT_TEST_DATABASE';
    if (!env.YOUPI_BASE_URL || !env.YOUPI_MERCHANT_ID || !env.YOUPI_MERCHANT_KEY || !env.YOUPI_WEBHOOK_SECRET) return 'NOT_CONFIGURED';
  }
  if (!(await isFeatureEnabled(prisma, YOUPI_FLAG))) return 'FLAG_OFF';
  return null;
}

const OBSERVER_ID = 'observer';

export async function recordObserverHeartbeat(prisma: PrismaClient, seenAt: Date): Promise<void> {
  await prisma.youpiObserverState.upsert({ where: { id: OBSERVER_ID }, create: { id: OBSERVER_ID, lastSeenAt: seenAt }, update: { lastSeenAt: seenAt } });
}

export async function observerState(prisma: PrismaClient): Promise<{ lastSeenAt: Date | null; silent: boolean }> {
  const state = await prisma.youpiObserverState.findUnique({ where: { id: OBSERVER_ID } });
  const silent = !state || Date.now() - state.lastSeenAt.getTime() > getEnv().YOUPI_HEARTBEAT_MINUTES * 60000;
  return { lastSeenAt: state?.lastSeenAt ?? null, silent };
}

/** Midnight in India, when the daily cap starts again. */
export function istDayStart(at = new Date()): Date {
  const day = new Date(at.getTime() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);
  return new Date(`${day}T00:00:00+05:30`);
}

/** Today's money through YouPI: paid, plus what open sessions may still bring in. */
export async function youpiUsedTodayPaise(db: any): Promise<bigint> {
  const openSince = new Date(Date.now() - YOUPI_SESSION_MINUTES * 60000);
  const sum = await db.payment.aggregate({
    where: {
      gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX },
      OR: [
        { status: { in: [PaymentStatus.CAPTURED, PaymentStatus.REFUNDED] }, updatedAt: { gte: istDayStart() } },
        { status: PaymentStatus.CREATED, createdAt: { gt: openSince } }
      ]
    },
    _sum: { amountPaise: true }
  });
  return BigInt(sum._sum.amountPaise ?? 0);
}

/** Why YouPI is not offered for a new payment right now, or null when it may be. */
export async function youpiUnavailableReason(prisma: PrismaClient): Promise<string | null> {
  const blocked = await youpiBlockedReason(prisma);
  if (blocked) return blocked;
  if (isYoupiPilot() && (await observerState(prisma)).silent) return 'OBSERVER_SILENT';
  if ((await youpiUsedTodayPaise(prisma)) >= BigInt(getEnv().YOUPI_DAILY_CAP_PAISE)) return 'DAILY_LIMIT';
  return null;
}

/**
 * YouPI matches a bank credit to a payment by exact amount, so two open payments must never ask for
 * the same amount. Adds 1-99 paise to the amount due, the smallest offset not already in use.
 */
export async function pickUniqueAmountPaise(prisma: PrismaClient, duePaise: bigint): Promise<bigint | null> {
  // Recently closed sessions keep their amount too, so a late credit cannot match a new one
  const open = await prisma.payment.findMany({
    where: {
      gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX },
      OR: [{ status: PaymentStatus.CREATED }, { createdAt: { gt: new Date(Date.now() - 60 * 60000) } }]
    },
    select: { amountPaise: true }
  });
  const taken = new Set(open.map((p) => BigInt(p.amountPaise)));
  for (let offset = 1n; offset <= 99n; offset++) {
    if (!taken.has(duePaise + offset)) return duePaise + offset;
  }
  return null;
}

/**
 * After an admin cancels or re-prices a booking outside the normal flow: records what now has to go
 * back and is not already on the refunds list. `newTotalPaise` is 0 for a cancellation. Under the
 * booking's lock, so a retry or a second click owes nothing more.
 */
export async function oweUpiAfterOverride(prisma: any, bookingId: string, newTotalPaise: bigint, reason: string, actorId: string | null): Promise<void> {
  if (!prisma.cashRefund?.create) return;
  await prisma.$transaction(async (tx: any) => {
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    const paid = await tx.payment.aggregate({
      where: { bookingId, status: PaymentStatus.CAPTURED, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } },
      _sum: { amountPaise: true }
    });
    const upi = BigInt(paid._sum.amountPaise ?? 0);
    if (upi === 0n) return;
    const earlier = await tx.cashRefund.aggregate({ where: { bookingId, id: { notIn: await statementRefundIds(tx) } }, _sum: { amountPaise: true } });
    const listed = BigInt(earlier._sum.amountPaise ?? 0);
    const target = upi - newTotalPaise;
    // The unique paise (under Rs 1) are not worth a transfer on a price change
    if (target - listed > (newTotalPaise === 0n ? 0n : 99n)) {
      await oweUpiRefund(tx, bookingId, target - listed, reason, actorId);
    } else if (listed > (target > 0n ? target : 0n)) {
      // The price went back up: what is listed as owed is now too much, and a person must correct it
      await tx.auditLog.create({
        data: { actorId, action: 'UPI_REFUND_NOW_TOO_HIGH', entityType: 'Booking', entityId: bookingId, newState: { listedPaise: Number(listed), dueBackPaise: Number(target > 0n ? target : 0n) } }
      });
    }
  });
}

/** Whether any payment on this booking went through YouPI, so manual mark-paid tools must leave it alone. */
export async function bookingUsedUpi(db: any, bookingId: string | undefined): Promise<boolean> {
  if (!bookingId) return false;
  const rows: { gatewayOrderId?: string | null }[] = (await db.payment?.findMany?.({ where: { bookingId }, select: { gatewayOrderId: true } })) ?? [];
  return rows.some(isYoupiPayment);
}

/** Refunds of bank credits that never counted as money taken on a booking (a wrong amount). */
export async function statementRefundIds(db: any): Promise<string[]> {
  if (!db.youpiStatementLine?.findMany) return [];
  const lines = await db.youpiStatementLine.findMany({ where: { paymentId: { not: null } }, select: { paymentId: true } });
  return lines.map((l: { paymentId: string }) => l.paymentId);
}

/**
 * YouPI money sits in our bank account, so a refund is a transfer someone makes by hand. Records it
 * as owed in the same place as cash refunds, never more than was paid this way.
 */
export async function oweUpiRefund(db: any, bookingId: string, amountPaise: bigint, reason: string, actorId: string | null): Promise<void> {
  if (!db.cashRefund?.create || !db.cashRefund?.aggregate) return;
  const paid = await db.payment.aggregate({
    where: { bookingId, status: PaymentStatus.CAPTURED, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } },
    _sum: { amountPaise: true }
  });
  const earlier = await db.cashRefund.aggregate({ where: { bookingId, id: { notIn: await statementRefundIds(db) } }, _sum: { amountPaise: true } });
  // All refunds on the booking count against all the money taken, so an earlier cash refund does not eat into this one
  const cash = await db.cashCollection?.findUnique?.({ where: { bookingId } });
  const taken = BigInt(paid._sum.amountPaise ?? 0) + BigInt(cash?.status === 'CONFIRMED' ? cash.amountPaise : 0);
  const room = taken - BigInt(earlier._sum.amountPaise ?? 0);
  const owed = amountPaise < room ? amountPaise : room;
  if (owed <= 0n) return;
  // No signed-in person when the observer reports the payment
  const recordedById = actorId ?? '00000000-0000-0000-0000-000000000000';
  const refund = await db.cashRefund.create({ data: { bookingId, amountPaise: owed, reason, recordedById } });
  await db.auditLog.create({
    data: { actorId, action: 'CASH_REFUND_OWED', entityType: 'Booking', entityId: bookingId, newState: { cashRefundId: refund.id, amountPaise: Number(owed), method: 'MANUAL_BANK_TRANSFER' } }
  });
}

export interface YoupiSession {
  paymentId: string;
  amountPaise: number;
  status: string;
  checkoutUrl?: string;
}

/** Creates a payment session through YouPI's documented API (POST /api/v1/payments). */
export async function createYoupiSession(orderId: string, amountPaise: bigint, description: string): Promise<YoupiSession> {
  const env = getEnv();
  const amount = `${amountPaise / 100n}.${String(amountPaise % 100n).padStart(2, '0')}`;
  const res = await fetch(`${env.YOUPI_BASE_URL}/api/v1/payments`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-merchant-id': env.YOUPI_MERCHANT_ID!,
      'x-merchant-key': env.YOUPI_MERCHANT_KEY!,
      'idempotency-key': orderId
    },
    body: JSON.stringify({ orderId, amount, currency: 'INR', description }),
    signal: AbortSignal.timeout(10000)
  });
  if (!res.ok) throw new Error(`YOUPI_CREATE_FAILED_${res.status}`);
  const body = (await res.json()) as Record<string, unknown>;
  const session: YoupiSession = {
    paymentId: String(body.paymentId ?? ''),
    amountPaise: Number(body.amountPaise),
    status: String(body.status ?? ''),
    checkoutUrl: typeof body.checkoutUrl === 'string' ? body.checkoutUrl : undefined
  };
  // YouPI must ask for exactly what we computed, or the bank credit would never match
  if (!session.paymentId || BigInt(session.amountPaise) !== amountPaise) throw new Error('YOUPI_AMOUNT_MISMATCH');
  return session;
}

/** Checks YouPI's timestamped webhook signature: sha256 HMAC of `${timestamp}.${body}`. */
export function verifyYoupiWebhook(rawBody: string, timestamp: string | undefined, signatureHeader: string | undefined, now = Date.now()): boolean {
  const secret = getEnv().YOUPI_WEBHOOK_SECRET;
  if (!secret || !timestamp || !signatureHeader) return false;
  const ts = Number(timestamp);
  if (!Number.isFinite(ts) || Math.abs(now - ts) > YOUPI_WEBHOOK_MAX_AGE_MS) return false;
  const expected = 'sha256=' + crypto.createHmac('sha256', secret).update(`${timestamp}.${rawBody}`).digest('hex');
  const a = Buffer.from(expected);
  const b = Buffer.from(signatureHeader);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/**
 * A UPI transaction reference: 12 digits for NPCI UTRs; YouPI's manual flow allows 6-35 letters/digits.
 * Spaces and hyphens are dropped, so one bank credit cannot be written two ways and used twice.
 */
export function normaliseUtr(value: unknown): string | null {
  const utr = String(value ?? '').replace(/[\s-]/g, '').toUpperCase();
  return /^[A-Z0-9]{6,35}$/.test(utr) ? utr : null;
}

/** A UPI ID such as name@bank. */
export function normaliseVpa(value: unknown): string | null {
  const vpa = String(value ?? '').trim().toLowerCase();
  return /^[a-z0-9._-]{2,256}@[a-z][a-z0-9.-]{1,64}$/.test(vpa) ? vpa : null;
}
