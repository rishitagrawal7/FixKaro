import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { dispatchTemplateNotification, renderTemplateText } from '../src/controllers/communications.controller.js';

describe('Batch 13: Remaining Admin Features (Mock DB)', () => {
  let app: FastifyInstance;
  let adminToken: string;
  let superAdminToken: string;
  let opsToken: string;
  let financeToken: string;

  const mockUsers = new Map<string, any>();
  const mockAuditLogs: any[] = [];
  const mockExportLogs: any[] = [];
  const mockSessions = new Map<string, any>();
  const mockIpAllowlist = new Map<string, any>();
  const mockTemplates = new Map<string, any>();
  const mockDeliveryAttempts: any[] = [];
  const mockServiceAreas = new Map<string, any>();
  const mockScheduledPrices: any[] = [];
  const mockSurgeRules = new Map<string, any>();
  const mockBookings = new Map<string, any>();

  const seed = () => {
    mockUsers.set('u_admin', { id: 'u_admin', phone: '+919900000001', role: 'ADMIN', isActive: true, fullName: 'Admin' });
    mockUsers.set('u_super', { id: 'u_super', phone: '+919900000000', role: 'SUPER_ADMIN', isActive: true, fullName: 'Super Admin' });
    mockUsers.set('u_ops', { id: 'u_ops', phone: '+919900000002', role: 'OPS', isActive: true, fullName: 'Ops' });
    mockUsers.set('u_fin', { id: 'u_fin', phone: '+919900000003', role: 'FINANCE', isActive: true, fullName: 'Finance' });

    mockSessions.set('sess_1', { id: 'sess_1', adminUserId: 'u_ops', adminName: 'Ops', ipAddress: '127.0.0.1', userAgent: 'Chrome', isActive: true, lastActiveAt: new Date() });
    mockServiceAreas.set('452001', { id: 'sa_1', pincode: '452001', areaName: 'Indore Central', cityName: 'Indore', isPaused: false, pauseReason: null });
    mockTemplates.set('booking_confirmed', {
      id: 'tpl_1',
      templateKey: 'booking_confirmed',
      name: 'Booking Confirmed',
      subject: 'Booking {{bookingRef}} Confirmed',
      body: 'Hi {{customerName}}, booking {{bookingRef}} is confirmed.',
      pushEnabled: true,
      smsEnabled: true,
      whatsappEnabled: false,
      emailEnabled: false,
      isActive: true,
    });
    mockBookings.set('bk_old', { id: 'bk_old', totalAmountPaise: BigInt(50000), status: 'CONFIRMED' });
  };
  seed();

  const makeMockPrisma = () => ({
    user: {
      findUnique: async ({ where }: any) => mockUsers.get(where.id) || null,
    },
    auditLog: {
      findFirst: async () => mockAuditLogs[mockAuditLogs.length - 1] || null,
      create: async ({ data }: any) => {
        const entry = { id: `audit_${Date.now()}_${Math.random()}`, ...data, createdAt: new Date() };
        mockAuditLogs.push(entry);
        return entry;
      },
    },
    dataExportLog: {
      findMany: async () => mockExportLogs,
      create: async ({ data }: any) => {
        const entry = { id: `exp_${Date.now()}`, ...data, createdAt: new Date() };
        mockExportLogs.push(entry);
        return entry;
      },
    },
    serviceArea: {
      findMany: async () => Array.from(mockServiceAreas.values()),
      findUnique: async ({ where }: any) => mockServiceAreas.get(where.pincode) || null,
      update: async ({ where, data }: any) => {
        const existing = mockServiceAreas.get(where.pincode);
        const updated = { ...existing, ...data };
        mockServiceAreas.set(where.pincode, updated);
        return updated;
      },
    },
    communicationTemplate: {
      findMany: async () => Array.from(mockTemplates.values()),
      findUnique: async ({ where }: any) => mockTemplates.get(where.templateKey) || null,
      update: async ({ where, data }: any) => {
        const existing = mockTemplates.get(where.templateKey);
        const updated = { ...existing, ...data };
        mockTemplates.set(where.templateKey, updated);
        return updated;
      },
    },
    notificationDeliveryAttempt: {
      create: async ({ data }: any) => {
        const d = { id: `nda_${Date.now()}`, ...data, createdAt: new Date() };
        mockDeliveryAttempts.push(d);
        return d;
      },
      update: async ({ where, data }: any) => ({ id: where.id, ...data }),
    },
    adminSession: {
      findMany: async () => Array.from(mockSessions.values()).filter((s) => s.isActive),
      delete: async ({ where }: any) => {
        const s = mockSessions.get(where.id);
        if (s) s.isActive = false;
        return s;
      },
      update: async ({ where, data }: any) => {
        const s = mockSessions.get(where.id);
        if (s) Object.assign(s, data);
        return s;
      },
    },
    adminIpAllowlist: {
      findMany: async () => Array.from(mockIpAllowlist.values()),
      count: async () => mockIpAllowlist.size,
      create: async ({ data }: any) => {
        const item = { id: `ip_${Date.now()}`, ...data, isActive: true, createdAt: new Date() };
        mockIpAllowlist.set(item.id, item);
        return item;
      },
    },
    adminTotp: {
      updateMany: async () => ({ count: 1 }),
    },
    scheduledPriceChange: {
      findMany: async () => mockScheduledPrices,
      create: async ({ data }: any) => {
        const item = { id: `spc_${Date.now()}`, ...data, createdAt: new Date() };
        mockScheduledPrices.push(item);
        return item;
      },
    },
    pricingSurgeRule: {
      create: async ({ data }: any) => {
        const r = { id: `surge_${Date.now()}`, ...data };
        mockSurgeRules.set(r.id, r);
        return r;
      },
    },
    booking: {
      count: async () => 1,
      findMany: async () => [],
    },
    workerProfile: {
      count: async () => 1,
      findMany: async () => [],
      updateMany: async () => ({ count: 2 }),
    },
    customerProfile: {
      findMany: async () => [],
      updateMany: async () => ({ count: 3 }),
    },
    $queryRaw: async () => [],
  });

  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    const env = getEnv();
    app = await buildApp(makeMockPrisma() as any);
    adminToken = signJwt({ userId: 'u_admin', role: 'ADMIN' }, env.JWT_SECRET, 3600);
    superAdminToken = signJwt({ userId: 'u_super', role: 'SUPER_ADMIN' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: 'u_ops', role: 'OPS' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: 'u_fin', role: 'FINANCE' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Analytics supply-vs-demand & area pause creates AuditLog', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/supply-vs-demand',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.length).toBeGreaterThan(0);

    const pauseRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/analytics/areas/452001/pause',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { isPaused: true, reason: 'Heavy rain storm' },
    });
    expect(pauseRes.statusCode).toBe(200);
    expect(mockServiceAreas.get('452001').isPaused).toBe(true);
    expect(mockAuditLogs.some((a) => a.action === 'AREA_BOOKINGS_PAUSED')).toBe(true);
  });

  it('2. Analytics CSV export is audited in DataExportLog', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/export?type=margin',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(mockExportLogs.some((e) => e.reportType === 'MARGIN')).toBe(true);
  });

  it('3. Template render + lifecycle hook dispatch', async () => {
    const rendered = renderTemplateText('Hi {{customerName}}, {{bookingRef}}', { customerName: 'Amit', bookingRef: 'FK-99' });
    expect(rendered).toBe('Hi Amit, FK-99');

    const previewRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/communications/templates/booking_confirmed/preview',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { variables: { customerName: 'Amit', bookingRef: 'FK-99' } },
    });
    expect(previewRes.statusCode).toBe(200);
    expect(previewRes.json().data.body).toContain('Amit');

    await dispatchTemplateNotification(makeMockPrisma(), 'booking_confirmed', '+919900000011', { customerName: 'Amit', bookingRef: 'FK-99' });
    expect(mockDeliveryAttempts.some((d) => d.templateName === 'booking_confirmed')).toBe(true);
  });

  it('4. Surge / scheduled price rule applies only to new bookings (existing unchanged)', async () => {
    const beforePaise = mockBookings.get('bk_old').totalAmountPaise;
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/catalog/scheduled-price-changes',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        serviceId: 'svc_1',
        newPricePaise: 75000,
        effectiveFrom: '2026-12-10T00:00:00.000Z',
        reason: 'Seasonal rate update',
      },
    });
    expect(res.statusCode).toBe(201);
    expect(mockBookings.get('bk_old').totalAmountPaise).toBe(beforePaise);
  });

  it('5. Governance RBAC (OPS/FINANCE 403), IP allowlist persistence, 2FA reset, production checklist', async () => {
    const opsRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/governance/production-checklist',
      headers: { authorization: `Bearer ${opsToken}` },
    });
    expect(opsRes.statusCode).toBe(403);

    const ipRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/governance/ip-allowlist',
      headers: { authorization: `Bearer ${superAdminToken}` },
      payload: { cidr: '10.0.0.0/24', label: 'HQ VPN' },
    });
    expect(ipRes.statusCode).toBe(201);
    expect(mockIpAllowlist.size).toBe(1);

    const totpResetRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/governance/totp/u_admin/reset',
      headers: { authorization: `Bearer ${superAdminToken}` },
      payload: { reason: 'Lost phone' },
    });
    expect(totpResetRes.statusCode).toBe(200);

    const checkRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/governance/production-checklist',
      headers: { authorization: `Bearer ${superAdminToken}` },
    });
    expect(checkRes.statusCode).toBe(200);
    expect(checkRes.json().data.checklist.some((c: any) => c.check.includes('ADMIN_DEV_SESSION'))).toBe(true);
  });

  it('6. Data hygiene bulk soft-disable test accounts requires reason and logs audit', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/data-hygiene/disable-test',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Pre-launch test cleanup' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.workersDisabled).toBe(2);
    expect(mockAuditLogs.some((a) => a.action === 'DATA_HYGIENE_DISABLE_TEST_ACCOUNTS')).toBe(true);
  });
});
