import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step57MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 41 — Partner & Business Accounts Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step57MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_57';
  const staffId = 'usr_staff_ops_57';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step57MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876557001', email: 'admin57@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876557002', email: 'staff57@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/b2b/accounts returns B2B account directory', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/b2b/accounts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/b2b/accounts creates new B2B corporate account', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/b2b/accounts',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        companyName: 'DLF CyberCity Facilities',
        businessType: 'FACILITIES_MGMT',
        contactPerson: 'Vikram Singh',
        email: 'vikram@dlf.in',
        phone: '+919876599001',
        gstin: '07AAACD1234F1Z1',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.companyName).toBe('DLF CyberCity Facilities');
  });

  it('PATCH /api/v1/admin/b2b/accounts/:id/status updates account status (ADMIN only)', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/b2b/accounts/b2b_001/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { accountStatus: 'SUSPENDED' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.accountStatus).toBe('SUSPENDED');
  });

  it('POST /api/v1/admin/b2b/accounts/:id/assign-manager assigns dedicated account owner', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/b2b/accounts/b2b_001/assign-manager',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { accountManagerId: 'usr_staff_ops_57' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.accountManagerId).toBe('usr_staff_ops_57');
  });

  it('POST /api/v1/admin/b2b/accounts/:id/notes appends internal account notes', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/b2b/accounts/b2b_001/notes',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { note: 'Client requested quarterly AC maintenance contract renewal.' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.notes.length).toBeGreaterThan(0);
  });
});
