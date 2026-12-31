// G06/G07: no online booking while online payments are off, no online order over an unconfirmed cash claim
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { uniqueCode, uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
const FLAG = 'online_payments_enabled';

describe('cash-only gates (real DB)', () => {
  let token: string, bookingId: string;
  let flagBefore: { enabled: boolean } | null;
  const post = (url: string, payload: object) =>
    app.inject({ method: 'POST', url, headers: { authorization: `Bearer ${token}` }, payload });
  const setOnline = (enabled: boolean) => prisma.featureFlag.upsert({
    where: { key: FLAG }, update: { enabled }, create: { key: FLAG, enabled, category: 'PAYMENT', label: 'Online Payments' }
  });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    flagBefore = await prisma.featureFlag.findUnique({ where: { key: FLAG } });
    const c = await prisma.user.create({
      data: { phone: uniquePhone(), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Cash Customer', referralCode: uniqueCode('CO') } } },
      include: { customerProfile: true }
    });
    const w = await prisma.user.create({
      data: { phone: uniquePhone(), role: 'WORKER', workerProfile: { create: { fullName: 'Cash Worker', verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    token = signJwt({ userId: c.id, role: 'CUSTOMER' }, getEnv().JWT_SECRET);
    const address = await prisma.address.create({
      data: { customerId: c.customerProfile!.id, label: 'HOME', houseFlat: '1', streetArea: 'Test Road', city: 'Gwalior', pincode: '474001', latitude: 26.2183, longitude: 78.1828 }
    });
    const start = new Date(Date.now() + 86_400_000);
    const booking = await prisma.booking.create({
      data: {
        bookingReference: uniqueCode('COB'), customerId: c.customerProfile!.id, addressId: address.id, workerId: w.workerProfile!.id,
        status: 'COMPLETED', scheduledStartTime: start, scheduledEndTime: new Date(start.getTime() + 3_600_000), subtotalPaise: 50000n, totalPaise: 50000n
      }
    });
    bookingId = booking.id;
  }, 60000);

  afterAll(async () => {
    if (flagBefore) await setOnline(flagBefore.enabled);
    else await prisma.featureFlag.deleteMany({ where: { key: FLAG } });
    await prisma.cashCollection.deleteMany({ where: { bookingId } });
    await prisma.payment.deleteMany({ where: { bookingId } });
    await prisma.auditLog.deleteMany({ where: { entityId: bookingId } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('refuses a booking that would need online payment while it is off', async () => {
    await setOnline(false);
    const body = {
      items: [{ serviceId: '00000000-0000-4000-8000-000000000000', quantity: 1 }],
      addressId: '00000000-0000-4000-8000-000000000001',
      scheduledStartTime: new Date(Date.now() + 2 * 86_400_000).toISOString()
    };
    for (const paymentMethod of [undefined, 'ONLINE']) {
      const res = await post('/api/v1/bookings', { ...body, paymentMethod });
      expect(res.json().error?.code, res.body).toBe('PAYMENTS_SUSPENDED');
    }
    const cash = await post('/api/v1/bookings', { ...body, paymentMethod: 'COD' });
    expect(cash.json().error?.code, cash.body).not.toBe('PAYMENTS_SUSPENDED');
  });

  const ORDER_ROUTES = ['/api/v1/payments/create-order', '/api/v1/payments/razorpay/order', '/api/v1/payments/retry'];
  const withKey = (url: string, key: string) => app.inject({
    method: 'POST', url, headers: { authorization: `Bearer ${token}`, 'idempotency-key': key }, payload: { bookingId }
  });

  it('still takes online payment for a finished cash job the customer has not claimed to have paid', async () => {
    await setOnline(true);
    const worker = (await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } })).workerId!;
    // what completing a pay-after-service job leaves behind
    await prisma.cashCollection.create({ data: { bookingId, workerId: worker, amountPaise: 50000, status: 'PENDING_CONFIRMATION' } });

    const open = await withKey('/api/v1/payments/create-order', `co-${bookingId}`);
    expect([200, 201], open.body).toContain(open.statusCode);
  });

  it('opens or replays no online order once the customer says they paid in cash', async () => {
    await prisma.auditLog.create({ data: { action: 'CUSTOMER_CASH_HANDOVER_REQUESTED', entityType: 'Booking', entityId: bookingId } });

    for (const url of ORDER_ROUTES) {
      const res = await post(url, { bookingId });
      expect(res.statusCode, `${url} ${res.body}`).toBe(409);
      expect(res.json().error.code).toBe('CASH_CLAIM_PENDING');
    }
    const replay = await withKey('/api/v1/payments/create-order', `co-${bookingId}`);
    expect(replay.json().error?.code, replay.body).toBe('CASH_CLAIM_PENDING');
    expect(await prisma.payment.count({ where: { bookingId } })).toBe(1);
  });

  it('replays no order once the cash is confirmed, or for another booking', async () => {
    await prisma.cashCollection.update({ where: { bookingId }, data: { status: 'CONFIRMED' } });
    const paid = await withKey('/api/v1/payments/create-order', `co-${bookingId}`);
    expect(paid.json().error?.code, paid.body).toBe('ALREADY_PAID');

    const other = await app.inject({
      method: 'POST', url: '/api/v1/payments/create-order', headers: { authorization: `Bearer ${token}`, 'idempotency-key': `co-${bookingId}` },
      payload: { bookingId: '00000000-0000-4000-8000-000000000009' }
    });
    expect(other.body).not.toContain('gatewayOrderId');
    await prisma.cashCollection.update({ where: { bookingId }, data: { status: 'PENDING_CONFIRMATION' } });
  });

  it('gives no order from any route while online payments are off, not even a replayed one', async () => {
    await setOnline(false);
    for (const url of ORDER_ROUTES) {
      expect((await post(url, { bookingId })).statusCode, url).toBe(503);
    }
    expect((await withKey('/api/v1/payments/create-order', `co-${bookingId}`)).statusCode).toBe(503);
  });
});
