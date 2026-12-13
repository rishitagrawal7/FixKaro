import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step65MockPrisma {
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

describe('INDEX 49 — Worker Incentive & Performance Program Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step65MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_65';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step65MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876565001', email: 'admin65@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/incentives/programs returns incentive programs', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/incentives/programs',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/incentives/programs creates incentive scheme', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/incentives/programs',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        programName: 'Monsoon Peak Plumbing Rush',
        targetJobs: 25,
        rewardRupees: 3500,
        category: 'PLUMBING',
        city: 'Delhi',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.programName).toBe('Monsoon Peak Plumbing Rush');
  });

  it('GET /api/v1/admin/incentives/worker-progress returns worker progress', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/incentives/worker-progress',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/incentives/approve-reward approves worker incentive payout', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/incentives/approve-reward',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { progressId: 'wip_301' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.incentiveStatus).toBe('APPROVED');
  });
});
