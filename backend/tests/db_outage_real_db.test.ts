import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { Prisma, PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/**
 * Reads work, writes fail as they do when the database drops. Every write request must answer 503 and
 * nothing may appear to be saved. Before the fix several of these answered 200/201 from process memory.
 */
describe('A database failure on a write is a 503, never a silent in-memory "success"', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  let failWrites = false;
  const WRITES = ['create', 'createMany', 'update', 'updateMany', 'upsert', 'delete', 'deleteMany'];
  const flaky = prisma.$extends({
    query: {
      $allModels: {
        async $allOperations({ operation, args, query }) {
          if (failWrites && WRITES.includes(operation)) {
            throw new Prisma.PrismaClientKnownRequestError('Server has closed the connection.', { code: 'P1017', clientVersion: 'test' });
          }
          return query(args);
        },
      },
    },
  }) as unknown as PrismaClient;

  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let worker = ''; let customer = ''; let admin = ''; let plainAdmin = ''; let workerId = ''; let categoryId = '';
  const users: string[] = [];

  const send = (method: 'POST' | 'PATCH', url: string, token: string, payload: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, payload });

  async function failsWithout503(response: { statusCode: number; json: () => any; body: string }) {
    expect(response.statusCode, response.body).toBe(503);
    expect(response.json().error.code).toBe('DATABASE_UNAVAILABLE');
  }

  beforeAll(async () => {
    app = buildApp(flaky);
    await app.ready();
    const user = async (suffix: string, role: 'WORKER' | 'CUSTOMER' | 'ADMIN') => {
      const u = await prisma.user.create({ data: { phone: `+9162${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    workerId = await user('01', 'WORKER');
    await prisma.workerProfile.create({ data: { userId: workerId, fullName: 'Outage Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE' } });
    worker = signJwt({ userId: workerId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
    const customerId = await user('02', 'CUSTOMER');
    await prisma.customerProfile.create({ data: { userId: customerId, fullName: 'Outage Customer', referralCode: `OUT${tag}` } });
    customer = signJwt({ userId: customerId, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
    admin = signJwt({ userId: await user('90', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    plainAdmin = signJwt({ userId: users[users.length - 1], role: 'ADMIN' }, getEnv().JWT_SECRET, 3600);
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Outage ${tag}`, slug: `outage-${tag}` } })).id;
  }, 60000);

  afterAll(async () => {
    failWrites = false;
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: users } } });
    await prisma.deviceFcmToken.deleteMany({ where: { userId: { in: users } } });
    await prisma.service.deleteMany({ where: { categoryId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: users } } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('payout destination: 503, and nothing is listed afterwards', async () => {
    failWrites = true;
    await failsWithout503(await send('POST', '/api/v1/worker/payments/methods', worker, { type: 'UPI', details: 'outage@upi' }));
    failWrites = false;
    const listed = await app.inject({ method: 'GET', url: '/api/v1/worker/payments/methods', headers: { authorization: `Bearer ${worker}` } });
    expect(listed.json().data).toEqual([]);
  });

  it('push tokens: worker and customer registration answer 503', async () => {
    failWrites = true;
    await failsWithout503(await send('POST', '/api/v1/worker/notifications/fcm-token', worker, { token: `w-${tag}` }));
    await failsWithout503(await send('POST', '/api/v1/customer/notifications/fcm-token', customer, { token: `c-${tag}` }));
    failWrites = false;
    expect(await prisma.deviceFcmToken.count({ where: { userId: { in: users } } })).toBe(0);
  });

  it('admin catalog and business rules: 503, not a memory-only record', async () => {
    failWrites = true;
    await failsWithout503(await send('POST', '/api/v1/admin/catalog/services', admin, { categoryId, title: `Ghost ${tag}`, basePricePaise: 10000 }));
    await failsWithout503(await send('PATCH', '/api/v1/admin/business-config', plainAdmin, { arrivalRadiusMeters: 300 }));
    failWrites = false;
    expect(await prisma.service.count({ where: { categoryId } })).toBe(0);
  });

  it('a route that catches the database error and answers 200 is still turned into 503', async () => {
    const down = new PrismaClient({ datasources: { db: { url: 'postgresql://nobody:x@127.0.0.1:1/none?connect_timeout=2' } } });
    const offline = buildApp(down);
    offline.post('/__swallows', async () => {
      await down.user.count().catch(() => null);
      return { success: true };
    });
    try {
      await offline.ready();
      await failsWithout503(await offline.inject({ method: 'POST', url: '/__swallows', payload: {} }));
    } finally {
      await offline.close().catch(() => {});
      await down.$disconnect().catch(() => {});
      buildApp(flaky); // put the controllers back on the working client
    }
  }, 60000);

  it('an unreachable database answers 503 on a public write', async () => {
    const down = new PrismaClient({ datasources: { db: { url: 'postgresql://nobody:x@127.0.0.1:1/none?connect_timeout=2' } } });
    const offline = buildApp(down);
    try {
      await offline.ready();
      const response = await offline.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone: `+919${tag}02` } });
      await failsWithout503(response);
    } finally {
      // Closing an app that never reached its database may itself report that
      await offline.close().catch(() => {});
      await down.$disconnect().catch(() => {});
      buildApp(flaky); // put the controllers back on the working client
    }
  }, 60000);
});
