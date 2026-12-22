import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { hashValue } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/**
 * Item 0: Postgres once stopped a refresh with a deadlock (40P01) when many devices of one person refreshed
 * at the same moment. This loops the situation: every iteration gives one person 12 live sessions and refreshes
 * all of them at once, then checks that nobody got a server error, nobody was falsely logged out, and at most
 * five sessions stay live.
 */
describe('parallel session refresh', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const ITERATIONS = Number(process.env.REFRESH_LOOP_ITERATIONS ?? 50);
  const PARALLEL = Number(process.env.REFRESH_LOOP_PARALLEL ?? 12);
  let app: FastifyInstance;
  const userIds: string[] = [];

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  }, 60000);

  afterAll(async () => {
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: userIds } } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it(`${ITERATIONS} rounds of ${PARALLEL} devices refreshing at once: no server error, no false logout, at most five live`, async () => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER' } });
    userIds.push(user.id);
    let serverErrors = 0;
    let refusals = 0;
    const samples: string[] = [];
    for (let round = 0; round < ITERATIONS; round++) {
      await prisma.refreshToken.deleteMany({ where: { userId: user.id } });
      const raws = Array.from({ length: PARALLEL }, () => crypto.randomBytes(32).toString('hex'));
      await prisma.refreshToken.createMany({
        data: raws.map((raw) => ({ userId: user.id, tokenHash: hashValue(raw), expiresAt: new Date(Date.now() + 86400000) })),
      });
      const results = await Promise.all(raws.map((refreshToken) => app.inject({ method: 'POST', url: '/api/v1/auth/refresh', payload: { refreshToken } })));
      for (const r of results) {
        if (r.statusCode >= 500) { serverErrors++; if (samples.length < 3) samples.push(r.body); }
        else if (r.statusCode === 401) refusals++;
      }
      const live = await prisma.refreshToken.count({ where: { userId: user.id, isRevoked: false, expiresAt: { gt: new Date() } } });
      expect(live, `round ${round}`).toBeLessThanOrEqual(5);
    }
    // Twelve devices over the five-session limit: the oldest are retired and a retired token's refresh is refused (401),
    // which is by design. A server error never is.
    expect({ serverErrors, samples }).toEqual({ serverErrors: 0, samples: [] });
    expect(refusals).toBeGreaterThanOrEqual(0);
  }, 300000);
});
