import crypto from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { youpiUsedTodayPaise } from '../src/services/youpi.service.js';

/** Attacks on the YouPI pilot's money paths, on the real schema: concurrency, forgery and bad input. */
const FLAG = 'payment_youpi_enabled';
const SECRET = 'youpi_attack_webhook_secret_0123456789';
const PILOT = {
  YOUPI_PILOT_ACK: true, YOUPI_BASE_URL: 'https://youpi.example', YOUPI_MERCHANT_ID: 'm', YOUPI_MERCHANT_KEY: 'k',
  YOUPI_WEBHOOK_SECRET: SECRET, YOUPI_MERCHANT_VPA: 'fixkaro@okbank', YOUPI_MAX_PAISE: 100000, YOUPI_DAILY_CAP_PAISE: 2_000_000_000, YOUPI_HEARTBEAT_MINUTES: 10
};

describe('YouPI attacks', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const phone = (n: string) => `+9157${tag}${n}`;
  const pincode = `2${tag.slice(-5)}`;
  const users: string[] = [];
  let app: FastifyInstance;
  let customer = ''; let finance = ''; let admin = ''; let workerToken = '';
  let customerId = ''; let addressId = ''; let serviceId = ''; let categoryId = ''; let workerProfileId = '';

  // A different source address each time, so the per-client rate limit is not what is being tested
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST', url: string, token?: string, payload?: object) =>
    app.inject({ method, url, headers: { 'x-forwarded-for': ip(), ...(token ? { authorization: `Bearer ${token}` } : {}) }, ...(payload ? { payload } : {}) });
  const flag = (enabled: boolean) => prisma.featureFlag.upsert({
    where: { key: FLAG }, update: { enabled }, create: { key: FLAG, enabled, label: 'YouPI UPI (pilot)', category: 'PAYMENT' }
  });
  const sign = (payload: string, ts: number | string, secret = SECRET) => `sha256=${crypto.createHmac('sha256', secret).update(`${ts}.${payload}`).digest('hex')}`;
  const send = (url: string, payload: string, headers: Record<string, string>) =>
    app.inject({ method: 'POST', url, payload, headers: { 'content-type': 'application/json', ...headers } });
  const signed = (url: string, body: object) => {
    const payload = JSON.stringify(body);
    const ts = String(Date.now());
    return send(url, payload, { 'x-gateway-timestamp': ts, 'x-gateway-signature-v2': sign(payload, ts) });
  };
  const HOOK = '/api/v1/payments/youpi/webhook';
  const newUtr = () => String(crypto.randomInt(100_000_000_000, 999_999_999_999));
  type Order = { bookingId: string; paymentId: string; amountPaise: number };
  const webhook = (p: Order, utr = newUtr(), deliveryId = crypto.randomUUID()) =>
    signed(HOOK, { deliveryId, event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr });
  let slot = 0;
  const book = async () => {
    const start = new Date(Date.now() + 2 * 86400000 + (slot += 1) * 60000);
    const res = await call('POST', '/api/v1/bookings', customer, { items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'UPI', scheduledStartTime: start.toISOString() });
    expect(res.statusCode, res.body).toBe(201);
    return res.json().data.id as string;
  };
  const order = (bookingId: string) => call('POST', '/api/v1/payments/youpi/create-order', customer, { bookingId });
  const openPayment = async (): Promise<Order> => {
    const bookingId = await book();
    const res = await order(bookingId);
    expect(res.statusCode, res.body).toBe(201);
    return { bookingId, ...res.json().data };
  };
  const paidPayment = async () => {
    const p = await openPayment();
    expect((await webhook(p)).json().data.outcome).toBe('CAPTURED');
    return p;
  };
  const captured = (bookingId: string) => prisma.payment.count({ where: { bookingId, status: 'CAPTURED' } });
  const owed = (bookingId: string) => prisma.cashRefund.findMany({ where: { bookingId } });
  const statement = (csv: string) => call('POST', '/api/v1/admin/money-hub/youpi/statement', finance, { csv });
  const times = <T>(n: number, run: (i: number) => Promise<T>) => Promise.all(Array.from({ length: n }, (_, i) => run(i)));
  const codes = (responses: { statusCode: number }[]) => responses.reduce<Record<number, number>>((all, r) => ({ ...all, [r.statusCode]: (all[r.statusCode] ?? 0) + 1 }), {});

  beforeAll(async () => {
    vi.stubGlobal('fetch', vi.fn(async (_url: string, init: RequestInit) => {
      const body = JSON.parse(String(init.body));
      return new Response(JSON.stringify({ paymentId: crypto.randomUUID(), amountPaise: Math.round(Number(body.amount) * 100), status: 'ACTIVE' }), { status: 201 });
    }));
    app = buildApp(prisma);
    await app.ready();
    const token = (userId: string, role: string) => signJwt({ userId, role: role as any }, getEnv().JWT_SECRET, 3600);
    const user = async (n: string, role: 'ADMIN' | 'CUSTOMER' | 'WORKER') => {
      const u = await prisma.user.create({ data: { phone: phone(n), role } });
      users.push(u.id);
      return u.id;
    };
    const customerUser = await user('01', 'CUSTOMER');
    customer = token(customerUser, 'CUSTOMER');
    finance = token(await user('90', 'ADMIN'), 'FINANCE');
    admin = signJwt({ userId: await user('92', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    const workerUser = await user('05', 'WORKER');
    workerToken = token(workerUser, 'WORKER');
    workerProfileId = (await prisma.workerProfile.create({ data: { userId: workerUser, fullName: 'Attack Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } })).id;
    customerId = (await prisma.customerProfile.create({ data: { userId: customerUser, fullName: 'Attack Customer', referralCode: `AT${tag}` } })).id;
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Attack ${tag}`, slug: `attack-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `Attack service ${tag}`, basePricePaise: 29900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Test area' } });
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode } })).id;
  }, 60000);

  beforeEach(async () => {
    resetEnvForTesting();
    setEnvForTesting(PILOT);
    await flag(true);
    await signed('/api/v1/payments/youpi/heartbeat', { type: 'HEARTBEAT' });
  });

  afterAll(async () => {
    vi.unstubAllGlobals();
    resetEnvForTesting();
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    await prisma.youpiStatementLine.deleteMany({ where: { uploadedById: { in: users } } });
    await prisma.youpiObserverState.deleteMany({});
    await prisma.featureFlag.deleteMany({ where: { key: FLAG } });
    for (const table of ['cashRefund', 'cashCollection', 'financialLedger', 'paymentRefund', 'payment', 'bookingItem'] as const) {
      await (prisma as any)[table].deleteMany({ where: { bookingId: { in: bookings } } });
    }
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('20 orders at once cannot pass the daily cap, and no two ask for the same amount', async () => {
    const bookings: string[] = [];
    for (let i = 0; i < 20; i++) bookings.push(await book());
    // Room for 5 bills of about Rs 353
    setEnvForTesting({ YOUPI_DAILY_CAP_PAISE: Number(await youpiUsedTodayPaise(prisma)) + 5 * 35400 });
    const results = await times(20, (i) => order(bookings[i]));
    expect(codes(results)).toEqual({ 201: 5, 409: 15 });
    const amounts = results.filter((r) => r.statusCode === 201).map((r) => r.json().data.amountPaise);
    expect(new Set(amounts).size).toBe(5);
    expect(await youpiUsedTodayPaise(prisma)).toBeLessThanOrEqual(BigInt(getEnv().YOUPI_DAILY_CAP_PAISE));
  }, 90000);

  it('20 taps at once make one payment', async () => {
    const bookingId = await book();
    const results = await times(20, () => order(bookingId));
    expect(new Set(results.map((r) => r.json().data?.paymentId)).size, JSON.stringify(codes(results))).toBe(1);
    expect(await prisma.payment.count({ where: { bookingId, status: 'CREATED' } })).toBe(1);
  }, 60000);

  it('20 webhooks at once, and one UTR raced across two bookings, credit money once', async () => {
    const p = await openPayment();
    const utr = newUtr();
    const results = await times(20, () => webhook(p, utr));
    expect(results.filter((r) => r.json().data?.outcome === 'CAPTURED'), JSON.stringify(codes(results))).toHaveLength(1);
    expect(await prisma.financialLedger.count({ where: { bookingId: p.bookingId, accountType: 'CUSTOMER_PAYMENT' } })).toBe(1);

    const [a, b] = [await openPayment(), await openPayment()];
    const shared = `AXIS${newUtr()}`;
    await Promise.all([webhook(a, shared), webhook(b, ` ${shared.toLowerCase()} `)]);
    expect((await captured(a.bookingId)) + (await captured(b.bookingId))).toBe(1);
  }, 60000);

  const confirm = (p: Order, utr: string) =>
    call('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, finance, { utr, payerVpa: 'ab@ybl', amountPaise: p.amountPaise, acceptLate: true });
  const today = () => new Date(Date.now() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);

  it('cannot use one credit twice by writing its UTR with hyphens or spaces', async () => {
    const a = await openPayment();
    const utr = newUtr();
    expect((await webhook(a, utr)).json().data.outcome).toBe('CAPTURED');
    const b = await openPayment();
    for (const disguised of [`${utr.slice(0, 6)}-${utr.slice(6)}`, `${utr.slice(0, 4)} ${utr.slice(4)}`]) {
      expect((await confirm(b, disguised)).json().error?.code).toBe('REPLAYED_UTR');
    }
    expect(await captured(b.bookingId)).toBe(0);
  });

  // Holds a capture uncommitted while another request reads the row as unpaid and then tries to write
  // it. That is the exact interleaving, made to happen every time
  const duringCapture = async <T>(paymentId: string, other: () => Promise<T>) => {
    let pending!: Promise<T>;
    await prisma.$transaction(async (tx) => {
      await tx.payment.update({ where: { id: paymentId }, data: { status: 'CAPTURED', gatewayPaymentId: newUtr() } });
      pending = other();
      await new Promise((resolve) => setTimeout(resolve, 700));
    }, { timeout: 10000 });
    return pending;
  };
  const statusOfPayment = async (id: string) => (await prisma.payment.findUniqueOrThrow({ where: { id } })).status;

  it('never lets a late failure overwrite a payment being captured', async () => {
    const p = await openPayment();
    await duringCapture(p.paymentId, () => signed(HOOK, { deliveryId: crypto.randomUUID(), event: 'EXPIRED', orderId: p.paymentId }));
    expect(await statusOfPayment(p.paymentId)).toBe('CAPTURED');
  });

  it('never lets a new order retire a payment being captured', async () => {
    const p = await openPayment();
    // Extra work changes the bill, so the next order wants to retire this session
    await prisma.booking.update({ where: { id: p.bookingId }, data: { totalPaise: { increment: 5000n } } });
    const next = await duringCapture(p.paymentId, () => order(p.bookingId));
    expect(await statusOfPayment(p.paymentId)).toBe('CAPTURED');
    expect(next.statusCode, next.body).toBe(409);
  });

  it('keeps manual mark-paid and mark-failed tools away from UPI payments', async () => {
    const open = await openPayment();
    const paid = await paidPayment();
    const reason = { reason: 'Customer says it is paid' };
    expect((await call('POST', `/api/v1/admin/money-hub/payments/${open.paymentId}/mark-paid`, admin, reason)).json().error?.code).toBe('USE_UPI_CONFIRM');
    expect((await call('POST', `/api/v1/admin/money-hub/payments/${paid.paymentId}/mark-failed`, admin, reason)).json().error?.code).toBe('USE_UPI_CONFIRM');
    expect((await call('POST', `/api/v1/admin/money-hub/payments/${open.paymentId}/verify-gateway`, admin, {})).json().error?.code).toBe('USE_UPI_CONFIRM');
    expect((await call('POST', `/api/v1/admin/bookings-center/${open.bookingId}/mark-paid`, admin, reason)).json().error?.code).toBe('USE_UPI_CONFIRM');
    expect([await captured(open.bookingId), await captured(paid.bookingId)]).toEqual([0, 1]);
  });

  it('records a second credit on a paid session, and refunds it from the statement without eating the cancellation refund', async () => {
    const p = await paidPayment();
    const second = newUtr();
    expect((await webhook(p, second)).json().data.outcome).toBe('ALREADY_CAPTURED');
    expect(await prisma.auditLog.count({ where: { entityId: p.paymentId, action: 'YOUPI_DUPLICATE_PAYMENT' } })).toBe(1);
    const [y, m, d] = today().split('-');
    await statement(`Date,Credit,UTR\n${d}/${m}/${y},${(p.amountPaise / 100).toFixed(2)},${second}`);
    const refund = (utr: string) => call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking: p.bookingId, amountPaise: p.amountPaise, reason: 'Paid twice', statementUtr: utr });
    const both = await Promise.all([refund(second), refund(second)]);
    expect(both.map((r) => r.statusCode).sort()).toEqual([201, 400]);
    await call('POST', `/api/v1/bookings/${p.bookingId}/cancel`, customer, { reason: 'Plans changed' });
    expect((await owed(p.bookingId)).map((r) => Number(r.amountPaise))).toEqual([p.amountPaise, p.amountPaise]);
  });

  it('will not refund a credit from weeks away from the booking, and never both refunds and uses one', async () => {
    const p = await openPayment();
    const old = newUtr();
    await statement(`Date,Credit,UTR\n01/01/2026,300.00,${old}`);
    const refund = (utr: string, booking = p.bookingId) => call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking, amountPaise: 100, reason: 'Wrong amount', statementUtr: utr });
    expect((await refund(old)).json().error?.code).toBe('NO_UNMATCHED_CREDIT');
    for (let i = 0; i < 4; i++) {
      const [a, b] = [await openPayment(), await openPayment()];
      const utr = newUtr();
      const [y, m, d] = today().split('-');
      await statement(`Date,Credit,UTR\n${d}/${m}/${y},999.00,${utr}`);
      const [r, c] = await Promise.all([refund(utr, a.bookingId), confirm(b, utr)]);
      expect(Number(r.statusCode === 201) + (await captured(b.bookingId)), `${r.body} ${c.body}`).toBe(1);
    }
  }, 60000);

  it('refuses mark-paid when any payment on the booking is UPI, whichever row is picked', async () => {
    const p = await openPayment();
    const other = await prisma.payment.create({ data: { bookingId: p.bookingId, gatewayOrderId: `order_rzp_${crypto.randomUUID().slice(0, 18)}`, amountPaise: 35282n, status: 'FAILED' } });
    const reason = { reason: 'Customer says it is paid' };
    expect((await call('POST', `/api/v1/admin/money-hub/payments/${other.id}/mark-paid`, admin, reason)).json().error?.code).toBe('USE_UPI_CONFIRM');
    const override = await call('POST', `/api/v1/admin/bookings/${p.bookingId}/override`, admin, { action: 'MARK_PAID', reason: 'Customer says it is paid' });
    expect(override.json().error?.code, override.body).toBe('USE_UPI_CONFIRM');
    expect(await captured(p.bookingId)).toBe(0);
  });

  it('keeps UPI money on the refunds list when an override cancels or cheapens a paid booking', async () => {
    const cheaper = await paidPayment();
    const cut = await call('POST', `/api/v1/admin/bookings/${cheaper.bookingId}/override`, admin, { action: 'ADJUST_PRICE', reason: 'Part not needed', payload: { newTotalPaise: 30000 } });
    expect(cut.statusCode, cut.body).toBe(200);
    expect((await owed(cheaper.bookingId)).map((r) => Number(r.amountPaise))).toEqual([cheaper.amountPaise - 30000]);

    const cancelled = await paidPayment();
    const res = await call('POST', `/api/v1/admin/bookings/${cancelled.bookingId}/override`, admin, { action: 'CANCEL', reason: 'No professional' });
    expect(res.statusCode, res.body).toBe(200);
    expect((await owed(cancelled.bookingId)).map((r) => Number(r.amountPaise))).toEqual([cancelled.amountPaise]);
  });

  it('owes a price cut once, however many times the override is sent', async () => {
    const p = await paidPayment();
    const override = (action: string, payload?: object) =>
      call('POST', `/api/v1/admin/bookings/${p.bookingId}/override`, admin, { action, reason: 'Part not needed', ...(payload ? { payload } : {}) });
    const total = async () => (await owed(p.bookingId)).reduce((sum, r) => sum + Number(r.amountPaise), 0);
    await times(10, () => override('ADJUST_PRICE', { newTotalPaise: 30000 }));
    expect(await total()).toBe(p.amountPaise - 30000);
    await override('ADJUST_PRICE', { newTotalPaise: 20000 });
    expect(await total()).toBe(p.amountPaise - 20000);
    // Put back up: nothing more is owed, and the office is told the list is now too high
    await override('ADJUST_PRICE', { newTotalPaise: 30000 });
    expect(await total()).toBe(p.amountPaise - 20000);
    expect(await prisma.auditLog.count({ where: { entityId: p.bookingId, action: 'UPI_REFUND_NOW_TOO_HIGH' } })).toBe(1);
    await times(10, () => override('CANCEL'));
    expect(await total()).toBe(p.amountPaise);
  }, 60000);

  it('will not open UPI once the professional is waiting for cash', async () => {
    const bookingId = await book();
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED', workerId: workerProfileId } });
    await prisma.cashCollection.create({ data: { bookingId, workerId: workerProfileId, amountPaise: 35282, status: 'PENDING_CONFIRMATION' } });
    expect((await order(bookingId)).json().error?.code).toBe('CASH_DUE');
  });

  it('will not refund to one booking a credit another booking is waiting for', async () => {
    const [waiting, unrelated] = [await openPayment(), await openPayment()];
    const utr = newUtr();
    const [y, m, d] = today().split('-');
    await statement(`Date,Credit,UTR\n${d}/${m}/${y},${(waiting.amountPaise / 100).toFixed(2)},${utr}`);
    const res = await call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking: unrelated.bookingId, amountPaise: waiting.amountPaise, reason: 'Wrong booking', statementUtr: utr });
    expect(res.json().error?.code).toBe('NO_UNMATCHED_CREDIT');
    expect((await webhook(waiting, utr)).json().data.outcome).toBe('CAPTURED');
  });

  it('rejects forged, stale, future and cross-purpose signatures', async () => {
    const p = await openPayment();
    const body = JSON.stringify({ deliveryId: crypto.randomUUID(), event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr: newUtr() });
    const now = Date.now();
    const attempts: Record<string, string>[] = [
      {},
      { 'x-gateway-timestamp': String(now), 'x-gateway-signature-v2': sign(body, now, 'wrong-secret') },
      { 'x-gateway-timestamp': String(now), 'x-gateway-signature-v2': sign(body + ' ', now) },
      { 'x-gateway-timestamp': String(now - 6 * 60000), 'x-gateway-signature-v2': sign(body, now - 6 * 60000) },
      { 'x-gateway-timestamp': String(now + 6 * 60000), 'x-gateway-signature-v2': sign(body, now + 6 * 60000) },
      { 'x-gateway-timestamp': 'NaN', 'x-gateway-signature-v2': sign(body, 'NaN') },
      { 'x-gateway-timestamp': String(now), 'x-gateway-signature-v2': sign(body, now).slice(0, -2) }
    ];
    for (const headers of attempts) expect((await send(HOOK, body, headers)).statusCode).toBe(401);
    // A real heartbeat signature is no use on the webhook, nor a webhook one as a heartbeat
    const beat = JSON.stringify({ type: 'HEARTBEAT' });
    expect((await send(HOOK, beat, { 'x-gateway-timestamp': String(now), 'x-gateway-signature-v2': sign(beat, now) })).statusCode).toBe(400);
    expect((await send('/api/v1/payments/youpi/heartbeat', body, { 'x-gateway-timestamp': String(now), 'x-gateway-signature-v2': sign(body, now) })).statusCode).toBe(401);
    expect(await captured(p.bookingId)).toBe(0);
  });

  it('records a refund once and pays it once under 20 parallel requests', async () => {
    const p = await paidPayment();
    const record = await times(20, () => call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking: p.bookingId, amountPaise: p.amountPaise, reason: 'Job not done' }));
    expect(codes(record)).toEqual({ 201: 1, 400: 19 });
    const id = record.find((r) => r.statusCode === 201)!.json().data.id;
    const pay = await times(20, () => call('POST', `/api/v1/admin/money-hub/cash-refunds/${id}/paid`, admin, { paidBy: 'ADMIN', paidOn: '2026-01-15', proofNote: 'UPI 5566778899' }));
    expect(codes(pay)).toEqual({ 200: 1, 409: 19 });
  }, 60000);

  it('20 cancellations at once owe the money back once', async () => {
    const p = await paidPayment();
    await times(20, () => call('POST', `/api/v1/bookings/${p.bookingId}/cancel`, customer, { reason: 'Plans changed' }));
    expect((await owed(p.bookingId)).map((r) => Number(r.amountPaise))).toEqual([p.amountPaise]);
  }, 60000);

  it('switch-to-cash racing the webhook ends as one or the other, never both', async () => {
    for (let i = 0; i < 4; i++) {
      const p = await openPayment();
      const [cash, paid] = await Promise.all([
        call('POST', '/api/v1/payments/youpi/switch-to-cash', customer, { bookingId: p.bookingId }),
        webhook(p)
      ]);
      const upi = await captured(p.bookingId);
      if (cash.statusCode === 200) expect([upi, paid.json().data.outcome], cash.body).toEqual([0, 'LATE_PAYMENT_REVIEW']);
      else expect([upi, cash.json().error.code]).toEqual([1, 'ALREADY_PAID']);
      expect((await prisma.booking.findUniqueOrThrow({ where: { id: p.bookingId } })).status).toBe('CONFIRMED');
    }
  }, 60000);

  it('UPI paid after the job leaves no cash stuck against the professional', async () => {
    const p = await openPayment();
    await prisma.booking.update({ where: { id: p.bookingId }, data: { status: 'COMPLETED', workerId: workerProfileId } });
    await prisma.cashCollection.create({ data: { bookingId: p.bookingId, workerId: workerProfileId, amountPaise: p.amountPaise, status: 'PENDING_CONFIRMATION' } });
    expect((await webhook(p)).json().data.outcome).toBe('CAPTURED');
    expect((await prisma.cashCollection.findUniqueOrThrow({ where: { bookingId: p.bookingId } })).status).toBe('PAID_ONLINE');
    const confirm = await call('POST', '/api/v1/cash-collections/confirm', workerToken, { bookingId: p.bookingId, amountPaise: p.amountPaise });
    expect(confirm.statusCode).toBeGreaterThanOrEqual(400);
    expect(await owed(p.bookingId)).toEqual([]);
  });

  it('the kill switch and a silent observer stop 20 new orders at once; money already sent is still recorded', async () => {
    const p = await openPayment();
    const bookingId = await book();
    await prisma.youpiObserverState.updateMany({ data: { lastSeenAt: new Date(Date.now() - 11 * 60000) } });
    expect(codes(await times(20, () => order(bookingId)))).toEqual({ 404: 20 });
    await call('POST', '/api/v1/admin/money-hub/youpi/kill-switch', finance, {});
    expect((await webhook(p)).json().data.outcome).toBe('IGNORED_DISABLED');
    const confirm = await call('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, finance, { utr: newUtr(), payerVpa: 'ab@ybl', amountPaise: p.amountPaise });
    expect(confirm.json().data?.outcome, confirm.body).toBe('CAPTURED');
  });

  it('cannot be offered in production without every pilot condition', async () => {
    const missing: object[] = [
      { YOUPI_PILOT_ACK: false }, { YOUPI_MERCHANT_VPA: undefined }, { YOUPI_BASE_URL: 'http://youpi.example' },
      { YOUPI_WEBHOOK_SECRET: 'short' }, { YOUPI_MERCHANT_KEY: undefined }, { YOUPI_DAILY_CAP_PAISE: 100 }
    ];
    const bookingId = await book();
    for (const change of missing) {
      resetEnvForTesting();
      setEnvForTesting({ ...PILOT, NODE_ENV: 'production', ...change } as any);
      expect((await call('GET', '/api/v1/public/youpi-status')).json().data, JSON.stringify(change)).toEqual({ available: false });
      expect((await order(bookingId)).statusCode).toBeGreaterThanOrEqual(400);
    }
    await prisma.featureFlag.deleteMany({ where: { key: FLAG } });
    resetEnvForTesting();
    setEnvForTesting({ ...PILOT, NODE_ENV: 'production' });
    expect((await call('GET', '/api/v1/public/youpi-status')).json().data).toEqual({ available: false });
  });

  it.each([
    ['nothing but a header', 'Date,Credit,UTR'],
    ['an unterminated quote', 'Date,Credit,UTR\n01/12/2026,"500,123456789012'],
    ['binary junk', '\u0000\u0001\u0002PK\u0003\u0004'],
    ['an absurd amount', 'Date,Credit,UTR\n01/12/2026,99999999999999999999,123456789099'],
    ['a NUL inside a cell', 'Date,Narration,Credit,UTR\n01/12/2026,bad\u0000byte,5.00,123456789098'],
    ['impossible dates', 'Date,Credit,UTR\n31/02/2026,5.00,123456789097\n99/99/99,5.00,123456789096']
  ])('a malformed statement (%s) is answered, not crashed on', async (_name, csv) => {
    const res = await statement(csv);
    expect([200, 400], res.body).toContain(res.statusCode);
  });

  it('takes a huge statement with duplicate rows once, and refuses one too large', async () => {
    const utr = newUtr();
    const base = crypto.randomInt(100000, 900000);
    const rows = Array.from({ length: 12000 }, (_, i) => `01/12/2026,1.00,${base}${String(i).padStart(6, '0')}`);
    const res = await statement(['Date,Credit,UTR', ...rows, `01/12/2026,5.00,${utr}`, `01/12/2026,7.00,${utr}`].join('\n'));
    expect(res.statusCode, res.body.slice(0, 200)).toBe(200);
    expect(res.json().data.added).toBe(12001);
    expect((await statement('Date,Credit,UTR\n' + 'x'.repeat(950_000))).statusCode).toBe(400);
  }, 120000);
});
