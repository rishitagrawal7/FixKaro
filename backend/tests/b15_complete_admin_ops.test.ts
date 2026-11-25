import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const dbUrl = process.env.DATABASE_URL || '';
if (dbUrl.includes('fixkaro') && !dbUrl.includes('test') && !dbUrl.includes('localhost') && !dbUrl.includes('127.0.0.1')) {
  throw new Error('B15 TEST REFUSED: DATABASE_URL points to production fixkaro DB');
}

describe('B15 Complete Admin Ops', () => {
  let app: FastifyInstance;
  let superToken: string;
  let adminToken: string;
  let opsToken: string;
  let financeToken: string;

  const auditLogs: any[] = [];
  const notifReads: any[] = [];
  const qualityConfigs: any[] = [];
  const proofReviews: any[] = [];
  const cancellationPolicies: any[] = [
    {
      id: 'cp_old',
      name: 'Old Policy',
      serviceId: null,
      minHoursBeforeSlot: 0,
      maxHoursBeforeSlot: 5,
      customerFeePct: 10,
      workerCompPct: 5,
      freeWindowMinutes: 30,
      effectiveFrom: new Date('2025-01-01T00:00:00Z'),
      isActive: true,
      isDeleted: false,
    },
  ];
  const serviceAreas: any[] = [
    { id: 'sa_1', pincode: '452001', areaName: 'Indore Central', cityName: 'Indore', isEnabled: true, isPaused: false, pauseReason: null, surgeMultiplier: 1.0, capacityPerSlot: 10 },
  ];
  const services: any[] = [
    { id: 'svc_1', title: 'AC Service', basePricePaise: 50000n, minMarginPct: 15, isActive: true, competitorNotes: null },
  ];
  const bulkBatches: any[] = [];
  const kitIssues: any[] = [];
  const vendors: any[] = [];
  const vendorBills: any[] = [];
  const marketingExpenses: any[] = [];
  const b2bAccounts: any[] = [];
  const suspiciousAlerts: any[] = [];

  const mockPrisma: any = {
    auditLog: {
      create: async ({ data }: any) => { const row = { id: `aud_${Date.now()}`, createdAt: new Date(), ...data }; auditLogs.push(row); return row; },
      findMany: async () => auditLogs,
    },
    adminNotificationRead: {
      findMany: async ({ where }: any) => notifReads.filter((r) => r.adminUserId === where.adminUserId),
      upsert: async ({ where, create }: any) => {
        const key = where.adminUserId_alertId;
        let row = notifReads.find((r) => r.adminUserId === key.adminUserId && r.alertId === key.alertId);
        if (!row) { row = { id: `nr_${Date.now()}`, readAt: new Date(), ...create }; notifReads.push(row); }
        return row;
      },
    },
    booking: {
      findMany: async () => [
        { id: 'bk_sla', bookingReference: 'FK-101', status: 'ASSIGNED', createdAt: new Date(), scheduledEndTime: new Date(Date.now() - 600000) },
      ],
    },
    payment: { findMany: async () => [{ id: 'pmt_1', status: 'FAILED', createdAt: new Date() }] },
    workerRating: { findMany: async () => [] },
    workerProfile: { findMany: async () => [], count: async () => 5 },
    workerKycDocument: { findMany: async () => [] },
    paymentRefund: { findMany: async () => [] },
    workerPayout: { findMany: async () => [] },
    serviceQualityConfig: {
      findMany: async () => qualityConfigs,
      findUnique: async ({ where }: any) => qualityConfigs.find((c) => c.serviceId === where.serviceId) || null,
      upsert: async ({ where, update, create }: any) => {
        let row = qualityConfigs.find((c) => c.serviceId === where.serviceId);
        if (row) { Object.assign(row, update); return row; }
        row = { id: `sqc_${Date.now()}`, updatedAt: new Date(), ...create };
        qualityConfigs.push(row);
        return row;
      },
    },
    bookingProofReview: {
      findMany: async () => proofReviews,
      findUnique: async ({ where }: any) => proofReviews.find((p) => p.bookingId === where.bookingId) || null,
      upsert: async ({ where, update, create }: any) => {
        let row = proofReviews.find((p) => p.bookingId === where.bookingId);
        if (row) { Object.assign(row, update); return row; }
        row = { id: `bpr_${Date.now()}`, createdAt: new Date(), ...create };
        proofReviews.push(row);
        return row;
      },
    },
    cancellationPolicy: {
      findMany: async () => cancellationPolicies.filter((p) => !p.isDeleted),
      findUnique: async ({ where }: any) => cancellationPolicies.find((p) => p.id === where.id) || null,
      create: async ({ data }: any) => { const row = { id: `cp_${Date.now()}`, isActive: true, isDeleted: false, ...data }; cancellationPolicies.push(row); return row; },
      update: async ({ where, data }: any) => { const row = cancellationPolicies.find((p) => p.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    serviceArea: {
      findMany: async () => serviceAreas,
      findUnique: async ({ where }: any) => serviceAreas.find((a) => a.id === where.id || a.pincode === where.pincode) || null,
      update: async ({ where, data }: any) => { const row = serviceAreas.find((a) => a.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    service: {
      findMany: async () => services,
      findUnique: async ({ where }: any) => services.find((s) => s.id === where.id) || null,
      update: async ({ where, data }: any) => { const row = services.find((s) => s.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    pricingBulkChange: {
      create: async ({ data }: any) => { const row = { id: `pbc_${Date.now()}`, ...data }; bulkBatches.push(row); return row; },
      findUnique: async ({ where }: any) => bulkBatches.find((b) => b.rollbackToken === where.rollbackToken) || null,
      update: async ({ where, data }: any) => { const row = bulkBatches.find((b) => b.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    inventoryPart: { findMany: async () => [{ id: 'part_1', sku: 'SKU-1', name: 'AC Filter', currentStock: 2, minStockThreshold: 5, costPricePaise: 10000n, sellingPricePaise: 15000n }] },
    workerKitIssue: {
      create: async ({ data }: any) => { const row = { id: `ki_${Date.now()}`, createdAt: new Date(), ...data }; kitIssues.push(row); return row; },
      findMany: async () => kitIssues,
    },
    vendorPartner: {
      findMany: async () => vendors,
      create: async ({ data }: any) => { const row = { id: `vp_${Date.now()}`, ...data }; vendors.push(row); return row; },
    },
    vendorBill: {
      findMany: async () => vendorBills,
      findUnique: async ({ where }: any) => vendorBills.find((b) => b.id === where.id) || null,
      create: async ({ data }: any) => { const row = { id: `vb_${Date.now()}`, status: 'PENDING', ...data }; vendorBills.push(row); return row; },
      update: async ({ where, data }: any) => { const row = vendorBills.find((b) => b.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    marketingExpense: {
      findMany: async () => marketingExpenses,
      create: async ({ data }: any) => { const row = { id: `me_${Date.now()}`, ...data }; marketingExpenses.push(row); return row; },
    },
    b2bAccount: {
      findMany: async () => b2bAccounts.filter((a) => !a.isDeleted),
      findUnique: async ({ where }: any) => b2bAccounts.find((a) => a.id === where.id) || null,
      create: async ({ data }: any) => { const row = { id: `b2b_${Date.now()}`, isDeleted: false, status: 'ACTIVE', ...data }; b2bAccounts.push(row); return row; },
      update: async ({ where, data }: any) => { const row = b2bAccounts.find((a) => a.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    dataExportLog: {
      findMany: async () => Array.from({ length: 6 }, (_, i) => ({ id: `exp_${i}`, actorId: 'susp_actor', createdAt: new Date() })),
    },
    piiRevealLog: {
      findMany: async () => Array.from({ length: 11 }, (_, i) => ({ id: `pii_${i}`, actorId: 'susp_actor', createdAt: new Date() })),
    },
    suspiciousActivityAlert: {
      findMany: async () => suspiciousAlerts,
      create: async ({ data }: any) => { const row = { id: `sa_${Date.now()}`, status: 'OPEN', createdAt: new Date(), ...data }; suspiciousAlerts.push(row); return row; },
      update: async ({ where, data }: any) => { const row = suspiciousAlerts.find((a) => a.id === where.id); if (row) Object.assign(row, data); return row; },
    },
  };

  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    const env = getEnv();
    app = await buildApp(mockPrisma as any);
    superToken = signJwt({ userId: 'u_super', role: 'SUPER_ADMIN', name: 'Super Tester' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: 'u_admin', role: 'ADMIN', name: 'Admin Tester' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: 'u_ops', role: 'OPS', name: 'Ops Tester' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: 'u_fin', role: 'FINANCE', name: 'Finance Tester' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('1. Notification Bell: aggregates SLA breach + failed payment, marks read & updates count', async () => {
    const r1 = await app.inject({ method: 'GET', url: '/api/v1/admin/notifications/bell', headers: { authorization: `Bearer ${superToken}` } });
    expect(r1.statusCode).toBe(200);
    expect(r1.json().data.unreadCount).toBe(2);
    expect(r1.json().data.alerts[0].navSection).toBeDefined();

    const firstId = r1.json().data.alerts[0].id;
    const rRead = await app.inject({ method: 'POST', url: `/api/v1/admin/notifications/bell/${firstId}/read`, headers: { authorization: `Bearer ${superToken}` }, payload: {} });
    expect(rRead.statusCode).toBe(200);

    const r2 = await app.inject({ method: 'GET', url: '/api/v1/admin/notifications/bell', headers: { authorization: `Bearer ${superToken}` } });
    expect(r2.json().data.unreadCount).toBe(1);
  });

  it('2. Cancellation Policy Engine: applies only to new bookings (respects effectiveFrom)', async () => {
    const futureRes = await app.inject({
      method: 'POST', url: '/api/v1/admin/cancellation-policies',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { name: 'Future Strict Rule', minHoursBeforeSlot: 0, maxHoursBeforeSlot: 5, customerFeePct: 50, workerCompPct: 25, effectiveFrom: '2027-01-01T00:00:00Z' },
    });
    expect(futureRes.statusCode).toBe(201);

    const simOld = await app.inject({
      method: 'POST', url: '/api/v1/admin/cancellation-policies/simulate',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { bookingCreatedAt: '2026-06-01T00:00:00Z', bookingAmountPaise: 100000, hoursBeforeSlot: 1 },
    });
    expect(simOld.statusCode).toBe(200);
    expect(simOld.json().data.matchedPolicy.id).toBe('cp_old');
    expect(simOld.json().data.customerFeePaise).toBe(10000);
  });

  it('3. Margin Guard: blocks bulk price drop below minimum margin (422)', async () => {
    const blocked = await app.inject({
      method: 'POST', url: '/api/v1/admin/pricing-tools/bulk-preview',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { adjustmentPct: -25, reason: 'Deep discount' },
    });
    expect(blocked.statusCode).toBe(422);
    expect(blocked.json().error).toBe('MARGIN_GUARD_BLOCKED');

    const ok = await app.inject({
      method: 'POST', url: '/api/v1/admin/pricing-tools/bulk-preview',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { adjustmentPct: 10, reason: 'Festival surge' },
    });
    expect(ok.statusCode).toBe(201);
    expect(ok.json().data.rollbackToken).toContain('rb_');
  });

  it('4. Service Area Pause: requires pauseReason and blocks new booking check', async () => {
    const noReason = await app.inject({
      method: 'PATCH', url: '/api/v1/admin/service-areas-ops/sa_1',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { isPaused: true },
    });
    expect(noReason.statusCode).toBe(400);

    const pauseOk = await app.inject({
      method: 'PATCH', url: '/api/v1/admin/service-areas-ops/sa_1',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { isPaused: true, pauseReason: 'Heavy rain' },
    });
    expect(pauseOk.statusCode).toBe(200);

    const chk = await app.inject({
      method: 'POST', url: '/api/v1/admin/service-areas-ops/check-booking-allowed',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { pincode: '452001' },
    });
    expect(chk.statusCode).toBe(409);
    expect(chk.json().error).toBe('AREA_PAUSED');
  });

  it('5. Service Quality Ops: config + proof review reject requires reason + writes AuditLog', async () => {
    const cfg = await app.inject({
      method: 'PUT', url: '/api/v1/admin/quality-ops/configs/svc_1',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { requirePrePhoto: true, requireCustomerStartOtp: true, checklistItems: ['Filter cleaned'] },
    });
    expect(cfg.statusCode).toBe(200);

    const rejBad = await app.inject({
      method: 'POST', url: '/api/v1/admin/quality-ops/proof-queue/bk_1/review',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { decision: 'REJECTED' },
    });
    expect(rejBad.statusCode).toBe(400);

    const appOk = await app.inject({
      method: 'POST', url: '/api/v1/admin/quality-ops/proof-queue/bk_1/review',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { decision: 'APPROVED', reason: 'Clear proof' },
    });
    expect(appOk.statusCode).toBe(200);
    expect(auditLogs.some((a) => a.action === 'PROOF_APPROVED' && a.actorName === 'Ops Tester')).toBe(true);
  });

  it('6. Inventory, Vendors, Marketing CAC, B2B soft-delete, Live Ops Wall', async () => {
    const kit = await app.inject({ method: 'POST', url: '/api/v1/admin/inventory-ops/kit-issue', headers: { authorization: `Bearer ${opsToken}` }, payload: { partId: 'part_1', workerId: 'wp_1', qty: 1, chargedPaise: 15000 } });
    expect(kit.statusCode).toBe(201);

    const v = await app.inject({ method: 'POST', url: '/api/v1/admin/vendors', headers: { authorization: `Bearer ${adminToken}` }, payload: { name: 'CoolParts Ltd' } });
    expect(v.statusCode).toBe(201);

    const m = await app.inject({ method: 'POST', url: '/api/v1/admin/marketing-expenses', headers: { authorization: `Bearer ${adminToken}` }, payload: { channel: 'GOOGLE_ADS', campaignName: 'Summer AC', spendPaise: 50000, bookingsAttributed: 10 } });
    expect(m.statusCode).toBe(201);

    const b2b = await app.inject({ method: 'POST', url: '/api/v1/admin/b2b-accounts', headers: { authorization: `Bearer ${adminToken}` }, payload: { companyName: 'Metro Society', contactName: 'Raj', contactPhone: '9999999999' } });
    expect(b2b.statusCode).toBe(201);

    const wall = await app.inject({ method: 'GET', url: '/api/v1/admin/live-ops-wall', headers: { authorization: `Bearer ${opsToken}` } });
    expect(wall.statusCode).toBe(200);
    expect(wall.json().data.workersOnline).toBe(5);
  });

  it('7. Suspicious activity scan fires alerts on excessive exports & PII reveals', async () => {
    const scan = await app.inject({ method: 'POST', url: '/api/v1/admin/audit-safety/suspicious-alerts/scan', headers: { authorization: `Bearer ${superToken}` }, payload: {} });
    expect(scan.statusCode).toBe(200);
    expect(scan.json().data.firedCount).toBe(2);
    expect(scan.json().data.fired.map((f: any) => f.alertType)).toEqual(expect.arrayContaining(['EXCESSIVE_EXPORTS', 'EXCESSIVE_PII_REVEALS']));
  });

  it('8. RBAC 403/401 checks across modules', async () => {
    const rUnauth = await app.inject({ method: 'GET', url: '/api/v1/admin/live-ops-wall' });
    expect(rUnauth.statusCode).toBe(401);

    const rFinQuality = await app.inject({ method: 'GET', url: '/api/v1/admin/quality-ops/configs', headers: { authorization: `Bearer ${financeToken}` } });
    expect(rFinQuality.statusCode).toBe(403);

    const rOpsVendor = await app.inject({ method: 'POST', url: '/api/v1/admin/vendors', headers: { authorization: `Bearer ${opsToken}` }, payload: { name: 'Blocked' } });
    expect(rOpsVendor.statusCode).toBe(403);
  });
});
