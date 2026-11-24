import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, VerificationStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient, workerLedgerStore } from '../src/controllers/worker.controller.js';
import { setBookingPrismaClient } from '../src/controllers/booking.controller.js';

describe('Worker Batch 3 Gap-Fill: Earnings History, Payout Constraints, Idempotency, and UTR Confirmation', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  let workerUser: any;
  let workerProfile: any;
  let workerToken: string;

  let adminUser: any;
  let adminToken: string;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();

    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setBookingPrismaClient(prisma);

    const testWorkPhone = '+919666611111';
    const testAdminPhone = '+919666622222';

    await prisma.user.deleteMany({
      where: { phone: { in: [testWorkPhone, testAdminPhone] } }
    });

    workerUser = await prisma.user.create({
      data: {
        phone: testWorkPhone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 3 Worker',
            isOnline: true,
            verificationStatus: VerificationStatus.VERIFIED
          }
        }
      },
      include: { workerProfile: true }
    });
    workerProfile = workerUser.workerProfile;

    workerToken = signJwt({
      userId: workerUser.id,
      role: 'WORKER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    adminUser = await prisma.user.create({
      data: {
        phone: testAdminPhone,
        email: 'admin.batch3@fixkaro.in',
        role: UserRole.ADMIN,
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Batch 3 Admin',
            department: 'OPERATIONS'
          }
        }
      }
    });

    adminToken = signJwt({
      userId: adminUser.id,
      role: 'ADMIN',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    workerLedgerStore.set(workerUser.id, [
      {
        id: `ledger_b3_${Date.now()}`,
        bookingId: `bk_${Date.now()}`,
        amountPaise: 250000,
        description: 'Job completed payout credit',
        createdAt: new Date().toISOString()
      }
    ]);
  });

  afterAll(async () => {
    if (prisma) {
      if (workerUser?.id) {
        workerLedgerStore.delete(workerUser.id);
        await (prisma as any).workerPayout?.deleteMany({
          where: { workerId: workerUser.id }
        });
      }
      const uIds = [workerUser?.id, adminUser?.id].filter(Boolean);
      if (uIds.length > 0) {
        await prisma.user.deleteMany({
          where: { id: { in: uIds } }
        });
      }
      await prisma.$disconnect();
    }
    if (app) {
      await app.close();
    }
  });

  it('retrieves earnings history with accurate breakdown and positive credit ledger entries', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/history',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.summary).toBeDefined();
    expect(Array.isArray(body.data.transactions)).toBe(true);
    expect(body.data.transactions.length).toBeGreaterThanOrEqual(1);
    expect(body.data.summary.availableBalancePaise).toBeGreaterThan(0);
  });

  it('rejects payout requests with non-positive amounts', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 0 }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_AMOUNT');
  });

  it('rejects payout amounts that exceed withdrawable balance', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 9999999 }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INSUFFICIENT_BALANCE');
  });

  it('safely handles idempotent payout requests without creating duplicate records', async () => {
    const testIdempotencyKey = `payout-idemp-${Date.now()}`;
    const payload = { amountPaise: 50000 };

    const firstRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: {
        authorization: `Bearer ${workerToken}`,
        'x-idempotency-key': testIdempotencyKey
      },
      payload
    });

    expect(firstRes.statusCode).toBe(201);
    const firstBody = JSON.parse(firstRes.body);
    expect(firstBody.success).toBe(true);
    const payoutId = firstBody.data.id;

    const secondRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: {
        authorization: `Bearer ${workerToken}`,
        'x-idempotency-key': testIdempotencyKey
      },
      payload
    });

    expect(secondRes.statusCode).toBe(200);
    const secondBody = JSON.parse(secondRes.body);
    expect(secondBody.success).toBe(true);
    expect(secondBody.data.id).toBe(payoutId);
  });

  it('allows admin to update payout status with UTR reference upon bank transfer execution', async () => {
    const payout = await (prisma as any).workerPayout.findFirst({
      where: { workerId: workerUser.id },
      orderBy: { createdAt: 'desc' }
    });

    const utr = `UTR${Date.now()}`;
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/payouts/${payout.id}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: 'PAID',
        providerReference: utr
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('PAID');
    expect(body.data.providerReference).toBe(utr);
  });
});
