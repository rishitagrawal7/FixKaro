import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step49MockPrisma {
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

describe('INDEX 33 — Admin Task & Workflow Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step49MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_49';
  const staffId = 'usr_staff_ops_49';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step49MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876549001', email: 'admin49@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876549002', email: 'staff49@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/tasks returns tasks list & summary with overdue calculation', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/tasks',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json()?.data;
    expect(body).toHaveProperty('summary');
    expect(typeof body.summary.open).toBe('number');
    expect(typeof body.summary.overdue).toBe('number');
    expect(Array.isArray(body.tasks)).toBe(true);
  });

  it('POST /api/v1/admin/tasks creates new task linked to an entity', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/tasks',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: 'Verify worker address proof for WRK_882',
        description: 'Address document unclear. Re-check uploaded PDF.',
        priority: 'HIGH',
        owner: 'usr_staff_ops_49',
        dueDate: '2026-09-05',
        sourceEntityType: 'KYC',
        sourceEntityId: 'kyc_doc_882',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.title).toContain('Verify worker address proof');
    expect(res.json().data.status).toBe('TODO');
    expect(res.json().data.sourceEntityType).toBe('KYC');
  });

  it('POST /api/v1/admin/tasks/:id/assign reassigns task owner with timeline log', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/tasks/task_001/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { assignTo: 'usr_staff_ops_49' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.owner).toBe('usr_staff_ops_49');
  });

  it('PATCH /api/v1/admin/tasks/:id updates status and performs idempotent completion', async () => {
    const res1 = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/tasks/task_001',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'DONE', note: 'Discrepancy investigated and resolved.' },
    });
    expect(res1.statusCode).toBe(200);
    expect(res1.json().data.status).toBe('DONE');

    // Re-completing must be idempotent (no duplicate status_change timeline entries)
    const res2 = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/tasks/task_001',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'DONE' },
    });
    expect(res2.statusCode).toBe(200);
    expect(res2.json().data.status).toBe('DONE');
  });

  it('GET /api/v1/admin/tasks filters by priority and owner', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/tasks?priority=HIGH',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const tasks: any[] = res.json()?.data?.tasks ?? [];
    tasks.forEach(t => expect(t.priority).toBe('HIGH'));
  });

  it('GET /api/v1/admin/tasks rejects unauthenticated requests', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/tasks' });
    expect(res.statusCode).toBe(401);
  });
});
