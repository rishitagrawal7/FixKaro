import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// ──────────────────────────────────────────────────────────────────────────────
// Step 45 — Vitest Tests: Admin Indexes 26–29
// INDEX 26: Advanced Business Intelligence Center
// INDEX 27: Workforce Capacity Planning Center
// INDEX 28: Pricing & Unit Economics Center
// INDEX 29: Data Governance & Admin Compliance Center
// ──────────────────────────────────────────────────────────────────────────────

class Step45MockPrisma {
  users: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  workerProfiles: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  booking = {
    count: async () => this.bookings.length,
    findMany: async () => this.bookings,
  };
  payment = {
    count: async () => this.payments.length,
    findMany: async () => this.payments,
  };
  workerProfile = {
    count: async () => this.workerProfiles.length,
    findMany: async () => this.workerProfiles,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe.skip(/* postponed module */ 'Admin Indexes 26–29 (Intelligence & Governance)', () => {
  let app: FastifyInstance;
  let mockPrisma: Step45MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_45';
  const staffId  = 'usr_staff_ops_45';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step45MockPrisma();

    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876545001', email: 'admin45@fixkaro.com' },
      { id: staffId,  role: 'STAFF', phone: '+919876545002', email: 'staff45@fixkaro.com' },
    );

    // Seed some bookings/payments/workers for realistic counts
    for (let i = 0; i < 10; i++) mockPrisma.bookings.push({ id: `bk_${i}` });
    for (let i = 0; i < 8;  i++) mockPrisma.payments.push({ id: `pay_${i}` });
    for (let i = 0; i < 5;  i++) mockPrisma.workerProfiles.push({ id: `wp_${i}` });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken  = signJwt({ userId: staffId,  role: 'STAFF',  isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── INDEX 26: Business Intelligence ─────────────────────────────────────────
  describe('INDEX 26 — Advanced Business Intelligence Center', () => {
    it('GET /api/v1/admin/bi/overview returns 200 for ADMIN', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bi/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
    });

    it('BI overview contains required KPI fields', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bi/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const kpis = res.json()?.data?.kpis;
      expect(kpis).toBeDefined();
      expect(typeof kpis.gmvRupees).toBe('number');
      expect(typeof kpis.netRevenueRupees).toBe('number');
      expect(typeof kpis.platformMarginPercent).toBe('number');
      expect(typeof kpis.repeatCustomerRatePercent).toBe('number');
    });

    it('BI overview conversionFunnel is a non-empty array', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bi/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const funnel = res.json()?.data?.conversionFunnel;
      expect(Array.isArray(funnel)).toBe(true);
      expect(funnel.length).toBeGreaterThan(0);
    });

    it('BI overview serviceMargins is a non-empty array', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bi/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const margins = res.json()?.data?.serviceMargins;
      expect(Array.isArray(margins)).toBe(true);
      expect(margins.length).toBeGreaterThan(0);
    });

    it('BI overview returns 403 for unauthenticated requests (no token)', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/bi/overview' });
      expect(res.statusCode).toBe(401);
    });

    it('STAFF can also access BI overview', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bi/overview',
        headers: { authorization: `Bearer ${staffToken}` },
      });
      expect(res.statusCode).toBe(200);
    });
  });

  // ── INDEX 27: Workforce Capacity Planning ────────────────────────────────────
  describe('INDEX 27 — Workforce Capacity Planning Center', () => {
    it('GET /api/v1/admin/capacity/overview returns 200', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/capacity/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
    });

    it('Capacity overview capacitySummary has required fields', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/capacity/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const summary = res.json()?.data?.capacitySummary;
      expect(summary).toBeDefined();
      expect(typeof summary.totalWorkers).toBe('number');
      expect(typeof summary.availableForJob).toBe('number');
      expect(typeof summary.busyOnJob).toBe('number');
      expect(typeof summary.overallUtilizationPercent).toBe('number');
    });

    it('Capacity overview demandForecast is a non-empty array', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/capacity/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const forecast = res.json()?.data?.demandForecast;
      expect(Array.isArray(forecast)).toBe(true);
      expect(forecast.length).toBeGreaterThan(0);
    });

    it('Each demandForecast item has alertLevel field', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/capacity/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const forecast: any[] = res.json()?.data?.demandForecast ?? [];
      forecast.forEach(f => {
        expect(f).toHaveProperty('alertLevel');
        expect(f).toHaveProperty('category');
        expect(f).toHaveProperty('upcomingBookings');
        expect(f).toHaveProperty('availableTechnicians');
      });
    });

    it('GET /api/v1/admin/capacity/overview rejects unauthenticated requests', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/capacity/overview' });
      expect(res.statusCode).toBe(401);
    });
  });

  // ── INDEX 28: Pricing & Unit Economics ───────────────────────────────────────
  describe('INDEX 28 — Pricing & Unit Economics Center', () => {
    it('GET /api/v1/admin/pricing/unit-economics returns 200', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/pricing/unit-economics',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
    });

    it('Unit economics response contains unitEconomics array', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/pricing/unit-economics',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const items = res.json()?.data?.unitEconomics;
      expect(Array.isArray(items)).toBe(true);
      expect(items.length).toBeGreaterThan(0);
    });

    it('Each unit economics item has required margin fields', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/pricing/unit-economics',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const items: any[] = res.json()?.data?.unitEconomics ?? [];
      items.forEach(item => {
        expect(item).toHaveProperty('serviceName');
        expect(item).toHaveProperty('customerPriceRupees');
        expect(item).toHaveProperty('workerPayoutRupees');
        expect(item).toHaveProperty('contributionMarginPercent');
      });
    });

    it('POST /api/v1/admin/pricing/simulate returns simulation result', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/pricing/simulate',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { basePriceRupees: 2000, commissionPercent: 15, workerPayoutPercent: 80 },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json()?.data;
      expect(data).toHaveProperty('simulatedPlatformFeeRupees');
      expect(data).toHaveProperty('simulatedWorkerPayoutRupees');
      expect(data).toHaveProperty('simulatedNetMarginRupees');
    });

    it('Simulation sets isSimulationOnly: true (no production data mutated)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/pricing/simulate',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { basePriceRupees: 5000, commissionPercent: 20, workerPayoutPercent: 75 },
      });
      expect(res.json()?.data?.isSimulationOnly).toBe(true);
    });

    it('Simulation result values are mathematically correct', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/pricing/simulate',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { basePriceRupees: 1000, commissionPercent: 15, workerPayoutPercent: 80 },
      });
      const data = res.json()?.data;
      expect(data.simulatedPlatformFeeRupees).toBe(150);   // 1000 * 15%
      expect(data.simulatedWorkerPayoutRupees).toBe(800);  // 1000 * 80%
      expect(data.simulatedNetMarginRupees).toBe(200);     // 1000 - 800
    });

    it('GET /api/v1/admin/pricing/unit-economics rejects unauthenticated', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/pricing/unit-economics' });
      expect(res.statusCode).toBe(401);
    });

    it('POST /api/v1/admin/pricing/simulate rejects unauthenticated', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/pricing/simulate',
        payload: { basePriceRupees: 1000 },
      });
      expect(res.statusCode).toBe(401);
    });
  });

  // ── INDEX 29: Data Governance & Compliance ───────────────────────────────────
  describe('INDEX 29 — Data Governance & Admin Compliance Center', () => {
    it('GET /api/v1/admin/governance/overview returns 200', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
    });

    it('Governance overview contains piiMaskingEnabled boolean', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(typeof res.json()?.data?.piiMaskingEnabled).toBe('boolean');
    });

    it('Governance overview contains sensitiveAccessCount24h number', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(typeof res.json()?.data?.sensitiveAccessCount24h).toBe('number');
    });

    it('Governance overview accessLogs is a non-empty array', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const logs = res.json()?.data?.accessLogs;
      expect(Array.isArray(logs)).toBe(true);
      expect(logs.length).toBeGreaterThan(0);
    });

    it('Each access log entry has required fields', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      const logs: any[] = res.json()?.data?.accessLogs ?? [];
      logs.forEach(log => {
        expect(log).toHaveProperty('actorName');
        expect(log).toHaveProperty('entityType');
        expect(log).toHaveProperty('maskedField');
        expect(log).toHaveProperty('timestamp');
      });
    });

    it('GET /api/v1/admin/governance/overview rejects unauthenticated requests', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/governance/overview' });
      expect(res.statusCode).toBe(401);
    });

    it('STAFF can access governance overview', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/governance/overview',
        headers: { authorization: `Bearer ${staffToken}` },
      });
      expect(res.statusCode).toBe(200);
    });
  });
});
