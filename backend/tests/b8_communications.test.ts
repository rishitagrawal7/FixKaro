import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

let app: FastifyInstance;
let prisma: PrismaClient;
let adminToken: string;
let opsToken: string;
let financeToken: string;

let testCampaignId: string;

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

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 8: Communications & Broadcast Campaigns', () => {
  describe('1. RBAC & Access Controls', () => {
    it('OPS role has access to communications campaigns', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/communications/campaigns',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });

    it('FINANCE role is denied access (403) to communications hub', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/communications/campaigns',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { name: 'Unauthorized Campaign' },
      });
      expect(res.statusCode).toBe(403);
    });
  });

  describe('2. Broadcast Campaigns Lifecycle', () => {
    it('POST /campaigns validates mandatory parameters and reason', async () => {
      const badRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/communications/campaigns',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { name: 'Diwali Special' }, // missing targetAudience, reason, etc.
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/communications/campaigns',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          name: 'Diwali Festive AC Servicing Blast',
          targetAudience: 'CUSTOMERS',
          channels: ['SMS', 'WHATSAPP'],
          title: 'Special Rs 150 Off Festive Deal',
          messageBody: 'Get Rs 150 off on deep cleaning and AC services today with code FESTIVE150.',
          rateLimitPerSec: 100,
          reason: 'Festive promotion broadcast campaign for Delhi NCR customer segment',
        },
      });
      expect(okRes.statusCode).toBe(201);
      const json = okRes.json();
      expect(json.success).toBe(true);
      expect(json.data.status).toBe('DRAFT');
      testCampaignId = json.data.id;
    });

    it('GET /campaigns returns list of campaigns', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/communications/campaigns',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('GET /campaigns/:id returns detail of specific campaign', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/communications/campaigns/${testCampaignId}`,
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.name).toContain('Diwali Festive');
    });

    it('POST /campaigns/:id/send dispatches broadcast with opt-out enforcement', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/communications/campaigns/${testCampaignId}/send`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          reason: 'Approved by content lead; initiating blast transmission',
        },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.data.status).toBe('COMPLETED');
      expect(json.data.sentCount).toBeGreaterThan(0);
      expect(json.data.optOutCount).toBeDefined();
    });
  });

  describe('3. Single Test Send', () => {
    it('POST /test-send validates recipient and sends test message', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/communications/test-send',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          channel: 'SMS',
          recipient: '+919999900001',
          messageBody: 'FixKaro test preview message.',
          reason: 'Internal QA verification of SMS gateway formatting',
        },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.data.status).toBe('DELIVERED');
      expect(json.data.recipient).toContain('*****'); // PII masked
    });
  });

  describe('4. Delivery Logs (Rule R5 Masked)', () => {
    it('GET /delivery-logs returns attempts with masked recipients', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/communications/delivery-logs',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(Array.isArray(json.data)).toBe(true);
      if (json.data.length > 0) {
        expect(json.data[0].recipientMasked).toBeDefined();
      }
    });
  });

  describe('5. Provider Configuration (Masked Secrets)', () => {
    it('GET /providers returns providers with masked secrets', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/communications/providers',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      const list = res.json().data;
      expect(Array.isArray(list)).toBe(true);
      expect(list.length).toBeGreaterThan(0);
      expect(list[0].apiKeyMasked).toContain('****');
    });

    it('POST /providers updates provider and masks secret key', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/communications/providers',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          providerName: 'TWILIO_SMS',
          channel: 'SMS',
          apiKey: 'AC9876543210fedcba',
          apiSecret: 'secret_live_tok_9988',
          senderId: 'FIXKRO',
          isPrimary: false,
          reason: 'Configuring backup SMS gateway provider',
        },
      });
      expect(res.statusCode).toBe(201);
      const json = res.json();
      expect(json.data.apiKeyMasked).toContain('****');
      expect(json.data.apiSecretMasked).toContain('****');
    });
  });

  describe('6. Audited CSV Export', () => {
    it('GET /export returns CSV format', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/communications/export?type=campaigns',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('ID,Name,TargetAudience');
    });
  });
});
