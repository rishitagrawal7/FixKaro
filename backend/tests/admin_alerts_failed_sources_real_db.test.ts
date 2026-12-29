import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { uniquePhone, cleanupCreatedPhones } from './helpers/unique-values.js';

assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
const prisma = new PrismaClient();
let app: FastifyInstance;
let token: string;

const alerts = async () => (await app.inject({ method: 'GET', url: '/api/v1/admin/alerts', headers: { authorization: `Bearer ${token}` } })).json().data;

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();
  const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN' } });
  token = signJwt({ userId: user.id, role: 'ADMIN' }, getEnv().JWT_SECRET);
}, 60000);
afterEach(() => vi.restoreAllMocks());
afterAll(async () => {
  await app.close();
  await cleanupCreatedPhones(prisma);
  await prisma.$disconnect();
});

describe('Admin alerts say which sources could not be read', () => {
  it('names nothing when every source answers', async () => {
    const data = await alerts();
    expect(data.failedSources).toEqual([]);
    expect(data.alerts.filter((a: any) => a.type === 'ALERT_SOURCE_FAILED')).toEqual([]);
  });

  it('names the failed sources and adds a row, keeping the others', async () => {
    vi.spyOn(prisma.workerRating, 'findMany').mockRejectedValue(new Error('down'));
    vi.spyOn(prisma.paymentRefund, 'findMany').mockRejectedValue(new Error('down'));
    const data = await alerts();
    expect(data.failedSources).toEqual(['Low ratings', 'Failed refunds']);
    const row = data.alerts.find((a: any) => a.type === 'ALERT_SOURCE_FAILED');
    expect(row.message).toContain('Low ratings, Failed refunds');
    expect(data.totalAlerts).toBe(data.alerts.length);
  });
});
