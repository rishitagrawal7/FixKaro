import crypto from 'node:crypto';
import http from 'node:http';
import { AddressInfo } from 'node:net';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { YOUPI_FLAG } from '../src/services/youpi.service.js';

/**
 * YouPI-PG sandbox against the real database. A small local server plays YouPI, answering its
 * documented POST /api/v1/payments; webhooks are signed the way YouPI signs them.
 */
describe('YouPI sandbox payments', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+917${String(run).slice(-8)}${n}`;
  const pincode = String(800000 + (run % 99999));
  const SECRET = 'youpi_test_webhook_secret_0123456789';

  let app: FastifyInstance;
  let stub: http.Server;
  let stubCalls = 0;
  let token: string;
  let adminToken: string;
  let staffToken: string;
  let userIds: string[] = [];
  let customerId: string;
  let serviceId: string;
  let categoryId: string;
  let addressId: string;

  const as = (t: string) => (method: 'GET' | 'POST', url: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${t}` }, ...(payload ? { payload } : {}) });
  const call = (method: 'GET' | 'POST', url: string, payload?: object) => as(token)(method, url, payload);
  const setFlag = (enabled: boolean) => prisma.featureFlag.upsert({
    where: { key: YOUPI_FLAG },
    create: { key: YOUPI_FLAG, enabled, label: 'YouPI UPI (sandbox)', category: 'PAYMENT' },
    update: { enabled }
  });
  const sandboxEnv = () => { resetEnvForTesting(); setEnvForTesting({
    YOUPI_BASE_URL: `http://127.0.0.1:${(stub.address() as AddressInfo).port}`,
    YOUPI_MERCHANT_ID: 'merchant-test', YOUPI_MERCHANT_KEY: 'merchant-key-test', YOUPI_WEBHOOK_SECRET: SECRET, YOUPI_MAX_PAISE: 100000
  }); };
  const newBooking = async () => {
    const res = await call('POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'UPI', scheduledStartTime: new Date(Date.now() + 2 * 86400000).toISOString()
    });
    expect(res.statusCode).toBe(201);
    return res.json().data as { id: string; bookingReference: string };
  };
  /** Sends a webhook signed like YouPI's: sha256 HMAC of `${timestamp}.${body}`. */
  const webhook = (body: Record<string, unknown>, opts: { ts?: number; secret?: string } = {}) => {
    const payload = JSON.stringify({ deliveryId: crypto.randomUUID(), ...body });
    const ts = String(opts.ts ?? Date.now());
    const sig = crypto.createHmac('sha256', opts.secret ?? SECRET).update(`${ts}.${payload}`).digest('hex');
    return app.inject({
      method: 'POST', url: '/api/v1/payments/youpi/webhook', payload,
      headers: { 'content-type': 'application/json', 'x-gateway-timestamp': ts, 'x-gateway-signature-v2': `sha256=${sig}` }
    });
  };
  const utr = () => String(100000000000 + Math.floor(Math.random() * 899999999999));
  const statusOf = async (bookingId: string) => (await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } })).status;

  beforeAll(async () => {
    stub = http.createServer((req, res) => {
      let data = '';
      req.on('data', (c) => (data += c));
      req.on('end', () => {
        stubCalls++;
        const body = JSON.parse(data || '{}');
        const ok = req.headers['x-merchant-key'] === 'merchant-key-test' && req.url === '/api/v1/payments' && req.method === 'POST';
        if (!ok) { res.writeHead(401).end('{}'); return; }
        const [rupees, paise = '00'] = String(body.amount).split('.');
        res.writeHead(201, { 'content-type': 'application/json' }).end(JSON.stringify({
          paymentId: crypto.randomUUID(), orderId: body.orderId, amount: body.amount,
          amountPaise: String(Number(rupees) * 100 + Number(paise.padEnd(2, '0'))), currency: 'INR', status: 'ACTIVE', queuePosition: 0,
          checkoutUrl: `http://127.0.0.1/checkout/${body.orderId}`
        }));
      });
    });
    await new Promise<void>((r) => stub.listen(0, '127.0.0.1', r));
    app = buildApp(prisma);
    await app.ready();
    const env = getEnv();
    const user = await prisma.user.create({
      data: { phone: phone(1), role: 'CUSTOMER', customerProfile: { create: { fullName: 'YouPI Customer', referralCode: `YP${String(run).slice(-8)}` } } },
      include: { customerProfile: true }
    });
    const admin = await prisma.user.create({ data: { phone: phone(2), role: 'ADMIN' } });
    const staff = await prisma.user.create({ data: { phone: phone(3), role: 'STAFF' } });
    userIds = [user.id, admin.id, staff.id];
    staffToken = signJwt({ userId: staff.id, role: 'STAFF' }, env.JWT_SECRET, 3600);
    customerId = user.customerProfile!.id;
    token = signJwt({ userId: user.id, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: admin.id, role: 'ADMIN' }, env.JWT_SECRET, 3600);
    categoryId = (await prisma.serviceCategory.create({ data: { name: `YouPI ${run}`, slug: `youpi-${run}` } })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `YouPI Fan Repair ${run}`, basePricePaise: 29900n, taxRateBasisPoints: 1800 } })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Morar' } });
    addressId = (await prisma.address.create({
      data: { customerId, label: 'HOME', houseFlat: '7', streetArea: 'Morar', city: 'Gwalior', state: 'Madhya Pradesh', pincode, latitude: 26.22, longitude: 78.22 }
    })).id;
  });

  beforeEach(async () => {
    sandboxEnv();
    await setFlag(true);
  });

  afterAll(async () => {
    resetEnvForTesting();
    await prisma.featureFlag.deleteMany({ where: { key: YOUPI_FLAG } });
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    const payments = (await prisma.payment.findMany({ where: { bookingId: { in: bookings } }, select: { id: true } })).map((p) => p.id);
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.paymentRefund.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { customerId } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: userIds } }, { entityId: { in: [...bookings, ...payments] } }] } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await app.close();
    await new Promise<void>((r) => stub.close(() => r()));
    await prisma.$disconnect();
  });

  it('is hidden when the flag is off, in production, or outside a test database', async () => {
    const b = await newBooking();
    await setFlag(false);
    const off = await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id });
    expect(off.statusCode).toBe(404);
    expect(off.json().error.code).toBe('PAYMENT_METHOD_UNAVAILABLE');
    const flags = (await app.inject({ method: 'GET', url: '/api/v1/config/flags' })).json();
    expect(JSON.stringify(flags)).toMatch(/"payment_youpi_enabled"[^}]*false|payment_youpi_enabled":false/);

    await setFlag(true);
    setEnvForTesting({ ...getEnv(), NODE_ENV: 'production' });
    expect((await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).statusCode).toBe(404);
    sandboxEnv();
    setEnvForTesting({ ...getEnv(), DATABASE_URL: 'postgresql://u:p@db.example.com:5432/fixkaro' });
    expect((await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).statusCode).toBe(404);
    expect(stubCalls).toBe(0);
  });

  it('gives each open payment its own paise amount, and keeps the booking pending until paid', async () => {
    const [a, b] = [await newBooking(), await newBooking()];
    const pa = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: a.id })).json().data;
    const pb = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    expect(pa.amountPaise).not.toBe(pb.amountPaise);
    for (const p of [pa, pb]) {
      expect(p.uniquePaise).toBeGreaterThanOrEqual(1);
      expect(p.uniquePaise).toBeLessThanOrEqual(99);
      expect(p.amountPaise).toBe(p.amountDuePaise + p.uniquePaise);
    }
    expect(await statusOf(a.id)).toBe('PENDING_PAYMENT');
    const saved = await prisma.payment.findUniqueOrThrow({ where: { id: pa.paymentId } });
    expect(Number(saved.amountPaise)).toBe(pa.amountPaise);
    expect(saved.gatewayOrderId).toBe(`youpi_${pa.paymentId}`);
  });

  it('is idempotent: a second tap reuses the payment, and a repeated webhook confirms once', async () => {
    const b = await newBooking();
    const first = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    const again = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    expect(again.paymentId).toBe(first.paymentId);

    const ref = utr();
    const body = { event: 'OBSERVED_SUCCESS', orderId: first.paymentId, amountPaise: first.amountPaise, utr: ref, deliveryId: crypto.randomUUID() };
    expect((await webhook(body)).json().data.outcome).toBe('CAPTURED');
    expect((await webhook(body)).json().data.outcome).toBe('DUPLICATE_DELIVERY');
    expect((await webhook({ ...body, deliveryId: crypto.randomUUID(), event: 'RECONCILED' })).json().data.outcome).toBe('ALREADY_CAPTURED');

    expect(await statusOf(b.id)).toBe('CONFIRMED');
    const captured = await prisma.payment.findMany({ where: { bookingId: b.id, status: 'CAPTURED' } });
    expect(captured).toHaveLength(1);
    expect(captured[0].gatewayPaymentId).toBe(ref);
    expect((await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().error.code).toBe('ALREADY_PAID');
  });

  it('times out: an expired session is retired, a new one is issued, and a late credit goes to review', async () => {
    const b = await newBooking();
    const old = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    await prisma.payment.update({ where: { id: old.paymentId }, data: { createdAt: new Date(Date.now() - 16 * 60000) } });
    const fresh = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    expect(fresh.paymentId).not.toBe(old.paymentId);
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: old.paymentId } })).status).toBe('FAILED');

    const late = await webhook({ event: 'OBSERVED_SUCCESS', orderId: old.paymentId, amountPaise: old.amountPaise, utr: utr() });
    expect(late.json().data.outcome).toBe('LATE_PAYMENT_REVIEW');
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');

    expect((await webhook({ event: 'EXPIRED', orderId: fresh.paymentId, amountPaise: fresh.amountPaise })).json().data.outcome).toBe('PAYMENT_FAILED');
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: fresh.paymentId } })).status).toBe('FAILED');
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');
  });

  it('gives two taps at the same moment one payment, not two', async () => {
    const b = await newBooking();
    const [x, y] = await Promise.all([
      call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id }),
      call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })
    ]);
    expect(x.json().data.paymentId).toBe(y.json().data.paymentId);
    expect(await prisma.payment.count({ where: { bookingId: b.id, status: 'CREATED' } })).toBe(1);
  });

  it('refuses a wrong amount, even by one paisa', async () => {
    const b = await newBooking();
    const p = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    for (const amountPaise of [p.amountPaise - 1, p.amountPaise + 1, p.amountDuePaise]) {
      const res = await webhook({ event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise, utr: utr() });
      expect(res.json().data.outcome).toBe('AMOUNT_MISMATCH');
    }
    expect((await prisma.payment.findUniqueOrThrow({ where: { id: p.paymentId } })).status).toBe('CREATED');
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');
  });

  it('refuses a UTR that already paid another booking, from the observer and from an admin', async () => {
    const [a, b] = [await newBooking(), await newBooking()];
    const pa = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: a.id })).json().data;
    const pb = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    const ref = utr();
    expect((await webhook({ event: 'OBSERVED_SUCCESS', orderId: pa.paymentId, amountPaise: pa.amountPaise, utr: ref })).json().data.outcome).toBe('CAPTURED');
    expect((await webhook({ event: 'OBSERVED_SUCCESS', orderId: pb.paymentId, amountPaise: pb.amountPaise, utr: ref })).json().data.outcome).toBe('REPLAYED_UTR');
    const admin = await as(adminToken)('POST', `/api/v1/admin/payments/youpi/${pb.paymentId}/confirm`, { utr: ref, payerVpa: 'priya@okhdfc', amountPaise: pb.amountPaise });
    expect(admin.json().error.code).toBe('REPLAYED_UTR');
    expect(admin.statusCode).toBe(409);
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');
  });

  it('refuses unsigned, wrongly signed and stale webhooks', async () => {
    const b = await newBooking();
    const p = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    const body = { event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr: utr() };
    expect((await webhook(body, { secret: 'not-the-secret' })).statusCode).toBe(401);
    expect((await webhook(body, { ts: Date.now() - 10 * 60000 })).statusCode).toBe(401);
    expect((await app.inject({ method: 'POST', url: '/api/v1/payments/youpi/webhook', payload: body })).statusCode).toBe(401);
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');
  });

  it('lets an admin confirm by UTR and payer UPI ID, which are stored', async () => {
    const b = await newBooking();
    const p = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    expect((await call('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, { utr: utr(), payerVpa: 'x@ybl', amountPaise: p.amountPaise })).statusCode).toBe(403);
    expect((await as(staffToken)('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, { utr: utr(), payerVpa: 'x@ybl', amountPaise: p.amountPaise })).statusCode).toBe(403);
    expect((await as(adminToken)('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, { utr: '12', payerVpa: 'nope' })).statusCode).toBe(400);
    const ref = utr();
    const ok = await as(adminToken)('POST', `/api/v1/admin/payments/youpi/${p.paymentId}/confirm`, { utr: ref, payerVpa: 'Priya.V@okhdfc', amountPaise: p.amountPaise });
    expect(ok.json().data.outcome).toBe('CAPTURED');
    expect(await statusOf(b.id)).toBe('CONFIRMED');
    const event = await prisma.paymentEvent.findFirstOrThrow({ where: { paymentId: p.paymentId, eventType: 'YOUPI_CAPTURED' } });
    expect(event.payload).toMatchObject({ utr: ref, payerVpa: 'priya.v@okhdfc', source: 'ADMIN' });
  });

  it('caps each booking at the sandbox limit, and kill switch stops automatic confirmation', async () => {
    setEnvForTesting({ ...getEnv(), YOUPI_MAX_PAISE: 100 });
    const b = await newBooking();
    expect((await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().error.code).toBe('AMOUNT_ABOVE_SANDBOX_LIMIT');
    sandboxEnv();

    const p = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    await setFlag(false);
    const delivery = { event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr: utr(), deliveryId: crypto.randomUUID() };
    expect((await webhook(delivery)).json().data.outcome).toBe('IGNORED_DISABLED');
    expect(await statusOf(b.id)).toBe('PENDING_PAYMENT');
    // Switched back on, YouPI's retry of the same delivery is handled, not dropped as a duplicate
    await setFlag(true);
    expect((await webhook(delivery)).json().data.outcome).toBe('CAPTURED');
    expect(await statusOf(b.id)).toBe('CONFIRMED');
  });

  it('is never verified through the Razorpay route, and is refunded by hand, not through Razorpay', async () => {
    const b = await newBooking();
    const p = (await call('POST', '/api/v1/payments/youpi/create-order', { bookingId: b.id })).json().data;
    const verify = await call('POST', '/api/v1/payments/verify', { razorpayOrderId: `youpi_${p.paymentId}`, razorpayPaymentId: 'pay_x', razorpaySignature: 'sig' });
    expect(verify.statusCode).toBe(400);
    expect(verify.json().error.code).toBe('INVALID_PAYMENT_METHOD');

    expect((await webhook({ event: 'OBSERVED_SUCCESS', orderId: p.paymentId, amountPaise: p.amountPaise, utr: utr() })).json().data.outcome).toBe('CAPTURED');
    const cancel = await call('POST', `/api/v1/bookings/${b.id}/cancel`, { reason: 'Plans changed' });
    expect(cancel.statusCode).toBe(200);
    expect(await prisma.paymentRefund.count({ where: { paymentId: p.paymentId } })).toBe(0);
    const trail = await prisma.auditLog.findFirst({ where: { action: 'BOOKING_CANCELLATION_REFUND_REQUIRED', entityId: p.paymentId } });
    expect(trail?.newState).toMatchObject({ method: 'MANUAL_BANK_TRANSFER' });
  });
});
