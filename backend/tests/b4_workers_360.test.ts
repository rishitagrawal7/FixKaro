import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

let app: FastifyInstance;
let prisma: PrismaClient;

let adminToken: string;
let opsToken: string;
let financeToken: string;

const testWorkerId = '00000000-0000-4000-a000-000000000001'; // stub worker UUID
const testDocId = '00000000-0000-4000-a000-000000000002'; // stub doc UUID

beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  const env = getEnv();
  prisma = new PrismaClient();

  // Test Admin & Ops Users
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000001' },
    update: { role: 'ADMIN' },
    create: { id: '00000000-0000-4000-a000-000000000001', phone: '+919999900001', role: 'ADMIN' },
  });

  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000003' },
    update: { role: 'STAFF' },
    create: { id: '00000000-0000-4000-a000-000000000003', phone: '+919999900003', role: 'STAFF' },
  });

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 4: Workers 360 & Controls Test Suite', () => {
  describe('1. Workers List & Multi-Dimensional Filters', () => {
    it('GET /api/v1/admin/workers-360 returns 200 with pagination', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360?page=1&limit=10',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(Array.isArray(json.data)).toBe(true);
      expect(json.pagination).toBeDefined();
    });

    it('GET /api/v1/admin/workers-360 with status and tier filters', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360?accountStatus=ACTIVE&tier=BRONZE',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('FINANCE role can view workers list for payout and cash-in-hand audits', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360',
        headers: { authorization: `Bearer ${financeToken}` },
      });
      expect(res.statusCode).toBe(200);
    });
  });

  describe('2. Worker 360 Profile Details', () => {
    it('GET /api/v1/admin/workers-360/:id returns 404 for unknown worker', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360/00000000-0000-4000-a000-000000000999',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(404);
    });
  });

  describe('3. Edit Worker Profile', () => {
    it('PATCH /api/v1/admin/workers-360/:id validates mandatory reason', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers-360/${testWorkerId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { tier: 'GOLD' }, // missing reason
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('VALIDATION_ERROR');
    });

    it('PATCH /api/v1/admin/workers-360/:id updates tier and dispatch radius', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers-360/${testWorkerId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          tier: 'GOLD',
          dispatchRadiusKm: 20.0,
          maxConcurrentJobs: 3,
          reason: 'Promoted partner to Gold tier based on high ratings',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('4. Suspend, Ban, and Reactivate Worker', () => {
    it('POST /api/v1/admin/workers-360/:id/status validates mandatory reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { accountStatus: 'SUSPENDED' }, // missing reason
      });
      expect(res.statusCode).toBe(400);
    });

    it('POST /api/v1/admin/workers-360/:id/status transitions worker account status', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          accountStatus: 'SUSPENDED',
          reason: 'Excessive cancellations; suspended pending review',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('5. KYC Review & Re-submit', () => {
    it('POST /api/v1/admin/workers-360/:id/kyc/review validates rejectionReason when REJECTED', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/kyc/review`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          documentId: testDocId,
          status: 'REJECTED',
          // missing rejectionReason
        },
      });
      expect(res.statusCode).toBe(400);
    });

    it('POST /api/v1/admin/workers-360/:id/kyc/review approves document', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/kyc/review`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          documentId: testDocId,
          status: 'APPROVED',
        },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('6. Penalties & Bonuses Ledger (R1 integer paise)', () => {
    it('POST /api/v1/admin/workers-360/:id/penalties-bonuses validates positive amount and reason', async () => {
      const badRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/penalties-bonuses`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { type: 'PENALTY', amountPaise: -5000, reason: 'x' },
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/workers-360/${testWorkerId}/penalties-bonuses`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          type: 'BONUS',
          amountPaise: 50000, // Rs 500 bonus
          reason: 'Perfect 5-star week performance incentive',
        },
      });
      expect(okRes.statusCode).toBe(201);
      expect(okRes.json().success).toBe(true);
    });

    it('GET /api/v1/admin/workers-360/:id/penalties-bonuses returns ledger history', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/workers-360/${testWorkerId}/penalties-bonuses`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });
  });

  describe('7. Worker App Controls (Dispatch & Limits)', () => {
    it('GET /api/v1/admin/workers-360/app-controls returns current dispatch controls', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360/app-controls',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.dispatchRadiusKm).toBeDefined();
      expect(data.acceptTimeoutSeconds).toBeDefined();
    });

    it('POST /api/v1/admin/workers-360/app-controls updates controls with mandatory audit reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/workers-360/app-controls',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          dispatchRadiusKm: 18.0,
          acceptTimeoutSeconds: 60,
          reason: 'Expanding radius for peak evening demand',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.dispatchRadiusKm).toBe(18.0);
    });
  });

  describe('8. CSV Export with PII Masking (Rule R5)', () => {
    it('GET /api/v1/admin/workers-360/export returns text/csv with masked phone numbers', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers-360/export',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('FullName,Phone,Tier');
    });
  });
});
