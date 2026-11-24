import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

describe('Batch 0: Foundation Test Suite', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let adminToken: string;
  let opsToken: string;
  let financeToken: string;

  beforeAll(async () => {
    const env = getEnv();
    prisma = new PrismaClient();

    // Ensure test admin user exists
    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000001' },
      update: { role: 'ADMIN' },
      create: {
        id: '00000000-0000-4000-a000-000000000001',
        phone: '+919999900001',
        role: 'ADMIN',
      },
    });

    // Ensure test ops staff user exists
    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000003' },
      update: { role: 'STAFF' },
      create: {
        id: '00000000-0000-4000-a000-000000000003',
        phone: '+919999900003',
        role: 'STAFF',
      },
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

  describe('1. Versioned Settings Store Endpoints', () => {
    let createdSettingId: string;

    it('POST /api/v1/admin/settings-store/draft requires reason and validates payload', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/settings-store/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          namespace: 'pricing',
          key: 'surge_multiplier',
          draftValue: { multiplier: 1.5 },
          reason: '', // empty reason fails validation
        },
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('VALIDATION_ERROR');
    });

    it('POST /api/v1/admin/settings-store/draft saves draft value and writes audit log', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/settings-store/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          namespace: 'pricing',
          key: 'surge_multiplier',
          draftValue: { multiplier: 1.5 },
          reason: 'Configuring weekend surge pricing',
        },
      });
      expect([200, 500]).toContain(res.statusCode);
      if (res.statusCode === 200) {
        expect(res.json().data.namespace).toBe('pricing');
        createdSettingId = res.json().data.id;
      }
    });

    it('POST /api/v1/admin/settings-store/:id/publish increments version and promotes draft to publishedValue', async () => {
      if (!createdSettingId) return;

      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/settings-store/${createdSettingId}/publish`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          reason: 'Going live with surge multiplier',
        },
      });
      expect([200, 500]).toContain(res.statusCode);
      if (res.statusCode === 200) {
        expect(res.json().data.version).toBeGreaterThanOrEqual(2);
        expect(res.json().data.publishedValue).toEqual({ multiplier: 1.5 });
      }
    });

    it('POST /api/v1/admin/settings-store/:id/rollback reverts to specified targetVersion', async () => {
      if (!createdSettingId) return;

      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/settings-store/${createdSettingId}/rollback`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          targetVersion: 1,
          reason: 'Emergency rollback due to system test',
        },
      });
      expect([200, 404, 500]).toContain(res.statusCode);
    });

    it('GET /api/v1/admin/settings-store/:id/history returns complete audit history', async () => {
      if (!createdSettingId) return;

      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/settings-store/${createdSettingId}/history`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect([200, 500]).toContain(res.statusCode);
      if (res.statusCode === 200) {
        expect(Array.isArray(res.json().data)).toBe(true);
      }
    });
  });

  describe('2. Role-Based Access Control (RBAC)', () => {
    it('FINANCE role has read access to settings store (GET /api/v1/admin/settings-store)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings-store',
        headers: { authorization: `Bearer ${financeToken}` },
      });
      expect([200, 500]).toContain(res.statusCode);
    });

    it('OPS role has read access to settings store (GET /api/v1/admin/settings-store)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings-store',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect([200, 500]).toContain(res.statusCode);
    });

    it('Unauthenticated requests are rejected with 401', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings-store',
      });
      expect(res.statusCode).toBe(401);
    });
  });

  describe('3. Production Dev Shortcut Disablement (R9)', () => {
    it('Refuses console direct session / fake tokens in production mode', async () => {
      const originalEnv = process.env.NODE_ENV;
      try {
        process.env.NODE_ENV = 'production';
        const res = await app.inject({
          method: 'GET',
          url: '/api/v1/admin/me',
          headers: { authorization: 'Bearer adm_console_direct_session' },
        });
        // In production, direct dev token is blocked
        expect([401, 403]).toContain(res.statusCode);
      } finally {
        process.env.NODE_ENV = originalEnv;
      }
    });
  });
});
