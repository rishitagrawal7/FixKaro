import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 8: Worker account deletion guard (F4)', () => {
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
      data: { phone: `+9193${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: wUser.id, fullName: 'Batch8 Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const cUser = await prisma.user.create({
      data: { phone: `+9190${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = cUser.id;
    const cp = await prisma.customerProfile.create({
      data: { userId: cUser.id, fullName: 'Batch8 Customer', referralCode: `B8-${String(ts).slice(-6)}` },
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
        bookingReference: `B8-${String(ts).slice(-6)}`,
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
  });

  afterAll(async () => {
    if (bookingId) await prisma.booking.delete({ where: { id: bookingId } }).catch(() => {});
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (customerUserId) await prisma.user.delete({ where: { id: customerUserId } }).catch(() => {});
    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: workerUserId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('F4: blocks account deletion when active job exists', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Retiring' },
    });
    expect(res.statusCode).toBe(400);
    const body = res.json();
    expect(body.error.code).toBe('ACTIVE_JOBS_EXIST');
  });

  it('F4: allows account deletion request after active job completes', async () => {
    await prisma.booking.update({
      where: { id: bookingId },
      data: { status: 'COMPLETED' },
    });
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Retiring' },
    });
    expect([200, 201]).toContain(res.statusCode);
    const body = res.json();
    expect(body.success).toBe(true);
  });
});
