import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step66MockPrisma {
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

describe('INDEX 50 — External Service Partner Network Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step66MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_66';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step66MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876566001', email: 'admin66@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/partners returns external partner directory', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/partners',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/partners registers external partner vendor', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/partners',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        legalName: 'Urban Cool Tech Private Limited',
        contactEmail: 'contact@urbancool.in',
        partnerType: 'SPECIALIZED_VENDOR',
        services: ['HVAC', 'CENTRAL_AC'],
        cities: ['Gurgaon', 'Delhi'],
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.legalName).toBe('Urban Cool Tech Private Limited');
  });

  it('PATCH /api/v1/admin/partners/:id/stage advances partner onboarding stage', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/partners/part_401/stage',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { onboardingStage: 'APPROVED' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.onboardingStage).toBe('APPROVED');
  });
});
