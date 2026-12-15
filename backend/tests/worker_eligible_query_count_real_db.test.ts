import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

/**
 * Under load the worker's job list waited on the connection pool once per query, and it read the
 * worker's own profile and areas again for every open job. Its number of queries must not grow
 * with the number of jobs.
 */
const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('Worker job list on the real database', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: dbUrl } }, log: [{ emit: 'event', level: 'query' }] });
  let queries = 0;
  prisma.$on('query', () => { queries++; });
  const tag = String(Date.now()).slice(-7);
  const pincode = `9${tag.slice(-5)}`;
  let app: FastifyInstance;
  const users: string[] = []; const bookings: string[] = [];
  let customerId = ''; let addressId = ''; let serviceId = ''; let categoryId = ''; let token = '';

  const addJobs = async (count: number) => {
    const at = new Date(Date.now() + 86400000);
    for (let i = 0; i < count; i++) {
      const b = await prisma.booking.create({
        data: {
          bookingReference: `QC-${tag}-${bookings.length}`, customerId, addressId, scheduledStartTime: at, scheduledEndTime: at,
          subtotalPaise: 50000n, totalPaise: 50000n, status: 'CONFIRMED',
          bookingItems: { create: { serviceId, quantity: 1, unitPricePaise: 50000n } }
        }
      });
      bookings.push(b.id);
    }
  };
  // Waits until no query has run for a moment, so work a request leaves running after its response
  // (and the previous request's tail) is counted with that request and not with the next one
  const settle = async () => {
    for (let last = -1; last !== queries;) {
      last = queries;
      await new Promise((resolve) => setTimeout(resolve, 80));
    }
  };
  const list = async () => {
    await settle();
    queries = 0;
    const res = await app.inject({ method: 'GET', url: '/api/v1/worker/jobs/eligible', headers: { authorization: `Bearer ${token}` } });
    expect(res.statusCode).toBe(200);
    const mine = res.json().data.filter((j: any) => bookings.includes(j.id)).length;
    await settle();
    return { queries, mine };
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (n: number, role: 'CUSTOMER' | 'WORKER') => {
      const u = await prisma.user.create({ data: { phone: `+9168${tag}${n}`, role } });
      users.push(u.id);
      return u.id;
    };
    customerId = (await prisma.customerProfile.create({ data: { userId: await user(1, 'CUSTOMER'), fullName: 'QC Customer', referralCode: `QC${tag}` } })).id;
    addressId = (await prisma.address.create({ data: { customerId, label: 'HOME', houseFlat: '1', streetArea: 'Lashkar', city: 'Gwalior', state: 'MP', pincode } })).id;
    categoryId = (await prisma.serviceCategory.create({ data: { name: `QC Plumbing ${tag}`, slug: `qc-plumbing-${tag}` } })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `QC Tap ${tag}`, basePricePaise: 50000n, taxRateBasisPoints: 0 } })).id;
    const workerUserId = await user(2, 'WORKER');
    await prisma.workerProfile.create({
      data: { userId: workerUserId, fullName: 'QC Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true, selectedServices: [categoryId] }
    });
    await prisma.workerServiceAreaRecord.create({ data: { workerId: workerUserId, city: 'Gwalior', pincode } });
    token = signJwt({ userId: workerUserId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: bookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.address.deleteMany({ where: { customerId } });
    await prisma.workerServiceAreaRecord.deleteMany({ where: { workerId: { in: users } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { id: customerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await app.close();
    await prisma.$disconnect();
  }, 60000);

  it('lists every job in the worker\'s area and trade with the same number of queries for 2 jobs or 12', async () => {
    // Each measurement follows its own warm-up call a moment earlier. Platform settings are cached for 30
    // seconds, so a single warm-up at the start could expire before one measurement and not the other
    const measure = async () => { await list(); return list(); };
    await addJobs(2);
    const few = await measure();
    await addJobs(10);
    const many = await measure();
    expect([few.mine, many.mine]).toEqual([2, 12]);
    expect(many.queries).toBe(few.queries);
  }, 60000);
});
