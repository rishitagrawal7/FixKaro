import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

/** S0: the founder command runs on the server; the web apps pass CORS. */
describe('admin S0: first founder account and admin web CORS', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  let app: FastifyInstance;

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });

  afterAll(async () => {
    await app.close();
    await prisma.$disconnect();
  });

  // Creation and two-step enrolment are tested in first_admin_cli_real_db.test.ts; here only that the old name runs it
  it('assign-super-admin is the same server-only command, and refuses to run unattended', () => {
    const tsx = createRequire(import.meta.url).resolve('tsx/cli');
    let output = '';
    try {
      execFileSync(process.execPath, [tsx, 'scripts/assign-super-admin.ts', '9000000000'], { env: process.env, encoding: 'utf8', stdio: 'pipe' });
    } catch (e: any) {
      output = String(e.stderr);
    }
    expect(output).toContain('interactive terminal');
  }, 60000);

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
