import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 6: Earnings PDF statement (E1)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let customerToken = '';
  let workerUserId = '';
  let workerProfileId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const user = await prisma.user.create({
      data: { phone: `+9194${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = user.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: user.id, fullName: 'Batch6 Worker', verificationStatus: 'VERIFIED' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: user.id, role: 'WORKER' }, getEnv().JWT_SECRET);
    customerToken = signJwt({ userId: user.id, role: 'CUSTOMER' }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('GET /api/v1/worker/earnings/statement returns valid PDF bytes', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/statement',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toContain('application/pdf');
    expect(res.body.startsWith('%PDF-1.4')).toBe(true);
  });

  it('rejects non-worker token with 403', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/statement',
      headers: { authorization: `Bearer ${customerToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
