import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

const prisma = new PrismaClient();

describe('Phase 4 Batch 6: Worker Concurrency & Reliability Tests', () => {
  let app: FastifyInstance;
  const env = getEnv();

  const suffix = Date.now().toString().slice(-6);
  let worker1UserId: string;
  let worker1ProfileId: string;
  let worker1Token: string;
  let worker2UserId: string;
  let worker2Token: string;
  let busyWorkerToken: string;
  let freeWorkerToken: string;
  let targetBookingId: string;
  let secondBookingId: string;
  let customerProfileId: string;
  let addressId: string;

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();

    // Worker 1
    const w1 = await prisma.user.create({ data: { phone: `+91881${suffix}1`, role: UserRole.WORKER, isActive: true } });
    worker1UserId = w1.id;
    const w1Profile = await prisma.workerProfile.create({
      data: {
        userId: worker1UserId, fullName: 'Worker One',  city: 'Noida', verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true, accountStatus: 'ACTIVE', ratingAvg: 4.8, totalJobs: 10,
      },
    });
    worker1ProfileId = w1Profile.id;
    worker1Token = signJwt({ userId: worker1UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // Worker 2
    const w2 = await prisma.user.create({ data: { phone: `+91881${suffix}2`, role: UserRole.WORKER, isActive: true } });
    worker2UserId = w2.id;
    await prisma.workerProfile.create({
      data: {
        userId: worker2UserId, fullName: 'Worker Two',  city: 'Noida', verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true, accountStatus: 'ACTIVE', ratingAvg: 4.6, totalJobs: 4,
      },
    });
    worker2Token = signJwt({ userId: worker2UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // Customer
    const custUser = await prisma.user.create({ data: { phone: `+91881${suffix}3`, role: UserRole.CUSTOMER, isActive: true } });
    const custProfile = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'Concurrency Customer', referralCode: `CC12${suffix}` },
    });
    customerProfileId = custProfile.id;

    const addr = await prisma.address.create({
      data: {
        customerId: customerProfileId, houseFlat: '102', streetArea: 'Sector 18',
        city: 'Noida', state: 'UP', pincode: '201301', label: 'HOME', isDefault: true,
      },
    });
    addressId = addr.id;

    // Target Booking for Concurrent Claim
    const targetBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-CLN-S12A-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        totalPaise: 89900n,
        subtotalPaise: 89900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    targetBookingId = targetBk.id;

    // Second Booking for Conflict Test
    const secondBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-CLN-S12B-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        totalPaise: 59900n,
        subtotalPaise: 59900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    secondBookingId = secondBk.id;
  });

  afterAll(async () => {
    try {
      await prisma.auditLog.deleteMany({ where: { entityId: { in: [targetBookingId, secondBookingId] } } }).catch(() => {});
      await prisma.bookingItem.deleteMany({ where: { bookingId: { in: [targetBookingId, secondBookingId] } } });
      await prisma.booking.deleteMany({ where: { id: { in: [targetBookingId, secondBookingId] } } });
      await prisma.address.deleteMany({ where: { id: addressId } });
      await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
      const custUser = await prisma.user.findFirst({ where: { phone: `+91881${suffix}3` } });
      if (custUser) await prisma.user.delete({ where: { id: custUser.id } });
      await prisma.workerProfile.deleteMany({ where: { userId: { in: [worker1UserId, worker2UserId] } } });
      await prisma.user.deleteMany({ where: { id: { in: [worker1UserId, worker2UserId] } } });
    } catch (_) {}
    await prisma.$disconnect();
    await app.close();
  });

  it('Task 1: Concurrent claims on the same booking allow only one winner', async () => {
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${targetBookingId}/accept`,
        headers: { authorization: `Bearer ${worker1Token}` }
      }),
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${targetBookingId}/accept`,
        headers: { authorization: `Bearer ${worker2Token}` }
      })
    ]);

    const statuses = [res1.statusCode, res2.statusCode];
    expect(statuses).toContain(200);
    // The losing request must be rejected with 409 or 400
    expect(statuses.some(s => s === 409 || s === 400)).toBe(true);

    busyWorkerToken = res1.statusCode === 200 ? worker1Token : worker2Token;
    freeWorkerToken = res1.statusCode === 200 ? worker2Token : worker1Token;

    // Verify real DB booking is ASSIGNED
    const bookingInDb = await prisma.booking.findUnique({ where: { id: targetBookingId } });
    expect(bookingInDb?.status).toBe(BookingStatus.ASSIGNED);
  });

  it('Task 2: Worker with active job cannot accept another simultaneous active job', async () => {
    // Busy worker now has targetBookingId as active assigned job
    const conflictRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${secondBookingId}/accept`,
      headers: { authorization: `Bearer ${busyWorkerToken}` }
    });

    expect(conflictRes.statusCode).toBe(409);
    const body = JSON.parse(conflictRes.body);
    expect(body.error.code).toBe('WORKER_ALREADY_BUSY');

    // But the free worker CAN accept secondBookingId
    const freeRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${secondBookingId}/accept`,
      headers: { authorization: `Bearer ${freeWorkerToken}` }
    });

    expect(freeRes.statusCode).toBe(200);

    // Verify real DB
    const secondBookingInDb = await prisma.booking.findUnique({ where: { id: secondBookingId } });
    expect(secondBookingInDb?.status).toBe(BookingStatus.ASSIGNED);
  });

  it('Task 3 & 4: Audit logs and transaction state remain consistent after assignments', async () => {
    const auditLogs = await prisma.auditLog.findMany({
      where: {
        action: 'WORKER_ACCEPTED_JOB',
        entityId: { in: [targetBookingId, secondBookingId] },
      },
    });
    expect(auditLogs.length).toBe(2); // One for each booking
  });
});
