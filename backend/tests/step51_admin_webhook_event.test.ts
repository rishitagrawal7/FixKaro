import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step51MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];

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
}

describe.skip(/* postponed module */ 'INDEX 35 — API & Webhook Event Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step51MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_51';
  const staffId = 'usr_staff_ops_51';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step51MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876551001', email: 'admin51@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876551002', email: 'staff51@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/api-events returns API event audit log', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/api-events',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('GET /api/v1/admin/webhooks returns configured webhooks', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/webhooks',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/webhooks registers a new webhook endpoint', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/webhooks',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'KYC Verification Status Webhook',
        endpoint: 'https://api.fixkaro.com/webhooks/kyc',
        eventTypes: ['kyc.approved', 'kyc.rejected'],
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('KYC Verification Status Webhook');
  });

  it('POST /api/v1/admin/webhooks/deliveries/:deliveryId/retry executes idempotent delivery retry', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/webhooks/deliveries/wh_del_102/retry',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('SUCCESS');
    expect(res.json().data.attempt).toBe(2);
  });

  it('POST /api/v1/admin/webhooks requires ADMIN role (STAFF forbidden 403)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/webhooks',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { name: 'Unauthorized Webhook', endpoint: 'https://example.com', eventTypes: ['test'] },
    });
    expect(res.statusCode).toBe(403);
  });
});
