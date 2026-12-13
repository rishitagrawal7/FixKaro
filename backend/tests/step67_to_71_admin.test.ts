import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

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

describe('INDEX 67 - 71: ADMIN ADVANCED CAPABILITIES TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;

  const adminId = 'usr_admin_67_71';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876567071', email: 'admin6771@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // Index 67: Invoice & Tax Document Center
  it('GET /api/v1/admin/invoices returns invoice list & tax metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/invoices',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().metrics.totalTaxablePaise).toBeGreaterThan(0);
  });

  it('GET /api/v1/admin/invoices/:id returns single invoice details', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/invoices/inv_6701',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.invoiceNumber).toBe('FK-INV-2026-0091');
  });

  it('POST /api/v1/admin/invoices/:id/correction issues credit/debit note', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/invoices/inv_6701/correction',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Tax adjustment requested by customer', correctionType: 'CREDIT', adjustedTotalPaise: 25000 }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('CORRECTED');
    expect(res.json().data.creditNotes.length).toBeGreaterThan(0);
  });

  it('GET /api/v1/admin/invoices/:id/pdf generates invoice document reference', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/invoices/inv_6701/pdf',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.pdfDocumentRef).toContain('FK-INV-2026-0091.pdf');
  });

  // Index 68: Fraud & Abuse Case Management
  it('GET /api/v1/admin/fraud/cases returns list of fraud cases', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/fraud/cases',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().metrics.totalOpenCases).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/fraud/cases creates new fraud case', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/fraud/cases',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        sourceEvent: 'PAYMENT_ANOMALY',
        entityType: 'CUSTOMER',
        entityId: 'cust_99',
        entityName: 'Suspicious User',
        riskSeverity: 'CRITICAL',
        evidenceSummary: 'Repeated failed card attempts from same IP.'
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.caseId).toBeDefined();
    expect(res.json().data.status).toBe('OPEN');
  });

  it('PATCH /api/v1/admin/fraud/cases/:id updates case status & assigned investigator', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/fraud/cases/fc_6801',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'CONFIRMED', assignedInvestigator: 'admin_lead_analyst', internalNotes: 'Sybil attack verified.' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('CONFIRMED');
    expect(res.json().data.assignedInvestigator).toBe('admin_lead_analyst');
  });

  // Index 69: Customer Voice & Feedback Intelligence
  it('GET /api/v1/admin/feedback/intelligence returns feedback dashboard & complaint themes', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/feedback/intelligence',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data.feedbacks)).toBe(true);
    expect(res.json().data.metrics.averageRating).toBeDefined();
  });

  it('PATCH /api/v1/admin/feedback/:id/status updates feedback resolution state', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feedback/fb_6901/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'RESOLVED' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RESOLVED');
  });

  // Index 70: Platform Rules Studio
  it('GET /api/v1/admin/rules returns rule definitions', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/rules',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/rules creates new rule definition', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        ruleName: 'VIP Customer Service SLA Priority',
        category: 'SLA',
        conditionJson: JSON.stringify({ isVipCustomer: true }),
        valueJson: JSON.stringify({ responseSlaMinutes: 10 }),
        priority: 15
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.approvalStatus).toBe('PENDING_APPROVAL');
  });

  it('POST /api/v1/admin/rules/test evaluates sample context against rule condition', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/rules/test',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        conditionJson: JSON.stringify({ maxDistanceKm: 12.5 }),
        sampleContext: { maxDistanceKm: 12.5 }
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.matchResult).toBe(true);
  });

  it('POST /api/v1/admin/rules/:id/approval processes rule approval', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/rules/rule_7001/approval',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'APPROVE' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.approvalStatus).toBe('APPROVED');
  });

  // Index 71: Platform Status & Service Availability Center
  it('GET /api/v1/admin/platform/status returns availability status', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/platform/status',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('PATCH /api/v1/admin/platform/status/:id overrides component operational status', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/platform/status/sa_7101',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'DEGRADED', availabilityReason: 'Upstream payment gateway latency spikes.' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('DEGRADED');
    expect(res.json().data.overrideBy).toBeDefined();
  });
});
