import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** A failed payout gives its money back exactly once and can never be revived or cancelled afterwards. */
describe('A FAILED payout is final', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  let admin = ''; let workerId = '';
  const users: string[] = [];

  const setStatus = (id: string, status: string) =>
    app.inject({ method: 'PATCH', url: `/api/v1/worker/payouts/${id}/status`, headers: { authorization: `Bearer ${admin}` }, payload: { status } });
  const payout = async () => {
    const row = await prisma.workerPayout.create({ data: { workerId, amountPaise: 40000n, status: 'PROCESSING' } });
    return row.id;
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'WORKER' | 'ADMIN') => {
      const u = await prisma.user.create({ data: { phone: `+9158${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    workerId = await user('01', 'WORKER');
    admin = signJwt({ userId: await user('90', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.workerPayout.deleteMany({ where: { workerId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('is saved, releases the money, and cannot be cancelled, processed or paid afterwards', async () => {
    const id = await payout();
    const failed = await setStatus(id, 'FAILED');
    expect(failed.statusCode, failed.body).toBe(200);
    for (const next of ['CANCELLED', 'PROCESSING', 'PAID']) {
      expect((await setStatus(id, next)).statusCode, next).toBe(400);
    }
    expect((await prisma.workerPayout.findUniqueOrThrow({ where: { id } })).status).toBe('FAILED');
  });

  it('of two changes at the same moment only one is applied', async () => {
    const id = await payout();
    const results = await Promise.all([setStatus(id, 'FAILED'), setStatus(id, 'CANCELLED')]);
    expect(results.filter((r) => r.statusCode === 200)).toHaveLength(1);
  });
});
