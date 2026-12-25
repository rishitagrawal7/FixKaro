import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { runAssignmentTimeoutJob } from '../src/jobs/scheduler.js';
import { findEligibleWorkersForBooking, reassignBookingToNextCandidate } from '../src/services/worker-dispatch.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** V3 (C-T07, C-T08, PJ-04): each fails on the old code. */
describe('fix v3', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `4${tag.slice(-5)}`;
  const userIds: string[] = [];
  let app: FastifyInstance;
  let customerId = '';
  let addressId = '';
  let admin = '';
  let seq = 0;
  const MINUTE = 60_000;

  const headers = (token: string) => ({ authorization: `Bearer ${token}`, 'x-forwarded-for': `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.13` });
  const makeUser = async (role: any) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role, isActive: true } });
    userIds.push(user.id);
    return user.id;
  };
  const makeBooking = async (data: Record<string, unknown>) => {
    const start = (data.scheduledStartTime as Date) ?? new Date(Date.now() + 86400_000);
    const booking = await prisma.booking.create({
      data: { bookingReference: `V3-${tag}-${seq++}`, customerId, addressId, status: 'CONFIRMED', subtotalPaise: 50000n, totalPaise: 50000n,
        ...data, scheduledStartTime: start, scheduledEndTime: new Date(start.getTime() + 60 * MINUTE) } as any,
    });
    return booking.id;
  };
  const statusOf = async (id: string) => (await prisma.booking.findUniqueOrThrow({ where: { id } })).status;
  const alertIds = async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/alerts', headers: headers(admin) });
    const data = res.json().data;
    return (data.alerts ?? data).filter((a: any) => a.type === 'BOOKING_UNCLAIMED').map((a: any) => a.bookingId);
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const adminId = await makeUser('ADMIN');
    admin = signJwt({ userId: adminId, role: 'ADMIN' } as any, getEnv().JWT_SECRET, 3600);
    const userId = await makeUser('CUSTOMER');
    customerId = (await prisma.customerProfile.create({ data: { userId, fullName: 'V3 Customer', referralCode: `V3${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, houseFlat: '1', streetArea: 'V3 Road', city: 'Gwalior', pincode } })).id;
  });

  afterAll(async () => {
    // Leftover bookings would slow the scheduled-job tests that scan the whole table
    const mine = { bookingId: { in: (await prisma.booking.findMany({ where: { customerId }, select: { id: true } })).map((b) => b.id) } };
    await prisma.bookingTimeline.deleteMany({ where: mine });
    await prisma.booking.deleteMany({ where: { customerId } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('C-T07: a pay-after-service booking is offered once unclaimed for 5 minutes, not before', async () => {
    // A start just behind now puts both first in the queue the job works through
    const scheduledStartTime = new Date(Date.now() - 115 * MINUTE);
    const fresh = await makeBooking({ scheduledStartTime });
    const waiting = await makeBooking({ scheduledStartTime, updatedAt: new Date(Date.now() - 6 * MINUTE) });
    await runAssignmentTimeoutJob(prisma);
    expect(await statusOf(fresh)).toBe('CONFIRMED');
    expect(await statusOf(waiting)).not.toBe('CONFIRMED');
  });

  it('never offers a job whose time is long past, or one more than a day away', async () => {
    const updatedAt = new Date(Date.now() - 6 * MINUTE);
    const stale = await makeBooking({ scheduledStartTime: new Date(Date.now() - 180 * MINUTE), updatedAt });
    const far = await makeBooking({ scheduledStartTime: new Date(Date.now() + 3 * 86400_000), updatedAt });
    await runAssignmentTimeoutJob(prisma);
    expect(await statusOf(stale)).toBe('CONFIRMED');
    expect(await statusOf(far)).toBe('CONFIRMED');
  });

  it('C-T08: the founder is alerted once, after 15 minutes or when no professional is left', async () => {
    const scheduledStartTime = new Date(Date.now() - 23 * 60 * MINUTE);
    const recent = await makeBooking({ scheduledStartTime, createdAt: new Date(Date.now() - 10 * MINUTE) });
    const old = await makeBooking({ scheduledStartTime, createdAt: new Date(Date.now() - 16 * MINUTE) });
    const noCandidate = await makeBooking({ scheduledStartTime, status: 'ASSIGNING_WORKER' });
    const ids = await alertIds();
    expect(ids.filter((id: string) => id === old)).toHaveLength(1);
    expect(ids).toContain(noCandidate);
    expect(ids).not.toContain(recent);
  });

  it('a reassigned offer skips a professional at the cash-hold limit', async () => {
    const area = `5${tag.slice(-5)}`;
    const address = await prisma.address.create({ data: { customerId, houseFlat: '2', streetArea: 'V3 Cash', city: `V3City${tag}`, pincode: area } });
    const worker = async (ratingAvg: number) => {
      const userId = await makeUser('WORKER');
      return prisma.workerProfile.create({ data: { userId, fullName: 'V3 Cash', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true, pincode: area, ratingAvg } as any });
    };
    const holding = await worker(5);
    const free = await worker(4);
    const done = await makeBooking({ status: 'COMPLETED', workerId: holding.id, addressId: address.id });
    await prisma.cashCollection.create({ data: { bookingId: done, workerId: holding.id, amountPaise: 100_000_000, status: 'PENDING_CONFIRMATION' } });
    const job = await makeBooking({ status: 'ASSIGNING_WORKER', addressId: address.id, scheduledStartTime: new Date(Date.now() + 8 * 60 * MINUTE) });
    await reassignBookingToNextCandidate(prisma, job, 'ASSIGNMENT_TIMEOUT');
    const after = await prisma.booking.findUniqueOrThrow({ where: { id: job } });
    await prisma.cashCollection.deleteMany({ where: { bookingId: done } });
    expect(after.workerId).not.toBe(holding.id);
    expect(after.workerId).toBe(free.id);
  }, 180000);

  it('PJ-04: a job tomorrow does not make a professional busy today; an overlapping one does', async () => {
    const userId = await makeUser('WORKER');
    const worker = await prisma.workerProfile.create({ data: { userId, fullName: 'V3 Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true, pincode } as any });
    const today = new Date(Date.now() + 3 * 60 * MINUTE);
    const wanted = await makeBooking({ scheduledStartTime: today });
    await makeBooking({ scheduledStartTime: new Date(today.getTime() + 86400_000), status: 'ASSIGNED', workerId: worker.id });
    const eligible = async () => (await findEligibleWorkersForBooking(prisma, wanted)).some((w) => w.id === worker.id);
    expect(await eligible()).toBe(true);

    const nextSlot = await makeBooking({ scheduledStartTime: new Date(today.getTime() + 60 * MINUTE), status: 'ASSIGNED', workerId: worker.id });
    expect(await eligible()).toBe(false); // back to back leaves no time to travel
    await prisma.booking.delete({ where: { id: nextSlot } });

    // A job overrunning its slot still occupies the professional
    await makeBooking({ scheduledStartTime: new Date(Date.now() - 240 * MINUTE), status: 'WORK_IN_PROGRESS', workerId: worker.id });
    expect(await eligible()).toBe(false);
  }, 180000); // matching walks every online professional in the shared test database

  it('PJ-04: accepting today is allowed with a job tomorrow, and refused over an overlapping one', async () => {
    const userId = await makeUser('WORKER');
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
    const token = signJwt({ userId, role: 'WORKER', sid, ck: 'app' } as any, getEnv().JWT_SECRET, 3600);
    const worker = await prisma.workerProfile.create({ data: { userId, fullName: 'V3 Acceptor', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true, pincode } as any });
    const today = new Date(Date.now() + 5 * 60 * MINUTE);
    await makeBooking({ scheduledStartTime: new Date(today.getTime() + 86400_000), status: 'ASSIGNED', workerId: worker.id });
    const accept = async (id: string) => app.inject({ method: 'POST', url: `/api/v1/worker/jobs/${id}/accept`, headers: headers(token), payload: {} });
    const first = await accept(await makeBooking({ scheduledStartTime: today }));
    expect(first.statusCode, first.body).toBe(200);
    const second = await accept(await makeBooking({ scheduledStartTime: new Date(today.getTime() + 30 * MINUTE) }));
    expect(second.statusCode, second.body).toBe(409);

    // A reassigned job still running past its slot has only workerId to show for it
    await prisma.booking.deleteMany({ where: { workerId: worker.id } });
    await makeBooking({ scheduledStartTime: new Date(Date.now() - 240 * MINUTE), status: 'WORK_IN_PROGRESS', workerId: worker.id });
    const whileOverrunning = await accept(await makeBooking({ scheduledStartTime: new Date(Date.now() + 90 * MINUTE) }));
    expect(whileOverrunning.statusCode, whileOverrunning.body).toBe(409);
  });
});
