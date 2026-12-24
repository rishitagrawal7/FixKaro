import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** V1 (PJ-02, PJ-11): each fails on the old code. */
describe('fix v1', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  let app: FastifyInstance;
  let customerId = '';
  let addressId = '';
  let customer = '';
  let workerId = '';
  let workerUserId = '';
  let seq = 0;

  const call = (url: string, payload: object) =>
    app.inject({ method: 'POST', url, payload, headers: { authorization: `Bearer ${customer}`, 'x-forwarded-for': `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.9` } });
  const makeUser = async (role: 'CUSTOMER' | 'WORKER') => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role, isActive: true } });
    userIds.push(user.id);
    return user.id;
  };
  const makeBooking = async (status: any) => {
    const booking = await prisma.booking.create({
      data: { bookingReference: `V1-${tag}-${seq++}`, customerId, addressId, workerId, status, scheduledStartTime: new Date(Date.now() + 86400_000),
        scheduledEndTime: new Date(Date.now() + 90000_000), subtotalPaise: 50000n, totalPaise: 50000n },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const userId = await makeUser('CUSTOMER');
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
    customer = signJwt({ userId, role: 'CUSTOMER', sid, ck: 'app' } as any, getEnv().JWT_SECRET, 3600);
    customerId = (await prisma.customerProfile.create({ data: { userId, fullName: 'V1 Customer', referralCode: `V1${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'V1 Road', city: 'Gwalior', pincode: '474001' } })).id;
    workerUserId = await makeUser('WORKER');
    workerId = (await prisma.workerProfile.create({ data: { userId: workerUserId, fullName: 'V1 Worker' } })).id;
  });

  afterAll(async () => {
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: bookingIds } } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('PJ-02: a customer cannot cancel once the professional has arrived', async () => {
    const id = await makeBooking('WORKER_EN_ROUTE');
    await prisma.auditLog.create({ data: { actorId: workerUserId, action: 'WORKER_ARRIVED', entityType: 'Booking', entityId: id, newState: {} } });
    const res = await call(`/api/v1/bookings/${id}/cancel`, { reason: 'changed my mind' });
    expect(res.statusCode, res.body).toBe(400);
    expect(res.json().error.code).toBe('CANCELLATION_NOT_ALLOWED');
    expect((await prisma.booking.findUniqueOrThrow({ where: { id } })).status).toBe('WORKER_EN_ROUTE');
  });

  it('PJ-02: nor reschedule after arrival, which would make the arrival stale and allow the cancel', async () => {
    const id = await makeBooking('ASSIGNED');
    await prisma.auditLog.create({ data: { actorId: workerUserId, action: 'WORKER_ARRIVED', entityType: 'Booking', entityId: id, newState: {} } });
    const res = await call(`/api/v1/bookings/${id}/reschedule`, { newStartTime: new Date(Date.now() + 3 * 86400_000).toISOString() });
    expect(res.statusCode, res.body).toBe(400);
    expect(res.json().error.code).toBe('RESCHEDULE_NOT_ALLOWED');
  });

  it('PJ-11: two taps at once before completion record one handover', async () => {
    const id = await makeBooking('WORK_IN_PROGRESS');
    const both = await Promise.all([1, 2].map(() => call('/api/v1/cash-collections/request', { bookingId: id })));
    expect(both.map((r) => r.statusCode)).toEqual([200, 200]);
    expect(await prisma.auditLog.count({ where: { entityId: id, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED' } })).toBe(1);
  });

  it('PJ-11: "I paid cash" is recorded once, though completion already made the pending row', async () => {
    const id = await makeBooking('COMPLETED');
    await prisma.cashCollection.create({ data: { bookingId: id, workerId, amountPaise: 50000, status: 'PENDING_CONFIRMATION' } });
    for (let i = 0; i < 2; i++) {
      const res = await call('/api/v1/cash-collections/request', { bookingId: id });
      expect(res.statusCode, res.body).toBe(200);
    }
    expect(await prisma.auditLog.count({ where: { entityId: id, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED' } })).toBe(1);
  });
});
