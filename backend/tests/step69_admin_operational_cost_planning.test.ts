import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step69MockPrisma {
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

describe('INDEX 53 — Operational Cost & Resource Planning Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step69MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_69';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step69MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876569001', email: 'admin69@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/cost-planning/dashboard returns cost overview dashboard', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/cost-planning/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('summary');
  });

  it('GET /api/v1/admin/cost-planning/budgets returns operating budgets', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/cost-planning/budgets',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/cost-planning/budgets allocates new branch operating budget with persistence', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cost-planning/budgets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        branchId: 'branch_delhi_south',
        category: 'CUSTOMER_RETENTION_CREDITS',
        allocatedRupees: 250000,
        period: 'Q3-2026',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.allocatedRupees).toBe(250000);

    // Verify persistence in subsequent GET
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/cost-planning/budgets',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(getRes.statusCode).toBe(200);
    const found = getRes.json().data.find((b: any) => b.branchId === 'branch_delhi_south');
    expect(found).toBeDefined();
    expect(found.allocatedRupees).toBe(250000);
  });

  it('POST /api/v1/admin/cost-planning/budgets rejects invalid negative budget', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cost-planning/budgets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        branchId: 'branch_invalid',
        allocatedRupees: -5000,
      },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().success).toBe(false);
  });

  it('POST /api/v1/admin/cost-planning/simulate runs cost simulation scenario', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cost-planning/simulate',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        growthPct: 20,
        workerIncentiveBudgetRupees: 500000,
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('simulatedCostRupees');
  });
});
