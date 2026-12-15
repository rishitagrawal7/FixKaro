import crypto from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { productionProblems } from '../src/utils/production-guard.js';
import { youpiUsedTodayPaise } from '../src/services/youpi.service.js';

/**
 * The capped YouPI pilot on the real schema: who may start it, how money is confirmed, the limits,
 * the observer and kill switch, bank reconciliation and refunds. YouPI itself is a stubbed fetch.
 */
const FLAG = 'payment_youpi_enabled';
const SECRET = 'youpi_pilot_webhook_secret_0123456789';
const PILOT = {
  YOUPI_PILOT_ACK: true, YOUPI_BASE_URL: 'https://youpi.example', YOUPI_MERCHANT_ID: 'm', YOUPI_MERCHANT_KEY: 'k',
  YOUPI_WEBHOOK_SECRET: SECRET, YOUPI_MERCHANT_VPA: 'fixkaro@okbank', YOUPI_MAX_PAISE: 100000, YOUPI_DAILY_CAP_PAISE: 2_000_000_000, YOUPI_HEARTBEAT_MINUTES: 10
};

describe('YouPI startup guard for the pilot', () => {
  const server = () => ({
    DEV_SKIP_OTP: false, CORS_ORIGINS: 'https://fixkaro.example', JWT_SECRET: 'a-strong-production-secret-of-over-32-characters',
    DATA_ENCRYPTION_KEY: Buffer.alloc(32, 7).toString('base64'), TRUST_PROXY: '1', RAZORPAY_KEY_ID: 'rzp_live_x', RAZORPAY_KEY_SECRET: 's',
    RAZORPAY_WEBHOOK_SECRET: 'h', PAYMENT_GATEWAY_PROVIDER: 'razorpay', DATABASE_URL: 'postgresql://app@db.example.com:5432/fixkaro?sslmode=require',
    SMS_PROVIDER: 'production', SMS_ADAPTER: 'msg91', SMS_API_KEY: 'a', SMS_TEMPLATE_ID: 't', SMS_SENDER_ID: 'FIXKRO', SMS_DLT_ENTITY_ID: '1', SMS_DLT_TEMPLATE_ID: '2',
    ...PILOT, YOUPI_DAILY_CAP_PAISE: 2000000
  });

  it('starts when the pilot is fully set up, with or without the default caps', () => {
    expect(productionProblems(server())).toEqual([]);
    expect(productionProblems({ ...server(), YOUPI_MAX_PAISE: undefined, YOUPI_DAILY_CAP_PAISE: undefined })).toEqual([]);
  });

  it.each([
    ['no acknowledgement', { YOUPI_PILOT_ACK: false }, /YOUPI_PILOT_ACK/],
    ['no merchant UPI ID', { YOUPI_MERCHANT_VPA: undefined }, /YOUPI_MERCHANT_VPA/],
    ['a bad merchant UPI ID', { YOUPI_MERCHANT_VPA: 'fixkaro' }, /YOUPI_MERCHANT_VPA/],
    ['no per-booking cap', { YOUPI_MAX_PAISE: 0 }, /per-booking cap/],
    ['a daily cap below one booking', { YOUPI_DAILY_CAP_PAISE: 100 }, /daily cap/],
    ['plain http', { YOUPI_BASE_URL: 'http://youpi.example' }, /https/],
    ['a short webhook secret', { YOUPI_WEBHOOK_SECRET: 'short' }, /32 characters/],
    ['OTP skipping', { DEV_SKIP_OTP: true }, /DEV_SKIP_OTP/],
    ['stand-in SMS', { SMS_ADAPTER: 'gateway', SMS_GATEWAY_URL: 'http://sms-stub/send' }, /stand-in/],
    ['a test database', { DATABASE_URL: 'postgresql://a@db:5432/fixkaro_test_b?sslmode=require' }, /test database/]
  ])('refuses to start: %s', (_name, change, message) => {
    expect(productionProblems({ ...server(), ...change }).join('\n')).toMatch(message);
  });
});

describe('YouPI controlled pilot', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const phone = (n: string) => `+9156${tag}${n}`;
  const pincode = `3${tag.slice(-5)}`;
  const users: string[] = [];
  const utrs: string[] = [];
  let app: FastifyInstance;
  let customer = ''; let other = ''; let finance = ''; let support = ''; let admin = '';
  let customerId = ''; let addressId = ''; let serviceId = ''; let categoryId = '';

  const call = (method: 'GET' | 'POST', url: string, token?: string, payload?: object) =>
    app.inject({ method, url, ...(token ? { headers: { authorization: `Bearer ${token}` } } : {}), ...(payload ? { payload } : {}) });
  const flag = (enabled: boolean) => prisma.featureFlag.upsert({
    where: { key: FLAG }, update: { enabled }, create: { key: FLAG, enabled, label: 'YouPI UPI (pilot)', category: 'PAYMENT' }
  });
  const signed = (url: string, body: object, ts = Date.now()) => {
    const payload = JSON.stringify(body);
    const sig = crypto.createHmac('sha256', SECRET).update(`${ts}.${payload}`).digest('hex');
    return app.inject({ method: 'POST', url, payload, headers: { 'content-type': 'application/json', 'x-gateway-timestamp': String(ts), 'x-gateway-signature-v2': `sha256=${sig}` } });
  };
  const heartbeat = (ts?: number) => signed('/api/v1/payments/youpi/heartbeat', { type: 'HEARTBEAT' }, ts);
  const webhook = (p: { paymentId: string; amountPaise: number }, utr = newUtr()) =>
    signed('/api/v1/payments/youpi/webhook', { deliveryId: crypto.randomUUID(), event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr });
  const newUtr = () => { const utr = String(100000000000 + Math.floor(Math.random() * 899999999999)); utrs.push(utr); return utr; };
  let slot = 0;
  const book = async () => {
    const start = new Date(Date.now() + 2 * 86400000 + (slot += 1) * 60000);
    const res = await call('POST', '/api/v1/bookings', customer, { items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'UPI', scheduledStartTime: start.toISOString() });
    expect(res.statusCode, res.body).toBe(201);
    return res.json().data.id as string;
  };
  const order = (bookingId: string) => call('POST', '/api/v1/payments/youpi/create-order', customer, { bookingId });
  const openPayment = async () => {
    const bookingId = await book();
    const res = await order(bookingId);
    expect(res.statusCode, res.body).toBe(201);
    return { bookingId, ...(res.json().data as { paymentId: string; amountPaise: number }) };
  };
  const status = async (query = '') => (await call('GET', `/api/v1/public/youpi-status${query}`)).json().data;
  const bookingStatus = async (id: string) => (await prisma.booking.findUniqueOrThrow({ where: { id } })).status;
  const confirm = (paymentId: string, body: object, token = finance) =>
    call('POST', `/api/v1/admin/payments/youpi/${paymentId}/confirm`, token, { payerVpa: 'priya@okhdfc', ...body });
  const expire = (paymentId: string) => prisma.payment.update({ where: { id: paymentId }, data: { createdAt: new Date(Date.now() - 16 * 60000) } });
  const today = () => new Date(Date.now() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);

  beforeAll(async () => {
    vi.stubGlobal('fetch', vi.fn(async (_url: string, init: RequestInit) => {
      const body = JSON.parse(String(init.body));
      return new Response(JSON.stringify({ paymentId: crypto.randomUUID(), amountPaise: Math.round(Number(body.amount) * 100), status: 'ACTIVE' }), { status: 201 });
    }));
    app = buildApp(prisma);
    await app.ready();
    const token = (userId: string, role: string) => signJwt({ userId, role: role as any }, getEnv().JWT_SECRET, 3600);
    const user = async (n: string, role: 'ADMIN' | 'CUSTOMER') => {
      const u = await prisma.user.create({ data: { phone: phone(n), role } });
      users.push(u.id);
      return u.id;
    };
    const customerUser = await user('01', 'CUSTOMER');
    const otherUser = await user('02', 'CUSTOMER');
    customer = token(customerUser, 'CUSTOMER');
    other = token(otherUser, 'CUSTOMER');
    finance = token(await user('90', 'ADMIN'), 'FINANCE');
    support = token(await user('91', 'ADMIN'), 'SUPPORT');
    admin = signJwt({ userId: await user('92', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    customerId = (await prisma.customerProfile.create({ data: { userId: customerUser, fullName: 'Pilot Customer', referralCode: `YV${tag}` } })).id;
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Pilot ${tag}`, slug: `pilot-yp-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `Pilot service ${tag}`, basePricePaise: 29900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Test area' } });
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode } })).id;
  }, 60000);

  beforeEach(async () => {
    resetEnvForTesting();
    setEnvForTesting(PILOT);
    await flag(true);
    expect((await heartbeat()).statusCode).toBe(200);
  });

  afterAll(async () => {
    vi.unstubAllGlobals();
    resetEnvForTesting();
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    await prisma.youpiStatementLine.deleteMany({ where: { uploadedById: { in: users } } });
    await prisma.youpiObserverState.deleteMany({});
    await prisma.featureFlag.deleteMany({ where: { key: FLAG } });
    await prisma.cashRefund.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.paymentRefund.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('works on a production server only with the acknowledgement and the flag', async () => {
    setEnvForTesting({ NODE_ENV: 'production' });
    expect(await status()).toMatchObject({ available: true, pilot: true, merchantVpa: 'fixkaro@okbank', perBookingCapPaise: 100000 });
    expect((await order(await book())).statusCode).toBe(201);

    setEnvForTesting({ NODE_ENV: 'production', YOUPI_PILOT_ACK: false });
    expect(await status()).toEqual({ available: false });
    setEnvForTesting({ YOUPI_PILOT_ACK: true });
    await flag(false);
    expect(await status()).toEqual({ available: false });
    expect((await order(await book())).statusCode).toBe(404);
  });

  it('keeps the booking pending until the exact amount arrives, once', async () => {
    const p = await openPayment();
    expect(await bookingStatus(p.bookingId)).toBe('PENDING_PAYMENT');
    expect((await webhook({ ...p, amountPaise: p.amountPaise - 1 })).json().data.outcome).toBe('AMOUNT_MISMATCH');
    const utr = newUtr();
    expect((await webhook(p, utr)).json().data.outcome).toBe('CAPTURED');
    expect(await bookingStatus(p.bookingId)).toBe('CONFIRMED');
    expect((await webhook(await openPayment(), utr)).json().data.outcome).toBe('REPLAYED_UTR');
  });

  it('refuses an expired session, unless an admin says the late money is in the bank', async () => {
    const p = await openPayment();
    await expire(p.paymentId);
    expect((await webhook(p)).json().data.outcome).toBe('LATE_PAYMENT_REVIEW');
    expect(await bookingStatus(p.bookingId)).toBe('PENDING_PAYMENT');

    const utr = newUtr();
    expect((await confirm(p.paymentId, { utr, amountPaise: p.amountPaise })).json().error.code).toBe('SESSION_EXPIRED');
    expect((await confirm(p.paymentId, { utr, amountPaise: p.amountPaise + 1, acceptLate: true })).json().error.code).toBe('AMOUNT_MISMATCH');
    expect((await confirm(p.paymentId, { utr, amountPaise: p.amountPaise, acceptLate: true }, support)).statusCode).toBe(403);
    const ok = await confirm(p.paymentId, { utr, amountPaise: p.amountPaise, acceptLate: true });
    expect(ok.json().data?.outcome, ok.body).toBe('CAPTURED');
    expect(await bookingStatus(p.bookingId)).toBe('CONFIRMED');
    expect(await prisma.auditLog.count({ where: { entityId: p.paymentId, action: 'YOUPI_PAYMENT_CAPTURED' } })).toBe(1);
  });

  it('lets the customer switch to cash, after which UPI money waits for review', async () => {
    const p = await openPayment();
    expect((await call('POST', '/api/v1/payments/youpi/switch-to-cash', other, { bookingId: p.bookingId })).statusCode).toBe(404);
    for (let i = 0; i < 2; i++) {
      const res = await call('POST', '/api/v1/payments/youpi/switch-to-cash', customer, { bookingId: p.bookingId });
      expect(res.statusCode, res.body).toBe(200);
    }
    expect(await bookingStatus(p.bookingId)).toBe('CONFIRMED');
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.paymentId } })).status).toBe('FAILED');
    expect((await webhook(p)).json().data.outcome).toBe('LATE_PAYMENT_REVIEW');

    const paid = await openPayment();
    await webhook(paid);
    const refused = await call('POST', '/api/v1/payments/youpi/switch-to-cash', customer, { bookingId: paid.bookingId });
    expect(refused.json().error.code).toBe('ALREADY_PAID');
  });

  it('owes the UPI money back when the customer has paid in cash as well', async () => {
    const worker = await prisma.user.create({ data: { phone: phone('05'), role: 'WORKER' } });
    users.push(worker.id);
    const workerId = (await prisma.workerProfile.create({ data: { userId: worker.id, fullName: 'Pilot Worker' } })).id;
    const switched = async (cashStatus: 'CONFIRMED' | 'PENDING_CONFIRMATION') => {
      const p = await openPayment();
      await call('POST', '/api/v1/payments/youpi/switch-to-cash', customer, { bookingId: p.bookingId });
      await prisma.cashCollection.create({ data: { bookingId: p.bookingId, workerId, amountPaise: p.amountPaise, status: cashStatus } });
      return p;
    };
    const owed = (bookingId: string) => prisma.cashRefund.findMany({ where: { bookingId } });
    const cashOf = async (bookingId: string) => (await prisma.cashCollection.findUniqueOrThrow({ where: { bookingId } })).status;
    const late = (p: { paymentId: string; amountPaise: number }, extra: object = {}) =>
      confirm(p.paymentId, { utr: newUtr(), amountPaise: p.amountPaise, acceptLate: true, ...extra });

    const both = await switched('CONFIRMED');
    expect((await late(both)).json().data?.outcome).toBe('CAPTURED');
    expect(await owed(both.bookingId)).toMatchObject([{ status: 'OWED', amountPaise: BigInt(both.amountPaise) }]);

    // Job done, cash not yet confirmed: nothing is guessed
    const unsure = await switched('PENDING_CONFIRMATION');
    expect((await late(unsure)).json().error.code).toBe('CASH_PENDING');
    await prisma.cashCollection.update({ where: { bookingId: unsure.bookingId }, data: { status: 'CONFIRMED' } });
    expect((await late(unsure)).json().data?.outcome).toBe('CAPTURED');
    expect(await owed(unsure.bookingId)).toHaveLength(1);

    const notTaken = await switched('PENDING_CONFIRMATION');
    expect((await late(notTaken, { cashNotTaken: true })).json().data?.outcome).toBe('CAPTURED');
    expect(await owed(notTaken.bookingId)).toEqual([]);
    expect(await cashOf(notTaken.bookingId)).toBe('PAID_ONLINE');

    // A single late payment with cash pending (the session just timed out) is not a refund
    const single = await openPayment();
    await prisma.cashCollection.create({ data: { bookingId: single.bookingId, workerId, amountPaise: single.amountPaise, status: 'PENDING_CONFIRMATION' } });
    await expire(single.paymentId);
    expect((await late(single)).json().data?.outcome).toBe('CAPTURED');
    expect(await owed(single.bookingId)).toEqual([]);
    expect(await cashOf(single.bookingId)).toBe('PAID_ONLINE');

    await prisma.cashCollection.deleteMany({ where: { workerId } });
    await prisma.workerProfile.delete({ where: { id: workerId } });
  });

  it('owes the second UPI payment back when both sessions of a booking were paid', async () => {
    const first = await openPayment();
    await expire(first.paymentId);
    const second = (await order(first.bookingId)).json().data as { paymentId: string; amountPaise: number };
    expect((await webhook(second)).json().data.outcome).toBe('CAPTURED');
    const res = await confirm(first.paymentId, { utr: newUtr(), amountPaise: first.amountPaise, acceptLate: true });
    expect(res.json().data?.outcome, res.body).toBe('CAPTURED');
    expect(await prisma.cashRefund.findMany({ where: { bookingId: first.bookingId } })).toMatchObject([{ amountPaise: BigInt(first.amountPaise) }]);
  });

  it('can refund a wrong-amount credit found on the bank statement, once', async () => {
    const p = await openPayment();
    const utr = newUtr();
    const [y, m, d] = today().split('-');
    await call('POST', '/api/v1/admin/money-hub/youpi/statement', finance, { csv: `Txn Date,Deposit Amount (INR ),RRN\n${d}/${m}/${y},300.00,${utr}` });
    const owe = (amountPaise: number) => call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking: p.bookingId, amountPaise, reason: 'Paid the wrong amount', statementUtr: utr });
    expect((await owe(30001)).json().error.code).toBe('OVER_REFUND');
    const ok = await owe(30000);
    expect(ok.statusCode, ok.body).toBe(201);
    expect((await owe(30000)).json().error.code).toBe('NO_UNMATCHED_CREDIT');
    expect(await bookingStatus(p.bookingId)).toBe('PENDING_PAYMENT');
    expect((await confirm(p.paymentId, { utr, amountPaise: p.amountPaise, acceptLate: true })).json().error.code).toBe('REPLAYED_UTR');

    // The customer then pays the right amount: later uploads still work, and cancelling owes all of it
    const good = newUtr();
    expect((await confirm(p.paymentId, { utr: good, amountPaise: p.amountPaise, acceptLate: true })).json().data?.outcome).toBe('CAPTURED');
    const upload = await call('POST', '/api/v1/admin/money-hub/youpi/statement', finance, {
      csv: `Value Date,Transaction Remarks,Amount,Dr/Cr\n${d}/${m}/${y},UPI/${good}/right amount,${(p.amountPaise / 100).toFixed(2)},CR\n${d}/${m}/${y},UPI/${newUtr()}/paid out,10.00,DR`
    });
    expect(upload.json().data, upload.body).toMatchObject({ added: 1, matched: 1 });
    await call('POST', `/api/v1/bookings/${p.bookingId}/cancel`, customer, { reason: 'Plans changed' });
    const amounts = (await prisma.cashRefund.findMany({ where: { bookingId: p.bookingId }, orderBy: { createdAt: 'asc' } })).map((r) => Number(r.amountPaise));
    expect(amounts).toEqual([30000, p.amountPaise]);
  });

  it('stops at the daily cap, and hides above the per-booking cap', async () => {
    // Room for exactly one more booking of about Rs 353
    setEnvForTesting({ YOUPI_DAILY_CAP_PAISE: Number(await youpiUsedTodayPaise(prisma)) + 40000 });
    expect((await status('?amountPaise=35282')).available).toBe(true);
    expect((await status('?amountPaise=100001')).available).toBe(false);
    const [a, b] = [await book(), await book()];
    const both = await Promise.all([order(a), order(b)]);
    expect(both.map((r) => r.statusCode).sort()).toEqual([201, 409]);
    expect(both.find((r) => r.statusCode === 409)!.json().error.code).toBe('DAILY_LIMIT_REACHED');
    expect((await status('?amountPaise=35282')).available).toBe(false);
    setEnvForTesting({ YOUPI_DAILY_CAP_PAISE: 100 });
    expect(await status()).toEqual({ available: false });
  });

  it('hides when the observer goes silent, shows the admin, and dies at once on the kill switch', async () => {
    const p = await openPayment();
    const overview = async () => (await call('GET', '/api/v1/admin/money-hub/youpi/overview', finance)).json().data;
    expect((await overview()).observerSilent).toBe(false);

    await prisma.youpiObserverState.updateMany({ data: { lastSeenAt: new Date(Date.now() - 11 * 60000) } });
    expect(await status()).toEqual({ available: false });
    expect((await order(await book())).statusCode).toBe(404);
    expect((await overview()).observerSilent).toBe(true);
    // An old signed heartbeat, sent again, does not revive it; an unsigned one is refused
    await heartbeat(Date.now() - 4 * 60000);
    expect((await call('POST', '/api/v1/payments/youpi/heartbeat', undefined, { type: 'HEARTBEAT' })).statusCode).toBe(401);
    await prisma.youpiObserverState.updateMany({ data: { lastSeenAt: new Date(Date.now() - 11 * 60000) } });
    await heartbeat();
    expect((await status()).available).toBe(true);

    expect((await call('POST', '/api/v1/admin/money-hub/youpi/kill-switch', support, {})).statusCode).toBe(403);
    expect((await call('POST', '/api/v1/admin/money-hub/youpi/kill-switch', finance, {})).statusCode).toBe(200);
    expect(await status()).toEqual({ available: false });
    expect((await webhook(p)).json().data.outcome).toBe('IGNORED_DISABLED');
    expect((await overview()).blockedReason).toBe('FLAG_OFF');
  });

  it('matches the bank statement by UTR, amount and date, and lists what is left over', async () => {
    const [a, b] = [await openPayment(), await openPayment()];
    const [ua, ub, stray] = [newUtr(), newUtr(), newUtr()];
    await webhook(a, ua);
    await webhook(b, ub);
    const [y, m, d] = today().split('-');
    const rs = (paise: number) => (paise / 100).toFixed(2);
    const csv = [
      'Statement of account,,,', 'Date,Narration,Credit,Debit',
      `${d}/${m}/${y},"UPI/${ua}/priya, thanks",${rs(a.amountPaise)},`,
      `${d}-${m}-${y},UPI/${ub}/wrong amount,${rs(b.amountPaise + 100)},`,
      `${d}/${m}/${y},UPI/${stray}/someone else,"1,234.00",`,
      `${d}/${m}/${y},ATM cash,,500.00`
    ].join('\r\n');
    const upload = () => call('POST', '/api/v1/admin/money-hub/youpi/statement', finance, { csv });
    expect((await call('POST', '/api/v1/admin/money-hub/youpi/statement', support, { csv })).statusCode).toBe(403);
    expect((await upload()).json().data).toMatchObject({ added: 3, matched: 1 });
    expect((await upload()).json().data).toMatchObject({ added: 0, alreadyUploaded: 3, matched: 0 });

    const report = (await call('GET', `/api/v1/admin/money-hub/youpi/report?date=${today()}`, finance)).json().data;
    const ref = async (id: string) => (await prisma.booking.findUniqueOrThrow({ where: { id } })).bookingReference;
    const unmatched = report.unmatchedPayments.map((p: any) => p.bookingReference);
    expect(unmatched).toContain(await ref(b.bookingId));
    expect(unmatched).not.toContain(await ref(a.bookingId));
    expect(report.unmatchedCredits.find((c: any) => c.utr === stray)).toMatchObject({ amountPaise: 123400, reason: 'NO_PAYMENT' });
    expect(report.unmatchedCredits.find((c: any) => c.utr === ub)).toMatchObject({ reason: 'AMOUNT_DIFFERS' });
    expect(report.confirmed.count).toBeGreaterThanOrEqual(2);
    expect((await call('POST', '/api/v1/admin/money-hub/youpi/statement', finance, { csv: 'a,b\n1,2' })).json().error.code).toBe('NO_HEADER');
  });

  it('records a refund owed when a paid booking is cancelled, settled once on the cash-refund record', async () => {
    const p = await openPayment();
    await webhook(p);
    expect((await call('POST', `/api/v1/bookings/${p.bookingId}/cancel`, customer, { reason: 'Plans changed' })).statusCode).toBe(200);
    const refunds = await prisma.cashRefund.findMany({ where: { bookingId: p.bookingId } });
    expect(refunds).toMatchObject([{ status: 'OWED', amountPaise: BigInt(p.amountPaise) }]);
    const more = await call('POST', '/api/v1/admin/money-hub/cash-refunds', finance, { booking: p.bookingId, amountPaise: 1, reason: 'Asked again' });
    expect(more.json().error.code).toBe('OVER_REFUND');
    const paid = () => call('POST', `/api/v1/admin/money-hub/cash-refunds/${refunds[0].id}/paid`, admin, { paidBy: 'ADMIN', paidOn: '2026-01-15', proofNote: 'UPI 5566778899' });
    expect((await paid()).statusCode).toBe(200);
    expect((await paid()).json().error.code).toBe('ALREADY_PAID');
  });
});
