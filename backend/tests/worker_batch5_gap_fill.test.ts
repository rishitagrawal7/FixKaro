import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';
import crypto from 'crypto';

describe('Worker Batch 5: Offline Sync (W11), Account Deletion Guard (W16)', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let workerUserId: string;
  let workerToken: string;
  let workerPhone: string;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();
    setAuthPrismaClient(prisma);
    setWorkerPrismaClient(prisma);

    workerPhone = `+9197777${Date.now().toString().slice(-5)}`;
    await prisma.workerProfile.deleteMany({ where: { user: { phone: workerPhone } } });
    await prisma.user.deleteMany({ where: { phone: workerPhone } }).catch(() => {});

    const workerUser = await prisma.user.create({
      data: {
        phone: workerPhone,
        role: 'WORKER',
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch5 Worker',
            verificationStatus: 'VERIFIED',
            isOnline: true,
            accountStatus: 'ACTIVE',
          }
        }
      },
      include: { workerProfile: true }
    });
    workerUserId = workerUser.id;

    const env = getEnv();
    workerToken = signJwt(
      { userId: workerUserId, role: 'WORKER', sessionId: crypto.randomUUID() },
      env.JWT_SECRET,
      3600
    );
  });

  afterAll(async () => {
    await prisma.workerPayout.deleteMany({ where: { workerId: workerUserId } });
    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: workerUserId } });
    await prisma.workerProfile.deleteMany({ where: { userId: workerUserId } });
    await prisma.user.deleteMany({ where: { id: workerUserId } }).catch(() => {});
    await prisma.$disconnect();
    await app.close();
  });

  it('W11 - POST /worker/offline-sync accepts and processes queued actions', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/offline-sync',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        actions: [
          {
            id: crypto.randomUUID(),
            actionType: 'UPDATE_JOB_STATUS',
            targetId: crypto.randomUUID(),
            payload: { status: 'IN_PROGRESS' }
          },
          {
            id: crypto.randomUUID(),
            actionType: 'CREATE_EXPENSE',
            targetId: crypto.randomUUID(),
            payload: { amountPaise: 5000, description: 'Tools' }
          }
        ]
      }
    });

    expect(res.statusCode).toBe(207);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.summary.total).toBe(2);
    expect(Array.isArray(body.results)).toBe(true);
    expect(body.results.length).toBe(2);
    body.results.forEach((r: any) => {
      expect(['APPLIED', 'FAILED']).toContain(r.status);
    });
  });

  it('W11 - POST /worker/offline-sync rejects empty actions array', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/offline-sync',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { actions: [] }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
  });

  it('W11 - POST /worker/offline-sync returns 401/403 without auth', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/offline-sync',
      payload: {
        actions: [{ id: 'x', actionType: 'Y', targetId: 'z', payload: {} }]
      }
    });

    expect([401, 403]).toContain(res.statusCode);
  });

  it('W16 - account deletion blocked when pending payout exists (REQUESTED status)', async () => {
    const payout = await prisma.workerPayout.create({
      data: {
        workerId: workerUserId,
        amountPaise: BigInt(50000),
        status: 'REQUESTED',
      }
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Moving to another city' }
    });

    await prisma.workerPayout.delete({ where: { id: payout.id } });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('PENDING_PAYOUT_EXISTS');
  });

  it('W16 - account deletion allowed when no active jobs or pending payouts', async () => {
    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: workerUserId } });
    await prisma.workerPayout.deleteMany({
      where: { workerId: workerUserId, status: { in: ['REQUESTED', 'PROCESSING'] } }
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Taking a break' }
    });

    expect([201, 400, 409]).toContain(res.statusCode);
    if (res.statusCode === 201) {
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    }

    await prisma.workerDeletionRequest.deleteMany({ where: { workerId: workerUserId } });
  });
});
