import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 9: Arrival spoofing, poor accuracy & configurable radius', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let adminToken = '';
  let workerUserId = '';
  let workerProfileId = '';
  let adminUserId = '';
  let customerUserId = '';
  let customerProfileId = '';
  let addressId = '';
  const bookingIds: string[] = [];
  let prevConfig: any = null;

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    prevConfig = await (prisma as any).featureFlag.findUnique({
      where: { key: 'business_config_settings' },
    }).catch(() => null);

    const ts = Date.now();
    const wUser = await prisma.user.create({
      data: { phone: `+9171${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: wUser.id, fullName: 'Batch9 Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const aUser = await prisma.user.create({
      data: { phone: `+9172${String(ts).slice(-8)}`, role: 'ADMIN', isActive: true },
    });
    adminUserId = aUser.id;
    adminToken = signJwt({ userId: aUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET);

    const cUser = await prisma.user.create({
      data: { phone: `+9173${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = cUser.id;
    const cp = await prisma.customerProfile.create({
      data: { userId: cUser.id, fullName: 'Batch9 Customer', referralCode: `B9-${String(ts).slice(-6)}` },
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
  });

  afterAll(async () => {
    if (prevConfig) {
      await (prisma as any).featureFlag.update({
        where: { key: 'business_config_settings' },
        data: { metadata: prevConfig.metadata },
      }).catch(() => {});
    } else {
      await (prisma as any).featureFlag.deleteMany({
        where: { key: 'business_config_settings' },
      }).catch(() => {});
    }
    for (const bid of bookingIds) {
      await prisma.auditLog.deleteMany({ where: { entityId: bid } }).catch(() => {});
      await prisma.booking.delete({ where: { id: bid } }).catch(() => {});
    }
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (customerUserId) await prisma.user.delete({ where: { id: customerUserId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    if (adminUserId) await prisma.user.delete({ where: { id: adminUserId } }).catch(() => {});
    await app.close();
  });

  async function createAssignedBooking(suffix: string) {
    const now = Date.now();
    const b = await prisma.booking.create({
      data: {
        bookingReference: `B9-${suffix}-${String(now).slice(-4)}`,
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
    bookingIds.push(b.id);
    await prisma.auditLog.create({
      data: {
        actorId: workerUserId,
        action: 'WORKER_ACCEPTED_JOB',
        entityType: 'Booking',
        entityId: b.id,
        newState: { workerUserId },
      },
    });
    return b.id;
  }

  it('flags mock location & poor GPS accuracy for admin review and surfaces in admin booking detail', async () => {
    const bId = await createAssignedBooking('MK');
    const arriveRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        latitude: 28.57,
        longitude: 77.32,
        isMockLocation: true,
        accuracyMeters: 250,
      },
    });
    expect(arriveRes.statusCode).toBe(200);
    const arriveJson = arriveRes.json();
    expect(arriveJson.data.flaggedForReview).toBe(true);
    expect(arriveJson.data.flagReasons).toEqual(expect.arrayContaining(['MOCK_LOCATION', 'POOR_GPS_ACCURACY']));

    const adminRes = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/bookings/${bId}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(adminRes.statusCode).toBe(200);
    const adminJson = adminRes.json();
    expect(adminJson.data.arrivalVerification).toBeDefined();
    expect(adminJson.data.arrivalVerification.flaggedForReview).toBe(true);
    expect(adminJson.data.arrivalVerification.isMockLocation).toBe(true);
    expect(adminJson.data.arrivalVerification.accuracyMeters).toBe(250);
  });

  it('respects configurable arrivalRadiusMeters from business_config_settings', async () => {
    await (prisma as any).featureFlag.upsert({
      where: { key: 'business_config_settings' },
      update: { metadata: { arrivalRadiusMeters: 50 } },
      create: { key: 'business_config_settings', label: 'Business Config Settings', enabled: true, metadata: { arrivalRadiusMeters: 50 } },
    });

    const bId = await createAssignedBooking('RD');
    const arriveRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        latitude: 28.571,
        longitude: 77.321,
      },
    });
    expect(arriveRes.statusCode).toBe(422);
    const body = arriveRes.json();
    expect(body.error.code).toBe('NOT_AT_LOCATION');
    expect(body.error.radiusMeters).toBe(50);
  });
  // The worker web app sent no coordinates when its GPS read failed, and arrival 2 km away
  // was accepted because the radius check was skipped without a fix.
  it('refuses arrival without a GPS fix, and flags an override for review', async () => {
    const bId = await createAssignedBooking('NL');
    const arrive = (payload?: Record<string, unknown>) => app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      ...(payload ? { payload } : {}),
    });
    const arrivals = () => prisma.auditLog.count({ where: { entityId: bId, action: 'WORKER_ARRIVED' } });

    for (const payload of [undefined, { latitude: null, longitude: null }, { latitude: 'abc', longitude: 77.32 }]) {
      const res = await arrive(payload);
      expect(res.statusCode).toBe(422);
      expect(res.json().error).toMatchObject({ code: 'LOCATION_REQUIRED', manualOverrideAvailable: true });
    }
    expect(await arrivals()).toBe(0);

    const override = await arrive({ manualOverride: true });
    expect(override.statusCode).toBe(200);
    expect(override.json().data.flaggedForReview).toBe(true);
    expect(override.json().data.flagReasons).toEqual(expect.arrayContaining(['MANUAL_OVERRIDE', 'NO_LOCATION']));
    expect(await arrivals()).toBe(1);
  });
});
