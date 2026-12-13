import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

class Step73MockPrisma {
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

describe('INDEX 58 — Incident & Disaster Response Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step73MockPrisma;
  let adminToken: string;

  const adminId = 'usr_super_admin_73';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step73MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876573001', email: 'admin73@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/incidents/response-center returns incident list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/incidents/response-center',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/incidents/response-center creates new incident record', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/incidents/response-center',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: 'SMS Gateway Timeout in Noida Hub',
        severity: 'SEV2',
        customerImpact: 'Worker SMS dispatch delay',
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe('OPEN');
    expect(mockPrisma.auditLogs.some(l => l.action === 'INCIDENT_CREATED')).toBe(true);
  });

  it('PATCH /api/v1/admin/incidents/response-center/:id/status updates status & timeline', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/incidents/response-center/inc_801/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'MITIGATED', note: 'Switched to backup Twilio SMS provider.' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('MITIGATED');
    expect(mockPrisma.auditLogs.some(l => l.action === 'INCIDENT_STATUS_UPDATED')).toBe(true);
  });

  it('POST /api/v1/admin/incidents/response-center/:id/postmortem submits postmortem report', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/incidents/response-center/inc_801/postmortem',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        rootCause: 'Third party gateway rate limiting during flash sale',
        impactSummary: '142 worker dispatch notifications delayed by 4 minutes',
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.postmortem.rootCause).toBeDefined();
    expect(mockPrisma.auditLogs.some(l => l.action === 'INCIDENT_POSTMORTEM_SUBMITTED')).toBe(true);
  });
});
