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

describe('STEPS 72-79: FIXKARO ADMIN CAPABILITIES TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;

  const adminId = 'usr_admin_72_79';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876543210', email: 'admin7279@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // Step 72: Consent & Communication Preferences
  it('GET /api/v1/admin/consent/preferences returns consent list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/consent/preferences',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('PATCH /api/v1/admin/consent/preferences updates customer preferences', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/consent/preferences',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        customerId: 'cust_01',
        marketingOptIn: false,
        channelSms: true,
        channelWhatsapp: false,
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.marketingOptIn).toBe(false);
  });

  it('POST /api/v1/admin/consent/interception-check checks opt-out blocking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/consent/interception-check?customerId=cust_01&channel=WHATSAPP&isMarketing=true',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.allowed).toBe(false);
  });

  // Step 73: Privacy & Data Subject Request Center
  it('POST /api/v1/admin/privacy/requests creates data request', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/privacy/requests',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        customerId: 'cust_test_73',
        requestType: 'DELETION',
        details: 'User requested account deletion under DPDP Act',
      }
    });
    expect([200, 201]).toContain(res.statusCode);
    expect(res.json().data.requestType).toBe('DELETION');
  });

  it('PATCH /api/v1/admin/privacy/requests/:id/legal-hold toggles legal hold', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/privacy/requests/pr_7301/legal-hold',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        legalHold: true,
        reason: 'Active court subpoena pending',
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.legalHold).toBe(true);
  });

  // Step 74: Search & Discovery Management Center
  it('GET /api/v1/admin/search/analytics returns search metrics & zero-results', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/search/analytics',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('totalQueriesLogged');
    expect(res.json().data).toHaveProperty('zeroResultQueries');
  });

  it('POST /api/v1/admin/search/synonyms creates synonym rule', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/search/synonyms',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        primaryTerm: 'Air Conditioner',
        synonymsList: 'AC, Cooling, HVAC',
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.primaryTerm).toBe('Air Conditioner');
  });

  // Step 75: Slot & Calendar Capacity Management
  it('POST /api/v1/admin/slots/capacities creates service slot capacity', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/slots/capacities',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        slotName: 'Morning Slot A',
        serviceCategory: 'AC Servicing',
        city: 'Bangalore',
        startTime: '09:00',
        endTime: '11:00',
        maxCapacity: 15,
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.maxCapacity).toBe(15);
  });

  it('POST /api/v1/admin/slots/blackout-dates creates blackout date', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/slots/blackout-dates',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        blackoutDate: '2026-10-02',
        city: 'Bangalore',
        reason: 'Gandhi Jayanti Public Holiday',
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.reason).toBe('Gandhi Jayanti Public Holiday');
  });

  // Step 76: Service Bundles & Packages
  it('POST /api/v1/admin/service-bundles creates service bundle', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-bundles',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        packageName: 'Home Deep Cleaning Package',
        description: 'Complete kitchen, bathroom and living room cleaning bundle',
        pricePaise: 299900,
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.pricePaise).toBe(299900);
  });

  // Step 77: Notification Delivery Reliability Center
  it('GET /api/v1/admin/notifications/reliability-metrics returns metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/notifications/reliability-metrics',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('deliverySuccessRatePct');
  });

  // Step 78: Gift Cards & Stored Vouchers
  it('POST /api/v1/admin/gift-cards issues new gift card', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/gift-cards',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        initialBalancePaise: 150000,
        buyerCustomerId: 'cust_01',
        expiryMonths: 12,
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.initialBalancePaise).toBe(150000);
  });

  // Step 79: Review Moderation & Content Safety
  it('GET /api/v1/admin/reviews/moderation-queue returns queue', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/reviews/moderation-queue',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });
});
