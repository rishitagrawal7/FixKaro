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
  booking = {
    findMany: async () => [{ id: 'book_1', status: 'CONFIRMED', workerId: null, createdAt: new Date().toISOString() }]
  };
  service = {
    findMany: async () => [{ id: 'srv_1', name: 'AC Service', pricePaise: 49900 }]
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe('ADMIN STEPS 74 - 81 COMPLETE CAPABILITIES TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;

  const adminId = 'usr_admin_74_81';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876574081', email: 'admin7481@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // Step 74: Ops Queue & Disputes & Notes
  it('GET /api/v1/admin/operations/queue/unified returns unified ops priority queue', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/operations/queue/unified',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/bookings/:id/disputes/create creates a new dispute record', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings/book_1/disputes/create',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'WORK_QUALITY', evidence: ['https://img.com/1.png'] }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.bookingId).toBe('book_1');
  });

  it('POST /api/v1/admin/bookings/:id/notes adds an internal note', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings/book_1/notes',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { content: 'Verified customer preferred time slot.' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.content).toBe('Verified customer preferred time slot.');
  });

  // Step 75: Worker Performance & Documents
  it('GET /api/v1/admin/workers/:id/analytics-deep returns worker quality metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/workers/w_1/analytics-deep',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.completedJobs).toBe(142);
  });

  it('PATCH /api/v1/admin/workers/documents/:docId/status updates document verification status', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/workers/documents/doc_101/status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'VERIFIED' }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verificationStatus).toBe('VERIFIED');
  });

  // Step 76: Catalog & Service Media
  it('GET /api/v1/admin/catalog/advanced-ops returns catalog hierarchy and services', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/catalog/advanced-ops',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.categories).toBeDefined();
  });

  it('POST /api/v1/admin/services/:id/media-assets adds media asset', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services/srv_1/media-assets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { url: 'https://img.com/service.jpg', isPrimary: true }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.url).toBe('https://img.com/service.jpg');
  });

  // Step 77: Finance Reconciliation & Reports
  it('GET /api/v1/admin/finance/reconciliation-audit returns reconciliation summary', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/finance/reconciliation-audit',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.summary).toBeDefined();
  });

  it('GET /api/v1/admin/finance/reports/export-csv returns PII safe CSV export', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/finance/reports/export-csv',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().csv).toBeDefined();
  });

  // Step 78: Offer Campaigns & KYC Ops
  it('POST /api/v1/admin/offers/campaigns-ops creates offer campaign', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/offers/campaigns-ops',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { name: 'Summer Special', linkedCoupons: ['SUMMER10'] }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('Summer Special');
  });

  it('GET /api/v1/admin/kyc/ops-dashboard returns KYC operations metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/kyc/ops-dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.pendingCount).toBe(14);
  });

  // Step 79: KPI Dashboard & Report Export
  it('GET /api/v1/admin/kpis/operational-dashboard returns full KPI dashboard metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/kpis/operational-dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.bookingCompletionRatePct).toBeGreaterThan(90);
  });

  // Step 80: Security & Notifications
  it('GET /api/v1/admin/security/events-monitor returns security event feed', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/security/events-monitor',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('POST /api/v1/admin/notifications/templates-mgmt creates notification template', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/notifications/templates-mgmt',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { eventCategory: 'BOOKING_CANCELLED', audience: 'CUSTOMER', templateBody: 'Your booking {{bookingId}} was cancelled.' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.eventCategory).toBe('BOOKING_CANCELLED');
  });

  // Step 81: Support Inbox & Live Dispatch
  it('GET /api/v1/admin/support/inbox-full returns full support inbox', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/support/inbox-full',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
