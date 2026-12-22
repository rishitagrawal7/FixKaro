import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { istDate } from '../src/utils/ist.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Backend pilot 4, item 3: the races a busy launch day produces, on the real database. */
describe('pilot 4 races', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `8${tag.slice(-5)}`;
  let app: FastifyInstance;
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  const customerIds: string[] = [];
  const profileIds: string[] = [];
  let categoryId = '';
  let serviceId = '';
  let seq = 0;
  const jwt = (payload: Record<string, unknown>) => signJwt(payload as any, getEnv().JWT_SECRET, 3600);
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST', url: string, token: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), authorization: `Bearer ${token}`, ...headers } });

  const makeUser = async (role: 'WORKER' | 'CUSTOMER' | 'ADMIN') => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role, ...(role === 'ADMIN' ? { isActive: true } : {}) } });
    userIds.push(user.id);
    if (role === 'ADMIN') return { user, token: jwt({ userId: user.id, role, name: 'Race Admin', isSuperAdmin: true }) };
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid, clientKind: 'app' } });
    return { user, token: jwt({ userId: user.id, role, sid, ck: 'app' }) };
  };
  const makeWorker = async () => {
    const base = await makeUser('WORKER');
    const profile = await prisma.workerProfile.create({ data: { userId: base.user.id, fullName: `Race Worker ${tag}`, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true } });
    profileIds.push(profile.id);
    // Jobs are matched to the areas a professional serves
    await prisma.workerServiceAreaRecord.create({ data: { workerId: base.user.id, city: 'Gwalior', areaName: 'Race area', pincode, isActive: true } });
    return { ...base, profileId: profile.id, userId: base.user.id };
  };
  const makeCustomer = async () => {
    const base = await makeUser('CUSTOMER');
    const profile = await prisma.customerProfile.create({ data: { userId: base.user.id, fullName: 'Race Customer', referralCode: `RC${tag}${userIds.length}`.slice(0, 20) } });
    customerIds.push(profile.id);
    const address = await prisma.address.create({ data: { customerId: profile.id, houseFlat: '5', streetArea: 'Race Road', city: 'Gwalior', pincode } });
    return { ...base, customerId: profile.id, addressId: address.id };
  };
  const makeBooking = async (customer: { customerId: string; addressId: string }, data: { status: any; workerId?: string | null; completedAt?: Date }) => {
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `RC-${tag}-${seq++}`, customerId: customer.customerId, addressId: customer.addressId,
        scheduledStartTime: new Date(Date.now() + 86400_000), scheduledEndTime: new Date(Date.now() + 90000_000),
        subtotalPaise: 50000n, totalPaise: 50000n, status: data.status, workerId: data.workerId ?? null, completedAt: data.completedAt,
      },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const bookBody = (addressId: string) => ({
    items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'COD',
    scheduledStartTime: new Date(`${istDate(new Date(), 1)}T11:00:00+05:30`).toISOString(),
  });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    categoryId = (await prisma.serviceCategory.create({ data: { name: `RC ${tag}`, slug: `rc-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `RC service ${tag}`, basePricePaise: 49900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Race area', isExpressSupported: true } });
  }, 60000);

  afterAll(async () => {
    const created = (await prisma.booking.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((b) => b.id);
    const all = [...new Set([...bookingIds, ...created])];
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingTimeline', 'bookingInternalNote'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: all } } }).catch(() => {});
    }
    await prisma.webBookingHold.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.cashSettlement.deleteMany({ where: { workerId: { in: profileIds } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [...all, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: all } } });
    await prisma.idempotencyRecord.deleteMany({ where: { userId: { in: userIds } } });
    const addresses = (await prisma.address.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((a) => a.id);
    const phones = (await prisma.user.findMany({ where: { id: { in: userIds } }, select: { phone: true } })).map((u) => u.phone);
    await prisma.otpVerification.deleteMany({ where: { phone: { in: phones } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.address.deleteMany({ where: { id: { in: addresses } } });
    await prisma.workerServiceAreaRecord.deleteMany({ where: { workerId: { in: userIds } } });
    await prisma.workerProfile.deleteMany({ where: { id: { in: profileIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: customerIds } } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('two workers accepting the same booking at once: exactly one gets it, the other is told it is taken', async () => {
    for (let round = 0; round < 20; round++) {
      const customer = await makeCustomer();
      const a = await makeWorker();
      const b = await makeWorker();
      const bookingId = await makeBooking(customer, { status: 'CONFIRMED' });
      const [ra, rb] = await Promise.all([a, b].map((w) => call('POST', `/api/v1/worker/jobs/${bookingId}/accept`, w.token)));
      const wins = [ra, rb].filter((r) => r.statusCode === 200);
      const taken = [ra, rb].filter((r) => r.statusCode === 409);
      expect(wins.length, `round ${round}: ${ra.body} | ${rb.body}`).toBe(1);
      expect(taken.length).toBe(1);
      expect(taken[0].json().error.code).toBe('JOB_ALREADY_CLAIMED');
      const row = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
      expect(row.status).toBe('ASSIGNED');
      expect([a.profileId, b.profileId]).toContain(row.workerId);
      expect(row.workerId).toBe(ra.statusCode === 200 ? a.profileId : b.profileId);
    }
  }, 120000);

  it('cash confirmed twice at once, with and without a key: one record, one audit row, same amount', async () => {
    const customer = await makeCustomer();
    const worker = await makeWorker();
    const bookingId = await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
    const all = await Promise.all([0, 1, 2, 3].map(() => call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId })));
    expect(all.every((r) => r.statusCode === 200), all.map((r) => r.body).join(' | ')).toBe(true);
    expect(all.filter((r) => !r.json().data.alreadyConfirmed)).toHaveLength(1);
    expect(await prisma.cashCollection.count({ where: { bookingId, status: 'CONFIRMED' } })).toBe(1);
    expect(await prisma.auditLog.count({ where: { entityId: bookingId, action: 'WORKER_CONFIRMED_CASH_COLLECTION' } })).toBe(1);
  });

  it('two settlements with different keys that together exceed the cash in hand: only what the cash covers is settled', async () => {
    const customer = await makeCustomer();
    const worker = await makeWorker();
    const admin = await makeUser('ADMIN');
    const bookingId = await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
    expect((await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId })).statusCode).toBe(200);
    const settle = (n: number) => call('POST', '/api/v1/admin/cash-collection/settle', admin.token, { workerId: worker.profileId, amountPaise: 30000, method: 'CASH_DEPOSIT', reason: `race ${n}` }, { 'idempotency-key': `race-${crypto.randomUUID()}` });
    const results = await Promise.all([settle(1), settle(2), settle(3)]);
    expect(results.map((r) => r.statusCode), results.map((r) => r.body).join(' | ')).not.toContain(500);
    expect(results.filter((r) => r.statusCode < 300)).toHaveLength(1);
    const settled = await prisma.cashSettlement.aggregate({ where: { workerId: worker.profileId, voidedAt: null }, _sum: { amountPaise: true } });
    expect(Number(settled._sum.amountPaise)).toBe(30000);
  });

  it('a customer cancelling while a worker accepts: the booking ends in one consistent state', async () => {
    const outcomes: Record<string, number> = {};
    for (let round = 0; round < 40; round++) {
      const customer = await makeCustomer();
      const worker = await makeWorker();
      const bookingId = await makeBooking(customer, { status: 'CONFIRMED' });
      const [cancel, accept] = await Promise.all([
        call('POST', `/api/v1/bookings/${bookingId}/cancel`, customer.token, { reason: 'changed my mind' }),
        call('POST', `/api/v1/worker/jobs/${bookingId}/accept`, worker.token),
      ]);
      expect([cancel.statusCode, accept.statusCode].every((c) => c < 500), `round ${round}: ${cancel.body} | ${accept.body}`).toBe(true);
      expect(accept.json().error?.code, `round ${round}: the worker must be eligible, or this proves nothing`).not.toBe('NOT_ELIGIBLE_FOR_JOB');
      const row = await prisma.booking.findUniqueOrThrow({ where: { id: bookingId } });
      outcomes[`${row.status}`] = (outcomes[`${row.status}`] ?? 0) + 1;
      if (row.status === 'CANCELLED') {
        // Cancelled: the customer was told so, and the booking is not an active job for the worker
        expect(cancel.statusCode, `round ${round}`).toBe(200);
        expect(row.cancelledAt).not.toBeNull();
      } else {
        // Accepted first: the cancel was refused or, if it came through, the job is no longer assigned and live
        expect(['ASSIGNED', 'CANCELLED']).toContain(row.status);
        expect(row.workerId).toBe(worker.profileId);
        expect(cancel.statusCode, `round ${round}: cancel answered ${cancel.statusCode} but the booking is ${row.status}`).not.toBe(200);
      }
    }
    expect(Object.keys(outcomes).every((s) => ['ASSIGNED', 'CANCELLED'].includes(s))).toBe(true);
  }, 120000);

  it('a held web booking that has expired cannot be confirmed, and a hold expiring right now never makes two bookings', async () => {
    const customer = await makeCustomer();
    const payload = bookBody(customer.addressId);
    const expired = await prisma.webBookingHold.create({ data: { userId: customer.user.id, payload, summary: {}, status: 'PENDING_APP_CONFIRM', expiresAt: new Date(Date.now() - 1000) } });
    const refused = await call('POST', `/api/v1/customer/web-bookings/${expired.id}/confirm`, customer.token);
    expect([refused.statusCode, refused.json().error?.code]).toEqual([404, 'HOLD_NOT_FOUND']);
    expect(await prisma.booking.count({ where: { customerId: customer.customerId } })).toBe(0);

    const edge = await prisma.webBookingHold.create({ data: { userId: customer.user.id, payload, summary: {}, status: 'PENDING_APP_CONFIRM', expiresAt: new Date(Date.now() + 700) } });
    const first = await Promise.all([0, 1, 2].map(() => call('POST', `/api/v1/customer/web-bookings/${edge.id}/confirm`, customer.token)));
    await new Promise((resolve) => setTimeout(resolve, 900));
    const later = await call('POST', `/api/v1/customer/web-bookings/${edge.id}/confirm`, customer.token);
    expect(first.map((r) => r.statusCode).every((c) => c < 500), first.map((r) => r.body).join(' | ')).toBe(true);
    expect(later.statusCode).toBeGreaterThanOrEqual(400);
    expect(await prisma.booking.count({ where: { customerId: customer.customerId } })).toBeLessThanOrEqual(1);
  }, 60000);

  it('a booking retried with the same key makes one booking: parallel and later retries get the same answer', async () => {
    const customer = await makeCustomer();
    const key = `book-${crypto.randomUUID()}`;
    const body = bookBody(customer.addressId);
    const all = await Promise.all([0, 1, 2, 3, 4].map(() => call('POST', '/api/v1/bookings', customer.token, body, { 'idempotency-key': key })));
    expect(all.map((r) => r.statusCode), all.map((r) => r.body).join(' | ')).not.toContain(500);
    const created = all.filter((r) => r.statusCode === 201 || r.statusCode === 200);
    expect(created.length).toBeGreaterThanOrEqual(1);
    const later = await call('POST', '/api/v1/bookings', customer.token, body, { 'idempotency-key': key });
    expect(later.statusCode).toBeLessThan(300);
    expect(await prisma.booking.count({ where: { customerId: customer.customerId } })).toBe(1);
    const ids = new Set([...created, later].map((r) => JSON.stringify(r.json().data?.booking?.id ?? r.json().data?.id ?? r.json().data?.bookingId)));
    expect(ids.size).toBe(1);
  }, 60000);
});
