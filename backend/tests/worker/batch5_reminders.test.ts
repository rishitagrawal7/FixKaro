import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 5: Job reminders (60m, 15m, late arrival)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let customerToken = '';
  let workerUserId = '';
  let workerProfileId = '';
  let customerUserId = '';
  let customerProfileId = '';
  let addressId = '';
  const createdBookingIds: string[] = [];

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const wUser = await prisma.user.create({
      data: { phone: `+9196${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: wUser.id, fullName: 'Batch5 Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const cUser = await prisma.user.create({
      data: { phone: `+9195${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = cUser.id;
    const cp = await prisma.customerProfile.create({
      data: { userId: cUser.id, fullName: 'Batch5 Customer', referralCode: `B5-${String(ts).slice(-6)}` },
    });
    customerProfileId = cp.id;
    customerToken = signJwt({ userId: cUser.id, role: 'CUSTOMER' }, getEnv().JWT_SECRET);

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
    const b60 = await prisma.booking.create({
      data: {
        bookingReference: `B5A-${String(ts).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(now + 45 * 60000),
        scheduledEndTime: new Date(now + 105 * 60000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    const b15 = await prisma.booking.create({
      data: {
        bookingReference: `B5B-${String(ts).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(now + 10 * 60000),
        scheduledEndTime: new Date(now + 70 * 60000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    const bLate = await prisma.booking.create({
      data: {
        bookingReference: `B5C-${String(ts).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(now - 20 * 60000),
        scheduledEndTime: new Date(now + 40 * 60000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    createdBookingIds.push(b60.id, b15.id, bLate.id);
  });

  afterAll(async () => {
    for (const id of createdBookingIds) {
      await prisma.booking.delete({ where: { id } }).catch(() => {});
    }
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (customerUserId) await prisma.user.delete({ where: { id: customerUserId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('GET /api/v1/worker/jobs/reminders returns 60m, 15m and late arrival reminders', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/reminders',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    const types = (body.data?.reminders ?? []).map((r: any) => r.reminderType);
    expect(types).toContain('REMINDER_60M');
    expect(types).toContain('REMINDER_15M');
    expect(types).toContain('LATE_ARRIVAL');
  });

  it('rejects non-worker token with 403', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/reminders',
      headers: { authorization: `Bearer ${customerToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
