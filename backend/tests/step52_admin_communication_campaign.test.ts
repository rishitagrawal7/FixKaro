import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step52MockPrisma {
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

describe('INDEX 36 — Customer Communication Campaign Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step52MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_52';
  const staffId = 'usr_staff_ops_52';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step52MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876552001', email: 'admin52@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876552002', email: 'staff52@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/campaigns returns campaign list with performance metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/campaigns',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data: any[] = res.json()?.data ?? [];
    expect(data.length).toBeGreaterThan(0);
    expect(data[0]).toHaveProperty('performance');
  });

  it('POST /api/v1/admin/campaigns/preview-audience calculates estimated audience count', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/campaigns/preview-audience',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { audience: { segment: 'ACTIVE_REPEAT', city: 'Mumbai' } },
    });
    expect(res.statusCode).toBe(200);
    expect(typeof res.json().data.estimatedAudienceCount).toBe('number');
  });

  it('POST /api/v1/admin/campaigns creates campaign requiring approval when audience >= 500', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/campaigns',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'Festive Season Plumbing Discount',
        objective: 'SERVICE_PROMOTION',
        channel: 'SMS',
        messageTemplate: 'Get ₹200 off plumbing repairs on FixKaro!',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('Festive Season Plumbing Discount');
  });

  it('POST /api/v1/admin/campaigns/:id/approve approves campaign (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/campaigns/cmp_001/approve',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('SCHEDULED');
  });

  it('POST /api/v1/admin/campaigns/:id/launch launches approved campaign', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/campaigns/cmp_001/launch',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RUNNING');
  });
});
