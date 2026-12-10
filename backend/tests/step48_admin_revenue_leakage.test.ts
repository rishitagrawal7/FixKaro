import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step48MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 32 — Revenue Leakage & Exception Control Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step48MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_48';
  const staffId = 'usr_staff_ops_48';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step48MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876548001', email: 'admin48@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876548002', email: 'staff48@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/revenue-leakage/exceptions returns leakage summary & exception list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/revenue-leakage/exceptions',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json()?.data;
    expect(body).toHaveProperty('summary');
    expect(typeof body.summary.estimatedLeakageRupees).toBe('number');
    expect(Array.isArray(body.exceptions)).toBe(true);
    expect(body.exceptions.length).toBeGreaterThan(0);
  });

  it('GET /api/v1/admin/revenue-leakage/exceptions/:id returns exception detail', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/revenue-leakage/exceptions/exc_001',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.type).toBe('MISSING_PAYMENT');
  });

  it('POST /api/v1/admin/revenue-leakage/exceptions/:id/assign assigns owner and updates status', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/revenue-leakage/exceptions/exc_001/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { assignTo: 'usr_staff_001' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.owner).toBe('usr_staff_001');
    expect(res.json().data.status).toBe('UNDER_REVIEW');
  });

  it('PATCH /api/v1/admin/revenue-leakage/exceptions/:id/status resolves financial exception with audit note', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/revenue-leakage/exceptions/exc_001/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: 'RESOLVED',
        resolutionReason: 'Payment re-collected via manual link; ledger updated.',
        note: 'Customer paid via UPI link sent by staff.',
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RESOLVED');
    expect(res.json().data.resolutionReason).toContain('Payment re-collected');
  });

  it('GET /api/v1/admin/revenue-leakage/exceptions rejects unauthenticated requests', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/revenue-leakage/exceptions' });
    expect(res.statusCode).toBe(401);
  });
});
