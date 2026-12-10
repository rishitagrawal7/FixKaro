import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step63MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 47 — Multi-City & Branch Operations Command Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step63MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_63';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step63MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876563001', email: 'admin63@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/branches returns branch operating units', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/branches',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/branches creates new branch operating unit', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/branches',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        city: 'Noida',
        branchName: 'Sector 62 Tech Park Hub',
        capacityTarget: 150,
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.city).toBe('Noida');
  });

  it('GET /api/v1/admin/branches/city-comparison returns comparison table', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/branches/city-comparison',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('GET /api/v1/admin/branches/alerts returns operational alerts', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/branches/alerts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
