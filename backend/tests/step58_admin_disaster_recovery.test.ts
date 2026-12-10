import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step58MockPrisma {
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

describe('INDEX 42 — Backup & Disaster Recovery Control Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step58MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_58';
  const staffId = 'usr_staff_ops_58';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step58MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876558001', email: 'admin58@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876558002', email: 'staff58@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/dr/dashboard returns DR dashboard telemetry (no credentials exposed)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dr/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('latestBackup');
    expect(res.json().data).toHaveProperty('recoveryReadiness');

    const rawStr = JSON.stringify(res.json().data);
    expect(rawStr).not.toContain('password');
    expect(rawStr).not.toContain('secret');
  });

  it('GET /api/v1/admin/dr/history returns snapshot backup history', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dr/history',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/dr/verify/:backupId verifies backup integrity (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/dr/verify/bkp_20260901_01',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verificationStatus).toBe('VERIFIED_PASSED');
  });

  it('POST /api/v1/admin/dr/verify/:backupId rejects STAFF user (403 forbidden)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/dr/verify/bkp_20260901_01',
      headers: { authorization: `Bearer ${staffToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
