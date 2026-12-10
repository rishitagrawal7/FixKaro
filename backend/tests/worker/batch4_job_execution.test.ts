import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('Batch 4: Job execution gaps (D1 masked call, D6 collect-cash)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let workerUserId = '';
  let workerProfileId = '';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const user = await prisma.user.create({
      data: {
        phone: `+9197${String(ts).slice(-8)}`,
        role: 'WORKER',
        isActive: true,
      },
    });
    workerUserId = user.id;
    const wp = await prisma.workerProfile.create({
      data: {
        userId: user.id,
        fullName: 'Batch4 Worker',
        verificationStatus: 'VERIFIED',
      },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: user.id, role: 'WORKER' }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    await app.close();
  });

  it('POST /api/v1/worker/jobs/:id/call-initiate returns callSessionId', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/00000000-0000-4000-8000-000000000001/call-initiate',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data?.callSessionId).toMatch(/^mock-call-/);
  });

  it('POST /api/v1/worker/jobs/:id/collect-cash increments cashInHandPaise', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/00000000-0000-4000-8000-000000000001/collect-cash',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 50000 },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data?.status).toBe('COLLECTED');
    expect(body.data?.amountPaise).toBe(50000);

    const updated = await prisma.workerProfile.findUnique({ where: { id: workerProfileId } });
    expect(Number(updated?.cashInHandPaise ?? 0n)).toBe(50000);
  });
});
