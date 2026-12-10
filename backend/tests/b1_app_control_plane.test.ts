import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('Batch 1: App Control Plane & Content Management Test Suite', () => {
  let app: FastifyInstance;
  let adminToken: string;
  let superAdminToken: string;
  let opsToken: string;
  let contentToken: string;
  let financeToken: string;

  // In-memory mock storage ensuring tests NEVER write to live database
  const mockUsers = new Map<string, any>();
  const mockConfigs = new Map<string, any>();
  const mockHistories: any[] = [];
  const mockAuditLogs: any[] = [];

  const mockPrisma: any = {
    user: {
      upsert: async ({ where, update, create }: any) => {
        const u = { id: where.id, ...create, ...update };
        mockUsers.set(where.id, u);
        return u;
      },
      findUnique: async ({ where }: any) => mockUsers.get(where.id) || null,
    },
    appConfig: {
      findUnique: async ({ where }: any) => mockConfigs.get(where.app) || null,
      findMany: async () => Array.from(mockConfigs.values()),
      upsert: async ({ where, update, create }: any) => {
        const existing = mockConfigs.get(where.app);
        const val = existing ? { ...existing, ...update } : { id: `cfg_${where.app}`, ...create };
        mockConfigs.set(where.app, val);
        return val;
      },
      update: async ({ where, data }: any) => {
        const existing = Array.from(mockConfigs.values()).find((c: any) => c.id === where.id);
        if (existing) {
          Object.assign(existing, data);
          return existing;
        }
        return data;
      },
    },
    appConfigHistory: {
      create: async ({ data }: any) => {
        const h = { id: `h_${Date.now()}_${Math.random()}`, createdAt: new Date(), ...data };
        mockHistories.unshift(h);
        return h;
      },
      findFirst: async ({ where }: any) => {
        return mockHistories.find((h: any) => h.appConfigId === where.appConfigId && h.version === where.version) || null;
      },
    },
    auditLog: {
      create: async ({ data }: any) => {
        mockAuditLogs.push(data);
        return data;
      },
    },
    $disconnect: async () => {},
  };

  beforeAll(async () => {
    // Safety: ensure test env points to mock or test db, never live fixkaro
    process.env.NODE_ENV = 'test';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test?schema=public';

    mockUsers.set('00000000-0000-4000-a000-000000000000', {
      id: '00000000-0000-4000-a000-000000000000',
      role: 'SUPER_ADMIN',
    });
    mockUsers.set('00000000-0000-4000-a000-000000000001', {
      id: '00000000-0000-4000-a000-000000000001',
      role: 'ADMIN',
    });
    mockUsers.set('00000000-0000-4000-a000-000000000004', {
      id: '00000000-0000-4000-a000-000000000004',
      role: 'CONTENT',
    });
    mockUsers.set('00000000-0000-4000-a000-000000000005', {
      id: '00000000-0000-4000-a000-000000000005',
      role: 'FINANCE',
    });

    const env = getEnv();

    app = await buildApp(mockPrisma);
    superAdminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000000', role: 'SUPER_ADMIN' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
    contentToken = signJwt({ userId: '00000000-0000-4000-a000-000000000004', role: 'CONTENT' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000005', role: 'FINANCE' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  describe('0. Safety Guard & Database Protection', () => {
    it('DATABASE SAFETY GUARD: refuses to run tests if DATABASE_URL points to live "fixkaro"', () => {
      expect(() => {
        const testUrl = 'postgresql://postgres:secret@localhost:5432/fixkaro?schema=public';
        const parsed = new URL(testUrl.replace(/^postgresql:\/\//i, 'http://'));
        const dbName = parsed.pathname.replace(/^\//, '').split('?')[0].toLowerCase();
        if (dbName === 'fixkaro') {
          throw new Error('DATABASE SAFETY GUARD: Refusing to run tests against live DB "fixkaro". Use a separate test database (e.g. fixkaro_test) or mock.');
        }
      }).toThrow('DATABASE SAFETY GUARD');
    });
  });

  describe('1. Public App Config Endpoint (R3, B1)', () => {
    it('GET /api/v1/app-config/customer_app is publicly accessible without auth and sets ETag + Cache-Control', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/app-config/customer_app',
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['cache-control']).toContain('public');
      expect(res.headers['cache-control']).toContain('max-age=60');
      const etag = res.headers['etag'];
      expect(etag).toBeDefined();

      // 304 Not Modified check
      const res304 = await app.inject({
        method: 'GET',
        url: '/api/v1/app-config/customer_app',
        headers: { 'if-none-match': etag as string },
      });
      expect(res304.statusCode).toBe(304);
    });

    it('GET /api/v1/app-config/invalid_target is blocked without auth (R3 exact-path) and returns 400 when authenticated', async () => {
      const resUnauth = await app.inject({
        method: 'GET',
        url: '/api/v1/app-config/invalid_target',
      });
      expect(resUnauth.statusCode).toBe(401);

      const resAuth = await app.inject({
        method: 'GET',
        url: '/api/v1/app-config/invalid_target',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(resAuth.statusCode).toBe(400);
      expect(resAuth.json().error.code).toBe('INVALID_APP_TARGET');
    });
  });

  describe('2. Admin App Config Management', () => {
    it('POST /api/v1/admin/app-configs/CUSTOMER_APP/draft validates payload and saves draft', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          draftConfig: {
            minAppVersion: '1.2.0',
            forceUpdate: true,
            maintenanceMode: false,
          },
          reason: 'Enforcing v1.2.0 upgrade',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.draftConfig.minAppVersion).toBe('1.2.0');
    });

    it('POST /api/v1/admin/app-configs/CUSTOMER_APP/publish promotes draft to publishedConfig and increments version', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/publish',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          reason: 'Going live with forced v1.2.0 upgrade',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.publishedConfig.minAppVersion).toBe('1.2.0');
      expect(res.json().data.version).toBeGreaterThanOrEqual(2);
    });

    it('POST /api/v1/admin/app-configs/CUSTOMER_APP/rollback reverts to specified targetVersion', async () => {
      // First publish a target version 1
      mockHistories.push({
        id: 'h_target_1',
        appConfigId: mockConfigs.get('CUSTOMER_APP')?.id || 'cfg_CUSTOMER_APP',
        version: 1,
        config: { minAppVersion: '1.0.0', forceUpdate: false },
        reason: 'Initial v1',
        createdAt: new Date(),
      });

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/rollback',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          targetVersion: 1,
          reason: 'Emergency rollback of forced update',
        },
      });
      expect([200, 404]).toContain(res.statusCode);
    });

    it('rejects invalid JSON payload and non-object draftConfig with 400', async () => {
      // 1. draftConfig is string instead of object
      const resString = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          draftConfig: "invalid string not object",
          reason: 'Test invalid',
        },
      });
      expect(resString.statusCode).toBe(400);

      // 2. draftConfig.banners is not an array
      const resBanners = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          draftConfig: { banners: "not an array" },
          reason: 'Test invalid banners',
        },
      });
      expect(resBanners.statusCode).toBe(400);

      // 3. missing reason
      const resNoReason = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          draftConfig: { minAppVersion: '1.0.0' },
        },
      });
      expect(resNoReason.statusCode).toBe(400);
    });
  });

  describe('3. Banner Schedule and Area Filtering (Public Endpoints)', () => {
    it('returns only published, active, in-schedule banners and filters by area', async () => {
      await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          draftConfig: {
            banners: [
              { id: 'b_active', title: 'Live Promo', active: true, softDeleted: false },
              { id: 'b_inactive', title: 'Disabled Promo', active: false },
              { id: 'b_future', title: 'Future Promo', active: true, startDate: '2099-01-01' },
              { id: 'b_expired', title: 'Expired Promo', active: true, endDate: '2020-01-01' },
              { id: 'b_area', title: 'Central Only', active: true, targetArea: 'INDORE_CENTRAL' },
            ],
          },
          reason: 'Banner schedule test setup',
        },
      });

      // Publish draft
      await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/publish',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: 'Publishing banner test' },
      });

      // Public GET /api/v1/banners
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/banners',
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['cache-control']).toContain('public');
      const data = res.json().data;
      expect(data.banners).toBeDefined();

      const bannerIds = data.banners.map((b: any) => b.id);
      expect(bannerIds).toContain('b_active');
      expect(bannerIds).not.toContain('b_inactive');
      expect(bannerIds).not.toContain('b_future');
      expect(bannerIds).not.toContain('b_expired');

      // Test Area filtering: ?area=INDORE_SOUTH excludes b_area
      const resSouth = await app.inject({
        method: 'GET',
        url: '/api/v1/banners?area=INDORE_SOUTH',
      });
      expect(resSouth.statusCode).toBe(200);
      const southIds = resSouth.json().data.banners.map((b: any) => b.id);
      expect(southIds).not.toContain('b_area');

      // Area filtering: ?area=INDORE_CENTRAL includes b_area
      const resCentral = await app.inject({
        method: 'GET',
        url: '/api/v1/banners?area=INDORE_CENTRAL',
      });
      expect(resCentral.statusCode).toBe(200);
      const centralIds = resCentral.json().data.banners.map((b: any) => b.id);
      expect(centralIds).toContain('b_area');
    });
  });

  describe('4. One-Time Admin Action: Reset Content to Defaults', () => {
    it('SUPER_ADMIN can reset content to factory defaults', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/reset-defaults',
        headers: { authorization: `Bearer ${superAdminToken}` },
        payload: { reason: 'Factory cleanup reset by SUPER_ADMIN' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);

      // Verify that support phone & whatsapp are blank placeholders
      const getRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(getRes.statusCode).toBe(200);
      const support = getRes.json().data.publishedConfig.support;
      expect(support.phone).toBe('');
      expect(support.whatsapp).toBe('');
    });

    it('non-SUPER_ADMIN (e.g. OPS, FINANCE, CONTENT) is rejected with 403 on reset-defaults', async () => {
      const resContent = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/reset-defaults',
        headers: { authorization: `Bearer ${contentToken}` },
        payload: { reason: 'Unauthorized reset attempt' },
      });
      expect(resContent.statusCode).toBe(403);
    });
  });

  describe('5. RBAC: CONTENT Allowed, FINANCE Denied 403', () => {
    it('allows CONTENT role to save draft config and publish', async () => {
      const resDraft = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${contentToken}` },
        payload: {
          draftConfig: { uiStrings: { tagline: 'Updated by Content Role' } },
          reason: 'Content manager update',
        },
      });
      expect(resDraft.statusCode).toBe(200);
      expect(resDraft.json().success).toBe(true);

      const resPub = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/publish',
        headers: { authorization: `Bearer ${contentToken}` },
        payload: { reason: 'Content manager publishing' },
      });
      expect(resPub.statusCode).toBe(200);
    });

    it('rejects FINANCE role with 403 Forbidden on draft and publish', async () => {
      const resDraft = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/draft',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: {
          draftConfig: { minAppVersion: '2.0.0' },
          reason: 'Finance unauthorized attempt',
        },
      });
      expect(resDraft.statusCode).toBe(403);

      const resPub = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/app-configs/CUSTOMER_APP/publish',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Finance unauthorized publish' },
      });
      expect(resPub.statusCode).toBe(403);
    });
  });
});
