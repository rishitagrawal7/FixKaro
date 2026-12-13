import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step59MockPrisma {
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

describe('INDEX 43 — Subscription & Membership Management Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step59MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_59';
  const staffId = 'usr_staff_ops_59';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step59MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876559001', email: 'admin59@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876559002', email: 'staff59@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/memberships/plans returns membership plans catalog', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/memberships/plans',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/memberships/plans creates a new membership plan (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/memberships/plans',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'FixKaro Platinum Care',
        description: 'Unlimited free visits + 20% discount on all spare parts.',
        priceRupees: 2499,
        billingPeriod: 'ANNUAL',
        benefits: ['UNLIMITED_VISITS', 'PART_DISCOUNT_20%'],
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('FixKaro Platinum Care');
  });

  it('GET /api/v1/admin/memberships/subscribers returns active subscribers directory', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/memberships/subscribers',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/memberships/subscribers/grant grants manual subscription to customer with audit trail', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/memberships/subscribers/grant',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { customerId: 'cust_882', planId: 'plan_vip_01' },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.customerId).toBe('cust_882');
    expect(res.json().data.grantedBy).toBe(adminId);
  });

  it('POST /api/v1/admin/memberships/subscribers/:id/revoke revokes customer subscription', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/memberships/subscribers/sub_101/revoke',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('CANCELLED');
  });
});
