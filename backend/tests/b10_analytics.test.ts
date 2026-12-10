/**
 * B10 ANALYTICS – Backend RBAC + endpoint tests
 */
import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

let app: FastifyInstance;
let prisma: PrismaClient;
let adminToken: string;
let opsToken: string;
let financeToken: string;

beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  const env = getEnv();
  prisma = new PrismaClient();

  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000001' },
    update: { role: 'ADMIN' },
    create: { id: '00000000-0000-4000-a000-000000000001', phone: '+919999900001', role: 'ADMIN' },
  });
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000003' },
    update: { role: 'STAFF' },
    create: { id: '00000000-0000-4000-a000-000000000003', phone: '+919999900003', role: 'STAFF' },
  });

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 10: Advanced Analytics & Saved Reports', () => {
  // ── 1. RBAC & Access ───────────────────────────────────────────────────
  it('OPS role has access to analytics dashboard KPIs', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/dashboard-kpis',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
  });

  it('FINANCE role has access to analytics margin analysis', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/margin-analysis',
      headers: { authorization: `Bearer ${financeToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
  });

  // ── 2. Dashboard KPIs + Drill-Down ────────────────────────────────────
  it('GET /analytics/dashboard-kpis returns KPIs and drill-down metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/dashboard-kpis',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(typeof data.todayBookings).toBe('number');
    expect(typeof data.pendingAssignment).toBe('number');
    expect(typeof data.cancellations).toBe('number');
    expect(typeof data.revenuePaise).toBe('number');
    expect(Array.isArray(data.drillDown.byStatus)).toBe(true);
    expect(Array.isArray(data.drillDown.byArea)).toBe(true);
  });

  // ── 3. Funnel ──────────────────────────────────────────────────────────
  it('GET /analytics/funnel returns conversion stages with drop-off rates', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/funnel',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.stages.length).toBeGreaterThanOrEqual(3);
    expect(data.overallConversionPercent).toBeGreaterThanOrEqual(0);
  });

  // ── 4. Cancellation Reasons ────────────────────────────────────────────
  it('GET /analytics/cancellation-reasons returns breakdown by reason and canceler', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/cancellation-reasons',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(Array.isArray(data.reasons)).toBe(true);
    expect(data.totalCancellations).toBeGreaterThanOrEqual(0);
  });

  // ── 5. Worker Utilization ──────────────────────────────────────────────
  it('GET /analytics/worker-utilization returns online vs job hours & tiers', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/worker-utilization',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.utilizationRatePercent).toBeGreaterThanOrEqual(0);
    expect(Array.isArray(data.tiers)).toBe(true);
  });

  // ── 6. Repeat Customer Rate ────────────────────────────────────────────
  it('GET /analytics/repeat-rate returns repeat metrics and cohorts', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/repeat-rate',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.repeatRatePercent).toBeGreaterThanOrEqual(0);
    expect(Array.isArray(data.cohorts)).toBe(true);
  });

  // ── 7. Margin Analysis ─────────────────────────────────────────────────
  it('GET /analytics/margin-analysis returns margin breakdown by area & service', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/margin-analysis',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(Array.isArray(data.byArea)).toBe(true);
    expect(Array.isArray(data.byService)).toBe(true);
    expect(data.overallMarginPercent).toBeGreaterThanOrEqual(0);
  });

  // ── 8. Saved Reports CRUD ──────────────────────────────────────────────
  it('POST /analytics/saved-reports validates required fields', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/analytics/saved-reports',
      headers: { authorization: `Bearer ${adminToken}`, 'content-type': 'application/json' },
      payload: JSON.stringify({}),
    });
    expect(res.statusCode).toBe(400);
  });

  it('POST /analytics/saved-reports creates a report and GET retrieves it', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/analytics/saved-reports',
      headers: { authorization: `Bearer ${adminToken}`, 'content-type': 'application/json' },
      payload: JSON.stringify({
        name: 'Weekly Revenue Drilldown',
        type: 'MARGIN',
        filters: { area: 'Indore Central' },
        schedule: 'WEEKLY',
      }),
    });
    expect(createRes.statusCode).toBe(201);
    const created = createRes.json().data;
    expect(created.name).toBe('Weekly Revenue Drilldown');

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/saved-reports',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(getRes.statusCode).toBe(200);
    const list = getRes.json().data;
    expect(list.some((r: any) => r.id === created.id)).toBe(true);

    // Delete it
    const delRes = await app.inject({
      method: 'DELETE',
      url: `/api/v1/admin/analytics/saved-reports/${created.id}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(delRes.statusCode).toBe(200);
  });

  // ── 9. CSV Export ──────────────────────────────────────────────────────
  it('GET /analytics/export returns CSV data', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/export?type=margin',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toContain('text/csv');
    expect(res.body).toContain('Metric,Value');
  });
});
