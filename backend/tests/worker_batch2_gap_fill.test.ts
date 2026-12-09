import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt, hashValue } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';
import { setBookingPrismaClient } from '../src/controllers/booking.controller.js';

describe('Worker Batch 2 Gap-Fill: Availability, Job Feed Masking, Concurrency, Lifecycle, Cancellation Penalty', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  let customerUser: any;
  let customerProfile: any;

  let worker1User: any;
  let worker1Profile: any;
  let worker1Token: string;

  let worker2User: any;
  let worker2Profile: any;
  let worker2Token: string;

  let testAddress: any;
  let bookingConf: any;
  let bookingRace: any;
  let bookingLifecycle: any;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();

    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setBookingPrismaClient(prisma);

    const testCustPhone = '+919777711111';
    const testWork1Phone = '+919777722222';
    const testWork2Phone = '+919777733333';

    await prisma.booking.deleteMany({
      where: {
        customer: { user: { phone: testCustPhone } }
      }
    });
    await prisma.user.deleteMany({
      where: { phone: { in: [testCustPhone, testWork1Phone, testWork2Phone] } }
    });

    customerUser = await prisma.user.create({
      data: {
        phone: testCustPhone,
        role: UserRole.CUSTOMER,
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Batch 2 Customer',
            referralCode: `REF${Date.now().toString().slice(-6)}`
          }
        }
      },
      include: { customerProfile: true }
    });
    customerProfile = customerUser.customerProfile;

    worker1User = await prisma.user.create({
      data: {
        phone: testWork1Phone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 2 Worker One',
            city: 'Bengaluru',
            isOnline: true,
            verificationStatus: VerificationStatus.VERIFIED
          }
        }
      },
      include: { workerProfile: true }
    });
    worker1Profile = worker1User.workerProfile;

    worker1Token = signJwt({
      userId: worker1User.id,
      role: 'WORKER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    worker2User = await prisma.user.create({
      data: {
        phone: testWork2Phone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 2 Worker Two',
            city: 'Bengaluru',
            isOnline: true,
            verificationStatus: VerificationStatus.VERIFIED
          }
        }
      },
      include: { workerProfile: true }
    });
    worker2Profile = worker2User.workerProfile;

    worker2Token = signJwt({
      userId: worker2User.id,
      role: 'WORKER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    testAddress = await prisma.address.create({
      data: {
        customerId: customerProfile.id,
        houseFlat: 'Penthouse 9',
        streetArea: 'MG Road Highstreet',
        city: 'Bengaluru',
        state: 'Karnataka',
        pincode: '560001',
        latitude: 12.975,
        longitude: 77.605
      }
    });

    bookingConf = await prisma.booking.create({
      data: {
        bookingReference: `BK-B2-CONF-${Date.now().toString().slice(-4)}`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(45000),
        totalPaise: BigInt(45000),
        cancellationFeePaise: BigInt(9900)
      }
    });

    bookingRace = await prisma.booking.create({
      data: {
        bookingReference: `BK-B2-RACE-${Date.now().toString().slice(-4)}`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 5400000),
        scheduledEndTime: new Date(Date.now() + 9000000),
        subtotalPaise: BigInt(70000),
        totalPaise: BigInt(70000)
      }
    });

    const startOtp = '4321';
    const completionPin = '8765';

    bookingLifecycle = await prisma.booking.create({
      data: {
        bookingReference: `BK-B2-LIFE-${Date.now().toString().slice(-4)}`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.ASSIGNED,
        workerId: worker1Profile.id,
        scheduledStartTime: new Date(Date.now() + 7200000),
        scheduledEndTime: new Date(Date.now() + 10800000),
        subtotalPaise: BigInt(80000),
        totalPaise: BigInt(80000),
        startJobOtpHash: hashValue(startOtp),
        startOtpExpiresAt: new Date(Date.now() + 86400000),
        completionPinHash: hashValue(completionPin),
        endOtpExpiresAt: new Date(Date.now() + 86400000)
      }
    });
  });

  afterAll(async () => {
    if (prisma) {
      const bIds = [bookingConf?.id, bookingRace?.id, bookingLifecycle?.id].filter(Boolean);
      if (bIds.length > 0) {
        await prisma.booking.deleteMany({
          where: { id: { in: bIds } }
        });
      }
      if (testAddress?.id) {
        await prisma.address.deleteMany({ where: { id: testAddress.id } });
      }
      const uIds = [customerUser?.id, worker1User?.id, worker2User?.id].filter(Boolean);
      if (uIds.length > 0) {
        await prisma.user.deleteMany({
          where: { id: { in: uIds } }
        });
      }
      await prisma.$disconnect();
    }
    if (app) {
      await app.close();
    }
  });

  it('filters out jobs when worker is offline and returns jobs when worker is online', async () => {
    await prisma.workerProfile.update({
      where: { id: worker1Profile.id },
      data: { isOnline: false }
    });

    const offlineRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/eligible',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(offlineRes.statusCode).toBe(200);
    const offlineBody = JSON.parse(offlineRes.body);
    expect(offlineBody.success).toBe(true);
    expect(offlineBody.data).toEqual([]);

    await prisma.workerProfile.update({
      where: { id: worker1Profile.id },
      data: { isOnline: true }
    });

    const onlineRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/eligible',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(onlineRes.statusCode).toBe(200);
    const onlineBody = JSON.parse(onlineRes.body);
    expect(onlineBody.success).toBe(true);
    expect(onlineBody.data.length).toBeGreaterThanOrEqual(1);
  });

  it('masks address and does not leak customer phone in unassigned job view', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingConf.id}`,
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.address.houseFlat).toBeNull();
    expect(body.data.address.streetArea).toBeNull();
    expect(body.data.customerPhone).toBeUndefined();
    expect(body.data.address.city).toBe('Bengaluru');
    expect(body.data.address.pincode).toBe('560001');
  });

  it('safely handles concurrent accept so only one worker wins and the second gets 409', async () => {
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${bookingRace.id}/accept`,
        headers: { authorization: `Bearer ${worker1Token}` }
      }),
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${bookingRace.id}/accept`,
        headers: { authorization: `Bearer ${worker2Token}` }
      })
    ]);

    const statuses = [res1.statusCode, res2.statusCode].sort();
    expect(statuses).toEqual([200, 409]);
  });

  it('rejects direct ASSIGNED to COMPLETED transition with 400 INVALID_TRANSITION', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingLifecycle.id}/status`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: {
        status: 'COMPLETED'
      }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_TRANSITION');
  });

  it('returns penalty warning and fee when worker cancels an active job', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingLifecycle.id}/cancel`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: {
        reason: 'Vehicle breakdown on way to customer location'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('CANCELLED');
    expect(body.data.penaltyPaise).toBe(9900);
    expect(typeof body.data.penaltyWarning).toBe('string');
  });
});
