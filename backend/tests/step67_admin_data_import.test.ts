import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step67MockPrisma {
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

describe('INDEX 51 — Data Import & Migration Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step67MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_67';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step67MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876567001', email: 'admin67@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/import/jobs returns past import jobs history', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/import/jobs',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/import/preview validates payload in dry-run mode', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/import/preview',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        datasetType: 'WORKERS',
        payloadRows: [
          { fullName: 'Vikram Singh', phone: '+919811005544', category: 'ELECTRICAL' },
          { fullName: '', phone: '' },
        ],
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.totalRows).toBe(2);
    expect(res.json().data.validRows).toBe(1);
    expect(res.json().data.invalidRows).toBe(1);
  });

  it('POST /api/v1/admin/import/execute executes data import job', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/import/execute',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        datasetType: 'CUSTOMERS',
        payloadRows: [
          { fullName: 'Pooja Sharma', phone: '+919811007788', email: 'pooja@example.com' },
        ],
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('COMPLETED');
    expect(res.json().data.importedRows).toBe(1);
  });
});
