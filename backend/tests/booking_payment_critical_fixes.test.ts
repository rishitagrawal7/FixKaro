import crypto from 'node:crypto';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { BookingStatus } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { runAssignmentTimeoutJob } from '../src/jobs/scheduler.js';
import { reassignBookingToNextCandidate } from '../src/services/worker-dispatch.service.js';
import { normalizePaymentMethod } from '../src/utils/payment-method.js';
import { signJwt } from '../src/utils/crypto.js';

// Mock-only: nothing here touches a database.
const BOOKING_ID = '22222222-2222-4222-8222-222222222222';
const PAYMENT_ID = '11111111-1111-4111-8111-111111111111';
const CUSTOMER_USER_ID = '33333333-3333-4333-8333-333333333333';

function p2002() {
  return Object.assign(new Error('Unique constraint failed'), { code: 'P2002' });
}

/** In-memory payment store whose $transaction rolls back on error, like PostgreSQL. */
function createPaymentDb(bookingStatus: string, paymentStatus = 'CREATED') {
  let state = {
    booking: { id: BOOKING_ID, status: bookingStatus, workerId: null as string | null },
    payment: {
      id: PAYMENT_ID,
      bookingId: BOOKING_ID,
      gateway: 'RAZORPAY',
      gatewayOrderId: 'order_1',
      gatewayPaymentId: null as string | null,
      amountPaise: 50000n,
      status: paymentStatus
    },
    webhookLogs: [] as any[],
    events: [] as string[],
    ledger: [] as any[],
    audits: [] as any[]
  };
  let failLedgerOnce = false;
  const customer = { id: 'cust-1', userId: CUSTOMER_USER_ID };
  const bookingView = () => ({ ...state.booking, customer, totalPaise: 50000n, payments: [{ ...state.payment }] });
  const statusMatches = (filter: any) =>
    !filter ||
    (filter.in && filter.in.includes(state.payment.status)) ||
    (filter.notIn && !filter.notIn.includes(state.payment.status));

  const db: any = {
    user: { findUnique: async () => null },
    webhookEventLog: {
      findUnique: async ({ where }: any) =>
        state.webhookLogs.find((w) => w.eventId === where.gateway_eventId.eventId) ?? null,
      create: async ({ data }: any) => {
        if (state.webhookLogs.some((w) => w.eventId === data.eventId)) throw p2002();
        state.webhookLogs.push(data);
      }
    },
    payment: {
      findFirst: async () => ({ ...state.payment, booking: bookingView() }),
      findUnique: async () => ({ ...state.payment }),
      update: async ({ data }: any) => Object.assign(state.payment, data),
      updateMany: async ({ where, data }: any) => {
        if (!statusMatches(where.status)) return { count: 0 };
        Object.assign(state.payment, data);
        return { count: 1 };
      }
    },
    paymentEvent: {
      create: async ({ data }: any) => {
        if (state.events.includes(data.idempotencyKey)) throw p2002();
        state.events.push(data.idempotencyKey);
      }
    },
    financialLedger: {
      create: async ({ data }: any) => {
        if (failLedgerOnce) {
          failLedgerOnce = false;
          throw new Error('connection lost');
        }
        if (state.ledger.some((l) => l.id === data.id)) throw p2002();
        state.ledger.push(data);
      }
    },
    booking: {
      findUnique: async () => bookingView(),
      update: async ({ data }: any) => {
        Object.assign(state.booking, data);
        return bookingView();
      }
    },
    auditLog: { create: async ({ data }: any) => { state.audits.push(data); } },
    $executeRaw: async () => 1,
    $transaction: async (fn: any) => {
      const before = structuredClone(state);
      try {
        const { $transaction: _omit, ...tx } = db;
        return await fn(tx);
      } catch (err) {
        state = before;
        throw err;
      }
    }
  };
  return { db, get: () => state, failNextLedgerWrite: () => { failLedgerOnce = true; } };
}

describe('C1: pay-after-service detection', () => {
  it('recognises the labels the apps send, and never confuses UPI with pay-after-service', () => {
    expect(normalizePaymentMethod('Pay on Completion (Cash / UPI at Doorstep)')).toBe('COD');
    expect(normalizePaymentMethod('cash_on_delivery')).toBe('COD');
    expect(normalizePaymentMethod('PAY_AFTER_SERVICE')).toBe('COD');
    expect(normalizePaymentMethod('COD')).toBe('COD');
    expect(normalizePaymentMethod('UPI Instant Pay (GPay / PhonePe / Paytm)')).toBe('UPI');
    expect(normalizePaymentMethod('Credit / Debit Card')).toBe('CARD');
    expect(normalizePaymentMethod('Net Banking')).toBe('NETBANKING');
    expect(normalizePaymentMethod(undefined)).toBeNull();
    expect(normalizePaymentMethod('anything else')).toBeNull();
  });
});

describe('C2: worker assignment', () => {
  const worker = {
    id: 'profile-2', userId: 'user-2', fullName: 'W', ratingAvg: 5, totalJobs: 1, selectedServices: []
  };

  function createDispatchDb(opts: { status: string; workerId: string | null; workers: any[]; lastAction?: string }) {
    const booking: any = {
      id: BOOKING_ID, bookingReference: 'FXK-1', status: opts.status, workerId: opts.workerId,
      bookingItems: [], address: null, customer: null
    };
    const audits: any[] = [];
    const db: any = {
      booking: {
        findUnique: async () => ({ ...booking }),
        findMany: async ({ where }: any) => {
          if (!where.OR) return []; // active-job lookup
          return where.OR.some((c: any) => c.status === booking.status && (!c.id || c.id.in.includes(BOOKING_ID)))
            ? [{ id: BOOKING_ID, status: booking.status }]
            : [];
        },
        update: async ({ data }: any) => { Object.assign(booking, data); return { ...booking }; }
      },
      workerProfile: { findMany: async () => opts.workers },
      deviceFcmToken: { findUnique: async () => null },
      auditLog: {
        findMany: async ({ distinct }: any) => (distinct ? [{ entityId: BOOKING_ID }] : []),
        findFirst: async () => (opts.lastAction ? { action: opts.lastAction } : null),
        create: async ({ data }: any) => { audits.push(data); }
      },
      $transaction: async (fn: any) => { const { $transaction: _omit, ...tx } = db; return fn(tx); }
    };
    return { db, booking, audits };
  }

  it.each(['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'ADMIN_WORKER_REASSIGNED'])(
    'timeout never takes a job away after %s',
    async (lastAction) => {
      for (const workers of [[], [worker]]) {
        const { db, booking } = createDispatchDb({ status: 'ASSIGNED', workerId: 'profile-1', workers, lastAction });
        await runAssignmentTimeoutJob(db);
        expect(booking).toMatchObject({ status: 'ASSIGNED', workerId: 'profile-1' });
      }
    }
  );

  it('timeout moves an unaccepted offer to the next worker and saves that worker', async () => {
    const { db, booking, audits } = createDispatchDb({
      status: 'ASSIGNED', workerId: 'profile-1', workers: [worker], lastAction: 'WORKER_REASSIGNED'
    });
    const result = await runAssignmentTimeoutJob(db);
    expect(result.reassigned).toBe(1);
    expect(booking).toMatchObject({ status: 'ASSIGNED', workerId: 'profile-2' });
    expect(audits).toContainEqual(expect.objectContaining({ action: 'WORKER_REASSIGNED', entityId: BOOKING_ID }));
  });

  it('releases an unaccepted offer to the queue, without a stale worker, when nobody else is free', async () => {
    const { db, booking } = createDispatchDb({ status: 'ASSIGNED', workerId: 'profile-1', workers: [], lastAction: 'WORKER_REASSIGNED' });
    await reassignBookingToNextCandidate(db, BOOKING_ID, 'ASSIGNMENT_TIMEOUT');
    expect(booking).toMatchObject({ status: 'ASSIGNING_WORKER', workerId: null });
  });

  it('keeps the job when the worker accepts while the timeout job is running', async () => {
    const { db, booking } = createDispatchDb({
      status: 'ASSIGNED', workerId: 'profile-1', workers: [worker], lastAction: 'WORKER_ACCEPTED_JOB'
    });
    const result = await reassignBookingToNextCandidate(db, BOOKING_ID, 'ASSIGNMENT_TIMEOUT');
    expect(result.matched).toBe(false);
    expect(booking).toMatchObject({ status: 'ASSIGNED', workerId: 'profile-1' });
  });

  it('assigns a queued booking to a real worker', async () => {
    const { db, booking } = createDispatchDb({ status: 'ASSIGNING_WORKER', workerId: null, workers: [worker] });
    const result = await reassignBookingToNextCandidate(db, BOOKING_ID);
    expect(result.matched).toBe(true);
    expect(booking).toMatchObject({ status: 'ASSIGNED', workerId: 'profile-2' });
  });
});

describe('C3/C4: payments', () => {
  let app: FastifyInstance | null = null;
  beforeEach(() => { vi.spyOn(console, 'error').mockImplementation(() => {}); });
  afterEach(async () => { await app?.close(); app = null; vi.restoreAllMocks(); });

  async function webhook(event: string, eventId: string) {
    const body = JSON.stringify({
      event,
      payload: { payment: { entity: { id: 'pay_1', order_id: 'order_1', amount: 50000 } } }
    });
    return app!.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'content-type': 'application/json',
        'x-razorpay-event-id': eventId,
        'x-razorpay-signature': crypto
          .createHmac('sha256', getEnv().RAZORPAY_WEBHOOK_SECRET).update(body).digest('hex')
      },
      payload: body
    });
  }

  it('confirms the booking when money arrives after it expired or failed', async () => {
    const store = createPaymentDb(BookingStatus.PAYMENT_FAILED, 'FAILED');
    app = buildApp(store.db);
    expect((await webhook('payment.captured', 'evt_late')).statusCode).toBe(200);
    expect(store.get().booking.status).toBe('CONFIRMED');
    expect(store.get().payment.status).toBe('CAPTURED');
  });

  it('confirms on client verify after expiry', async () => {
    const store = createPaymentDb(BookingStatus.PAYMENT_FAILED);
    app = buildApp(store.db);
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${signJwt({ userId: CUSTOMER_USER_ID, role: 'CUSTOMER' }, getEnv().JWT_SECRET)}` },
      payload: {
        razorpayOrderId: 'order_1',
        razorpayPaymentId: 'pay_1',
        razorpaySignature: crypto.createHmac('sha256', getEnv().RAZORPAY_KEY_SECRET).update('order_1|pay_1').digest('hex')
      }
    });
    expect(res.statusCode).toBe(200);
    expect(store.get().booking.status).toBe('CONFIRMED');
  });

  it('processes the gateway retry after a failed delivery, and credits only once', async () => {
    const store = createPaymentDb(BookingStatus.PENDING_PAYMENT);
    app = buildApp(store.db);
    store.failNextLedgerWrite();

    expect((await webhook('payment.captured', 'evt_retry')).statusCode).toBe(500);
    expect(store.get().payment.status).toBe('CREATED');

    expect((await webhook('payment.captured', 'evt_retry')).statusCode).toBe(200);
    expect(store.get().booking.status).toBe('CONFIRMED');

    const replay = await webhook('payment.captured', 'evt_retry');
    expect(replay.json().data.replayed).toBe(true);
    await webhook('order.paid', 'evt_other');
    expect(store.get().ledger).toHaveLength(1);
  });

  it('a late failure event never undoes a capture', async () => {
    const store = createPaymentDb(BookingStatus.CONFIRMED, 'CAPTURED');
    app = buildApp(store.db);
    expect((await webhook('payment.failed', 'evt_fail')).statusCode).toBe(200);
    expect(store.get().payment.status).toBe('CAPTURED');
    expect(store.get().booking.status).toBe('CONFIRMED');
  });

  it('flags a capture on a cancelled booking for refund instead of reviving it', async () => {
    const store = createPaymentDb(BookingStatus.CANCELLED);
    app = buildApp(store.db);
    expect((await webhook('payment.captured', 'evt_cancelled')).statusCode).toBe(200);
    expect(store.get().booking.status).toBe('CANCELLED');
    expect(store.get().audits).toContainEqual(expect.objectContaining({ action: 'PAYMENT_CAPTURED_AFTER_CANCELLATION' }));
  });

  it('refunds a capture that lands while the customer is cancelling', async () => {
    const store = createPaymentDb(BookingStatus.CONFIRMED, 'CAPTURED');
    store.get().payment.gatewayPaymentId = 'pay_1';
    const readPayment = store.db.payment.findFirst;
    let reads = 0;
    // First read (before the lock) misses the capture; the read under the lock sees it
    store.db.payment.findFirst = async () => (reads++ === 0 ? null : readPayment());
    const refunds: any[] = [];
    store.db.paymentRefund = {
      findMany: async () => [],
      create: async ({ data }: any) => { const r = { id: 'refund-1', ...data }; refunds.push(r); return r; },
      update: async ({ data }: any) => Object.assign(refunds[0], data)
    };
    store.db.couponRedemption = { findFirst: async () => null };
    app = buildApp(store.db);
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${BOOKING_ID}/cancel`,
      headers: { authorization: `Bearer ${signJwt({ userId: CUSTOMER_USER_ID, role: 'CUSTOMER' }, getEnv().JWT_SECRET)}` },
      payload: { reason: 'changed my mind' }
    });
    expect(res.statusCode).toBe(200);
    expect(store.get().booking.status).toBe('CANCELLED');
    expect(refunds).toEqual([expect.objectContaining({ amountPaise: 50000n, status: 'PROCESSED' })]);
  });

  it('flags a second capture on an already-paid booking for refund', async () => {
    const store = createPaymentDb(BookingStatus.CONFIRMED);
    store.db.payment.findMany = async () => [
      { id: 'other-payment', status: 'CAPTURED', amountPaise: 50000n },
      { ...store.get().payment }
    ];
    app = buildApp(store.db);
    expect((await webhook('payment.captured', 'evt_second')).statusCode).toBe(200);
    expect(store.get().audits).toContainEqual(expect.objectContaining({ action: 'DUPLICATE_PAYMENT_CAPTURED' }));
  });

  it('does not move a job already in progress when it is paid online', async () => {
    const store = createPaymentDb(BookingStatus.WORK_IN_PROGRESS);
    app = buildApp(store.db);
    expect((await webhook('payment.captured', 'evt_wip')).statusCode).toBe(200);
    expect(store.get().payment.status).toBe('CAPTURED');
    expect(store.get().booking.status).toBe('WORK_IN_PROGRESS');
  });

  it.each(['CUSTOMER', 'WORKER'])('%s cannot issue refunds', async (role) => {
    const store = createPaymentDb(BookingStatus.COMPLETED, 'CAPTURED');
    app = buildApp(store.db);
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${signJwt({ userId: CUSTOMER_USER_ID, role }, getEnv().JWT_SECRET)}` },
      payload: { bookingId: BOOKING_ID }
    });
    expect(res.statusCode).toBe(403);
    expect(store.get().payment.status).toBe('CAPTURED');
  });
});
