import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 7: GPS arrival radius (D2) & skill re-approval (F2)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let workerUserId = '';
  let workerProfileId = '';
  let customerUserId = '';
  let customerProfileId = '';
  let addressId = '';
  let bookingId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const wUser = await prisma.user.create({
      data: { phone: `+9192${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: {
        userId: wUser.id,
        fullName: 'Batch7 Worker',
        verificationStatus: 'VERIFIED',
        selectedServices: ['Plumbing'],
      },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const cUser = await prisma.user.create({
      data: { phone: `+9191${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = cUser.id;
    const cp = await prisma.customerProfile.create({
      data: { userId: cUser.id, fullName: 'Batch7 Customer', referralCode: `B7-${String(ts).slice(-6)}` },
    });
    customerProfileId = cp.id;

    const addr = await prisma.address.create({
      data: {
        customerId: cp.id,
        label: 'Home',
        houseFlat: '101',
        streetArea: 'Sector 18',
        city: 'Noida',
        state: 'UP',
        pincode: '201301',
        latitude: 28.57,
        longitude: 77.32,
      },
    });
    addressId = addr.id;

    const now = Date.now();
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `B7-${String(ts).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(now + 30 * 60000),
        scheduledEndTime: new Date(now + 90 * 60000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    bookingId = booking.id;

    await prisma.auditLog.create({
      data: {
        actorId: workerUserId,
        action: 'WORKER_ACCEPTED_JOB',
        entityType: 'Booking',
        entityId: bookingId,
        newState: { workerUserId },
      },
    });
  });

  afterAll(async () => {
    if (bookingId) {
      await prisma.auditLog.deleteMany({ where: { entityId: bookingId } }).catch(() => {});
      await prisma.booking.delete({ where: { id: bookingId } }).catch(() => {});
    }
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (customerUserId) await prisma.user.delete({ where: { id: customerUserId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('D2: rejects arrival with 422 when worker is >300m away without manualOverride', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { latitude: 28.60, longitude: 77.35 },
    });
    expect(res.statusCode).toBe(422);
    const body = res.json();
    expect(body.error.code).toBe('NOT_AT_LOCATION');
    expect(body.error.manualOverrideAvailable).toBe(true);
  });

  it('D2: allows arrival with manualOverride=true when outside radius', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { latitude: 28.60, longitude: 77.35, manualOverride: true },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
  });

  it('F2: changing selectedServices sets verificationStatus to PENDING', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { selectedServices: ['Plumbing', 'Electrical'] },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.data.verificationStatus).toBe('PENDING');
    expect(body.data.skillReviewRequired).toBe(true);
  });
});
