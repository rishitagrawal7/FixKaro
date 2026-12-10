import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const dbUrl = process.env.DATABASE_URL || '';
if (dbUrl.includes('fixkaro') && !dbUrl.includes('test') && !dbUrl.includes('localhost') && !dbUrl.includes('127.0.0.1')) {
  throw new Error('B16 TEST REFUSED: DATABASE_URL points to production fixkaro DB');
}

describe('B16 Full App Control', () => {
  let app: FastifyInstance;
  let superToken: string;
  let adminToken: string;
  let opsToken: string;

  const auditLogs: any[] = [];
  const versions: any[] = [
    {
      id: 'acv_1',
      appTarget: 'CUSTOMER_APP',
      sectionKey: 'checkout_rules',
      version: 1,
      status: 'PUBLISHED',
      configJson: { enabledMethods: ['UPI', 'COD'], codMinPaise: 10000, codMaxPaise: 500000 },
      etag: 'etag_chk_v1',
      reason: 'Seed',
      createdAt: new Date(),
    },
    {
      id: 'acv_2',
      appTarget: 'CUSTOMER_APP',
      sectionKey: 'booking_rules',
      version: 1,
      status: 'PUBLISHED',
      configJson: { minOrderPaise: 19900, maxBookingsPerDay: 3 },
      etag: 'etag_bkg_v1',
      reason: 'Seed',
      createdAt: new Date(),
    },
    {
      id: 'acv_3',
      appTarget: 'WORKER_APP',
      sectionKey: 'job_offer_rules',
      version: 1,
      status: 'PUBLISHED',
      configJson: { maxConcurrentJobs: 2, minAcceptanceRatePct: 60 },
      etag: 'etag_job_v1',
      reason: 'Seed',
      createdAt: new Date(),
    },
  ];
  const flags: any[] = [
    { id: 'ff_1', flagKey: 'new_checkout', appTarget: 'CUSTOMER_APP', isEnabled: true, rolloutPct: 50, killSwitchVersions: [], targetAreas: [], targetCohorts: [] },
    { id: 'ff_2', flagKey: 'zero_pct', appTarget: 'ALL', isEnabled: true, rolloutPct: 0, killSwitchVersions: [], targetAreas: [], targetCohorts: [] },
    { id: 'ff_3', flagKey: 'full_pct', appTarget: 'ALL', isEnabled: true, rolloutPct: 100, killSwitchVersions: [], targetAreas: [], targetCohorts: [] },
  ];
  const translations: any[] = [
    { id: 'tk_1', key: 'home.title', language: 'en', value: 'FixKaro Home', category: 'app' },
    { id: 'tk_2', key: 'home.only_en', language: 'en', value: 'Only English', category: 'app' },
    { id: 'tk_3', key: 'home.title', language: 'hi', value: 'फिक्सकरो होम', category: 'app' },
  ];
  const inAppMessages: any[] = [
    { id: 'msg_1', title: 'Welcome', body: 'Book now', messageType: 'POPUP', appTarget: 'CUSTOMER_APP', isActive: true, isDeleted: false },
  ];
  const cmsPages: any[] = [];
  const cmsTestimonials: any[] = [];
  const damageClaims: any[] = [
    { id: 'dc_1', bookingId: 'bkg_1', workerId: 'wrk_1', claimAmountPaise: 50000n, workerLiabilityPaise: 0n, status: 'PENDING', createdAt: new Date() },
  ];
  const ledgerEntries: any[] = [];
  const conductStrikes: any[] = [];
  const workerProfiles: any[] = [{ id: 'wrk_1', accountStatus: 'ACTIVE' }];
  const workerDevices: any[] = [{ id: 'dev_1', workerId: 'wrk_1', deviceId: 'android-123', isActive: true, isRooted: false, multiAccountFlag: false, lastSeenAt: new Date() }];
  const appEvents: any[] = [];
  const leakageFlags: any[] = [];
  const cityLaunches: any[] = [];
  const incidentBanners: any[] = [
    { id: 'ib_1', title: 'Rain Delay', message: 'Expect delays', appTarget: 'ALL', severity: 'WARNING', isActive: true, createdAt: new Date() },
  ];

  const mockPrisma: any = {
    auditLog: {
      create: async ({ data }: any) => {
        const row = { id: `aud_${auditLogs.length + 1}`, ...data, createdAt: new Date() };
        auditLogs.push(row);
        return row;
      },
    },
    appControlVersion: {
      findMany: async ({ where }: any) => versions.filter((v) => (!where?.appTarget || v.appTarget === where.appTarget) && (!where?.sectionKey || v.sectionKey === where.sectionKey) && (!where?.status || v.status === where.status)).sort((a, b) => b.version - a.version),
      findFirst: async ({ where }: any) => versions.filter((v) => (!where?.appTarget || v.appTarget === where.appTarget) && (!where?.sectionKey || v.sectionKey === where.sectionKey) && (!where?.status || v.status === where.status)).sort((a, b) => b.version - a.version)[0] || null,
      findUnique: async ({ where }: any) => versions.find((v) => v.id === where.id) || null,
      create: async ({ data }: any) => {
        const row = { id: `acv_${versions.length + 1}`, ...data, createdAt: new Date() };
        versions.push(row);
        return row;
      },
      update: async ({ where, data }: any) => {
        const row = versions.find((v) => v.id === where.id);
        if (row) Object.assign(row, data);
        return row;
      },
    },
    featureFlagRule: {
      findMany: async ({ where }: any) => {
        if (where?.appTarget?.in) return flags.filter((f) => where.appTarget.in.includes(f.appTarget));
        return flags;
      },
      findUnique: async ({ where }: any) => flags.find((f) => f.flagKey === where.flagKey_appTarget.flagKey && f.appTarget === where.flagKey_appTarget.appTarget) || null,
      upsert: async ({ where, update, create }: any) => {
        const existing = flags.find((f) => f.flagKey === where.flagKey_appTarget.flagKey && f.appTarget === where.flagKey_appTarget.appTarget);
        if (existing) { Object.assign(existing, update); return existing; }
        const row = { id: `ff_${flags.length + 1}`, ...create };
        flags.push(row);
        return row;
      },
    },
    translationKey: {
      findMany: async ({ where }: any = {}) => translations.filter((t) => (!where?.language || t.language === where.language) && (!where?.key?.contains || t.key.includes(where.key.contains))),
      upsert: async ({ where, update, create }: any) => {
        const ex = translations.find((t) => t.key === where.key_language.key && t.language === where.key_language.language);
        if (ex) { Object.assign(ex, update); return ex; }
        const row = { id: `tk_${translations.length + 1}`, ...create };
        translations.push(row);
        return row;
      },
    },
    inAppMessage: {
      findMany: async ({ where }: any = {}) => inAppMessages.filter((m) => (!where?.appTarget || m.appTarget === where.appTarget) && (!where?.isDeleted || m.isDeleted === where.isDeleted)),
      create: async ({ data }: any) => { const row = { id: `msg_${inAppMessages.length + 1}`, isActive: true, isDeleted: false, ...data }; inAppMessages.push(row); return row; },
    },
    cmsPage: {
      findMany: async () => cmsPages,
      findUnique: async ({ where }: any) => cmsPages.find((p) => p.slug === where.slug) || null,
      upsert: async ({ where, update, create }: any) => {
        const ex = cmsPages.find((p) => p.slug === where.slug);
        if (ex) { Object.assign(ex, update); return ex; }
        const row = { id: `cms_${cmsPages.length + 1}`, isDeleted: false, ...create };
        cmsPages.push(row);
        return row;
      },
    },
    cmsTestimonial: {
      findMany: async ({ where }: any = {}) => cmsTestimonials.filter((t) => (where?.verified === undefined || t.verified === where.verified) && (where?.isVisible === undefined || t.isVisible === where.isVisible)),
      findUnique: async ({ where }: any) => cmsTestimonials.find((t) => t.id === where.id) || null,
      create: async ({ data }: any) => { const row = { id: `tst_${cmsTestimonials.length + 1}`, ...data, createdAt: new Date() }; cmsTestimonials.push(row); return row; },
      update: async ({ where, data }: any) => { const row = cmsTestimonials.find((t) => t.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    damageClaim: {
      findMany: async () => damageClaims,
      findUnique: async ({ where }: any) => damageClaims.find((c) => c.id === where.id) || null,
      update: async ({ where, data }: any) => { const row = damageClaims.find((c) => c.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    financialLedger: {
      create: async ({ data }: any) => { const row = { id: `led_${ledgerEntries.length + 1}`, ...data }; ledgerEntries.push(row); return row; },
    },
    workerConductStrike: {
      findMany: async ({ where }: any) => conductStrikes.filter((s) => s.workerId === where.workerId),
      create: async ({ data }: any) => { const row = { id: `str_${conductStrikes.length + 1}`, ...data, createdAt: new Date() }; conductStrikes.push(row); return row; },
    },
    workerProfile: {
      update: async ({ where, data }: any) => { const row = workerProfiles.find((w) => w.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    workerDevice: {
      findMany: async () => workerDevices,
      findUnique: async ({ where }: any) => workerDevices.find((d) => d.id === where.id) || null,
      update: async ({ where, data }: any) => { const row = workerDevices.find((d) => d.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    appEvent: {
      findMany: async () => appEvents,
      create: async ({ data }: any) => { const row = { id: `ev_${appEvents.length + 1}`, ...data }; appEvents.push(row); return row; },
    },
    leakageFlag: {
      findMany: async () => leakageFlags,
      findUnique: async ({ where }: any) => leakageFlags.find((f) => f.id === where.id) || null,
      create: async ({ data }: any) => { const row = { id: `lf_${leakageFlags.length + 1}`, status: 'OPEN', ...data }; leakageFlags.push(row); return row; },
      update: async ({ where, data }: any) => { const row = leakageFlags.find((f) => f.id === where.id); if (row) Object.assign(row, data); return row; },
    },
    cityLaunchConfig: {
      findMany: async () => cityLaunches,
      upsert: async ({ where, update, create }: any) => {
        const ex = cityLaunches.find((c) => c.cityName === where.cityName);
        if (ex) { Object.assign(ex, update); return ex; }
        const row = { id: `ct_${cityLaunches.length + 1}`, ...create };
        cityLaunches.push(row);
        return row;
      },
    },
    incidentBanner: {
      findMany: async () => incidentBanners,
      create: async ({ data }: any) => { const row = { id: `ib_${incidentBanners.length + 1}`, isActive: true, ...data }; incidentBanners.push(row); return row; },
    },
    user: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'sup_1') return { id: 'sup_1', role: 'SUPER_ADMIN', fullName: 'Super Admin' };
        if (where.id === 'adm_1') return { id: 'adm_1', role: 'ADMIN', fullName: 'Regular Admin' };
        if (where.id === 'ops_1') return { id: 'ops_1', role: 'OPS', fullName: 'Ops User' };
        return null;
      },
    },
    adminUser: { findUnique: async () => null },
  };

  beforeAll(async () => {
    app = await buildApp(mockPrisma as any);
    const secret = getEnv().JWT_SECRET;
    superToken = signJwt({ userId: 'sup_1', role: 'SUPER_ADMIN', name: 'Super Admin', isSuperAdmin: true }, secret, 3600);
    adminToken = signJwt({ userId: 'adm_1', role: 'ADMIN', name: 'Regular Admin', isSuperAdmin: false }, secret, 3600);
    opsToken = signJwt({ userId: 'ops_1', role: 'OPS', name: 'Ops User', isSuperAdmin: false }, secret, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('1. GET /api/v1/public/app-bundle/customer_app returns sections, flags, incidents, messages, strings + ETag', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/public/app-bundle/customer_app?userId=u1&lang=en' });
    expect(res.statusCode).toBe(200);
    expect(res.headers.etag).toBeTruthy();
    const body = res.json();
    expect(body.data.sections.checkout_rules.enabledMethods).toContain('UPI');
    expect(body.data.strings['home.title']).toBe('FixKaro Home');
    expect(body.data.incidents.length).toBe(1);
    expect(body.data.messages.length).toBe(1);
  });

  it('2. ETag 304 Not Modified when If-None-Match matches', async () => {
    const r1 = await app.inject({ method: 'GET', url: '/api/v1/public/app-bundle/customer_app?userId=u1' });
    const etag = r1.headers.etag as string;
    const r2 = await app.inject({ method: 'GET', url: '/api/v1/public/app-bundle/customer_app?userId=u1', headers: { 'if-none-match': etag } });
    expect(r2.statusCode).toBe(304);
  });

  it('3. Flag stable bucketing: deterministic for userId, 0% always false, 100% always true', async () => {
    const r1 = await app.inject({ method: 'GET', url: '/api/v1/public/app-bundle/customer_app?userId=stable_user_42' });
    const r2 = await app.inject({ method: 'GET', url: '/api/v1/public/app-bundle/customer_app?userId=stable_user_42' });
    expect(r1.json().data.flags.new_checkout).toBe(r2.json().data.flags.new_checkout);
    expect(r1.json().data.flags.zero_pct).toBe(false);
    expect(r1.json().data.flags.full_pct).toBe(true);
  });

  it('4. POST /api/v1/public/validate-checkout blocks disabled payment method and passes enabled', async () => {
    const bad = await app.inject({ method: 'POST', url: '/api/v1/public/validate-checkout', payload: { paymentMethod: 'CARD', amountPaise: 30000 } });
    expect(bad.statusCode).toBe(400);
    expect(bad.json().error).toBe('PAYMENT_METHOD_DISABLED');
    const ok = await app.inject({ method: 'POST', url: '/api/v1/public/validate-checkout', payload: { paymentMethod: 'UPI', amountPaise: 30000 } });
    expect(ok.statusCode).toBe(200);
  });

  it('5. COD min/max enforced in validate-checkout', async () => {
    const low = await app.inject({ method: 'POST', url: '/api/v1/public/validate-checkout', payload: { paymentMethod: 'COD', amountPaise: 5000 } });
    expect(low.statusCode).toBe(400);
    expect(low.json().error).toBe('COD_BELOW_MIN');
    const high = await app.inject({ method: 'POST', url: '/api/v1/public/validate-checkout', payload: { paymentMethod: 'COD', amountPaise: 900000 } });
    expect(high.statusCode).toBe(400);
    expect(high.json().error).toBe('COD_ABOVE_MAX');
  });

  it('6. Daily booking limit enforced in validate-checkout', async () => {
    const res = await app.inject({ method: 'POST', url: '/api/v1/public/validate-checkout', payload: { paymentMethod: 'UPI', amountPaise: 30000, bookingsTodayCount: 3 } });
    expect(res.statusCode).toBe(400);
    expect(res.json().error).toBe('DAILY_BOOKING_LIMIT_EXCEEDED');
  });

  it('7. POST /api/v1/public/evaluate-job-offer enforces maxConcurrentJobs and minAcceptanceRatePct', async () => {
    const maxRes = await app.inject({ method: 'POST', url: '/api/v1/public/evaluate-job-offer', payload: { activeJobsCount: 2, acceptanceRatePct: 90 } });
    expect(maxRes.statusCode).toBe(409);
    const lowRes = await app.inject({ method: 'POST', url: '/api/v1/public/evaluate-job-offer', payload: { activeJobsCount: 0, acceptanceRatePct: 40 } });
    expect(lowRes.statusCode).toBe(403);
  });

  it('8. Draft -> Publish -> Rollback lifecycle with RBAC (SUPER_ADMIN rollback, ADMIN 403)', async () => {
    const draft = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/sections/CUSTOMER_APP/checkout_rules/draft',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { configJson: { enabledMethods: ['UPI'] }, reason: 'Disable COD temporarily' },
    });
    expect(draft.statusCode).toBe(201);
    const draftId = draft.json().data.id;
    expect(draft.json().data.version).toBe(2);

    const pub = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/app-control/sections/${draftId}/publish`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Go live' },
    });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.status).toBe('PUBLISHED');

    const rbForbidden = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/sections/acv_1/rollback',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Rollback' },
    });
    expect(rbForbidden.statusCode).toBe(403);

    const rbOk = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/sections/acv_1/rollback',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { reason: 'Revert to v1' },
    });
    expect(rbOk.statusCode).toBe(201);
    expect(rbOk.json().data.version).toBe(3);
  });

  it('9. Leakage scan detects Indian phone number and creates PHONE_IN_CHAT flag', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/leakage/scan',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { text: 'Call me directly at 9876543210 for cash deal', bookingId: 'bkg_99' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.flaggedCount).toBe(1);
    expect(res.json().data.flags[0].flagType).toBe('PHONE_IN_CHAT');
  });

  it('10. Conduct ladder: 1pt -> WARNING, 3pts -> SUSPENSION + updates workerProfile', async () => {
    const s1 = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/conduct/strike',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { workerId: 'wrk_1', violationCode: 'LATE', reason: 'Late arrival', strikePoints: 1 },
    });
    expect(s1.statusCode).toBe(201);
    expect(s1.json().data.actionTaken).toBe('WARNING');

    const s2 = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/conduct/strike',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { workerId: 'wrk_1', violationCode: 'NO_SHOW', reason: 'No show', strikePoints: 2 },
    });
    expect(s2.statusCode).toBe(201);
    expect(s2.json().data.actionTaken).toBe('SUSPENSION');
    expect(workerProfiles[0].accountStatus).toBe('SUSPENDED');
  });

  it('11. Damage claim approve creates financialLedger entry and AuditLog with actor name', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/damage-claims/dc_1/approve',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerLiabilityPaise: 25000, reason: 'Broken pipe verified' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('APPROVED');
    expect(res.json().data.ledgerEntryId).toBeTruthy();
    expect(auditLogs.some((a) => a.action === 'APPROVE_DAMAGE_CLAIM' && a.actorName === 'Regular Admin')).toBe(true);
  });

  it('12. CMS testimonial requires bookingId and forces isVisible=false when unverified', async () => {
    const bad = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/cms/testimonials',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { customerName: 'Rohan', quote: 'Great!' },
    });
    expect(bad.statusCode).toBe(400);

    const ok = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/cms/testimonials',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { customerName: 'Rohan', bookingId: 'bkg_1', quote: 'Great!', verified: false, isVisible: true },
    });
    expect(ok.statusCode).toBe(201);
    expect(ok.json().data.isVisible).toBe(false);
  });

  it('13. View-as writes AuditLog and returns piiMasked:true', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/app-control/view-as/CUSTOMER/cust_1',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.piiMasked).toBe(true);
    expect(auditLogs.some((a) => a.action === 'VIEW_AS_APP_USER')).toBe(true);
  });

  it('14. Missing translation report identifies keys in en missing from hi', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/app-control/localization/missing',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.missingInHi).toContain('home.only_en');
  });

  it('15. RBAC: OPS cannot publish app config (403); unauthenticated gets 401', async () => {
    const unauth = await app.inject({ method: 'GET', url: '/api/v1/admin/app-control/flags' });
    expect(unauth.statusCode).toBe(401);

    const opsForbidden = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/sections/acv_1/publish',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { reason: 'Try' },
    });
    expect(opsForbidden.statusCode).toBe(403);
  });

  it('16. Force-logout device marks isActive=false and writes AuditLog', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/app-control/devices/dev_1/force-logout',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Suspected multi-account' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.isActive).toBe(false);
    expect(auditLogs.some((a) => a.action === 'FORCE_LOGOUT_DEVICE')).toBe(true);
  });

  it('17. Resolve leakage flag marks RESOLVED with action and AuditLog', async () => {
    const flagId = leakageFlags[0].id;
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/app-control/leakage/${flagId}/resolve`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { resolutionAction: 'WARNED', reason: 'Warned worker' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('RESOLVED');
    expect(auditLogs.some((a) => a.action === 'RESOLVE_LEAKAGE_FLAG')).toBe(true);
  });

  it('18. PATCH testimonial verifies and exposes it', async () => {
    const tstId = cmsTestimonials[0].id;
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/app-control/cms/testimonials/${tstId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { verified: true, isVisible: true },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verified).toBe(true);
    expect(res.json().data.isVisible).toBe(true);
  });
});
