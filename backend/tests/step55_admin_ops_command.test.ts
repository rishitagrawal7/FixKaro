import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step55MockPrisma {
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

describe('INDEX 39 — Real-Time Operations Command Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step55MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_55';
  const staffId = 'usr_staff_ops_55';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step55MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876555001', email: 'admin55@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876555002', email: 'staff55@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/ops-command/feed returns live ops activity feed & metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/ops-command/feed',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('metrics');
    expect(Array.isArray(res.json().data.activityFeed)).toBe(true);
  });

  it('GET /api/v1/admin/ops-command/alerts returns operational alerts list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/ops-command/alerts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/ops-command/alerts/:id/acknowledge acknowledges operational alert', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ops-command/alerts/ops_alt_001/acknowledge',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('ACKNOWLEDGED');
  });

  it('POST /api/v1/admin/ops-command/alerts/:id/assign assigns operational owner', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ops-command/alerts/ops_alt_001/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { assignTo: 'usr_staff_ops_55' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.owner).toBe('usr_staff_ops_55');
  });

  it('POST /api/v1/admin/ops-command/alerts/:id/resolve resolves operational alert with event timeline entry', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ops-command/alerts/ops_alt_001/resolve',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RESOLVED');
    const timeline = res.json().data.timeline;
    expect(timeline[timeline.length - 1].event).toBe('ALERT_RESOLVED');
  });
});
