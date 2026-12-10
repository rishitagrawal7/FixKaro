import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step50MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 34 — API & Integration Control Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step50MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_50';
  const staffId = 'usr_staff_ops_50';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step50MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876550001', email: 'admin50@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876550002', email: 'staff50@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/integrations returns directory with masked configs (no secret leak)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/integrations',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data: any[] = res.json()?.data ?? [];
    expect(data.length).toBeGreaterThan(0);
    data.forEach(item => {
      expect(item).toHaveProperty('maskedConfig');
      const str = JSON.stringify(item);
      expect(str).not.toContain('secret_key_raw');
      expect(str).not.toContain('authorization_header');
    });
  });

  it('POST /api/v1/admin/integrations/:id/toggle toggles integration state', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/integrations/int_sms_01/toggle',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.enabled).toBe(false);
  });

  it('POST /api/v1/admin/integrations/:id/test performs safe connection check with latency', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/integrations/int_pay_01/test',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('CONNECTED');
    expect(typeof res.json().data.latencyMs).toBe('number');
  });

  it('GET /api/v1/admin/integrations/failures returns failure history', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/integrations/failures',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/integrations/failures/:failureId/retry retries failed operation', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/integrations/failures/fail_001/retry',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RESOLVED');
  });

  it('POST /api/v1/admin/integrations/:id/toggle requires ADMIN role (STAFF forbidden 403)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/integrations/int_map_01/toggle',
      headers: { authorization: `Bearer ${staffToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
