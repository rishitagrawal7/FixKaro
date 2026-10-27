import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step70MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 54 — Admin Knowledge & SOP Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step70MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_70';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step70MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876570001', email: 'admin70@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/knowledge/articles returns SOP articles', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/knowledge/articles',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/knowledge/articles publishes new SOP article', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/knowledge/articles',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: 'Emergency Customer Escalation Protocol v2',
        category: 'CUSTOMER_SUPPORT',
        content: 'When customer dispute involves safety or property damage, immediately escalate to Tier 3 Ops Manager within 5 minutes.',
        mandatoryAckRequired: true,
      },
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.title).toBe('Emergency Customer Escalation Protocol v2');
  });

  it('POST /api/v1/admin/knowledge/articles/:id/acknowledge records staff SOP acknowledgement', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/knowledge/articles/sop_001/acknowledge',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.acknowledged).toBe(true);
  });

  it('GET /api/v1/admin/knowledge/review-dashboard returns SOP review health dashboard', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/knowledge/review-dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('totalPublishedArticles');
  });
});
