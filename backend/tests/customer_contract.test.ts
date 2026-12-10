import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * Real responses, saved as the fixtures the Flutter tests parse. A change of shape fails here
 * until it is accepted with UPDATE_FIXTURES=1, which then re-tests the app against it.
 */
const FIXTURES = fileURLToPath(new URL('../../test/fixtures/customer/', import.meta.url));

function shapeOf(value: any): any {
  if (Array.isArray(value)) return value.length > 0 ? [shapeOf(value[0])] : [];
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map((k) => [k, shapeOf(value[k])]));
  }
  return value === null ? 'null' : typeof value;
}

function matchFixture(name: string, body: any) {
  const file = `${FIXTURES}${name}.json`;
  if (process.env.UPDATE_FIXTURES === '1' || !existsSync(file)) {
    mkdirSync(FIXTURES, { recursive: true });
    writeFileSync(file, `${JSON.stringify(body, null, 2)}\n`);
  }
  expect(shapeOf(body)).toEqual(shapeOf(JSON.parse(readFileSync(file, 'utf8'))));
}

describe('What the customer app receives', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const env = getEnv();
  const prisma = new PrismaClient();
  const run = Date.now();
  const phone = (n: number) => `+916${String(run).slice(-8)}${n}`;
  const pincode = String(900000 + (run % 99999));

  let app: FastifyInstance;
  let token: string;
  let userId: string;
  let workerUserId: string;
  let workerId: string;
  let customerId: string;
  let categoryId: string;
  let serviceId: string;
  let addressId: string;
  let bookingId: string;

  const call = (method: 'GET' | 'POST', url: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, ...(payload ? { payload } : {}) });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = await prisma.user.create({
      data: {
        phone: phone(1), role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Contract Customer', referralCode: `CT${String(run).slice(-8)}` } }
      },
      include: { customerProfile: true }
    });
    userId = user.id;
    customerId = user.customerProfile!.id;
    token = signJwt({ userId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    const worker = await prisma.user.create({
      data: {
        phone: phone(2), role: 'WORKER',
        workerProfile: { create: { fullName: 'Ramesh Contract', verificationStatus: 'VERIFIED', ratingAvg: 4.6, totalJobs: 12 } }
      },
      include: { workerProfile: true }
    });
    workerUserId = worker.id;
    workerId = worker.workerProfile!.id;
    const category = await prisma.serviceCategory.create({ data: { name: `Contract ${run}`, slug: `contract-${run}` } });
    categoryId = category.id;
    serviceId = (await prisma.service.create({
      data: {
        categoryId, title: `Contract Tap Repair ${run}`, basePricePaise: 59900n, taxRateBasisPoints: 1800,
        inclusions: 'Labour\nLeak test', exclusions: 'Spare parts',
        faqsJson: JSON.stringify([{ question: 'Is it covered?', answer: 'For 30 days.' }])
      }
    })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Lashkar', isExpressSupported: true } });
    addressId = (await prisma.address.create({
      data: {
        customerId, label: 'HOME', houseFlat: '14-B', streetArea: 'Phool Bagh', landmark: 'Moti Mahal',
        city: 'Gwalior', state: 'Madhya Pradesh', pincode, latitude: 26.21, longitude: 78.17
      }
    })).id;
  });

  afterAll(async () => {
    const bookings = (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id);
    await prisma.paymentRefund.deleteMany({ where: { payment: { bookingId: { in: bookings } } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.bookingChatMessage.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.workerRating.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.warrantyClaim.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.workerJobProof.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.customerSosIncident.deleteMany({ where: { customerId } });
    await prisma.booking.deleteMany({ where: { customerId } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: [userId, workerUserId] } }, { entityId: { in: bookings } }] } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: [userId, workerUserId] } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('quotes exactly what it then charges', async () => {
    const order = { items: [{ serviceId, quantity: 2 }], addressId, isExpress: true };
    const quote = await call('POST', '/api/v1/bookings/quote', order);
    expect(quote.statusCode).toBe(200);
    matchFixture('quote', quote.json());

    const created = await call('POST', '/api/v1/bookings', {
      ...order, paymentMethod: 'Pay on Completion', notes: 'Ring the side gate', scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
    });
    expect(created.statusCode).toBe(201);
    matchFixture('booking_created', created.json());
    bookingId = created.json().data.id;

    const saved = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
    expect(Number(saved.totalPaise)).toBe(quote.json().data.totalPaise);
    expect(await prisma.bookingInternalNote.findMany({ where: { bookingId } }))
      .toEqual([expect.objectContaining({ authorName: 'Customer', note: 'Ring the side gate' })]);
    expect(Number(saved.subtotalPaise)).toBe(119800);
    expect(Number(saved.taxPaise)).toBe(21564);
  });

  it('refuses a slot that has passed', async () => {
    const res = await call('POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
      scheduledStartTime: new Date(Date.now() - 3600000).toISOString()
    });
    expect(res.json().error.code).toBe('PAST_DATE_NOT_ALLOWED');
    expect(await prisma.booking.count({ where: { customerId } })).toBe(1);
  });

  it('lists and shows the same booking, with its professional', async () => {
    await prisma.booking.update({ where: { id: bookingId }, data: { workerId, status: 'ASSIGNED' } });
    const list = await call('GET', '/api/v1/bookings');
    expect(list.json().data).toHaveLength(1);
    expect(list.json().data[0]).toMatchObject({
      id: bookingId,
      status: 'ASSIGNED',
      address: { houseFlat: '14-B', pincode },
      items: [{ serviceId, quantity: 2, unitPricePaise: 59900 }],
      assignedProfessional: { name: 'Ramesh Contract', rating: 4.6, completedJobs: 12, isVerified: true }
    });
    expect(JSON.stringify(list.json())).not.toContain(phone(2));
    const job = await app.inject({
      method: 'GET', url: `/api/v1/worker/jobs/${bookingId}`,
      headers: { authorization: `Bearer ${signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600)}` }
    });
    expect(job.json().data.customerNotes).toBe('Ring the side gate');
    matchFixture('bookings', list.json());

    const details = await call('GET', `/api/v1/bookings/${bookingId}`);
    expect(details.json().data).toMatchObject({ ...list.json().data[0], startJobOtp: expect.stringMatching(/^\d{4}$/) });
    matchFixture('booking', details.json());

    const tracking = await call('GET', `/api/v1/bookings/${bookingId}/tracking`);
    expect(tracking.json().data.worker.fullName).toBe('Ramesh Contract');
    matchFixture('tracking', tracking.json());
  });

  it('keeps phone numbers private on both sides: chat is the only channel', async () => {
    const worker = { authorization: `Bearer ${signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600)}` };
    await prisma.bookingInternalNote.updateMany({ where: { bookingId }, data: { note: 'Call Asha on +91 98765-43210' } });
    const job = await app.inject({ method: 'GET', url: `/api/v1/worker/jobs/${bookingId}`, headers: worker });
    expect(job.json().data.customerNotes).toBe('Call Asha on [number hidden]');

    const messages = `/api/v1/worker/jobs/${bookingId}/messages`;
    expect((await app.inject({ method: 'POST', url: messages, headers: worker, payload: { messageText: 'Mera number 9876543210 hai' } })).statusCode).toBe(201);
    expect((await call('POST', messages, { messageText: 'Gate 2, flat 402, pincode 474001' })).statusCode).toBe(201);
    const saved = await prisma.bookingChatMessage.findMany({ where: { bookingId }, orderBy: { createdAt: 'asc' } });
    expect(saved.map((m) => m.messageText)).toEqual(['Mera number [number hidden] hai', 'Gate 2, flat 402, pincode 474001']);

    for (const url of ['/api/v1/worker/jobs', '/api/v1/worker/jobs/active', `/api/v1/worker/jobs/${bookingId}`]) {
      expect((await app.inject({ method: 'GET', url, headers: worker })).body).not.toContain(phone(1).slice(3));
    }
    const calling = await app.inject({ method: 'POST', url: `/api/v1/worker/jobs/${bookingId}/call-initiate`, headers: worker });
    expect(calling.statusCode).toBe(403);
    expect(calling.json().error.code).toBe('CALLING_NOT_AVAILABLE');
  });

  it('raises one SOS per emergency, for the customer\'s own booking only', async () => {
    const first = await call('POST', '/api/v1/customer/sos', { bookingId });
    expect(first.statusCode).toBe(201);
    const again = await call('POST', '/api/v1/customer/sos', { bookingId });
    expect(again.json().data.incidentId).toBe(first.json().data.incidentId);
    expect(await prisma.customerSosIncident.findMany({ where: { customerId } }))
      .toEqual([expect.objectContaining({ bookingId, workerId, status: 'ACTIVE', escalationLevel: 'CRITICAL_SOS' })]);
    const other = await prisma.booking.findFirst({ where: { customerId: { not: customerId } } });
    if (other) expect((await call('POST', '/api/v1/customer/sos', { bookingId: other.id })).statusCode).toBe(403);
  });

  it('shows the professional\'s photos to the customer', async () => {
    await prisma.workerJobProof.create({
      data: { bookingId, workerId: workerUserId, proofType: 'BEFORE_PHOTO', fileUrl: 'https://example.test/before.jpg' }
    });
    const details = await call('GET', `/api/v1/bookings/${bookingId}`);
    expect(details.json().data.photos).toEqual({ before: ['https://example.test/before.jpg'], after: [] });
  });

  it('reschedules to the Indian local time the customer picked', async () => {
    const date = new Date(Date.now() + 3 * 86400000).toISOString().slice(0, 10);
    const res = await call('POST', `/api/v1/bookings/${bookingId}/reschedule`, {
      newScheduledDate: date, newScheduledSlot: '09:00 AM - 11:00 AM'
    });
    expect(res.statusCode).toBe(200);
    const saved = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
    expect(saved.scheduledStartTime.toISOString()).toBe(`${date}T03:30:00.000Z`);
    expect(saved.scheduledEndTime.toISOString()).toBe(`${date}T05:30:00.000Z`);
  });

  it('saves a review against the professional who did the job', async () => {
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'COMPLETED' } });
    const res = await call('POST', `/api/v1/bookings/${bookingId}/review`, { rating: 4, comment: 'Good work', tags: [] });
    expect(res.statusCode).toBe(201);
    expect(await prisma.workerRating.findUnique({ where: { bookingId } })).toMatchObject({ workerId: workerUserId, score: 4 });
    expect((await call('GET', '/api/v1/bookings')).json().data[0].review).toMatchObject({ rating: 4, comment: 'Good work' });
  });

  it('takes a review without a comment', async () => {
    await prisma.workerRating.deleteMany({ where: { bookingId } });
    const other = await prisma.booking.create({
      data: {
        bookingReference: `RV${run}`.slice(0, 20), customerId, addressId, workerId, status: 'COMPLETED',
        scheduledStartTime: new Date(), scheduledEndTime: new Date(), subtotalPaise: 100n, totalPaise: 100n
      }
    });
    const res = await call('POST', `/api/v1/bookings/${other.id}/review`, { rating: 5, comment: null });
    expect(res.statusCode).toBe(201);
    expect(await prisma.workerRating.count({ where: { bookingId: other.id } })).toBe(1);
  });

  it('answers warranty questions and takes a claim', async () => {
    const eligibility = await call('GET', `/api/v1/bookings/${bookingId}/warranty-eligibility`);
    expect(eligibility.json().data.isEligible).toBe(true);
    matchFixture('warranty_eligibility', eligibility.json());
    const claim = await call('POST', '/api/v1/customer/warranty-claims', {
      bookingId, issueCategory: 'Recurring Issue', description: 'The tap is leaking again.'
    });
    expect(claim.statusCode).toBe(201);
    matchFixture('warranty_claim', claim.json());
    expect(await prisma.warrantyClaim.count({ where: { bookingId, customerId } })).toBe(1);
  });

  it('lists payments, with refunds, and gives a receipt', async () => {
    const payment = await prisma.payment.create({
      data: {
        bookingId, gateway: 'RAZORPAY', gatewayOrderId: `order_contract_${run}`, amountPaise: 60000n, status: 'REFUNDED',
        refunds: { create: [
          { bookingId, customerId, gatewayRefundId: `rf_${run}_0`, amountPaise: 50000n, status: 'FAILED', reason: 'Cancelled' },
          { bookingId, customerId, gatewayRefundId: `rf_${run}_1`, amountPaise: 50000n, status: 'PROCESSED', reason: 'Cancelled' }
        ] }
      }
    });
    const history = await call('GET', '/api/v1/payments/history');
    expect(history.json().data).toHaveLength(1);
    expect(history.json().data[0]).toMatchObject({ paymentId: payment.id, bookingId, amountPaise: 60000 });
    matchFixture('payment_history', history.json());
    const receipt = await call('GET', `/api/v1/payments/${payment.id}/receipt`);
    expect(receipt.statusCode).toBe(201);
    expect(receipt.json().data).toMatchObject({ paymentId: payment.id, amountPaise: 60000 });
    const shown = await call('GET', `/api/v1/bookings/${bookingId}`);
    expect(shown.json().data.refund).toEqual({ amountPaise: 50000, status: 'PROCESSED' });
  });

  it('serves the catalog, settings, flags and coupons', async () => {
    const service = (await call('GET', `/api/v1/services?categoryId=${categoryId}`)).json();
    expect(service.data[0]).toMatchObject({
      basePriceRupees: 599, inclusions: ['Labour', 'Leak test'], exclusions: ['Spare parts'],
      faqs: [{ question: 'Is it covered?', answer: 'For 30 days.' }]
    });
    matchFixture('services', service);
    matchFixture('service', (await call('GET', `/api/v1/services/${serviceId}`)).json());
    const config = (await call('GET', '/api/v1/app-config/customer_app')).json();
    expect(config.data.config).toBeTypeOf('object');
    const flags = (await call('GET', '/api/v1/config/flags')).json();
    expect(Array.isArray(flags.data)).toBe(true);
  });

  it('retires an unpaid order when the amount due changes, so only one order is payable', async () => {
    const created = await call('POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
      scheduledStartTime: new Date(Date.now() + 3 * 86400000).toISOString()
    });
    const id = created.json().data.id;
    await prisma.booking.update({ where: { id }, data: { status: 'CONFIRMED' } });
    const first = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    const total = BigInt(first.json().data.amountPaise);

    // Extra work raises the total
    await prisma.booking.update({ where: { id }, data: { totalPaise: total + 30000n } });
    const second = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    expect(second.statusCode).toBe(200);
    expect(second.json().data.amountPaise).toBe(Number(total + 30000n));
    const orders = await prisma.payment.findMany({ where: { bookingId: id }, orderBy: { createdAt: 'asc' } });
    expect(orders.map((o) => o.status)).toEqual(['FAILED', 'CREATED']);
  });

  it('pays a cash booking online once, for the server amount, retries after a failure, refunds to source', async () => {
    const created = await call('POST', '/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
      scheduledStartTime: new Date(Date.now() + 3 * 86400000).toISOString()
    });
    const id = created.json().data.id;
    await prisma.booking.update({ where: { id }, data: { status: 'CONFIRMED' } });
    const total = Number((await prisma.booking.findUniqueOrThrow({ where: { id } })).totalPaise);

    // The amount is the server's, and a second tap reuses the same order
    const first = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    expect(first.statusCode).toBe(200);
    expect(first.json().data.amountPaise).toBe(total);
    const again = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    expect(again.json().data.gatewayOrderId).toBe(first.json().data.gatewayOrderId);
    expect(await prisma.payment.count({ where: { bookingId: id } })).toBe(1);

    // A failed attempt can be retried with a fresh order
    await prisma.payment.updateMany({ where: { bookingId: id }, data: { status: 'FAILED' } });
    const retry = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    expect(retry.statusCode).toBe(200);
    expect(retry.json().data.gatewayOrderId).not.toBe(first.json().data.gatewayOrderId);
    expect(retry.json().data.amountPaise).toBe(total);

    const signed = (await app.inject({ method: 'POST', url: '/dev/payments/sign-dev-order', payload: { orderId: retry.json().data.gatewayOrderId } })).json().data;
    const verified = await call('POST', '/api/v1/payments/verify', {
      razorpayOrderId: retry.json().data.gatewayOrderId, razorpayPaymentId: signed.razorpayPaymentId, razorpaySignature: signed.razorpaySignature
    });
    expect(verified.statusCode).toBe(200);
    const paid = await prisma.booking.findUniqueOrThrow({ where: { id } });
    expect(paid.status).toBe('CONFIRMED');
    const shown = (await call('GET', `/api/v1/bookings/${id}`)).json().data;
    expect(shown).toMatchObject({ paymentStatus: 'Paid Online', amountDuePaise: 0 });

    // Paid: no second charge
    const twice = await call('POST', '/api/v1/payments/create-order', { bookingId: id });
    expect(twice.statusCode).toBe(400);
    expect(twice.json().error.code).toBe('ALREADY_PAID');

    // Cancelled before the visit: refunded to the card or UPI it came from
    expect((await call('POST', `/api/v1/bookings/${id}/cancel`, { reason: 'Plans changed' })).statusCode).toBe(200);
    const refunds = await prisma.paymentRefund.findMany({ where: { bookingId: id } });
    expect(refunds.reduce((sum, r) => sum + Number(r.amountPaise), 0)).toBe(total);
    expect(refunds.every((r) => r.refundMethod === 'ORIGINAL')).toBe(true);
    expect((await call('GET', `/api/v1/bookings/${id}`)).json().data.refund).toMatchObject({ amountPaise: total });
  });

  it('publishes the WhatsApp support number from the server settings', async () => {
    const saved = process.env.SUPPORT_WHATSAPP_NUMBER;
    process.env.SUPPORT_WHATSAPP_NUMBER = '+91 90000 00000';
    try {
      for (const app of ['customer_app', 'customer_web']) {
        const config = (await call('GET', `/api/v1/app-config/${app}`)).json().data.config;
        const published = (await prisma.appConfig.findUnique({ where: { app: app.toUpperCase() as any } }))?.publishedConfig as any;
        expect(config.support.whatsapp).toBe(published?.support?.whatsapp || '+91 90000 00000');
      }
    } finally {
      if (saved === undefined) delete process.env.SUPPORT_WHATSAPP_NUMBER; else process.env.SUPPORT_WHATSAPP_NUMBER = saved;
    }
  });

  it('lists what happened to the customer own bookings, and nobody else', async () => {
    const res = await call('GET', '/api/v1/customer/notifications');
    expect(res.statusCode).toBe(200);
    const items = res.json().data;
    expect(items.length).toBeGreaterThan(0);
    const ids = new Set((await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id));
    expect(items.every((n: any) => ids.has(n.bookingId))).toBe(true);
    expect(items.map((n: any) => n.kind)).toEqual(expect.arrayContaining(['CANCELLED', 'REFUND']));
    matchFixture('notifications', res.json());
    const worker = { authorization: `Bearer ${signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600)}` };
    expect((await app.inject({ method: 'GET', url: '/api/v1/customer/notifications', headers: worker })).statusCode).toBe(403);
  });
});
