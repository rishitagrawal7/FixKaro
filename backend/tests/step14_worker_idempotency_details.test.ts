import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();

describe('Phase 4 Batches 9 & 10: Idempotency & Job Detail Execution Data Integration Tests', () => {
  let app: FastifyInstance;
  const env = getEnv();

  const suffix = Date.now().toString().slice(-6);
  let workerUserId: string;
  let workerProfileId: string;
  let workerToken: string;
  let worker2UserId: string;
  let worker2ProfileId: string;
  let worker2Token: string;
  let acceptBookingId: string;
  let cancelBookingId: string;
  let completedBookingId: string;
  let customerProfileId: string;
  let addressId: string;
  let serviceId: string;
  let categoryId: string;

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();

    const workerUser = await prisma.user.create({
      data: { phone: `+91881${suffix}5`, role: UserRole.WORKER, isActive: true },
    });
    workerUserId = workerUser.id;
    const workerProf = await prisma.workerProfile.create({
      data: {
        userId: workerUserId, fullName: 'Idempotent Worker',  city: 'Noida', verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true, accountStatus: 'ACTIVE', ratingAvg: 4.9, totalJobs: 15,
      },
    });
    workerProfileId = workerProf.id;
    workerToken = signJwt({ userId: workerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    const worker2User = await prisma.user.create({
      data: { phone: `+91881${suffix}9`, role: UserRole.WORKER, isActive: true },
    });
    worker2UserId = worker2User.id;
    const worker2Prof = await prisma.workerProfile.create({
      data: {
        userId: worker2UserId, fullName: 'Idempotent Worker 2',  city: 'Noida', verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true, accountStatus: 'ACTIVE',
        ratingAvg: 4.9, totalJobs: 15,
      },
    });
    worker2ProfileId = worker2Prof.id;
    worker2Token = signJwt({ userId: worker2UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    const cat = await prisma.serviceCategory.upsert({
      where: { slug: `appliance-s14-${suffix}` },
      create: { name: `Appliance S14 ${suffix}`, slug: `appliance-s14-${suffix}`, isActive: true },
      update: {},
    });
    categoryId = cat.id;

    const srv = await prisma.service.upsert({
      where: { categoryId_title: { categoryId: cat.id, title: `AC Filter S14 ${suffix}` } },
      create: { categoryId: cat.id, title: `AC Filter S14 ${suffix}`, isActive: true, basePricePaise: 59900n, durationMinutes: 60 },
      update: {},
    });
    serviceId = srv.id;

    const custUser = await prisma.user.create({ data: { phone: `+91881${suffix}6`, role: UserRole.CUSTOMER, isActive: true } });
    const custProfile = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'Idempotent Customer', referralCode: `IC14${suffix}` },
    });
    customerProfileId = custProfile.id;

    const addr = await prisma.address.create({
      data: {
        customerId: customerProfileId, houseFlat: 'B-404', streetArea: 'Sector 30',
        city: 'Noida', state: 'UP', pincode: '201301', label: 'HOME', isDefault: true,
      },
    });
    addressId = addr.id;

    // 1. Accept Booking (CONFIRMED)
    const acceptBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-AC-S14A-${suffix}`,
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
    acceptBookingId = acceptBk.id;
    await prisma.bookingItem.create({
      data: { bookingId: acceptBookingId, serviceId, unitPricePaise: 59900n, quantity: 1 },
    });

    // 2. Cancel Booking (ASSIGNED to worker2 so worker1 has no active job during test 1)
    const cancelBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-AC-S14B-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.ASSIGNED,
        workerId: worker2ProfileId,
        totalPaise: 59900n,
        subtotalPaise: 59900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    cancelBookingId = cancelBk.id;
    // Seed audit log for cancel booking
    await prisma.auditLog.create({
      data: {
        actorId: worker2UserId,
        action: 'WORKER_ACCEPTED_JOB',
        entityType: 'Booking',
        entityId: cancelBookingId,
        newState: { workerProfileId: worker2ProfileId, workerUserId: worker2UserId, status: BookingStatus.ASSIGNED },
      },
    });

    // 3. Completed Booking
    const completedBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-AC-S14C-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.COMPLETED,
        workerId: workerProfileId,
        totalPaise: 59900n,
        subtotalPaise: 59900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() - 86400000),
        scheduledEndTime: new Date(Date.now() - 82800000),
      },
    });
    completedBookingId = completedBk.id;
    await prisma.bookingItem.create({
      data: { bookingId: completedBookingId, serviceId, unitPricePaise: 59900n, quantity: 1 },
    });
  });

  afterAll(async () => {
    try {
      await prisma.auditLog.deleteMany({ where: { entityId: { in: [acceptBookingId, cancelBookingId, completedBookingId] } } }).catch(() => {});
      await prisma.bookingItem.deleteMany({ where: { bookingId: { in: [acceptBookingId, cancelBookingId, completedBookingId] } } });
      await prisma.booking.deleteMany({ where: { id: { in: [acceptBookingId, cancelBookingId, completedBookingId] } } });
      await prisma.address.deleteMany({ where: { id: addressId } });
      await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
      const custUser = await prisma.user.findFirst({ where: { phone: `+91881${suffix}6` } });
      if (custUser) await prisma.user.delete({ where: { id: custUser.id } });
      await prisma.workerProfile.deleteMany({ where: { id: { in: [workerProfileId, worker2ProfileId] } } });
      await prisma.user.deleteMany({ where: { id: { in: [workerUserId, worker2UserId] } } });
      await prisma.service.deleteMany({ where: { id: serviceId } }).catch(() => {});
      await prisma.serviceCategory.deleteMany({ where: { id: categoryId } }).catch(() => {});
    } catch (_) {}
    await prisma.$disconnect();
    await app.close();
  });

  it('1. Repeated accept request by same worker is idempotent (200 OK)', async () => {
    // First accept
    const res1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${acceptBookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res1.statusCode).toBe(200);

    // Repeated accept
    const res2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${acceptBookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res2.statusCode).toBe(200);
    const body = JSON.parse(res2.body);
    expect(body.success).toBe(true);
    expect(body.data.booking.status).toBe(BookingStatus.ASSIGNED);
  });

  it('2. Repeated cancel request on cancelled job is idempotent (200 OK)', async () => {
    // First cancel
    const res1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${cancelBookingId}/cancel`,
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { reason: 'Customer requested reschedule' }
    });
    expect(res1.statusCode).toBe(200);

    // Repeated cancel
    const res2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${cancelBookingId}/cancel`,
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { reason: 'Customer requested reschedule' }
    });
    expect(res2.statusCode).toBe(200);
    const body = JSON.parse(res2.body);
    expect(body.data.status).toBe(BookingStatus.CANCELLED);
  });

  it('3. Status update on terminal completed job is rejected (400 INVALID_TRANSITION)', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${completedBookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: BookingStatus.WORK_IN_PROGRESS }
    });
    expect(res.statusCode).toBe(400);
  });

  it('4. Job Details returns rich execution data correctly', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${acceptBookingId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.bookingReference).toBe(`FXK-AC-S14A-${suffix}`);
    expect(body.data.address.city).toBe('Noida');
    expect(body.data.items.length).toBe(1);
    expect(body.data.items[0].title).toBe(`AC Filter S14 ${suffix}`);
  });
});
