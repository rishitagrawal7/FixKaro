import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step60MockPrisma {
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

describe('INDEX 44 — Worker Recruitment & Onboarding Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step60MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_60';
  const staffId = 'usr_staff_ops_60';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step60MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876560001', email: 'admin60@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876560002', email: 'staff60@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/recruitment/candidates returns candidate pipeline', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/recruitment/candidates',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/recruitment/candidates adds candidate to recruitment funnel', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/recruitment/candidates',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        fullName: 'Mahesh Sharma',
        phone: '+919876544005',
        city: 'Mumbai',
        primarySkill: 'Appliance Repair',
        experienceYears: 5,
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.fullName).toBe('Mahesh Sharma');
    expect(res.json().data.stage).toBe('APPLIED');
  });

  it('PATCH /api/v1/admin/recruitment/candidates/:id/stage updates candidate recruitment stage', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/recruitment/candidates/cand_901/stage',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { stage: 'APPROVED', note: 'Passed technical interview & practical test.' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.stage).toBe('APPROVED');
  });

  it('POST /api/v1/admin/recruitment/candidates/:id/convert-to-worker converts candidate into active worker (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/recruitment/candidates/cand_901/convert-to-worker',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.stage).toBe('ONBOARDED');
    expect(res.json().data).toHaveProperty('onboardedWorkerId');
  });

  it('POST /api/v1/admin/recruitment/candidates/:id/convert-to-worker rejects STAFF user (403 forbidden)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/recruitment/candidates/cand_902/convert-to-worker',
      headers: { authorization: `Bearer ${staffToken}` },
    });
    expect(res.statusCode).toBe(403);
  });
});
