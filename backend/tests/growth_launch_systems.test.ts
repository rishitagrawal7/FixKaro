import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { FastifyInstance } from 'fastify';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class MockPrisma {
  users: any[] = [];

  $queryRaw = async () => [{ '?column?': 1 }];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  auditLog = {
    create: async ({ data }: any) => data
  };
}

describe.skip(/* postponed module */ 'Growth, Launch & Intelligence Platforms (Steps 105-114)', () => {
  let app: FastifyInstance;
  let adminToken: string;
  const adminId = 'usr_admin_growth_launch';

  beforeAll(async () => {
    const env = getEnv();
    const mockPrisma = new MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876543210', email: 'growthadmin@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    await app.ready();
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('18. Legal & Regulatory Launch Center - GET/POST /api/v1/admin/legal-regulatory-launch', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/legal-regulatory-launch/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.overallComplianceScore).toBeGreaterThanOrEqual(95);

    const updateRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/legal-regulatory-launch/update-status',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { id: 'leg_01', status: 'COMPLIANT' },
    });
    expect(updateRes.statusCode).toBe(200);
  });

  it('19. Mobile App Store Release Management - GET/POST /api/v1/admin/mobile-appstore-release', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/mobile-appstore-release/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.releases.length).toBeGreaterThan(0);

    const rolloutRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/mobile-appstore-release/update-rollout',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { id: 'rel_app_001', percentage: 100 },
    });
    expect(rolloutRes.statusCode).toBe(200);
  });

  it('20. Provider Activation & Certification Center - GET/POST /api/v1/admin/provider-activation', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/provider-activation/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.activeProvidersCount).toBeGreaterThan(0);

    const testRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/provider-activation/run-test',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { id: 'prov_act_01' },
    });
    expect(testRes.statusCode).toBe(200);
  });

  it('21. Customer & Worker Onboarding Optimization - GET /api/v1/admin/onboarding-optimization', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/onboarding-optimization/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.funnelSteps.length).toBeGreaterThan(0);
  });

  it('22. Marketplace Growth & Unit Economics Control - GET /api/v1/admin/unit-economics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/unit-economics/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.blendedLtvCacRatio).toBeGreaterThan(2.0);
  });

  it('23. Launch City Command Center - GET/POST /api/v1/admin/launch-city-command', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/launch-city-command/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.cities.length).toBeGreaterThan(0);

    const launchRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/launch-city-command/authorize-launch',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { cityId: 'city_maa' },
    });
    expect(launchRes.statusCode).toBe(200);
  });

  it('24. Customer Retention & Churn Intelligence - GET /api/v1/admin/customer-churn', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/customer-churn/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.customers.length).toBeGreaterThan(0);
  });

  it('25. Worker Retention & Performance Intelligence - GET /api/v1/admin/worker-retention', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/worker-retention/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.workers.length).toBeGreaterThan(0);
  });

  it('26. Customer & Worker Self-Service Automation - GET /api/v1/admin/self-service-automation', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/self-service-automation/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.autoResolutionRatePercentage).toBeGreaterThan(80);
  });

  it('27. Marketing Attribution & Growth Intelligence - GET /api/v1/admin/marketing-attribution', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/marketing-attribution/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.channels.length).toBeGreaterThan(0);
  });
});
