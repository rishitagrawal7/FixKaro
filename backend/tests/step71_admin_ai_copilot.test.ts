import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step71MockPrisma {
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

describe('INDEX 55 & 57 — Admin AI Operations Copilot', () => {
  let app: FastifyInstance;
  let mockPrisma: Step71MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_71';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step71MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876571001', email: 'admin71@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('POST /api/v1/admin/ai/copilot/query returns structured analytical response', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ai/copilot/query',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { prompt: 'Why did cancellations increase this week?' }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json().data;
    expect(body.answer).toBeDefined();
    expect(Array.isArray(body.keyMetrics)).toBe(true);
    expect(body.sanitized).toBe(true);
    expect(mockPrisma.auditLogs.some(l => l.action === 'AI_COPILOT_QUERIED')).toBe(true);
  });

  it('POST /api/v1/admin/ai/copilot/execute-action rejects execution without confirmation', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ai/copilot/execute-action',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { actionType: 'INSPECT_BOOKING', confirmationConfirmed: false }
    });
    expect(res.statusCode).toBe(400);
  });

  it('POST /api/v1/admin/ai/copilot/execute-action executes action when confirmed', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/ai/copilot/execute-action',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { actionType: 'INSPECT_BOOKING', confirmationConfirmed: true, actionPayload: { entityId: 'bk_9011' } }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('SUCCESS');
    expect(mockPrisma.auditLogs.some(l => l.action === 'AI_COPILOT_ACTION_EXECUTED')).toBe(true);
  });

  it('GET /api/v1/admin/ai/copilot/history returns copilot query history', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/ai/copilot/history',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
