import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step61MockPrisma {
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

describe('INDEX 45 — Worker Training & Certification Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step61MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_61';
  const staffId = 'usr_staff_ops_61';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step61MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876561001', email: 'admin61@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876561002', email: 'staff61@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/training/courses returns training course catalog', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/training/courses',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/training/courses creates training course (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/training/courses',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        courseName: 'Plumbing Leakage & Hydrostatic Testing',
        category: 'Plumbing',
        description: 'Advanced hydrostatic testing procedures.',
        required: true,
        durationHours: 6,
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.courseName).toBe('Plumbing Leakage & Hydrostatic Testing');
  });

  it('POST /api/v1/admin/training/enroll enrolls worker in course', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/training/enroll',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: 'wrk_501', courseId: 'crs_ac_101' },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.workerId).toBe('wrk_501');
  });

  it('GET /api/v1/admin/training/certifications returns worker certifications list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/training/certifications',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/training/certifications/issue issues official certification (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/training/certifications/issue',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: 'wrk_501', certificationType: 'CERTIFIED_PLUMBER_V1' },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.certificationType).toBe('CERTIFIED_PLUMBER_V1');
  });
});
