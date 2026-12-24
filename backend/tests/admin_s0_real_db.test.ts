import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { verifyTotp } from '../src/utils/totp.helper.js';
import { totpNow } from './helpers/totp-now.js';

/** S0: the founder can be created from the server and can sign in and enrol two-step login; the web apps pass CORS. */
describe('admin S0: first founder account and admin web CORS', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-6);
  const [fresh, customer, off] = [1, 2, 3].map((i) => `+9164${tag}0${i}`);
  const password = `S0-${tag}-long-enough`;
  const tsx = createRequire(import.meta.url).resolve('tsx/cli');
  const run = (script: string, ...args: string[]) => {
    try {
      return { ok: true, out: execFileSync(process.execPath, [tsx, `scripts/${script}`, ...args], { env: process.env, encoding: 'utf8', stdio: 'pipe' }) };
    } catch (e: any) {
      return { ok: false, out: `${e.stdout ?? ''}${e.stderr ?? ''}` };
    }
  };
  let app: FastifyInstance;

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });

  afterAll(async () => {
    const users = await prisma.user.findMany({ where: { phone: { in: [fresh, customer, off] } }, include: { adminUser: true } });
    const ids = users.map((u) => u.id);
    await prisma.adminTotp.deleteMany({ where: { adminUserId: { in: ids } } });
    await prisma.auditLog.deleteMany({ where: { actorId: { in: ids } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: { in: users.flatMap((u) => (u.adminUser ? [u.adminUser.id] : [])) } } });
    await prisma.adminUser.deleteMany({ where: { userId: { in: ids } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('creates the founder on a new number, is safe to repeat, and that account signs in and enrols two-step login', async () => {
    const first = run('assign-super-admin.ts', fresh.slice(3));
    expect(first.ok, first.out).toBe(true);
    expect(run('assign-super-admin.ts', fresh).ok).toBe(true);
    const user = await prisma.user.findUniqueOrThrow({ where: { phone: fresh }, include: { adminUser: { include: { adminUserRoles: true } } } });
    expect(user.role).toBe('ADMIN');
    expect(user.adminUser?.adminUserRoles).toHaveLength(1);
    expect(await prisma.auditLog.count({ where: { actorId: user.id, action: 'SUPER_ADMIN_ASSIGNED_BY_SERVER_SCRIPT' } })).toBe(1);

    const set = run('set-admin-password.ts', fresh, password, `founder.${tag}@example.test`);
    expect(set.ok, set.out).toBe(true);
    expect(set.out).not.toContain(password);
    const login = await app.inject({
      method: 'POST', url: '/api/v1/admin/auth/login', headers: { 'x-forwarded-for': `10.64.${Number(tag) % 250}.1` },
      payload: { identifier: fresh, password },
    });
    expect(login.statusCode, login.body).toBe(200);
    const headers = { authorization: `Bearer ${login.json().data.tokens.accessToken}` };
    const setup = await app.inject({ method: 'POST', url: '/api/v1/admin/governance/totp/setup', headers, payload: {} });
    expect(setup.statusCode, setup.body).toBe(201);
    const verify = await app.inject({ method: 'POST', url: '/api/v1/admin/governance/totp/verify', headers, payload: { token: totpNow(setup.json().data.secret) } });
    expect(verify.statusCode, verify.body).toBe(200);
    expect((await prisma.adminTotp.findUnique({ where: { adminUserId: user.id } }))?.isEnabled).toBe(true);
  }, 120000);

  it('turns a customer number into an admin only when told to, and never revives a deactivated account', async () => {
    const c = await prisma.user.create({ data: { phone: customer, role: 'CUSTOMER' } });
    await prisma.customerProfile.create({ data: { userId: c.id, fullName: 'S0 Customer', referralCode: `S0${tag}` } });
    expect(run('assign-super-admin.ts', customer).ok).toBe(false);
    expect((await prisma.user.findUniqueOrThrow({ where: { id: c.id } })).role).toBe('CUSTOMER');
    expect(run('assign-super-admin.ts', customer, '--convert').ok).toBe(true);
    expect((await prisma.user.findUniqueOrThrow({ where: { id: c.id } })).role).toBe('ADMIN');

    await prisma.user.create({ data: { phone: off, role: 'STAFF', isActive: false } });
    expect(run('assign-super-admin.ts', off).ok).toBe(false);
    expect((await prisma.user.findUniqueOrThrow({ where: { phone: off } })).role).toBe('STAFF');
  }, 120000);

  const preflight = (server: FastifyInstance, origin: string) =>
    server.inject({
      method: 'OPTIONS', url: '/api/v1/admin/me',
      headers: { origin, 'access-control-request-method': 'GET', 'access-control-request-headers': 'authorization,x-device-id,x-device-label,x-step-up-proof' },
    });

  it('allows the three web headers in the preflight', async () => {
    const res = await preflight(app, 'http://localhost:5000');
    const allowed = String(res.headers['access-control-allow-headers']).toLowerCase();
    for (const header of ['x-device-id', 'x-device-label', 'x-step-up-proof']) expect(allowed).toContain(header);
  });

  it('in production allows only the origins listed in the environment, never "*" with credentials', async () => {
    const env = getEnv() as any;
    const saved = { NODE_ENV: env.NODE_ENV, CORS_ORIGINS: env.CORS_ORIGINS, PAYMENT_GATEWAY_PROVIDER: env.PAYMENT_GATEWAY_PROVIDER };
    env.NODE_ENV = 'production';
    env.CORS_ORIGINS = 'https://admin.example.test,*';
    const server = buildApp(prisma);
    try {
      await server.ready();
      const listed = await preflight(server, 'https://admin.example.test');
      expect(listed.headers['access-control-allow-origin']).toBe('https://admin.example.test');
      expect(listed.headers['access-control-allow-credentials']).toBe('true');
      for (const origin of ['https://evil.example.test', 'http://localhost:5000']) {
        expect((await preflight(server, origin)).headers['access-control-allow-origin']).toBeUndefined();
      }
    } finally {
      Object.assign(env, saved);
      await server.close();
    }
  });
});
