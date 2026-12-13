import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { MEMORY_ONLY_ADMIN_ROUTES, UNSAVED_TOOLS_FLAG } from '../src/config/memory-only-routes.js';

/** Tools that would lose what is typed into them are OFF unless someone switches them on. */
describe('Memory-only features in the pilot', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const saved = process.env.ADMIN_UNSAVED_TOOLS;
  let app: FastifyInstance;
  let admin = ''; let customer = ''; let customerUserId = '';
  const users: string[] = [];

  const call = (method: 'GET' | 'POST', url: string, token: string, payload?: object) =>
    app.inject({ method, url, headers: { authorization: `Bearer ${token}` }, payload });

  beforeAll(async () => {
    delete process.env.ADMIN_UNSAVED_TOOLS;
    resetEnvForTesting();
    await prisma.featureFlag.deleteMany({ where: { key: UNSAVED_TOOLS_FLAG } });
    app = buildApp(prisma);
    await app.ready();
    const user = async (suffix: string, role: 'ADMIN' | 'CUSTOMER') => {
      const u = await prisma.user.create({ data: { phone: `+9156${tag}${suffix}`, role } });
      users.push(u.id);
      return u.id;
    };
    admin = signJwt({ userId: await user('90', 'ADMIN'), role: 'SUPER_ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET, 3600);
    customerUserId = await user('01', 'CUSTOMER');
    customer = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    await prisma.featureFlag.deleteMany({ where: { key: UNSAVED_TOOLS_FLAG } });
    await prisma.customerSupportTicket.deleteMany({ where: { customerId: customerUserId } });
    await prisma.user.deleteMany({ where: { id: { in: users } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
    if (saved === undefined) delete process.env.ADMIN_UNSAVED_TOOLS;
    else process.env.ADMIN_UNSAVED_TOOLS = saved;
    resetEnvForTesting();
  });

  it('refuses them by default and opens them only when the flag is switched on', async () => {
    const tries = () => Promise.all([
      call('POST', '/api/v1/admin/tasks', admin, { title: 'x' }),
      call('POST', '/api/v1/admin/incidents', admin, { incidentType: 'X', severity: 'LOW', entityId: 'e1' }),
      call('POST', '/api/v1/admin/governance/approvals', admin, {}),
      call('POST', '/api/v1/admin/compensation/policies', admin, {}),
      call('POST', '/api/v1/admin/communications/test-send', admin, {}),
    ]);
    for (const response of await tries()) {
      expect(response.statusCode, response.body).toBe(403);
      expect(response.json().error.code).toBe('FEATURE_NOT_ENABLED');
    }
    await prisma.featureFlag.create({ data: { key: UNSAVED_TOOLS_FLAG, enabled: true, label: 'Unsaved tools' } });
    await new Promise((resolve) => setTimeout(resolve, 50));
    const { invalidateFeatureFlagCache } = await import('../src/services/feature-flag.service.js') as any;
    invalidateFeatureFlagCache?.();
    for (const response of await tries()) expect(response.json().error?.code).not.toBe('FEATURE_NOT_ENABLED');
  });

  it('asks for sign-in first, and reads stay open', async () => {
    const anonymous = await app.inject({ method: 'POST', url: '/api/v1/admin/tasks', payload: {} });
    expect(anonymous.statusCode).toBe(401);
    expect((await call('GET', '/api/v1/admin/tasks', admin)).statusCode).toBe(200);
  });

  it('every admin write whose data lives only in memory is on the list', () => {
    const source = fs.readFileSync(path.join(__dirname, '..', 'src', 'routes', 'admin.routes.ts'), 'utf8');
    const stores = [...source.matchAll(/^(?:export )?(?:const|let) ((?:_|memory|mem[A-Z])\w+)\b/gm)].map((m) => m[1]);
    const starts = [...source.matchAll(/^\s*fastify\.(get|post|put|patch|delete)\(\s*['"]([^'"]+)['"]/gm)];
    const missing = starts.flatMap((match, i) => {
      const body = source.slice(match.index, starts[i + 1]?.index ?? source.length).split('\n// ')[0];
      const memory = stores.some((s) => new RegExp(`\\b${s}\\b`).test(body));
      const database = /prisma(?: as any\))?\??\.\$?\w+\??\.?(findMany|findFirst|findUnique|create|update|upsert|delete|count|aggregate|groupBy)/.test(body);
      const route = `${match[1].toUpperCase()} ${match[2]}`;
      return memory && !database && match[1] !== 'get' && !MEMORY_ONLY_ADMIN_ROUTES.has(route) ? [route] : [];
    });
    expect(missing).toEqual([]);
  });

  it("a customer's safety report is saved, not kept in memory", async () => {
    const response = await call('POST', '/api/v1/customer/verify-worker/w-123/report-suspicious', customer, { reason: 'Impersonation', description: 'Not the person in the photo' });
    expect(response.statusCode, response.body).toBe(201);
    const ticket = await prisma.customerSupportTicket.findFirstOrThrow({ where: { customerId: customerUserId } });
    expect(ticket).toMatchObject({ category: 'SAFETY_REPORT', priority: 'HIGH', status: 'OPEN' });
    expect(response.json().data.id).toBe(ticket.id);
  });
});
