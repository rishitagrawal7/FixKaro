import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step62MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 46 — Procurement & Cost Management Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step62MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_62';
  const staffId = 'usr_staff_ops_62';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step62MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876562001', email: 'admin62@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876562002', email: 'staff62@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/procurement/requests returns purchase requests list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/procurement/requests',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/procurement/requests creates purchase request requiring approval when cost >= 10000', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/procurement/requests',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: {
        itemName: 'Refrigerant R32 Cylinder (10kg)',
        quantity: 5,
        estimatedCostRupees: 28000,
        reason: 'Pre-summer stock replenishment',
        priority: 'HIGH',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe('PENDING_APPROVAL');
  });

  it('PATCH /api/v1/admin/procurement/requests/:id/status approves purchase request (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/procurement/requests/prq_102/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'APPROVED' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('APPROVED');
    expect(res.json().data.approvedBy).toBe(adminId);
  });

  it('GET /api/v1/admin/procurement/analytics returns procurement cost intelligence', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/procurement/analytics',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('summary');
    expect(Array.isArray(res.json().data.spendByCategory)).toBe(true);
  });
});
