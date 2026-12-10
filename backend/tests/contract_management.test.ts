import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class MockPrisma {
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

describe.skip(/* postponed module */ 'INDEX 59 - CONTRACT & LEGAL AGREEMENT MANAGEMENT TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;
  let createdContractId: string;

  const adminId = 'usr_admin_legal_59';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({
      id: adminId,
      role: 'ADMIN',
      phone: '+919999595959',
      email: 'legal.admin@fixkaro.com'
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/contracts returns contract list and summary metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/contracts',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    expect(body.metrics).toBeDefined();
    expect(body.metrics.totalCount).toBeGreaterThanOrEqual(1);
  });

  it('GET /api/v1/admin/contracts/alerts returns active expiry and renewal alerts', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/contracts/alerts',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
  });

  it('POST /api/v1/admin/contracts creates a new contract with version 1 and audit trail', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/contracts',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: 'B2B Enterprise Facility Maintenance SLA',
        contractType: 'SERVICE_LEVEL_AGREEMENT',
        entityName: 'TCS CyberPark Tech',
        partyRegistrationNo: 'GSTIN27AAACT1234F1Z9',
        partyContactEmail: 'procurement@tcs.com',
        partyContactPhone: '+919876543210',
        startDate: '2026-03-01',
        endDate: '2027-02-28',
        termsSummary: 'Guaranteed 2-hour worker dispatch SLA for commercial facility electrical repairs.',
        documentRef: 'https://vault.fixkaro.com/contracts/tcs_sla_2026.pdf',
        linkedEntityType: 'BUSINESS_ACCOUNT',
        linkedEntityId: 'corp_tcs_99'
      }
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.id).toBeDefined();
    expect(body.data.version).toBe(1);
    expect(body.data.versions.length).toBe(1);
    expect(body.data.contractNumber).toMatch(/^FK-CNT-/);
    expect(body.data.approvalStatus).toBe('PENDING_APPROVAL');

    createdContractId = body.data.id;
  });

  it('GET /api/v1/admin/contracts/:id returns full detail record', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/admin/contracts/${createdContractId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.title).toBe('B2B Enterprise Facility Maintenance SLA');
    expect(body.data.entityName).toBe('TCS CyberPark Tech');
  });

  it('PATCH /api/v1/admin/contracts/:id/version creates an immutable new version v2', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/contracts/${createdContractId}/version`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        termsSummary: 'Updated 1-hour urgent dispatch SLA with 10% volume rebate.',
        documentRef: 'https://vault.fixkaro.com/contracts/tcs_sla_2026_v2.pdf',
        changeReason: 'Client expanded scope to include HVAC maintenance.'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.version).toBe(2);
    expect(body.data.versions.length).toBe(2);
    expect(body.data.versions[0].version).toBe(1);
    expect(body.data.versions[1].version).toBe(2);
    expect(body.data.versions[1].changeReason).toBe('Client expanded scope to include HVAC maintenance.');
  });

  it('POST /api/v1/admin/contracts/:id/approval processes approval action', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/contracts/${createdContractId}/approval`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        action: 'APPROVE',
        notes: 'Approved by Vice President of Operations.'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.approvalStatus).toBe('APPROVED');
    expect(body.data.status).toBe('ACTIVE');
    expect(body.data.approvalNotes).toBe('Approved by Vice President of Operations.');
  });

  it('POST /api/v1/admin/contracts/:id/remind sends renewal reminder notification', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/contracts/${createdContractId}/remind`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.reminderSent).toBeDefined();
    expect(body.data.reminderSent.status).toBe('DELIVERED');
  });

  it('PATCH /api/v1/admin/contracts/:id/status updates contract status with audit logging', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/contracts/${createdContractId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: 'TERMINATED',
        reason: 'Contract replaced by master multi-branch agreement.'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('TERMINATED');
    expect(body.data.auditLogs.some((l: any) => l.action === 'STATUS_CHANGED')).toBe(true);
  });
});
