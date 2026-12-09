import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 3: Job offer completeness (B2 decline stats, C1 overlap check)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let workerProfileId = '';
  let workerUserId = '';
  let customerProfileId = '';
  let addressId = '';
  const createdBookingIds: string[] = [];

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const workerUser = await prisma.user.create({
      data: {
        phone: `+9199${String(ts).slice(-8)}`,
        role: 'WORKER',
        isActive: true,
      },
    });
    workerUserId = workerUser.id;
    const wp = await prisma.workerProfile.create({
      data: {
        userId: workerUser.id,
        fullName: 'Batch3 Worker',
        city: 'Indore',
        verificationStatus: 'VERIFIED',
        isOnline: true,
      },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: workerUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const custUser = await prisma.user.create({
      data: {
        phone: `+9198${String(ts).slice(-8)}`,
        role: 'CUSTOMER',
        isActive: true,
      },
    });
    const cp = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'Batch3 Customer', referralCode: `REF-${ts}` },
    });
    customerProfileId = cp.id;
    const addr = await prisma.address.create({
      data: {
        customerId: cp.id,
        label: 'Home',
        houseFlat: '101',
        streetArea: 'Vijay Nagar',
        city: 'Indore',
        state: 'MP',
        pincode: '452010',
        latitude: 22.7533,
        longitude: 75.8937,
      },
    });
    addressId = addr.id;
  });

  afterAll(async () => {
    if (createdBookingIds.length > 0) {
      await prisma.booking.deleteMany({ where: { id: { in: createdBookingIds } } }).catch(() => {});
    }
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('returns 409 SCHEDULE_CONFLICT when accepting an overlapping job within 60-min buffer', async () => {
    const startA = new Date(Date.now() + 2 * 60 * 60 * 1000);
    const endA = new Date(startA.getTime() + 60 * 60 * 1000);

    const bA = await prisma.booking.create({
      data: {
        bookingReference: `B3A-${String(Date.now()).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: startA,
        scheduledEndTime: endA,
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    createdBookingIds.push(bA.id);

    const startB = new Date(endA.getTime() + 30 * 60 * 1000);
    const endB = new Date(startB.getTime() + 60 * 60 * 1000);

    const bB = await prisma.booking.create({
      data: {
        bookingReference: `B3B-${String(Date.now()).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        status: 'CONFIRMED',
        scheduledStartTime: startB,
        scheduledEndTime: endB,
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    createdBookingIds.push(bB.id);

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bB.id}/accept`,
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(res.statusCode).toBe(409);
    const body = JSON.parse(res.body);
    expect(body.error?.code).toBe('SCHEDULE_CONFLICT');
  });

  it('includes declineReasonBreakdown in GET /api/v1/worker/performance', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/performance',
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(Array.isArray(body.data?.declineReasonBreakdown)).toBe(true);
  });
});
