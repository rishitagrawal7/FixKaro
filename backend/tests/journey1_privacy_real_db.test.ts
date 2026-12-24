import crypto from 'node:crypto';
import fs from 'node:fs';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { isOldEnough, maskUrlForLog } from '../src/services/privacy.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Review findings 6-8 (phone in logs, age check, consent withdrawal). */
describe('journey 1 privacy', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  let app: FastifyInstance;
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.21`;
  const workerToken = async () => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'WORKER', isActive: true } });
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid } as any });
    return { userId: user.id, headers: { authorization: `Bearer ${signJwt({ userId: user.id, role: 'WORKER', sid, ck: 'app' } as any, getEnv().JWT_SECRET, 3600)}`, 'x-forwarded-for': ip() } };
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });
  afterAll(async () => {
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  it('no controller logs a whole phone number', () => {
    for (const file of ['src/controllers/auth.controller.ts', 'src/controllers/worker.controller.ts']) {
      expect(fs.readFileSync(file, 'utf8')).not.toMatch(/log\.(info|warn|error)\(\{\s*phone\s*[,}]/);
    }
  });

  it('masks a phone number searched in a URL, and leaves ids alone', () => {
    expect(maskUrlForLog('/api/v1/admin/customers-360?search=9876543210&page=1')).toBe('/api/v1/admin/customers-360?search=[masked]&page=1');
    expect(maskUrlForLog('/x?q=%2B91%2098765%2043210')).toBe('/x?q=[masked]');
    expect(maskUrlForLog('/x?ref=9876543210')).toBe('/x?ref=********10');
    expect(maskUrlForLog('/api/v1/bookings/12345678-0000-4000-a000-000000000000')).toBe('/api/v1/bookings/12345678-0000-4000-a000-000000000000');
  });

  it('refuses a professional under 18 and keeps the date out', async () => {
    const worker = await workerToken();
    await prisma.workerProfile.create({ data: { userId: worker.userId, fullName: 'Young' } });
    const res = await app.inject({ method: 'PATCH', url: '/api/v1/worker/profile', headers: worker.headers, payload: { dateOfBirth: `${new Date().getFullYear() - 16}-01-01` } });
    expect(res.statusCode, res.body).toBe(400);
    expect(res.json().error.code).toBe('AGE_UNDER_MINIMUM');
    expect((await prisma.workerProfile.findUniqueOrThrow({ where: { userId: worker.userId } })).dateOfBirth).toBeNull();
    expect(isOldEnough('2008-06-15', new Date('2026-06-15T12:00:00Z'))).toBe(true);
    expect(isOldEnough('2008-06-16', new Date('2026-06-15T12:00:00Z'))).toBe(false);
  });

  it('refuses a sign-in that says the person is under age', async () => {
    const res = await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', headers: { 'x-forwarded-for': ip() }, payload: { phone: uniquePhone(), ageConfirmed: false } });
    expect(res.statusCode, res.body).toBe(400);
    expect(res.json().error.code).toBe('AGE_UNDER_MINIMUM');
  });

  it('records consent withdrawal and takes the professional offline', async () => {
    const worker = await workerToken();
    await prisma.workerProfile.create({ data: { userId: worker.userId, fullName: 'Leaving', isOnline: true } });
    await app.inject({ method: 'PATCH', url: '/api/v1/worker/profile', headers: worker.headers, payload: { dateOfBirth: '1990-01-01' } });
    await app.inject({ method: 'PATCH', url: '/api/v1/worker/profile', headers: worker.headers, payload: { dateOfBirth: null } });
    expect((await prisma.workerProfile.findUniqueOrThrow({ where: { userId: worker.userId } })).dateOfBirth).not.toBeNull();
    const res = await app.inject({ method: 'POST', url: '/api/v1/consent/withdraw', headers: worker.headers, payload: {} });
    expect(res.statusCode, res.body).toBe(200);
    expect((await prisma.workerProfile.findUniqueOrThrow({ where: { userId: worker.userId } })).isOnline).toBe(false);
    expect(await prisma.auditLog.count({ where: { actorId: worker.userId, action: 'CONSENT_WITHDRAWN' } })).toBe(1);
  });
});
