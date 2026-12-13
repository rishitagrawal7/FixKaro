import { mockTable } from './helpers/mock-table.js';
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
  serviceWaitlistRecords: any[] = [];
  intelligentDispatchRecommendations: any[] = [];
  customerSosIncidents: any[] = [];
  customerSosIncident = mockTable(() => this.customerSosIncidents);
  omnichannelMessageRecords: any[] = [];
  communicationProviderConfigs: any[] = [];
  financialLedgerEntries: any[] = [];
  settlementCycleRecords: any[] = [];
  enterpriseOrganizations: any[] = [];
  enterpriseBranches: any[] = [];
  platformOperationalSignals: any[] = [];
  decisionRecommendations: any[] = [];
  workerAssetEquipments: any[] = [];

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

describe('STEPS 80-87: ADMIN PLATFORM EXTENSIONS TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;

  const adminId = 'usr_admin_80_87';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876543210', email: 'admin8087@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // Step 80: Service Waitlist & Demand Capture
  it('POST /api/v1/admin/waitlist creates a waitlist record', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/waitlist',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        customerId: 'cust_wl_01',
        serviceCategory: 'PLUMBING',
        city: 'Bengaluru',
        pincode: '560001',
        preferredSlot: '09:00 AM - 12:00 PM',
        priority: 10
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  it('GET /api/v1/admin/waitlist fetches waitlist records', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/waitlist',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('POST /api/v1/admin/waitlist/trigger-matching triggers slot matching', async () => {
    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/waitlist',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    const id = listRes.json().data[0].id;

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/waitlist/${id}/match`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
  });

  // Step 81: Intelligent Dispatch & Workforce Optimization
  it('GET & POST /api/v1/admin/dispatch/recommendations processes recommendations', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dispatch/recommendations',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    const recId = getRes.json().data[0].id;

    const procRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/dispatch/recommendations/${recId}/process`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'ACCEPT' }
    });
    expect(procRes.statusCode).toBe(200);
    expect(procRes.json().success).toBe(true);
  });

  // Step 82: Customer Safety & SOS Center
  it('POST & PATCH /api/v1/admin/safety/sos-incidents manages SOS incidents', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/safety/sos-incidents',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: 'bk_sos_01',
        customerId: 'cust_sos_01',
        escalationLevel: 'CRITICAL_SOS',
        timelineNotes: 'Customer reported emergency'
      }
    });
    expect(createRes.statusCode).toBe(201);
    const incidentId = createRes.json().data.id;

    const patchRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/safety/sos-incidents/${incidentId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: 'RESOLVED',
        notes: 'Dispatched emergency services'
      }
    });
    expect(patchRes.statusCode).toBe(200);
    expect(patchRes.json().success).toBe(true);
  });

  // Step 83: Omnichannel Communication Platform
  it('POST & GET /api/v1/admin/communication/messages sends and fetches messages', async () => {
    const sendRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/communication/messages',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        recipient: '+919876543210',
        channel: 'WHATSAPP',
        templateName: 'booking_confirmation_v2'
      }
    });
    expect(sendRes.statusCode).toBe(201);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/communication/messages',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBeGreaterThan(0);
  });

  // Step 84: Financial Operations & Settlement Platform
  it('GET & POST /api/v1/admin/financial/settlement-cycles handles settlements', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/financial/settlement-cycles',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    const cycleId = getRes.json().data[0].id;

    const appRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/financial/settlement-cycles/${cycleId}/approve`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { notes: 'Approved for payout' }
    });
    expect(appRes.statusCode).toBe(200);
    expect(appRes.json().success).toBe(true);
  });

  // Step 85: Enterprise & B2B Operations Platform
  it('POST & GET /api/v1/admin/enterprise/organizations manages B2B orgs', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/enterprise/organizations',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        orgName: 'Acme Facilities Pvt Ltd',
        registrationNumber: '29ABCDE1234F1Z5',
        spendingLimitPaise: 50000000
      }
    });
    expect(createRes.statusCode).toBe(201);
    const orgId = createRes.json().data.id;

    const branchRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/enterprise/organizations/${orgId}/branches`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        branchName: 'Koramangala Hub',
        city: 'Bengaluru',
        contactEmail: 'branch@acme.com',
        monthlyBudget: 1500000
      }
    });
    expect(branchRes.statusCode).toBe(201);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/enterprise/organizations',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBeGreaterThan(0);
  });

  // Step 86: Platform Intelligence & Decision Engine
  it('POST & GET /api/v1/admin/intelligence/recommendations handles AI decisions', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/intelligence/recommendations',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    const recId = getRes.json().data[0].id;

    const execRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/intelligence/recommendations/${recId}/execute`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(execRes.statusCode).toBe(200);
    expect(execRes.json().success).toBe(true);
  });

  // Step 87: Worker Asset & Equipment Management System
  it('POST & GET /api/v1/admin/worker-assets manages worker assets', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/worker-assets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        equipmentName: 'Bosch Power Drill GSB 600',
        serialNumber: 'BSH-99281-X',
        condition: 'GOOD'
      }
    });
    expect(createRes.statusCode).toBe(201);
    const assetId = createRes.json().data.id;

    const assignRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/worker-assets/${assetId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { assignedWorker: 'wrk_asset_10' }
    });
    expect(assignRes.statusCode).toBe(200);
    expect(assignRes.json().success).toBe(true);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/worker-assets',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.length).toBeGreaterThan(0);
  });
});
