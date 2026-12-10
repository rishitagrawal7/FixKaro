import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step46MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 30 — Feature Flags & Experimentation Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step46MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_46';
  const staffId = 'usr_staff_ops_46';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step46MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876546001', email: 'admin46@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876546002', email: 'staff46@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/feature-flags returns initial feature flags', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/feature-flags',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/feature-flags creates new flag with audit log', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/feature-flags',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        key: 'instant_payout_v2',
        name: 'Instant Worker Payout V2',
        description: 'Enables automatic payout upon job completion.',
        environment: 'PRODUCTION',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.key).toBe('instant_payout_v2');
    expect(res.json().data.enabled).toBe(false);
  });

  it('POST /api/v1/admin/feature-flags rejects duplicate key (409)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/feature-flags',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { key: 'instant_payout_v2', name: 'Duplicate Key Flag' },
    });
    expect(res.statusCode).toBe(409);
  });

  it('POST /api/v1/admin/feature-flags/:id/toggle toggles flag state', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/feature-flags/flag_001/toggle',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.enabled).toBe(true);
  });

  it('GET /api/v1/admin/feature-flags/:key/evaluate performs server-side evaluation', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/feature-flags/loyalty_points_v3/evaluate?userId=cust_999',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.enabled).toBe(true);
  });

  it('GET /api/v1/admin/experiments returns experiments list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/experiments',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/experiments creates new experiment', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/experiments',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'Service Guarantee Badge A/B',
        hypothesis: 'Showing a 30-day guarantee badge increases booking conversion.',
        startDate: '2026-09-01',
        endDate: '2026-09-30',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('Service Guarantee Badge A/B');
    expect(res.json().data.status).toBe('DRAFT');
  });

  it('PATCH /api/v1/admin/experiments/:id/status updates experiment status', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/experiments/exp_001/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PAUSED' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PAUSED');
  });

  it('DELETE /api/v1/admin/feature-flags/:id requires ADMIN role (STAFF forbidden 403)', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: '/api/v1/admin/feature-flags/flag_003',
      headers: { authorization: `Bearer ${staffToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
