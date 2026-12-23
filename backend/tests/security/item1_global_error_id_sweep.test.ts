import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Item 1 & 2: Runtime Fastify Route-Table :param Sweep (Real DB)', () => {
  let app: any;
  const prisma = new PrismaClient();
  const createdUserIds: string[] = [];
  let c1Token = '';
  let c2Token = '';
  let w1Token = '';
  let w2Token = '';
  let adminToken = '';
  let c1ProfileId = '';
  let w1ProfileId = '';
  let address1Id = '';
  let booking1Id = '';
  let payout1Id = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const env = getEnv();
    const uniq = `${Date.now().toString().slice(-6)}${Math.floor(10 + Math.random() * 89)}`;

    const c1 = await prisma.user.create({
      data: {
        phone: `+9131${uniq}`,
        role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Sweep C1', referralCode: `SW1${uniq}` } },
      },
      include: { customerProfile: true },
    });
    createdUserIds.push(c1.id);
    c1ProfileId = c1.customerProfile!.id;
    c1Token = signJwt({ userId: c1.id, role: 'CUSTOMER' }, env.JWT_SECRET);

    const c2 = await prisma.user.create({
      data: {
        phone: `+9132${uniq}`,
        role: 'CUSTOMER',
        customerProfile: { create: { fullName: 'Sweep C2', referralCode: `SW2${uniq}` } },
      },
      include: { customerProfile: true },
    });
    createdUserIds.push(c2.id);
    c2Token = signJwt({ userId: c2.id, role: 'CUSTOMER' }, env.JWT_SECRET);

    const w1 = await prisma.user.create({
      data: {
        phone: `+9133${uniq}`,
        role: 'WORKER',
        workerProfile: { create: { fullName: 'Sweep W1', verificationStatus: 'VERIFIED', isOnline: true } },
      },
      include: { workerProfile: true },
    });
    createdUserIds.push(w1.id);
    w1ProfileId = w1.workerProfile!.id;
    w1Token = signJwt({ userId: w1.id, role: 'WORKER' }, env.JWT_SECRET);

    const w2 = await prisma.user.create({
      data: {
        phone: `+9134${uniq}`,
        role: 'WORKER',
        workerProfile: { create: { fullName: 'Sweep W2', verificationStatus: 'VERIFIED', isOnline: true } },
      },
    });
    createdUserIds.push(w2.id);
    w2Token = signJwt({ userId: w2.id, role: 'WORKER' }, env.JWT_SECRET);

    const adm = await prisma.user.create({
      data: {
        phone: `+9135${uniq}`,
        role: 'ADMIN',
        adminUser: { create: { fullName: 'Sweep Admin', department: 'Sec' } },
      },
    });
    createdUserIds.push(adm.id);
    adminToken = signJwt({ userId: adm.id, role: 'ADMIN', isSuperAdmin: true }, env.JWT_SECRET);

    const addr1 = await prisma.address.create({
      data: {
        customerId: c1ProfileId,
        houseFlat: '10',
        streetArea: 'Sweep Rd',
        city: 'Noida',
        pincode: '201301',
      },
    });
    address1Id = addr1.id;

    const b1 = await prisma.booking.create({
      data: {
        bookingReference: `SW-${uniq.slice(-6)}`,
        customerId: c1ProfileId,
        addressId: address1Id,
        workerId: w1ProfileId,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(Date.now() + 3600_000),
        scheduledEndTime: new Date(Date.now() + 7200_000),
        subtotalPaise: 50000n,
        totalPaise: 50000n,
      },
    });
    booking1Id = b1.id;

    const p1 = await prisma.workerPayout.create({
      data: {
        workerId: w1.id,
        amountPaise: 10000n,
        payoutMethodId: 'pm_default_upi',
        status: 'REQUESTED',
      },
    });
    payout1Id = p1.id;
  }, 30000);

  afterAll(async () => {
    if (payout1Id) await prisma.workerPayout.delete({ where: { id: payout1Id } }).catch(() => {});
    if (booking1Id) await prisma.booking.delete({ where: { id: booking1Id } }).catch(() => {});
    if (address1Id) await prisma.address.delete({ where: { id: address1Id } }).catch(() => {});
    if (c1ProfileId) await prisma.customerProfile.delete({ where: { id: c1ProfileId } }).catch(() => {});
    if (w1ProfileId) await prisma.workerProfile.delete({ where: { id: w1ProfileId } }).catch(() => {});
    for (const uid of createdUserIds) {
      await prisma.customerProfile.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.workerProfile.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.adminUser.deleteMany({ where: { userId: uid } }).catch(() => {});
      await prisma.user.delete({ where: { id: uid } }).catch(() => {});
    }
    await app.close();
  });

  it('enumerates EVERY Fastify route with :param and asserts <500 on non-UUID, unknown UUID, and cross-user ID', async () => {
    const allParamRoutes: Array<{ method: string; url: string }> = (app.registeredRoutes || []).filter(
      (r: { method: string; url: string }) => r.url.includes('/:'),
    );
    expect(allParamRoutes.length).toBeGreaterThan(50);

    const badId = 'not-a-uuid';
    const unknownUuid = '00000000-0000-4000-8000-000000000999';
    const server500s: string[] = [];

    for (const r of allParamRoutes) {
      const token = r.url.startsWith('/api/v1/admin')
        ? adminToken
        : r.url.startsWith('/api/v1/worker')
          ? w2Token
          : c2Token;
      const otherId = r.url.includes('/payouts/')
        ? payout1Id
        : r.url.includes('/workers/')
          ? w1ProfileId
          : r.url.includes('/customers/')
            ? c1ProfileId
            : booking1Id;

      for (const idVal of [badId, unknownUuid, otherId]) {
        const concreteUrl = r.url.replace(/:[^/]+/g, idVal);
        const res = await app.inject({
          method: r.method as any,
          url: concreteUrl,
          headers: { authorization: `Bearer ${token}` },
          ...( ['POST', 'PUT', 'PATCH'].includes(r.method) ? { payload: {} } : {}),
        });
        // A deliberately switched-off feature (501 WORKER_VERIFICATION_UNAVAILABLE, SR-06) is not a crash
        const switchedOff = res.statusCode === 501 && res.body.includes('WORKER_VERIFICATION_UNAVAILABLE');
        if (res.statusCode >= 500 && !switchedOff) {
          server500s.push(`${r.method} ${r.url} (${idVal}) -> ${res.statusCode}: ${res.body}`);
        }
        expect(res.body).not.toContain('PrismaClient');
      }
    }

    expect(server500s, `Routes returning 500:\n${server500s.join('\n')}`).toEqual([]);
  }, 60000);
});
