import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * The admin reassign list filters workers in the database. It used to read the first 100 verified
 * workers and filter those, so a capable worker beyond them was never offered.
 */
describe('Admin eligible workers at scale', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? 'postgresql://localhost/fixkaro_test_b');
  const prisma = new PrismaClient();
  const run = Date.now();
  const tag = String(run).slice(-7);
  const pincode = String(700000 + (run % 99999)); // unique, so no other worker gets the same-area bonus
  let app: FastifyInstance;
  let adminToken: string;
  const ids = { users: [] as string[], category: '', otherCategory: '', service: '', customer: '', address: '', booking: '' };
  let targetWorkerId = '';

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const admin = await prisma.user.create({ data: { phone: `+9160${tag}00`, role: 'ADMIN' } });
    ids.users.push(admin.id);
    adminToken = signJwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    ids.category = (await prisma.serviceCategory.create({ data: { name: `Scale Plumbing ${run}`, slug: `scale-plumbing-${run}` } })).id;
    ids.otherCategory = (await prisma.serviceCategory.create({ data: { name: `Scale Painting ${run}`, slug: `scale-painting-${run}` } })).id;
    ids.service = (await prisma.service.create({ data: { categoryId: ids.category, title: `Scale Tap Fix ${run}`, basePricePaise: 30000n, taxRateBasisPoints: 0 } })).id;

    // 599 verified workers with another skill, created first; the one plumber is created last
    const phones = Array.from({ length: 600 }, (_, i) => `+9161${tag}${String(i).padStart(3, '0')}`);
    await prisma.user.createMany({ data: phones.map((phone) => ({ phone, role: 'WORKER' as const })) });
    const users = await prisma.user.findMany({ where: { phone: { in: phones } }, select: { id: true, phone: true }, orderBy: { phone: 'asc' } });
    ids.users.push(...users.map((u) => u.id));
    await prisma.workerProfile.createMany({
      data: users.slice(0, 599).map((u, i) => ({
        userId: u.id, fullName: `Painter ${i}`, verificationStatus: 'VERIFIED' as const, accountStatus: 'ACTIVE',
        isOnline: true, ratingAvg: 4.9, pincode, selectedServices: [ids.otherCategory]
      }))
    });
    const plumber = await prisma.workerProfile.create({
      data: {
        userId: users[599].id, fullName: 'The Only Plumber', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE',
        isOnline: true, ratingAvg: 4.8, pincode, selectedServices: [ids.category]
      }
    });
    targetWorkerId = plumber.id;

    const customer = await prisma.user.create({
      data: { phone: `+9162${tag}00`, role: 'CUSTOMER', customerProfile: { create: { fullName: 'Scale Customer', referralCode: `SC${tag}` } } },
      include: { customerProfile: true }
    });
    ids.users.push(customer.id);
    ids.customer = customer.customerProfile!.id;
    ids.address = (await prisma.address.create({
      data: { customerId: ids.customer, label: 'HOME', houseFlat: '9', streetArea: 'Thatipur', city: 'Gwalior', state: 'Madhya Pradesh', pincode }
    })).id;
    const at = new Date(Date.now() + 86400000);
    ids.booking = (await prisma.booking.create({
      data: {
        bookingReference: `SCL-${tag}`, customerId: ids.customer, addressId: ids.address, scheduledStartTime: at, scheduledEndTime: at,
        subtotalPaise: 30000n, totalPaise: 30000n, status: 'CONFIRMED',
        bookingItems: { create: { serviceId: ids.service, quantity: 1, unitPricePaise: 30000n } }
      }
    })).id;
  }, 120000);

  afterAll(async () => {
    await prisma.bookingItem.deleteMany({ where: { bookingId: ids.booking } });
    await prisma.booking.deleteMany({ where: { id: ids.booking } });
    await prisma.address.deleteMany({ where: { id: ids.address } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: ids.users } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: ids.users } } });
    await prisma.user.deleteMany({ where: { id: { in: ids.users } } });
    await prisma.service.deleteMany({ where: { id: ids.service } });
    await prisma.serviceCategory.deleteMany({ where: { id: { in: [ids.category, ids.otherCategory] } } });
    await app.close();
    await prisma.$disconnect();
  }, 120000);

  it('finds the only capable worker even when 599 others were created before them', async () => {
    const res = await app.inject({
      method: 'GET', url: `/api/v1/admin/bookings-center/eligible-workers/${ids.booking}`, headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const list = res.json().data as any[];
    expect(list.length).toBeLessThanOrEqual(50);
    const plumber = list.find((w) => w.id === targetWorkerId);
    expect(plumber).toMatchObject({ fullName: 'The Only Plumber', pincodeMatch: true });
    expect(list[0].id).toBe(targetWorkerId);
    expect(list.some((w) => /^Painter /.test(w.fullName))).toBe(false);
  });

  it('search reaches a capable worker ranked below the top 50, and never widens who is eligible', async () => {
    const phones = Array.from({ length: 61 }, (_, i) => `+9163${tag}${String(i).padStart(3, '0')}`);
    await prisma.user.createMany({ data: phones.map((phone) => ({ phone, role: 'WORKER' as const })) });
    const users = await prisma.user.findMany({ where: { phone: { in: phones } }, select: { id: true, phone: true }, orderBy: { phone: 'asc' } });
    ids.users.push(...users.map((u) => u.id));
    // 60 online plumbers in the same area outrank one offline, unrated plumber
    await prisma.workerProfile.createMany({
      data: users.slice(0, 60).map((u, i) => ({
        userId: u.id, fullName: `Busy Plumber ${i}`, verificationStatus: 'VERIFIED' as const, accountStatus: 'ACTIVE',
        isOnline: true, ratingAvg: 5, pincode, selectedServices: [ids.category]
      }))
    });
    const rekha = await prisma.workerProfile.create({
      data: { userId: users[60].id, fullName: 'Rekha Rare', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: false, selectedServices: [ids.category] }
    });
    const get = async (q = '') => {
      const res = await app.inject({
        method: 'GET', url: `/api/v1/admin/bookings-center/eligible-workers/${ids.booking}${q}`, headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      return res.json().data as any[];
    };

    expect((await get()).some((w) => w.id === rekha.id)).toBe(false);
    const byName = await get('?search=rekha');
    expect(byName.map((w) => w.id)).toEqual([rekha.id]);
    const byPhone = await get(`?search=${encodeURIComponent(users[60].phone.slice(-7))}`);
    expect(byPhone.map((w) => w.id)).toEqual([rekha.id]);
    // A worker without the skill stays out even when searched for by name
    expect(await get('?search=Painter')).toEqual([]);
  }, 60000);

  it('answers 404 for an unknown booking instead of listing everyone', async () => {
    const res = await app.inject({
      method: 'GET', url: '/api/v1/admin/bookings-center/eligible-workers/00000000-0000-0000-0000-000000000000', headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(404);
    const junk = await app.inject({
      method: 'GET', url: '/api/v1/admin/bookings-center/eligible-workers/not-a-booking', headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(junk.statusCode).toBe(404);
  });
});
