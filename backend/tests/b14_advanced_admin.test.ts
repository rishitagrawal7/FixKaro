import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// Guard: refuse if DATABASE_URL points to production
const dbUrl = process.env.DATABASE_URL || '';
if (dbUrl.includes('fixkaro') && !dbUrl.includes('test') && !dbUrl.includes('localhost') && !dbUrl.includes('127.0.0.1')) {
  throw new Error('B14 TEST REFUSED: DATABASE_URL points to production fixkaro DB');
}

describe('B14 Advanced Admin', () => {
  let app: FastifyInstance;
  let superToken: string;
  let financeToken: string;
  let opsToken: string;

  // In-memory stores per describe scope (reset for each describe if needed)
  const customerWalletAdjustments: any[] = [];
  const dispatchRules: any[] = [
    { id: 'dar1', name: 'Default', radiusKm: 10, minRating: 3.5, maxConcurrentJobs: 2, skillMatchRequired: true, priorityCustomersFirst: false, isActive: true, createdAt: new Date() }
  ];
  const tierRules: any[] = [
    { id: 'tr_bronze', tier: 'BRONZE', minScore: 0, minJobs: 0, autoPromote: true, isActive: true },
    { id: 'tr_gold',   tier: 'GOLD',   minScore: 4.5, minJobs: 50, autoPromote: true, isActive: true },
  ];
  const slaPolicies: any[] = [
    { id: 'sla1', name: 'Default SLA', category: 'SUPPORT', firstResponseHours: 4, resolutionHours: 24, escalationHours: 48, isActive: true }
  ];
  const changelogs: any[] = [
    { id: 'cl1', version: '1.0.0', title: 'Launch', body: 'Initial release', publishedAt: new Date() }
  ];
  const auditLogs: any[] = [];
  const csatResponses: any[] = [];
  const dispatchOverrideLogs: any[] = [];
  const notifPrefs: any[] = [];
  const ticketAutoAssignRules: any[] = [];
  const firstRunChecklist: any[] = [];

  const mockPrisma: any = {
    customerProfile: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'cust_ok') return { id: 'cust_ok', walletBalancePaise: 10000n, fullName: 'Test Customer', phone: '9999999999' };
        if (where.id === 'cust_broke') return { id: 'cust_broke', walletBalancePaise: 100n, fullName: 'Broke', phone: '8888888888' };
        return null;
      },
      update: async ({ where, data }: any) => ({ id: where.id, walletBalancePaise: 10000n }),
    },
    customerWalletAdjustment: {
      findFirst: async ({ where }: any) => customerWalletAdjustments.find(a => a.idempotencyKey && a.idempotencyKey === where?.idempotencyKey) || null,
      create: async ({ data }: any) => { const a = { id: 'adj_' + Date.now(), ...data, createdAt: new Date() }; customerWalletAdjustments.push(a); return a; },
      findMany: async () => customerWalletAdjustments,
      count: async () => customerWalletAdjustments.length,
    },
    workerTierRule: {
      findMany: async ({ orderBy, where }: any) => {
        let r = [...tierRules];
        if (where?.isActive) r = r.filter(t => t.isActive);
        return r.sort((a, b) => Number(b.minScore) - Number(a.minScore));
      },
      findUnique: async ({ where }: any) => tierRules.find(r => r.id === where.id) || null,
      update: async ({ where, data }: any) => { const r = tierRules.find(r => r.id === where.id); if (r) Object.assign(r, data); return r || null; },
    },
    workerProfile: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'wp_tst') return { id: 'wp_tst', tier: 'BRONZE', averageRating: 4.6, completedJobsCount: 55 };
        return null;
      },
      update: async ({ where, data }: any) => ({ id: where.id, ...data }),
    },
    slaPolicy: {
      findMany: async () => slaPolicies,
      findUnique: async ({ where }: any) => slaPolicies.find(p => p.id === where.id) || null,
      create: async ({ data }: any) => { const p = { id: 'sla_' + Date.now(), updatedAt: new Date(), ...data }; slaPolicies.push(p); return p; },
      update: async ({ where, data }: any) => { const p = slaPolicies.find(p => p.id === where.id); if (p) Object.assign(p, data); return p || null; },
    },
    csatResponse: {
      findUnique: async ({ where }: any) => csatResponses.find(c => c.ticketId === where.ticketId) || null,
      create: async ({ data }: any) => { const c = { id: 'csat_' + Date.now(), submittedAt: new Date(), ...data }; csatResponses.push(c); return c; },
      findMany: async () => csatResponses,
      count: async () => csatResponses.length,
    },
    notificationPreference: {
      findUnique: async ({ where }: any) => notifPrefs.find(n => n.adminUserId === where.adminUserId) || null,
      create: async ({ data }: any) => { const n = { id: 'np_' + Date.now(), updatedAt: new Date(), slaBreach: true, paymentFailed: true, lowRating: true, cashOverLimit: true, kycPending: true, refundPending: true, dailyDigest: false, ...data }; notifPrefs.push(n); return n; },
      upsert: async ({ where, update, create }: any) => {
        let n = notifPrefs.find(n => n.adminUserId === where.adminUserId);
        if (n) { Object.assign(n, update); return n; }
        n = { id: 'np_' + Date.now(), updatedAt: new Date(), slaBreach: true, paymentFailed: true, lowRating: true, cashOverLimit: true, kycPending: true, refundPending: true, dailyDigest: false, ...create };
        notifPrefs.push(n); return n;
      },
    },
    dispatchAutoAssignRule: {
      findMany: async () => dispatchRules,
      findUnique: async ({ where }: any) => dispatchRules.find(r => r.id === where.id) || null,
      create: async ({ data }: any) => { const r = { id: 'dar_' + Date.now(), isActive: true, updatedAt: new Date(), ...data }; dispatchRules.push(r); return r; },
      update: async ({ where, data }: any) => { const r = dispatchRules.find(r => r.id === where.id); if (r) Object.assign(r, data); return r || null; },
    },
    ticketAutoAssignRule: {
      findMany: async () => ticketAutoAssignRules,
      create: async ({ data }: any) => { const r = { id: 'tar_' + Date.now(), isActive: true, createdAt: new Date(), ...data }; ticketAutoAssignRules.push(r); return r; },
    },
    adminChangelog: {
      findMany: async () => changelogs,
      create: async ({ data }: any) => { const c = { id: 'cl_' + Date.now(), publishedAt: new Date(), ...data }; changelogs.push(c); return c; },
    },
    adminFirstRunChecklist: {
      findMany: async ({ where }: any) => firstRunChecklist.filter(c => c.adminUserId === where.adminUserId),
      upsert: async ({ where, update, create }: any) => {
        const key = where.adminUserId_step;
        let c = firstRunChecklist.find(c => c.adminUserId === key?.adminUserId && c.step === key?.step);
        if (c) { Object.assign(c, update); return c; }
        c = { id: 'frc_' + Date.now(), ...create }; firstRunChecklist.push(c); return c;
      },
    },
    dispatchManualOverrideLog: {
      create: async ({ data }: any) => { const l = { id: 'dml_' + Date.now(), createdAt: new Date(), ...data }; dispatchOverrideLogs.push(l); return l; },
      findMany: async () => dispatchOverrideLogs,
      count: async () => dispatchOverrideLogs.length,
    },
    booking: { findMany: async () => [] },
    workerKycDocument: { findMany: async () => [] },
    payment: { findMany: async () => [] },
    auditLog: {
      create: async ({ data }: any) => { auditLogs.push(data); return data; },
    },
    $transaction: async (ops: any[]) => Promise.all(ops),
  };

  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    const env = getEnv();
    app = await buildApp(mockPrisma as any);
    superToken = signJwt({ userId: 'admin_b14', role: 'SUPER_ADMIN', name: 'B14 Tester' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: 'admin_fin', role: 'FINANCE', name: 'Finance' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: 'admin_ops', role: 'OPS', name: 'Ops' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  // ── Wallet Tests ─────────────────────────────────────────────────────────────
  it('wallet adjust: credit succeeds for SUPER_ADMIN', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/wallet/adjust',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { customerId: 'cust_ok', amountPaise: 1000, type: 'CREDIT', reason: 'Manual credit test', idempotencyKey: 'ik_test_1' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  it('wallet adjust: idempotent — same key returns same result', async () => {
    const payload = { customerId: 'cust_ok', amountPaise: 500, type: 'CREDIT', reason: 'Idempotent test', idempotencyKey: 'ik_idem_1' };
    const r1 = await app.inject({ method: 'POST', url: '/api/v1/admin/wallet/adjust', headers: { authorization: `Bearer ${superToken}` }, payload });
    expect(r1.statusCode).toBe(201);
    const r2 = await app.inject({ method: 'POST', url: '/api/v1/admin/wallet/adjust', headers: { authorization: `Bearer ${superToken}` }, payload });
    expect(r2.statusCode).toBe(200);
    expect(r2.json().idempotent).toBe(true);
  });

  it('wallet adjust: DEBIT fails when insufficient balance', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/wallet/adjust',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { customerId: 'cust_broke', amountPaise: 99999, type: 'DEBIT', reason: 'Test overdraft', idempotencyKey: 'ik_overdraft_1' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error).toBe('INSUFFICIENT_BALANCE');
  });

  it('wallet adjust: ADMIN role 403 on large credit requiring SUPER_ADMIN approval', async () => {
    const adminToken = signJwt({ userId: 'admin_adm', role: 'ADMIN', name: 'Admin User' }, getEnv().JWT_SECRET, 3600);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/wallet/adjust',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { customerId: 'cust_ok', amountPaise: 100000, type: 'CREDIT', reason: 'Large credit attempt', idempotencyKey: 'ik_large_1' }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error).toBe('APPROVAL_REQUIRED');
  });

  it('wallet ledger: returns paginated results', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/wallet/ledger?page=1&limit=10', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('items');
  });

  // ── Tier Rules ───────────────────────────────────────────────────────────────
  it('tier rules: GET returns list', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/worker-tier-rules', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });

  it('tier evaluate: auto-promotes BRONZE worker with rating 4.6, 55 jobs to GOLD', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/workers/wp_tst/evaluate-tier',
      headers: { authorization: `Bearer ${superToken}` },
      payload: {}
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.newTier).toBe('GOLD');
    expect(res.json().data.changed).toBe(true);
  });

  // ── SLA Policies ─────────────────────────────────────────────────────────────
  it('SLA policies: GET returns list', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/sla-policies', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('SLA policies: POST requires name and category', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/sla-policies',
      headers: { authorization: `Bearer ${superToken}` },
      payload: {}
    });
    expect(res.statusCode).toBe(400);
  });

  it('SLA policies: POST creates successfully', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/sla-policies',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { name: 'VIP SLA', category: 'PREMIUM', firstResponseHours: 1, resolutionHours: 4, escalationHours: 8 }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('VIP SLA');
  });

  // ── CSAT ─────────────────────────────────────────────────────────────────────
  it('CSAT: submit rating 5', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/tickets/ticket_xyz/csat',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { rating: 5, comment: 'Excellent' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.rating).toBe(5);
  });

  it('CSAT: duplicate submit returns 409', async () => {
    // ticket_xyz already submitted above
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/tickets/ticket_xyz/csat',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { rating: 3 }
    });
    expect(res.statusCode).toBe(409);
  });

  it('CSAT: rating 0 returns 400', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/tickets/ticket_bad/csat',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { rating: 0 }
    });
    expect(res.statusCode).toBe(400);
  });

  // ── Dispatch Auto-Assign ─────────────────────────────────────────────────────
  it('dispatch rules: GET returns list', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/dispatch/auto-assign-rules', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('dispatch rules: POST creates rule', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/dispatch/auto-assign-rules',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { name: 'Surge Rule', radiusKm: 15, minRating: 4.0, maxConcurrentJobs: 3 }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.name).toBe('Surge Rule');
  });

  it('dispatch manual override: missing reason returns 400', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/dispatch/manual-override',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { bookingId: 'bk1', workerId: 'wp1' }
    });
    expect(res.statusCode).toBe(400);
  });

  it('dispatch manual override: creates log entry with audit', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/dispatch/manual-override',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { bookingId: 'bk1', workerId: 'wp1', reason: 'Worker called in sick' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.reason).toBe('Worker called in sick');
    // audit log created
    expect(auditLogs.some(a => a.action === 'DISPATCH_MANUAL_OVERRIDE')).toBe(true);
  });

  it('dispatch no-show candidates: returns array', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/dispatch/no-show-candidates', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
  });

  it('dispatch demand-heatmap: returns object', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/dispatch/demand-heatmap', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(typeof res.json().data).toBe('object');
  });

  // ── Notification Preferences ─────────────────────────────────────────────────
  it('notification prefs: GET creates defaults', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/notification-preferences', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('slaBreach');
  });

  it('notification prefs: PATCH updates', async () => {
    const res = await app.inject({
      method: 'PATCH', url: '/api/v1/admin/notification-preferences',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { dailyDigest: true, lowRating: false }
    });
    expect(res.statusCode).toBe(200);
  });

  // ── Changelog ────────────────────────────────────────────────────────────────
  it('changelog: GET returns entries with version', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/changelog', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data[0]).toHaveProperty('version');
  });

  // ── Onboarding Checklist ─────────────────────────────────────────────────────
  it('onboarding: GET returns steps with progressPct', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/onboarding-checklist', headers: { authorization: `Bearer ${superToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.steps.length).toBeGreaterThan(0);
    expect(res.json().data).toHaveProperty('progressPct');
  });

  it('onboarding: complete a valid step', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/onboarding-checklist/setup_profile/complete',
      headers: { authorization: `Bearer ${superToken}` },
      payload: {}
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.completed).toBe(true);
  });

  it('onboarding: unknown step returns 400', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/onboarding-checklist/unknown_step/complete',
      headers: { authorization: `Bearer ${superToken}` },
      payload: {}
    });
    expect(res.statusCode).toBe(400);
  });

  // ── Ticket Auto-Assign ───────────────────────────────────────────────────────
  it('ticket auto-assign: POST creates rule', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/ticket-auto-assign-rules',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { category: 'BILLING', assignedToRole: 'FINANCE' }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.category).toBe('BILLING');
  });

  // ── RBAC ─────────────────────────────────────────────────────────────────────
  it('RBAC: OPS cannot POST dispatch auto-assign rules', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/dispatch/auto-assign-rules',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { name: 'OPS Rule' }
    });
    expect(res.statusCode).toBe(403);
  });

  it('RBAC: OPS cannot PATCH tier rules (SUPER_ADMIN only)', async () => {
    const res = await app.inject({
      method: 'PATCH', url: '/api/v1/admin/worker-tier-rules/tr_bronze',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { minScore: 0.5, reason: 'test' }
    });
    expect(res.statusCode).toBe(403);
  });

  it('RBAC: unauthenticated request returns 401', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/admin/worker-tier-rules' });
    expect(res.statusCode).toBe(401);
  });
});
