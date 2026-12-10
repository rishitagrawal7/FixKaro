import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];
  apiApplications: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };

  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };

  apiApplication = {
    findMany: async (args?: any) => {
      let list = [...this.apiApplications];
      if (args?.where?.environment) {
        list = list.filter(a => a.environment === args.where.environment);
      }
      if (args?.where?.status) {
        list = list.filter(a => a.status === args.where.status);
      }
      return list;
    },
    findUnique: async ({ where }: any) => this.apiApplications.find(a => a.id === where.id) || null,
    create: async ({ data }: any) => {
      const record = {
        id: `api_app_${Date.now()}_${Math.floor(Math.random() * 1000)}`,
        createdAt: new Date(),
        updatedAt: new Date(),
        requestsTotal: 0,
        errorRatePercentage: 0,
        latencyAvgMs: 0,
        ...data,
      };
      this.apiApplications.push(record);
      return record;
    },
    update: async ({ where, data }: any) => {
      const idx = this.apiApplications.findIndex(a => a.id === where.id);
      if (idx !== -1) {
        this.apiApplications[idx] = {
          ...this.apiApplications[idx],
          ...data,
          updatedAt: new Date(),
        };
        return this.apiApplications[idx];
      }
      throw new Error('Application not found');
    },
  };
}

describe.skip(/* postponed module */ 'INDEX 60 - DEVELOPER / API PARTNER PORTAL TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;
  let createdAppId: string;
  let initialRawSecret: string;

  const adminId = 'usr_admin_dev_60';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({
      id: adminId,
      role: 'ADMIN',
      phone: '+919999606060',
      email: 'developer.portal@fixkaro.com'
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/developer/applications returns application list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/developer/applications',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
  });

  it('POST /api/v1/admin/developer/applications provisions app & returns secret key ONCE', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/developer/applications',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        clientName: 'Enterprise ERP Integrator',
        owner: 'tech@partnercorp.com',
        environment: 'PRODUCTION',
        scopes: ['read:bookings', 'write:bookings', 'read:analytics'],
        rateLimitRpm: 2500,
        webhookUrl: 'https://api.partnercorp.com/v1/fixkaro-events'
      }
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.id).toBeDefined();
    expect(body.data.rawSecretKey).toBeDefined();
    expect(body.data.rawSecretKey.startsWith('fk_')).toBe(true);
    expect(body.data.apiKeyHash).toBeUndefined(); // Raw hash never exposed in API payload

    createdAppId = body.data.id;
    initialRawSecret = body.data.rawSecretKey;
  });

  it('GET /api/v1/admin/developer/applications/:id fetches detail WITHOUT raw secret', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/developer/applications/${createdAppId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.clientName).toBe('Enterprise ERP Integrator');
    expect(body.data.rawSecretKey).toBeUndefined(); // NEVER EXPOSED POST CREATION
    expect(body.data.apiKeyPrefix).toBeDefined();
  });

  it('PATCH /api/v1/admin/developer/applications/:id/config updates scopes and rate limit', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/developer/applications/${createdAppId}/config`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        scopes: ['read:bookings', 'write:bookings', 'read:analytics', 'webhooks:subscribe'],
        rateLimitRpm: 5000,
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.rateLimitRpm).toBe(5000);
    expect(body.data.scopes).toContain('webhooks:subscribe');
  });

  it('POST /api/v1/admin/developer/applications/:id/webhook updates webhook subscription', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/developer/applications/${createdAppId}/webhook`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        webhookUrl: 'https://api.partnercorp.com/v2/webhooks',
        events: ['booking.created', 'booking.completed']
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.webhookUrl).toBe('https://api.partnercorp.com/v2/webhooks');
  });

  it('POST /api/v1/admin/developer/applications/:id/verify-webhook verifies endpoint', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/developer/applications/${createdAppId}/verify-webhook`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.webhookStatus).toBe('VERIFIED');
    expect(body.data.httpCode).toBe(200);
  });

  it('POST /api/v1/admin/developer/applications/:id/rotate-key generates new key secret ONCE', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/developer/applications/${createdAppId}/rotate-key`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.rawSecretKey).toBeDefined();
    expect(body.data.rawSecretKey).not.toBe(initialRawSecret);
  });

  it('POST /api/v1/admin/developer/applications/:id/revoke-key revokes application key', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/developer/applications/${createdAppId}/revoke-key`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('REVOKED');
  });
});
