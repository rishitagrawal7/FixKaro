import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step47MockPrisma {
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

describe('INDEX 31 — SLA & Escalation Control Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step47MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_47';
  const staffId = 'usr_staff_ops_47';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step47MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876547001', email: 'admin47@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876547002', email: 'staff47@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/sla/policies returns SLA policy list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/sla/policies',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('PATCH /api/v1/admin/sla/policies/:id updates policy targets', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/sla/policies/sla_001',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { responseTargetMinutes: 20, resolutionTargetMinutes: 180 },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.responseTargetMinutes).toBe(20);
  });

  it('GET /api/v1/admin/sla/dashboard returns computed SLA summary & escalations', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/sla/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const summary = res.json()?.data?.summary;
    expect(summary).toHaveProperty('withinSla');
    expect(summary).toHaveProperty('breached');
    expect(summary).toHaveProperty('averageResponseTimeMinutes');
  });

  it('POST /api/v1/admin/sla/escalations creates new escalation', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/sla/escalations',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        entityType: 'DISPUTE',
        entityId: 'dsp_901',
        slaPolicy: 'sla_003',
        escalationReason: 'High priority customer dispute unresolved past 24 hours.',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.entityType).toBe('DISPUTE');
    expect(res.json().data.state).toBe('WARNING');
  });

  it('POST /api/v1/admin/sla/escalations/:id/resolve resolves an escalation', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/sla/escalations/esc_001/resolve',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { resolutionNote: 'Refund issued to customer; ticket closed.' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.state).toBe('RESOLVED');
  });

  it('PATCH /api/v1/admin/sla/policies/:id requires ADMIN role (STAFF forbidden 403)', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/sla/policies/sla_002',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { responseTargetMinutes: 60 },
    });
    expect(res.statusCode).toBe(403);
  });
});
