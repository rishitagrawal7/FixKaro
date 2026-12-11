import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const prisma = new PrismaClient();
assertAllowedTestDatabase(requireDatabaseUrl());

describe('Admin Pilot Batch 1 (Real DB): Ranked Dispatch, Booking Detail, Price History & Express Fee', () => {
  let app: any;
  let adminToken: string;
  let adminUserId: string;
  let serviceId: string;
  let categoryId: string;
  let customerUserId: string;
  let customerProfileId: string;
  let addressId: string;
  let worker1ProfileId: string;
  let worker1UserId: string;
  let worker2ProfileId: string;
  let worker2UserId: string;
  let bookingId: string;
  const suffix = Date.now();

  beforeAll(async () => {
    app = await buildApp(prisma);
    await app.ready();

    const adminUser = await prisma.user.create({
      data: {
        phone: `+918881${String(suffix).slice(-6)}`,
        email: `admin_b1_${suffix}@fixkaro.local`,
        role: 'ADMIN',
        isActive: true,
      },
    });
    adminUserId = adminUser.id;
    adminToken = signJwt({ userId: adminUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET);

    const cat = await prisma.serviceCategory.create({
      data: { name: `B1 Cat ${suffix}`, slug: `b1-cat-${suffix}`, sortOrder: 1 },
    });
    categoryId = cat.id;

    const svc = await prisma.service.create({
      data: {
        categoryId,
        title: `B1 Service ${suffix}`,
        basePricePaise: BigInt(49900),
        durationMinutes: 60,
        isActive: true,
      },
    });
    serviceId = svc.id;

    const custUser = await prisma.user.create({
      data: { phone: `+918882${String(suffix).slice(-6)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = custUser.id;
    const custProfile = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'B1 Customer', referralCode: `REF_B1_${suffix}` },
    });
    customerProfileId = custProfile.id;

    const addr = await prisma.address.create({
      data: {
        customerId: custProfile.id,
        label: 'Home',
        houseFlat: '12-A',
        streetArea: 'Lashkar',
        city: 'Gwalior',
        pincode: '474001',
        latitude: 26.21,
        longitude: 78.17,
      },
    });
    addressId = addr.id;

    // Worker 1: Online + Same Pincode (474001) + High Rating (should rank #1)
    const w1User = await prisma.user.create({
      data: { phone: `+918883${String(suffix).slice(-6)}`, role: 'WORKER', isActive: true },
    });
    worker1UserId = w1User.id;
    const w1 = await prisma.workerProfile.create({
      data: {
        userId: w1User.id,
        fullName: 'Ranked Top Worker',
        verificationStatus: 'VERIFIED',
        accountStatus: 'ACTIVE',
        isOnline: true,
        ratingAvg: 4.9,
        pincode: '474001',
        selectedServices: [serviceId],
        isTestAccount: true,
      },
    });
    worker1ProfileId = w1.id;

    // Keep the lower-ranked worker inside the top-50 result in a seeded test database.
    const w2User = await prisma.user.create({
      data: { phone: `+918884${String(suffix).slice(-6)}`, role: 'WORKER', isActive: true },
    });
    worker2UserId = w2User.id;
    const w2 = await prisma.workerProfile.create({
      data: {
        userId: w2User.id,
        fullName: 'Ranked Lower Worker',
        verificationStatus: 'VERIFIED',
        accountStatus: 'ACTIVE',
        isOnline: false,
        ratingAvg: 5,
        pincode: '474001',
        selectedServices: [serviceId],
        isTestAccount: true,
      },
    });
    worker2ProfileId = w2.id;

    const b = await prisma.booking.create({
      data: {
        bookingReference: `FXK-B1-${suffix}`,
        customerId: customerProfileId,
        addressId,
        workerId: worker1ProfileId,
        status: 'WORK_IN_PROGRESS' as any,
        scheduledStartTime: new Date(Date.now() + 3600_000),
        scheduledEndTime: new Date(Date.now() + 7200_000),
        subtotalPaise: BigInt(49900),
        platformFeePaise: BigInt(4900),
        totalPaise: BigInt(54800),
        isTestBooking: true,
      },
    });
    bookingId = b.id;

    await prisma.bookingItem.create({
      data: { bookingId, serviceId, quantity: 1, unitPricePaise: BigInt(49900) },
    });
    await prisma.workerJobProof.create({
      data: {
        bookingId,
        workerId: worker1UserId,
        proofType: 'BEFORE_PHOTO',
        fileUrl: 'https://example.invalid/before.jpg',
      },
    });
    await prisma.auditLog.create({
      data: {
        actorId: adminUserId,
        action: 'BOOKING_CREATED_TEST',
        entityType: 'Booking',
        entityId: bookingId,
      },
    });
  });

  afterAll(async () => {
    await prisma.workerJobProof.deleteMany({ where: { bookingId } }).catch(() => {});
    await prisma.bookingItem.deleteMany({ where: { bookingId } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: bookingId } }).catch(() => {});
    await prisma.address.deleteMany({ where: { id: addressId } }).catch(() => {});
    await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { id: { in: [worker1ProfileId, worker2ProfileId] } } }).catch(() => {});
    await prisma.service.deleteMany({ where: { id: serviceId } }).catch(() => {});
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } }).catch(() => {});
    await prisma.auditLog.deleteMany({ where: { actorId: adminUserId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [adminUserId, customerUserId, worker1UserId, worker2UserId] } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('returns ranked eligible workers with score & reasonLabel, online worker first', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/bookings-center/eligible-workers/${bookingId}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    const w1 = body.data.find((w: any) => w.id === worker1ProfileId);
    const w2 = body.data.find((w: any) => w.id === worker2ProfileId);
    expect(w1).toBeDefined();
    expect(w2).toBeDefined();
    expect(w1.pincodeMatch).toBe(true);
    expect(w1.rankScore).toBeGreaterThan(w2.rankScore);
    expect(w1.reasonLabel).toContain('Same pincode');
  });

  it('returns booking detail with jobProofs, auditLogs, and assignedWorker from DB', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/bookings-center/${bookingId}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.assignedWorker?.fullName).toBe('Ranked Top Worker');
    expect(Array.isArray(data.jobProofs)).toBe(true);
    expect(data.jobProofs.length).toBeGreaterThanOrEqual(1);
    expect(Array.isArray(data.auditLogs)).toBe(true);
    expect(data.auditLogs.some((a: any) => a.action === 'BOOKING_CREATED_TEST')).toBe(true);
  });

  it('updates service price and reads price history from DB', async () => {
    const patchRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/services/${serviceId}/price`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { basePricePaise: 59900, reason: 'Gwalior pilot seasonal update' },
    });
    expect(patchRes.statusCode).toBe(200);

    const histRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/services/${serviceId}/price-history`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(histRes.statusCode).toBe(200);
    const hist = histRes.json().data;
    expect(Array.isArray(hist)).toBe(true);
    expect(hist.length).toBeGreaterThanOrEqual(1);
  });

  it('updates expressFeePaise via platform-controls and persists to DB', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { expressFeePaise: 12500, expressFeeEnabled: true, reason: 'Pilot fee test' },
    });
    expect(res.statusCode).toBe(200);
    const controls = await prisma.platformControlConfig.findFirst();
    expect(Number(controls?.expressFeePaise)).toBe(12500);
    // Restore default 10000 paise
    await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { expressFeePaise: 10000, reason: 'Restore default' },
    });
  });
});
