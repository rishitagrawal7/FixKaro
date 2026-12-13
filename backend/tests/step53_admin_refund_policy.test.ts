import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step53MockPrisma {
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

describe('INDEX 37 — Refund & Compensation Policy Engine', () => {
  let app: FastifyInstance;
  let mockPrisma: Step53MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_53';
  const staffId = 'usr_staff_ops_53';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step53MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876553001', email: 'admin53@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876553002', email: 'staff53@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/compensation/policies returns compensation policy directory', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/compensation/policies',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/compensation/policies creates new compensation policy', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/compensation/policies',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'Excessive Delay Guarantee',
        triggerReason: 'WORKER_DELAY_60M',
        compensationType: 'PARTIAL_REFUND',
        refundPercentage: 30,
        maxAmountRupees: 1000,
        requiresApproval: true,
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('Excessive Delay Guarantee');
  });

  it('POST /api/v1/admin/compensation/evaluate previews policy calculation without writing records', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/compensation/evaluate',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: 'bk_eval_101',
        triggerReason: 'WORKER_NO_SHOW',
        bookingTotalRupees: 2000,
      },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json()?.data;
    expect(data.eligibleRefundAmountRupees).toBe(2000);
    expect(data.eligibleCreditAmountRupees).toBe(200);
    expect(data).toHaveProperty('explanation');
  });

  it('POST /api/v1/admin/compensation/execute executes refund/credit with audit trail', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/compensation/execute',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: 'bk_eval_101',
        policyId: 'pol_001',
        refundAmountRupees: 2000,
        creditAmountRupees: 200,
        reason: 'Technician no-show verified by support desk.',
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.refundAmountRupees).toBe(2000);
    expect(res.json().data.executedBy).toBe(adminId);
  });

  it('POST /api/v1/admin/compensation/policies requires ADMIN role (STAFF forbidden 403)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/compensation/policies',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { name: 'Unauthorized Policy', triggerReason: 'TEST', compensationType: 'REFUND' },
    });
    expect(res.statusCode).toBe(403);
  });
});
