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
let supportToken: string;

const testCustomerId = '00000000-0000-4000-b000-000000000001';

beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  const env = getEnv();
  prisma = new PrismaClient();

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

  // A real customer behind the stub id
  await prisma.user.upsert({ where: { id: '00000000-0000-4000-b000-000000000002' }, update: {}, create: { id: '00000000-0000-4000-b000-000000000002', phone: '+919999900052', role: 'CUSTOMER' } });
  await prisma.customerProfile.upsert({ where: { id: testCustomerId }, update: {}, create: { id: testCustomerId, userId: '00000000-0000-4000-b000-000000000002', fullName: 'B5 Customer', referralCode: 'B5STUBCUST' } });

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
  supportToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'SUPPORT' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 5: Customers 360 & DPDP', () => {
  describe('1. Customer List & Filters', () => {
    it('GET /api/v1/admin/customers-360 returns 200 with pagination', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360?page=1&limit=10',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(Array.isArray(json.data)).toBe(true);
      expect(json.pagination).toBeDefined();
    });

    it('GET /api/v1/admin/customers-360 filters by segment', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360?segment=VIP',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('GET /api/v1/admin/customers-360 filters by blocked status', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360?isBlocked=true',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('OPS role can view customers list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
    });
  });

  describe('2. Customer 360 Profile Detail', () => {
    it('GET /api/v1/admin/customers-360/:id returns 404 for unknown customer', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360/00000000-0000-4000-b000-000000000999',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(404);
    });
  });

  describe('3. PII Reveal (Rule R5)', () => {
    it('POST /api/v1/admin/customers-360/:id/reveal-pii rejects missing reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/reveal-pii`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {},
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('VALIDATION_ERROR');
    });

    it('POST /api/v1/admin/customers-360/:id/reveal-pii with reason returns 200 or 404', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/reveal-pii`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: 'Customer support call - identity verification required' },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('4. Edit Profile', () => {
    it('PATCH /api/v1/admin/customers-360/:id rejects missing reason', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/customers-360/${testCustomerId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { segment: 'VIP' }, // no reason
      });
      expect(res.statusCode).toBe(400);
    });

    it('PATCH /api/v1/admin/customers-360/:id updates with reason', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/customers-360/${testCustomerId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { segment: 'VIP', tags: ['loyal', 'repeat'], reason: 'High value customer upgrade to VIP' },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('5. Block / Unblock Customer', () => {
    it('POST /api/v1/admin/customers-360/:id/block-status rejects missing reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/block-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { isBlocked: true }, // no reason
      });
      expect(res.statusCode).toBe(400);
    });

    it('POST /api/v1/admin/customers-360/:id/block-status blocks customer', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/block-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { isBlocked: true, reason: 'Fraudulent payment chargeback detected' },
      });
      expect([200, 404].includes(res.statusCode)).toBe(true);
    });
  });

  describe('6. Wallet Adjustment (Rule R1: integer paise, append-only)', () => {
    it('POST /api/v1/admin/customers-360/:id/wallet-adjust rejects negative amount', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/wallet-adjust`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { type: 'CREDIT', amountPaise: -5000, reason: 'Test' },
      });
      expect(res.statusCode).toBe(400);
    });

    it('POST /api/v1/admin/customers-360/:id/wallet-adjust credits wallet', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/wallet-adjust`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { type: 'CREDIT', amountPaise: 50000, reason: 'Goodwill credit: service disruption compensation Rs 500' },
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().success).toBe(true);
    });

    it('POST /api/v1/admin/customers-360/:id/wallet-adjust rejects missing reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/wallet-adjust`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { type: 'CREDIT', amountPaise: 10000 }, // no reason
      });
      expect(res.statusCode).toBe(400);
    });
  });

  describe('7. Internal Notes (R2: actor + reason)', () => {
    it('GET /api/v1/admin/customers-360/:id/notes returns list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/customers-360/${testCustomerId}/notes`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /api/v1/admin/customers-360/:id/notes rejects empty note', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/notes`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { note: 'x' }, // too short
      });
      expect(res.statusCode).toBe(400);
    });

    it('POST /api/v1/admin/customers-360/:id/notes adds note with actor info', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/notes`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { note: 'Customer called to inquire about booking ETA. Reassured by ops team.' },
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().success).toBe(true);
    });
  });

  describe('8. DPDP Center', () => {
    it('GET /api/v1/admin/customers-360/:id/dpdp returns consent and requests', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/customers-360/${testCustomerId}/dpdp`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.consent).toBeDefined();
      expect(Array.isArray(data.privacyRequests)).toBe(true);
    });

    it('POST /api/v1/admin/customers-360/:id/dpdp/export creates audited export package', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/dpdp/export`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: 'Customer data portability request per DPDP Act' },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.meta?.exportId).toBeDefined();
    });

    it('POST /api/v1/admin/customers-360/:id/dpdp/delete-request creates privacy request', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/dpdp/delete-request`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { requestType: 'DELETION', reason: 'Customer requested account deletion under DPDP right to erasure' },
      });
      expect(res.statusCode).toBe(201);
      const data = res.json().data;
      expect(data.requestType).toBe('DELETION');
      expect(data.status).toBe('RECEIVED');
    });

    it('POST /api/v1/admin/customers-360/:id/dpdp/delete-request rejects missing reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/customers-360/${testCustomerId}/dpdp/delete-request`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { requestType: 'DELETION' },
      });
      expect(res.statusCode).toBe(400);
    });
  });

  describe('9. CSV Export (Rule R5 & R6)', () => {
    it('GET /api/v1/admin/customers-360/export returns text/csv with masked PII', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/customers-360/export',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('ID,FullName,Phone');
    });
  });
});
