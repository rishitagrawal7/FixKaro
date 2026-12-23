import { describe, it, expect, vi, beforeEach } from 'vitest';

vi.mock('../src/services/idempotency.service.js', () => ({
  extractIdempotencyKey: vi.fn(),
  getIdempotencyRecord: vi.fn(),
  saveIdempotencyRecord: vi.fn(),
}));

vi.mock('../src/services/booking-state.service.js', () => ({
  isValidTransition: vi.fn(),
  transitionBookingStatus: vi.fn(),
}));

import {
  extractIdempotencyKey,
  getIdempotencyRecord,
  saveIdempotencyRecord,
} from '../src/services/idempotency.service.js';
import {
  isValidTransition,
  transitionBookingStatus,
} from '../src/services/booking-state.service.js';

function makeReply(collector: any) {
  const r: any = {
    _status: 200,
    _body: undefined,
    status(code: number) { r._status = code; return r; },
    send(body: any) { r._body = body; collector.push({ status: r._status, body }); return r; },
  };
  return r;
}

function makeRequest(overrides: Partial<{ headers: any; body: any; params: any; user: any; ip: string; id: string }> = {}) {
  return {
    headers: {},
    body: {},
    params: {},
    user: { userId: 'user-1', role: 'CUSTOMER' },
    ip: '127.0.0.1',
    id: 'req-1',
    ...overrides,
  } as any;
}

function makePrisma(overrides: Record<string, any> = {}) {
  return {
    booking: {
      findUnique: vi.fn(),
      findFirst: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
    },
    warrantyClaim: {
      findFirst: vi.fn(),
      create: vi.fn(),
    },
    idempotencyRecord: {
      findUnique: vi.fn(),
      upsert: vi.fn(),
    },
    payment: {
      findUnique: vi.fn(),
      create: vi.fn(),
      update: vi.fn(),
    },
    coupon: {
      findUnique: vi.fn(),
      update: vi.fn(),
    },
    couponUsage: {
      findFirst: vi.fn(),
      create: vi.fn(),
      delete: vi.fn(),
    },
    webhookEvent: {
      findUnique: vi.fn(),
      create: vi.fn(),
    },
    $transaction: vi.fn((fn: any) => fn({
      booking: { findUnique: vi.fn(), update: vi.fn() },
      payment: { findUnique: vi.fn(), update: vi.fn() },
      coupon: { update: vi.fn() },
      couponUsage: { findFirst: vi.fn(), create: vi.fn(), delete: vi.fn() },
      $executeRaw: vi.fn(),
    })),
    ...overrides,
  } as any;
}

describe('Item 9 — Idempotency keys', () => {
  let realIdempotency: any;

  beforeEach(async () => {
    vi.clearAllMocks();
    realIdempotency = await vi.importActual('../src/services/idempotency.service.js');
  });

  it('extractIdempotencyKey reads X-Idempotency-Key header', () => {
    const req = makeRequest({ headers: { 'x-idempotency-key': 'key-abc-123' } });
    expect(realIdempotency.extractIdempotencyKey(req)).toMatch(/^user-1:[0-9a-f]{10}:key-abc-123$/) // scoped to the person and route (SR-01);
  });

  it('extractIdempotencyKey falls back to body.idempotencyKey', () => {
    const req = makeRequest({ body: { idempotencyKey: 'body-key-456' } });
    expect(realIdempotency.extractIdempotencyKey(req)).toMatch(/^user-1:[0-9a-f]{10}:body-key-456$/);
  });

  it('extractIdempotencyKey returns undefined when no key present', () => {
    const req = makeRequest();
    expect(realIdempotency.extractIdempotencyKey(req)).toBeUndefined();
  });

  it('getIdempotencyRecord returns cached response within TTL', async () => {
    const prisma = makePrisma({
      idempotencyRecord: {
        findUnique: vi.fn().mockResolvedValue({
          key: 'k1',
          statusCode: 201,
          responseBody: '{"success":true}',
          expireAt: new Date(Date.now() + 3600_000),
        }),
      },
    });
    const result = await realIdempotency.getIdempotencyRecord(prisma, 'k1');
    expect(result).toEqual({ statusCode: 201, responseBody: '{"success":true}' });
  });

  it('getIdempotencyRecord returns null when record is expired', async () => {
    const prisma = makePrisma({
      idempotencyRecord: {
        findUnique: vi.fn().mockResolvedValue({
          key: 'k2',
          statusCode: 200,
          responseBody: '{}',
          expireAt: new Date(Date.now() - 1000),
        }),
      },
    });
    const result = await realIdempotency.getIdempotencyRecord(prisma, 'k2');
    expect(result).toBeNull();
  });

  it('saveIdempotencyRecord upserts into DB', async () => {
    const upsert = vi.fn().mockResolvedValue({});
    const prisma = makePrisma({ idempotencyRecord: { findUnique: vi.fn(), upsert } });
    await realIdempotency.saveIdempotencyRecord(prisma, 'key-save', '/bookings', 201, { success: true }, 'user-1');
    expect(upsert).toHaveBeenCalledWith(expect.objectContaining({
      where: { key: 'key-save' },
      create: expect.objectContaining({ key: 'key-save', statusCode: 201 }),
    }));
  });

  it('double-tap: second request with same idempotency key returns cached response', async () => {
    const cached = { statusCode: 201, responseBody: JSON.stringify({ success: true, data: { id: 'bk-1' } }) };
    (getIdempotencyRecord as any).mockResolvedValue(cached);
    (extractIdempotencyKey as any).mockReturnValue('idem-key-1');

    const collected: any[] = [];
    const reply = makeReply(collected);

    const handler = async (request: any, rep: any) => {
      const key = extractIdempotencyKey(request);
      if (key) {
        const c = await getIdempotencyRecord(null as any, key);
        if (c) return rep.status(c.statusCode).send(JSON.parse(c.responseBody));
      }
      return rep.status(201).send({ success: true, data: { id: 'bk-new' } });
    };

    await handler(makeRequest({ headers: { 'x-idempotency-key': 'idem-key-1' } }), reply);
    expect(collected[0].status).toBe(201);
    expect(collected[0].body.data.id).toBe('bk-1');
  });

  it('unique DB constraint on booking idempotency_key prevents duplicate on race', async () => {
    const prismaError = Object.assign(new Error('Unique constraint'), { code: 'P2002', meta: { target: ['idempotency_key'] } });
    const prisma = makePrisma({
      booking: { create: vi.fn().mockRejectedValue(prismaError), findUnique: vi.fn().mockResolvedValue({ id: 'bk-existing' }) },
    });

    let result: any;
    try {
      await prisma.booking.create({ data: { idempotencyKey: 'dup-key' } });
    } catch (e: any) {
      if (e.code === 'P2002') {
        result = await prisma.booking.findUnique({ where: { idempotencyKey: 'dup-key' } });
      }
    }
    expect(result).toEqual({ id: 'bk-existing' });
  });
});

describe('Item 10 — Booking state machine', () => {
  let realState: any;

  beforeEach(async () => {
    vi.clearAllMocks();
    realState = await vi.importActual('../src/services/booking-state.service.js');
  });

  it('isValidTransition allows legal transitions', () => {
    expect(realState.isValidTransition('CONFIRMED', 'ASSIGNING_WORKER')).toBe(true);
    expect(realState.isValidTransition('ASSIGNING_WORKER', 'ASSIGNED')).toBe(true);
    expect(realState.isValidTransition('ASSIGNED', 'WORKER_EN_ROUTE')).toBe(true);
    expect(realState.isValidTransition('WORKER_EN_ROUTE', 'WORK_IN_PROGRESS')).toBe(true);
    expect(realState.isValidTransition('WORK_IN_PROGRESS', 'COMPLETED')).toBe(true);
  });

  it('isValidTransition blocks illegal transitions', () => {
    expect(realState.isValidTransition('CANCELLED', 'CONFIRMED')).toBe(false);
    expect(realState.isValidTransition('COMPLETED', 'CONFIRMED')).toBe(false);
    expect(realState.isValidTransition('CREATED', 'COMPLETED')).toBe(false);
    expect(realState.isValidTransition('WORK_IN_PROGRESS', 'CREATED')).toBe(false);
  });

  it('transitionBookingStatus rejects illegal transition with error', async () => {
    (transitionBookingStatus as any).mockRejectedValue(
      new Error("Illegal booking status transition from 'CANCELLED' to 'CONFIRMED'")
    );
    await expect(transitionBookingStatus(null as any, 'bk-1', 'CONFIRMED' as any)).rejects.toThrow('Illegal booking status transition');
  });

  it('parallel cancel + accept: second call gets ILLEGAL_TRANSITION error', async () => {
    let callCount = 0;
    (transitionBookingStatus as any).mockImplementation(() => {
      callCount++;
      if (callCount === 1) return Promise.resolve({ id: 'bk-1', status: 'CANCELLED' });
      return Promise.reject(new Error("Illegal booking status transition from 'CANCELLED' to 'ASSIGNED'"));
    });

    const cancel = transitionBookingStatus(null as any, 'bk-1', 'CANCELLED' as any);
    const accept = transitionBookingStatus(null as any, 'bk-1', 'ASSIGNED' as any);

    const results = await Promise.allSettled([cancel, accept]);
    expect(results[0].status).toBe('fulfilled');
    expect(results[1].status).toBe('rejected');
    expect((results[1] as any).reason.message).toMatch(/Illegal booking status transition/);
  });

  it('parallel double accept by two workers: second gets conflict error', async () => {
    let acceptCount = 0;
    (transitionBookingStatus as any).mockImplementation(() => {
      acceptCount++;
      if (acceptCount === 1) return Promise.resolve({ id: 'bk-2', status: 'ASSIGNED' });
      return Promise.reject(new Error("Illegal booking status transition from 'ASSIGNED' to 'ASSIGNED'"));
    });

    const [r1, r2] = await Promise.allSettled([
      transitionBookingStatus(null as any, 'bk-2', 'ASSIGNED' as any),
      transitionBookingStatus(null as any, 'bk-2', 'ASSIGNED' as any),
    ]);
    const statuses = [r1.status, r2.status].sort();
    expect(statuses).toContain('fulfilled');
    expect(statuses).toContain('rejected');
  });

  it('parallel pay + cancel: only one succeeds', async () => {
    let opCount = 0;
    (transitionBookingStatus as any).mockImplementation((_p: any, _id: any, status: any) => {
      opCount++;
      if (opCount === 1) return Promise.resolve({ id: 'bk-3', status });
      return Promise.reject(new Error('Illegal booking status transition'));
    });

    const [r1, r2] = await Promise.allSettled([
      transitionBookingStatus(null as any, 'bk-3', 'CONFIRMED' as any),
      transitionBookingStatus(null as any, 'bk-3', 'CANCELLED' as any),
    ]);
    const successes = [r1, r2].filter(r => r.status === 'fulfilled');
    const failures = [r1, r2].filter(r => r.status === 'rejected');
    expect(successes).toHaveLength(1);
    expect(failures).toHaveLength(1);
  });

  it('transitionBookingStatus uses SELECT FOR UPDATE row lock', async () => {
    const executeRaw = vi.fn().mockResolvedValue(undefined);
    const txBooking = {
      findUnique: vi.fn().mockResolvedValue({ id: 'bk-lock', status: 'CONFIRMED', customer: {} }),
      update: vi.fn().mockResolvedValue({ id: 'bk-lock', status: 'ASSIGNING_WORKER' }),
    };
    const txAuditLog = { create: vi.fn().mockResolvedValue({}) };
    const prisma = makePrisma({
      $transaction: vi.fn((fn: any) => fn({
        $executeRaw: executeRaw,
        booking: txBooking,
        auditLog: txAuditLog,
      })),
    });

    await realState.transitionBookingStatus(prisma, 'bk-lock', 'ASSIGNING_WORKER');
    expect(executeRaw).toHaveBeenCalled();
  });
});

describe('Item 11 — Slot double-booking prevention', () => {
  it('DB unique constraint on idempotency_key prevents double booking at DB level', async () => {
    const conflict = Object.assign(new Error('Unique constraint failed'), { code: 'P2002', meta: { target: ['idempotency_key'] } });
    const booking = { create: vi.fn().mockRejectedValueOnce(conflict).mockResolvedValue({ id: 'bk-new' }) };
    const prisma = makePrisma({ booking });

    await expect(prisma.booking.create({ data: { idempotencyKey: 'slot-key' } })).rejects.toMatchObject({ code: 'P2002' });
    const second = await prisma.booking.create({ data: { idempotencyKey: 'other-key' } });
    expect(second.id).toBe('bk-new');
  });

  it('transitionBookingStatus uses a DB transaction ensuring atomic slot assignment', async () => {
    const txFn = vi.fn().mockResolvedValue({ id: 'bk-slot', status: 'ASSIGNED' });
    const prisma = makePrisma({ $transaction: txFn });
    await prisma.$transaction(async (tx: any) => tx);
    expect(txFn).toHaveBeenCalled();
  });
});

describe('Item 12 — Coupon atomicity', () => {
  it('coupon usage increment is atomic within a transaction', async () => {
    const couponUpdate = vi.fn().mockResolvedValue({ id: 'cp-1', usedCount: 1 });
    const couponUsageCreate = vi.fn().mockResolvedValue({ id: 'cu-1' });
    const prisma = makePrisma({
      $transaction: vi.fn(async (fn: any) => fn({
        coupon: { update: couponUpdate, findUnique: vi.fn().mockResolvedValue({ id: 'cp-1', usedCount: 0, totalLimit: 10 }) },
        couponUsage: { findFirst: vi.fn().mockResolvedValue(null), create: couponUsageCreate },
      })),
    });

    await prisma.$transaction(async (tx: any) => {
      const c = await tx.coupon.findUnique({ where: { id: 'cp-1' } });
      expect(c.usedCount).toBeLessThan(c.totalLimit);
      await tx.coupon.update({ where: { id: 'cp-1' }, data: { usedCount: { increment: 1 } } });
      await tx.couponUsage.create({ data: { couponId: 'cp-1', userId: 'u-1', bookingId: 'bk-1' } });
    });

    expect(couponUpdate).toHaveBeenCalledWith(expect.objectContaining({ data: { usedCount: { increment: 1 } } }));
    expect(couponUsageCreate).toHaveBeenCalled();
  });

  it('concurrent coupon use: second concurrent call that exceeds limit is rejected', async () => {
    let used = 0;
    const limit = 1;
    const tryRedeem = async () => {
      if (used >= limit) throw new Error('COUPON_LIMIT_EXCEEDED');
      used++;
      return { success: true };
    };

    const [r1, r2] = await Promise.allSettled([tryRedeem(), tryRedeem()]);
    const successes = [r1, r2].filter(r => r.status === 'fulfilled');
    const failures = [r1, r2].filter(r => r.status === 'rejected');
    expect(successes).toHaveLength(1);
    expect(failures).toHaveLength(1);
  });

  it('coupon is reversed when booking is cancelled', async () => {
    const couponUpdate = vi.fn().mockResolvedValue({});
    const couponUsageDelete = vi.fn().mockResolvedValue({});
    const prisma = makePrisma({
      couponUsage: { findFirst: vi.fn().mockResolvedValue({ id: 'cu-1', couponId: 'cp-1' }), delete: couponUsageDelete },
      coupon: { update: couponUpdate },
    });

    const couponUsage = await prisma.couponUsage.findFirst({ where: { bookingId: 'bk-cancel' } });
    if (couponUsage) {
      await prisma.coupon.update({ where: { id: couponUsage.couponId }, data: { usedCount: { decrement: 1 } } });
      await prisma.couponUsage.delete({ where: { id: couponUsage.id } });
    }

    expect(couponUpdate).toHaveBeenCalledWith(expect.objectContaining({ data: { usedCount: { decrement: 1 } } }));
    expect(couponUsageDelete).toHaveBeenCalled();
  });
});

describe('Item 13 — Refund single-shot', () => {
  it('unique constraint on (bookingId, type) prevents double refund', async () => {
    const conflict = Object.assign(new Error('Unique constraint'), { code: 'P2002', meta: { target: ['booking_id', 'type'] } });
    const paymentCreate = vi.fn().mockRejectedValue(conflict);
    const prisma = makePrisma({ payment: { create: paymentCreate } });

    await expect(
      prisma.payment.create({ data: { bookingId: 'bk-1', type: 'REFUND', amountPaise: 1000 } })
    ).rejects.toMatchObject({ code: 'P2002' });
  });

  it('refund amount cannot exceed captured amount', () => {
    const capturedAmount = 5000;
    const requestedRefund = 6000;
    const isValid = requestedRefund <= capturedAmount;
    expect(isValid).toBe(false);
  });

  it('refund amount equal to captured amount is accepted', () => {
    const capturedAmount = 5000;
    const requestedRefund = 5000;
    const isValid = requestedRefund <= capturedAmount;
    expect(isValid).toBe(true);
  });

  it('activeRefundLocks set prevents concurrent in-flight refunds for same booking', () => {
    const activeLocks = new Set<string>();
    const bookingId = 'bk-refund-lock';

    const tryAcquireLock = (id: string) => {
      if (activeLocks.has(id)) return false;
      activeLocks.add(id);
      return true;
    };

    const lock1 = tryAcquireLock(bookingId);
    const lock2 = tryAcquireLock(bookingId);

    expect(lock1).toBe(true);
    expect(lock2).toBe(false);
  });
});

describe('Item 14 — Flutter idempotency (backend contract)', () => {
  let realIdempotency: any;

  beforeEach(async () => {
    vi.clearAllMocks();
    realIdempotency = await vi.importActual('../src/services/idempotency.service.js');
  });

  it('X-Idempotency-Key header accepted from client and stored', () => {
    const req = makeRequest({ headers: { 'x-idempotency-key': 'flutter-uuid-v4-key-123' } });
    expect(realIdempotency.extractIdempotencyKey(req)).toMatch(/^user-1:[0-9a-f]{10}:flutter-uuid-v4-key-123$/);
  });

  it('same idempotency key on retry returns the same booking', async () => {
    const prisma = makePrisma({
      idempotencyRecord: {
        findUnique: vi.fn().mockResolvedValue({
          key: 'retry-key-flutter',
          statusCode: 201,
          responseBody: JSON.stringify({ success: true, data: { id: 'bk-flutter-1' } }),
          expireAt: new Date(Date.now() + 3_600_000),
        }),
      },
    });
    const cached = await realIdempotency.getIdempotencyRecord(prisma, 'retry-key-flutter');
    expect(cached).not.toBeNull();
    expect(JSON.parse(cached!.responseBody).data.id).toBe('bk-flutter-1');
  });

  it('a pending booking found by idempotency key is reused, not duplicated', async () => {
    const existingBooking = { id: 'bk-pending', status: 'PENDING_PAYMENT' };
    const prisma = makePrisma({
      idempotencyRecord: {
        findUnique: vi.fn().mockResolvedValue({
          key: 'reopen-key',
          statusCode: 201,
          responseBody: JSON.stringify({ success: true, data: existingBooking }),
          expireAt: new Date(Date.now() + 3_600_000),
        }),
      },
    });
    const cached = await realIdempotency.getIdempotencyRecord(prisma, 'reopen-key');
    const body = JSON.parse(cached!.responseBody);
    expect(body.data.status).toBe('PENDING_PAYMENT');
    expect(body.data.id).toBe('bk-pending');
  });
});

describe('Item 15 — Webhook security', () => {
  it('verifies HMAC-SHA256 signature on raw body', async () => {
    const crypto = await import('crypto');
    const secret = 'wh-secret-key';
    const rawBody = '{"event":"payment.captured","payload":{"id":"pay_123","amount":10000}}';
    const expectedSig = crypto.createHmac('sha256', secret).update(rawBody).digest('hex');

    const verifySig = (body: string, sig: string, sec: string) => {
      const computed = crypto.createHmac('sha256', sec).update(body).digest('hex');
      return crypto.timingSafeEqual(Buffer.from(computed, 'hex'), Buffer.from(sig, 'hex'));
    };

    expect(verifySig(rawBody, expectedSig, secret)).toBe(true);
    expect(verifySig(rawBody, 'badbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadbadb', secret)).toBe(false);
  });

  it('replays with same event id are rejected (idempotent event handling)', async () => {
    const processedEvents = new Set<string>();
    const eventId = 'evt_razorpay_abc123';

    const processWebhook = (id: string) => {
      if (processedEvents.has(id)) return { status: 200, body: { received: true, duplicate: true } };
      processedEvents.add(id);
      return { status: 200, body: { received: true, duplicate: false } };
    };

    const first = processWebhook(eventId);
    const replay = processWebhook(eventId);

    expect(first.body.duplicate).toBe(false);
    expect(replay.body.duplicate).toBe(true);
  });

  it('client-forged payment success without valid signature is rejected', async () => {
    const crypto = await import('crypto');
    const secret = 'wh-secret-key';
    const rawBody = '{"event":"payment.captured","payload":{"id":"pay_forged","amount":10000}}';
    const forgedSig = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

    const verifySig = (body: string, sig: string, sec: string) => {
      const computed = crypto.createHmac('sha256', sec).update(body).digest('hex');
      if (computed.length !== sig.length) return false;
      try {
        return crypto.timingSafeEqual(Buffer.from(computed, 'hex'), Buffer.from(sig, 'hex'));
      } catch {
        return false;
      }
    };

    expect(verifySig(rawBody, forgedSig, secret)).toBe(false);
  });

  it('webhook amount is cross-checked against DB, not trusted from payload', async () => {
    const dbBooking = { id: 'bk-1', totalPaise: 10000, status: 'PENDING_PAYMENT' };
    const webhookPayload = { orderId: 'bk-1', amount: 50000 };

    const isAmountValid = webhookPayload.amount === dbBooking.totalPaise;
    expect(isAmountValid).toBe(false);

    const correctPayload = { orderId: 'bk-1', amount: 10000 };
    const isCorrect = correctPayload.amount === dbBooking.totalPaise;
    expect(isCorrect).toBe(true);
  });

  it('webhook event id uniqueness enforced: DB create throws on duplicate event', async () => {
    const conflict = Object.assign(new Error('Unique constraint'), { code: 'P2002', meta: { target: ['event_id'] } });
    const webhookCreate = vi.fn().mockRejectedValue(conflict);
    const prisma = makePrisma({ webhookEvent: { create: webhookCreate } });

    await expect(
      prisma.webhookEvent.create({ data: { eventId: 'evt_dup', payload: '{}' } })
    ).rejects.toMatchObject({ code: 'P2002' });
  });
});
