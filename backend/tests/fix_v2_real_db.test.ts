import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { isUnacceptedOffer } from '../src/services/worker-dispatch.service.js';
import * as gatewayModule from '../src/services/razorpay.service.js';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import * as workerController from '../src/controllers/worker.controller.js';
import { reassignBookingToNextCandidate } from '../src/services/worker-dispatch.service.js';
import { getBookingWorkerLocationAndEta } from '../src/services/location-distance.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** V2 (C-T01..C-T04): unassign works; a founder reassign is checked, announced and not undone. */
describe('fix v2', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const userIds: string[] = [];
  let app: FastifyInstance;
  let customerId = '';
  let addressId = '';
  let founder = '';
  let founderId = '';
  let seq = 0;

  const call = (url: string, payload: object) =>
    app.inject({ method: 'POST', url, payload, headers: { authorization: `Bearer ${founder}`, 'x-forwarded-for': `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.11` } });
  const makeUser = async (role: any) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role, isActive: true } });
    userIds.push(user.id);
    return user.id;
  };
  const makeWorker = async () => {
    const userId = await makeUser('WORKER');
    const profile = await prisma.workerProfile.create({ data: { userId, fullName: 'V2 Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } as any });
    return { id: profile.id, userId };
  };
  // Each booking has its own day, so one test's jobs never collide with another's
  const makeBooking = async (status: any, workerId: string | null, day = ++seq) => {
    const start = new Date(Date.now() + day * 86400_000);
    const booking = await prisma.booking.create({
      data: { bookingReference: `V2-${tag}-${++seq}`, customerId, addressId, workerId, status, scheduledStartTime: start,
        scheduledEndTime: new Date(start.getTime() + 3600_000), subtotalPaise: 50000n, totalPaise: 50000n },
    });
    return booking.id;
  };
  const read = (id: string) => prisma.booking.findUniqueOrThrow({ where: { id } });
  const reassign = (id: string, workerId: string) => call(`/api/v1/admin/bookings-center/${id}/reassign`, { workerId, reason: 'v2 test' });

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const adminId = await makeUser('ADMIN');
    founderId = adminId;
    const role = await prisma.role.upsert({ where: { name: 'SUPER_ADMIN' }, update: {}, create: { name: 'SUPER_ADMIN', description: 'founder' } });
    const profile = await prisma.adminUser.create({ data: { userId: adminId, fullName: 'V2 Founder', department: 'V2' } });
    await prisma.adminUserRole.create({ data: { adminUserId: profile.id, roleId: role.id } });
    founder = signJwt({ userId: adminId, role: 'SUPER_ADMIN', isSuperAdmin: true } as any, getEnv().JWT_SECRET, 3600);
    const userId = await makeUser('CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId, fullName: 'V2 Customer', referralCode: `V2${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'V2 Road', city: 'Gwalior', pincode: '474001' } })).id;
  });

  afterAll(async () => {
    // Leftover bookings would slow the scheduled-job tests that scan the whole table
    const mine = { bookingId: { in: (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id) } };
    await prisma.bookingTimeline.deleteMany({ where: mine });
    await prisma.cashCollection.deleteMany({ where: mine });
    await prisma.booking.deleteMany({ where: { customerId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it.each(['ASSIGNED', 'WORKER_EN_ROUTE'])('unassigns a %s booking and tells the professional', async (status) => {
    const worker = await makeWorker();
    const id = await makeBooking(status, worker.id);
    const push = vi.spyOn(workerController, 'sendFcmNotificationToWorker').mockResolvedValue(undefined as any);
    const res = await call(`/api/v1/admin/bookings/${id}/unassign`, { reason: 'v2 test' });
    expect(res.statusCode, res.body).toBe(200);
    expect(await read(id)).toMatchObject({ status: 'ASSIGNING_WORKER', workerId: null });
    expect(push.mock.calls.map((c) => c[0])).toEqual([worker.userId]);
    push.mockRestore();
  });

  it('after an unassign the job is open again and the removed professional is off it', async () => {
    const worker = await makeWorker();
    const id = await makeBooking('WORKER_EN_ROUTE', worker.id);
    await prisma.auditLog.create({ data: { actorId: worker.userId, action: 'WORKER_ACCEPTED_JOB', entityType: 'Booking', entityId: id, newState: { workerUserId: worker.userId } } });
    workerController.claimedJobIds.add(id);
    expect((await call(`/api/v1/admin/bookings/${id}/unassign`, {})).statusCode).toBe(200);
    expect(workerController.claimedJobIds.has(id)).toBe(false);
    const tracking = await getBookingWorkerLocationAndEta(prisma, id, founderId, 'ADMIN');
    expect(JSON.stringify(tracking)).not.toContain(worker.userId);
    expect(tracking).toMatchObject({ isAssigned: false });
  });

  it('a founder booking made before the audit record was saved can still be assigned', async () => {
    const worker = await makeWorker();
    const id = await makeBooking('CREATED', null);
    await prisma.bookingTimeline.create({ data: { bookingId: id, status: 'CREATED', actorName: 'Founder', action: 'CREATED_ON_BEHALF' } as any });
    const res = await reassign(id, worker.id);
    expect(res.statusCode, res.body).toBe(200);
  });

  it('does not unassign once work has started', async () => {
    const worker = await makeWorker();
    const id = await makeBooking('WORK_IN_PROGRESS', worker.id);
    expect((await call(`/api/v1/admin/bookings/${id}/unassign`, {})).statusCode).toBe(409);
    expect((await read(id)).workerId).toBe(worker.id);
  });

  it('reassign notifies both professionals and the offer timer does not undo it', async () => {
    const [first, second] = [await makeWorker(), await makeWorker()];
    const id = await makeBooking('ASSIGNED', first.id);
    // The first professional only had an offer, which the timer would otherwise move on
    await prisma.auditLog.create({ data: { action: 'WORKER_DISPATCH_ASSIGNED', entityType: 'Booking', entityId: id, newState: {} } });
    const push = vi.spyOn(workerController, 'sendFcmNotificationToWorker').mockResolvedValue(undefined as any);
    const res = await reassign(id, second.id);
    expect(res.statusCode, res.body).toBe(200);
    expect(push.mock.calls.map((c) => c[0]).sort()).toEqual([first.userId, second.userId].sort());
    push.mockRestore();
    await reassignBookingToNextCandidate(prisma, id, 'ASSIGNMENT_TIMEOUT');
    expect(await read(id)).toMatchObject({ status: 'ASSIGNED', workerId: second.id });
  });

  it.each(['WORK_IN_PROGRESS', 'PENDING_PAYMENT', 'CREATED'])('refuses to reassign a %s booking', async (status) => {
    const [first, second] = [await makeWorker(), await makeWorker()];
    const id = await makeBooking(status, first.id);
    expect((await reassign(id, second.id)).statusCode).toBe(400);
    expect((await read(id)).workerId).toBe(first.id);
  });

  it('refuses a professional who is busy at that time', async () => {
    const [first, second] = [await makeWorker(), await makeWorker()];
    await prisma.workerProfile.update({ where: { id: second.id }, data: { maxConcurrentJobs: 1 } });
    const id = await makeBooking('ASSIGNED', first.id, 40);
    await makeBooking('ASSIGNED', second.id, 40);
    const res = await reassign(id, second.id);
    expect(res.statusCode, res.body).toBe(409);
    expect((await read(id)).workerId).toBe(first.id);
  });

  it('only the assigned professional can decline or accept an admin-assigned job', async () => {
    const holder = await makeWorker();
    const other = await makeWorker();
    const id = await makeBooking('ASSIGNED', null);
    const moved = await call(`/api/v1/admin/bookings/${id}/override`, { action: 'REASSIGN_WORKER', reason: 'v2 test', payload: { workerId: holder.id } });
    expect(moved.statusCode, moved.body).toBe(200);
    const as = async (userId: string, action: string) => {
      const sid = crypto.randomUUID();
      await prisma.refreshToken.create({ data: { userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
      const token = signJwt({ userId, role: 'WORKER', sid, ck: 'app' } as any, getEnv().JWT_SECRET, 3600);
      return app.inject({ method: 'POST', url: `/api/v1/worker/jobs/${id}/${action}`, payload: { reason: 'v2 test' }, headers: { authorization: `Bearer ${token}` } });
    };
    const declined = await as(other.userId, 'decline');
    expect(declined.statusCode, declined.body).toBe(403);
    expect((await read(id)).workerId).toBe(holder.id);
    const accepted = await as(holder.userId, 'accept');
    expect(accepted.statusCode, accepted.body).toBe(200);
  });

  it('tells the professional about an admin cancel, an override reassign and a customer cancel', async () => {
    const first = await makeWorker();
    const second = await makeWorker();
    const push = vi.spyOn(workerController, 'sendFcmNotificationToWorker').mockResolvedValue(undefined as any);
    const told = () => push.mock.calls.splice(0).map((c) => [c[0], (c[1] as any).data.type]);

    const moved = await makeBooking('ASSIGNED', first.id);
    const override = await call(`/api/v1/admin/bookings/${moved}/override`, { action: 'REASSIGN_WORKER', reason: 'v2 test', payload: { workerId: second.id } });
    expect(override.statusCode, override.body).toBe(200);
    expect(told()).toEqual([[first.userId, 'JOB_REMOVED'], [second.userId, 'JOB_ASSIGNED']]);
    // The offer timer must not take it back
    expect(await isUnacceptedOffer(prisma, moved)).toBe(false);

    const cancelled = await call(`/api/v1/admin/bookings-center/${moved}/cancel`, { reason: 'v2 test', refundChoice: 'NONE' });
    expect(cancelled.statusCode, cancelled.body).toBe(200);
    expect(told()).toEqual([[second.userId, 'JOB_CANCELLED']]);

    const own = await makeBooking('ASSIGNED', first.id);
    const customer = await prisma.customerProfile.findUniqueOrThrow({ where: { id: customerId } });
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: customer.userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
    const token = signJwt({ userId: customer.userId, role: 'CUSTOMER', sid, ck: 'app' } as any, getEnv().JWT_SECRET, 3600);
    const res = await app.inject({ method: 'POST', url: `/api/v1/bookings/${own}/cancel`, payload: { reason: 'v2 test' }, headers: { authorization: `Bearer ${token}` } });
    expect(res.statusCode, res.body).toBe(200);
    expect(told()).toEqual([[first.userId, 'JOB_CANCELLED']]);

    // ...also when the refund then fails at the gateway
    const paid = await makeBooking('ASSIGNED', first.id);
    await prisma.payment.create({ data: { bookingId: paid, amountPaise: 50000n, status: 'CAPTURED', gateway: 'RAZORPAY', gatewayOrderId: `v2o_${tag}`, gatewayPaymentId: `v2p_${tag}` } });
    const gateway = vi.spyOn(gatewayModule, 'getPaymentGateway').mockReturnValue({ createRefund: async () => { throw new Error('timeout'); } } as any);
    const failed = await app.inject({ method: 'POST', url: `/api/v1/bookings/${paid}/cancel`, payload: { reason: 'v2 test' }, headers: { authorization: `Bearer ${token}` } });
    gateway.mockRestore();
    expect(failed.statusCode, failed.body).toBeGreaterThanOrEqual(400);
    expect(told()).toEqual([[first.userId, 'JOB_CANCELLED']]);
    for (const table of [prisma.financialLedger, prisma.paymentRefund, prisma.payment] as any[]) await table.deleteMany({ where: { bookingId: paid } });
    push.mockRestore();
  });
});
