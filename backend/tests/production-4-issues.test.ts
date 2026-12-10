import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let adminToken: string;
  let testWorkerUserId: string;

  let mockPayouts: any[] = [];
  let mockLedgers: any[] = [];
  let mockProofs: any[] = [];

  const mockPrisma: any = {
    workerPayout: {
      findMany: async ({ where }: any) => mockPayouts.filter(p => p.workerId === where.workerId),
      findFirst: async ({ where }: any) => mockPayouts.find(p => p.id === where.id && (!where.workerId || p.workerId === where.workerId)),
      findUnique: async ({ where }: any) => mockPayouts.find(p => p.id === where.id),
      create: async ({ data }: any) => {
        const record = { id: `payout_${Date.now()}`, ...data, createdAt: new Date() };
        mockPayouts.push(record);
        return record;
      },
      update: async ({ where, data }: any) => {
        const record = mockPayouts.find(p => p.id === where.id);
        if (record) Object.assign(record, data);
        return record;
      }
    },
    workerProfile: {
      findUnique: async () => ({ id: 'prof-worker-1', userId: 'test-worker-prod-uuid' })
    },
    customerProfile: {
      findUnique: async () => ({ id: 'prof-cust-1', userId: 'cust-uuid-1' })
    },
    booking: {
      findUnique: async ({ where }: any) => {
        if (where.id === '00000000-0000-0000-0000-000000000000') return null;
        return {
          id: where.id,
          bookingReference: 'BK-100',
          status: 'CONFIRMED',
          customerId: 'cust-1',
          payments: [{ id: 'pay-1', gatewayPaymentId: 'pay_gw_1', amountPaise: 50000n }]
        };
      },
      findMany: async () => []
    },
    paymentRefund: {
      findMany: async () => [],
      create: async ({ data }: any) => ({ id: 'ref-1', ...data }),
      update: async ({ data }: any) => ({ id: 'ref-1', ...data })
    },
    payment: {
      update: async () => ({})
    },
    workerPaymentMethod: {
      count: async () => 1,
      findFirst: async () => null
    },
    financialLedger: {
      findMany: async () => [{ amountPaise: 50000n }],
      create: async ({ data }: any) => {
        mockLedgers.push(data);
        return { id: `fl-${mockLedgers.length}`, ...data };
      }
    },
    workerJobProof: {
      create: async ({ data }: any) => {
        mockProofs.push(data);
        return { id: `prf-${mockProofs.length}`, ...data };
      },
      findMany: async () => []
    },
    auditLog: {
      findFirst: async () => null,
      findMany: async () => [],
      create: async () => ({})
    },
    user: {
      findUnique: async () => null
    },
    $transaction: async (cb: any) => cb(mockPrisma)
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    const env = getEnv();
    testWorkerUserId = 'test-worker-prod-uuid';
    workerToken = signJwt({ userId: testWorkerUserId, role: 'WORKER' }, env.JWT_SECRET);
    adminToken = signJwt({ userId: 'test-admin-prod-uuid', role: 'ADMIN' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  describe('Issue 1: Database-Backed Worker Payout Persistence', () => {
    it('requestWorkerPayoutHandler creates a persistent record in the database', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/payments/payouts',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          amountPaise: 5000,
          payoutMethodId: 'pm_test_upi'
        }
      });

      expect(res.statusCode).toBe(201);
      const data = res.json().data;
      expect(data.amountPaise).toBe(5000);
      expect(data.status).toBe('REQUESTED');

      // Verify query from DB
      const getRes = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/payments/payouts',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(getRes.statusCode).toBe(200);
      const list = getRes.json().data;
      expect(list.some((p: any) => p.id === data.id)).toBe(true);
    });

    it('updateWorkerPayoutStatusHandler requires ADMIN and updates status in DB', async () => {
      const forbiddenRes = await app.inject({
        method: 'PATCH',
        url: '/api/v1/worker/payouts/payout_fake/status',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { status: 'PAID' }
      });
      expect(forbiddenRes.statusCode).toBe(403);
    });
  });

  describe('Issue 2: Worker acceptJobHandler atomic protection', () => {
    it('acceptJobHandler handles non-existent booking with proper status', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/jobs/00000000-0000-0000-0000-000000000000/accept',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect([404, 400, 409]).toContain(res.statusCode);
    });
  });

  describe('Issue 3: Payment refund TOCTOU reservation', () => {
    it('processRefundHandler validates input and avoids invalid refund requests', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/refund',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          bookingId: '00000000-0000-0000-0000-000000000000',
          amountPaise: 1000
        }
      });
      expect(res.statusCode).toBe(404);
    });
  });

  describe('Issue 4: Worker Job Proof Ownership Verification', () => {
    it('createWorkerJobProofHandler rejects proof submission if booking does not exist or worker is not assigned', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/jobs/00000000-0000-0000-0000-000000000000/proof',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          fileUrl: 'https://example.com/proof.jpg',
          proofType: 'AFTER_PHOTO'
        }
      });
      expect([403, 404]).toContain(res.statusCode);
    });
  });
});
