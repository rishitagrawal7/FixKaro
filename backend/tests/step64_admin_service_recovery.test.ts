import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step64MockPrisma {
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

describe('INDEX 48 — Customer Service Recovery & Retention Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step64MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_64';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step64MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876564001', email: 'admin64@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/recovery/queue returns recovery queue', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/recovery/queue',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/recovery/cases creates service recovery case', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/recovery/cases',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        customerId: 'cust_901',
        bookingId: 'bk_rework_01',
        trigger: 'REPEATED_DISPUTE',
        customerName: 'Amit Verma',
        severity: 'HIGH',
        complaint: 'Water leak persisted after repair',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.trigger).toBe('REPEATED_DISPUTE');
  });

  it('POST /api/v1/admin/recovery/cases/:id/execute-action executes recovery action', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/recovery/cases/rcv_001/execute-action',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        actionType: 'SERVICE_CREDIT',
        note: 'Issued ₹500 goodwill credit',
        creditRupees: 500,
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('ACTION_PLANNED');
  });

  it('GET /api/v1/admin/recovery/analytics returns retention metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/recovery/analytics',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('summary');
  });
});
