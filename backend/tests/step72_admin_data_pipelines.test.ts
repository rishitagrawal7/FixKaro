import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step72MockPrisma {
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

describe('INDEX 56 — Data Warehouse & BI Data Pipeline Control', () => {
  let app: FastifyInstance;
  let mockPrisma: Step72MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_72';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step72MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876572001', email: 'admin72@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/data-pipelines returns analytical pipeline list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/data-pipelines',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/data-pipelines/:id/run triggers manual pipeline run', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/data-pipelines/pipe_001/run',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.freshnessPct).toBe(100);
    expect(mockPrisma.auditLogs.some(l => l.action === 'DATA_PIPELINE_TRIGGERED')).toBe(true);
  });

  it('GET /api/v1/admin/data-pipelines/reconciliation returns DB vs DW count checks', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/data-pipelines/reconciliation',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('GET /api/v1/admin/data-pipelines/alerts returns pipeline health alerts', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/data-pipelines/alerts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
