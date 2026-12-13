import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step68MockPrisma {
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

describe('INDEX 52 — Admin Change Management Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step68MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_68';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step68MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876568001', email: 'admin68@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/changes returns change governance queue', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/changes',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/changes submits change request', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/changes',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: 'Update Peak Surge Multiplier in Gurgaon',
        affectedSystem: 'PRICING_ENGINE',
        riskLevel: 'HIGH',
        description: 'Increase multiplier to 1.35x during heavy rainfall',
        rollbackPlan: 'Revert surge policy config flag via Admin Console',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.title).toBe('Update Peak Surge Multiplier in Gurgaon');
  });

  it('PATCH /api/v1/admin/changes/:id/status approves production change request', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/changes/chg_001/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'APPROVED' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('APPROVED');
    expect(res.json().data.approvedBy).toBe(adminId);
  });
});
