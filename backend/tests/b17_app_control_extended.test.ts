import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import {
  enforceBookingRules,
  enforcePaymentRules,
  getActiveJobOfferPolicy,
} from '../src/controllers/b17-app-control-extended.controller.js';

const dbUrl = process.env.DATABASE_URL || '';
if (dbUrl.includes('fixkaro') && !dbUrl.includes('test') && !dbUrl.includes('localhost') && !dbUrl.includes('127.0.0.1')) {
  throw new Error('B17 TEST REFUSED: DATABASE_URL points to production fixkaro DB');
}

describe('B17 App Control Extended (Items 1-11)', () => {
  let app: FastifyInstance;
  let superToken: string;
  let adminToken: string;
  let supportToken: string;

  const auditLogs: any[] = [];
  const paymentRules: any[] = [];
  const bookingRules: any[] = [];
  const flagRollouts: any[] = [];
  let trustRule: any = {
    id: 'default', show_photo: true, show_rating: true, show_job_count: true,
    show_badges: true, show_kyc_verified: true, min_rating_to_display: 3.0, min_jobs_to_show_count: 5,
  };
  let jobOfferConfig: any = {
    id: 'default', offer_expiry_seconds: 90, offer_mode: 'SEQUENTIAL', max_concurrent_jobs: 2,
    rejection_penalty_points: 1, reason_catalog: ['Too far', 'Already busy'],
  };
  let payoutConfig: any = { id: 'default', schedule: 'WEEKLY', min_payout: 100, bank_change_cooling_days: 7 };
  const withdrawals: any[] = [
    { id: 'wd_1', worker_id: 'w_1', amount: 1500, status: 'PENDING', idempotency_key: 'ik_wd_1' },
  ];
  const bankChanges: any[] = [
    { id: 'bc_1', worker_id: 'w_1', status: 'PENDING', new_bank_details: { ifsc: 'SBIN0001' } },
  ];
  let safetyConfig: any = {
    id: 'default', geofence_checkin_radius_meters: 300, selfie_checkin_required: false,
    mock_location_block: true, sos_numbers: ['112'], sos_message: 'SOS',
  };
  const mockFlags: any[] = [{ id: 'mf_1', worker_id: 'w_1', booking_id: 'b_1', resolved: false }];
  const announcements: any[] = [];
  const videos: any[] = [];
  const sops: any[] = [];
  const faqs: any[] = [];
  const integrations: any[] = [
    { id: 'int_sms', integration_key: 'SMS', display_name: 'SMS Provider', status: 'HEALTHY', masked_key: 'sk_****12' },
  ];
  const schedulerJobs: any[] = [
    { id: 'sj_1', name: 'payout_sweep', cron_expression: '0 * * * *', last_status: 'OK', failure_count: 1, dead_letter_count: 1 },
  ];
  const configLifecycles: any[] = [];
  const configHistories: any[] = [];
  let discoveryControl: any = { id: 'default', popular_searches: ['AC Service', 'Plumber'], trending_searches: [] };
  let cmsRobots: any = { id: 'default', robots_txt: 'User-agent: *\nAllow: /', sitemap_xml: '<urlset/>' };
  const coverageItems: any[] = [
    { id: 'cov_1', app_id: 'CUSTOMER_APP', screen: 'CartModal', field_name: 'min_order', field_type: 'NUMBER', status: 'HARDCODED', admin_module: 'booking_rules' },
  ];

  const mockPrisma: any = {
    auditLog: {
      create: async ({ data }: any) => {
        const row = { id: `al_${auditLogs.length + 1}`, ...data, createdAt: new Date() };
        auditLogs.push(row);
        return row;
      },
    },
    $queryRawUnsafe: async (sql: string, ...args: any[]) => {
      const s = sql.toLowerCase();
      if (s.includes('from payment_rule')) {
        if (args[0] && s.includes('where app_id=$1')) return paymentRules.filter((r) => r.app_id === args[0]);
        return paymentRules;
      }
      if (s.includes('from booking_rule')) {
        if (args[0] && s.includes('where app_id=$1')) return bookingRules.filter((r) => r.app_id === args[0]);
        return bookingRules;
      }
      if (s.includes('from feature_flag_rollout')) {
        if (s.includes('where flag_key=$1')) return flagRollouts.filter((f) => f.flag_key === args[0] && f.app_id === args[1]);
        if (s.includes('where app_id=$1')) return flagRollouts.filter((f) => f.app_id === args[0] && f.is_enabled);
        return flagRollouts;
      }
      if (s.includes('from trust_display_rule')) return [trustRule];
      if (s.includes('from job_offer_config')) return [jobOfferConfig];
      if (s.includes('from payout_schedule_config')) return [payoutConfig];
      if (s.includes('select count(*) from withdrawal_request')) return [{ count: withdrawals.length }];
      if (s.includes('from withdrawal_request')) {
        if (s.includes('where id=$1')) return withdrawals.filter((w) => w.id === args[0]);
        return withdrawals;
      }
      if (s.includes('from bank_change_request')) {
        if (s.includes('where id=$1')) return bankChanges.filter((b) => b.id === args[0]);
        return bankChanges;
      }
      if (s.includes('from worker_safety_config')) return [safetyConfig];
      if (s.includes('from worker_mock_location_flag')) return mockFlags.filter((m) => !m.resolved);
      if (s.includes('insert into worker_announcement')) {
        const row = { id: `wa_${announcements.length + 1}`, title: args[0], body: args[1], is_active: true };
        announcements.push(row);
        return [row];
      }
      if (s.includes('from worker_announcement')) return announcements;
      if (s.includes('insert into worker_training_video')) {
        const row = { id: `wv_${videos.length + 1}`, title: args[0], url: args[1], is_active: true };
        videos.push(row);
        return [row];
      }
      if (s.includes('from worker_training_video')) return videos;
      if (s.includes('insert into worker_sop')) {
        const row = { id: `ws_${sops.length + 1}`, title: args[0], content: args[1], is_active: true };
        sops.push(row);
        return [row];
      }
      if (s.includes('from worker_sop')) return sops;
      if (s.includes('insert into worker_faq')) {
        const row = { id: `wf_${faqs.length + 1}`, question: args[0], answer: args[1], is_active: true };
        faqs.push(row);
        return [row];
      }
      if (s.includes('from worker_faq')) return faqs;
      if (s.includes('from integration_health')) return integrations;
      if (s.includes('insert into scheduler_job')) {
        const row = { id: `sj_${schedulerJobs.length + 1}`, name: args[0], cron_expression: args[1], last_status: 'NEVER_RUN', failure_count: 0 };
        schedulerJobs.push(row);
        return [row];
      }
      if (s.includes('from scheduler_job')) return schedulerJobs;
      if (s.includes('from config_lifecycle_history')) return configHistories.filter((h) => h.config_key === args[0]);
      if (s.includes('from config_lifecycle')) {
        if (s.includes('where config_key=$1')) return configLifecycles.filter((c) => c.config_key === args[0]);
        return configLifecycles;
      }
      if (s.includes('from discovery_control')) return [discoveryControl];
      if (s.includes('from cms_robots_config')) return [cmsRobots];
      if (s.includes('group by app_id, status')) return [{ app_id: 'CUSTOMER_APP', status: 'ADMIN-CONTROLLED', count: 1 }];
      if (s.includes('from app_coverage_item')) {
        if (s.includes('where id=$1')) return coverageItems.filter((c) => c.id === args[0]);
        return coverageItems;
      }
      return [];
    },
    $executeRawUnsafe: async (sql: string, ...args: any[]) => {
      const s = sql.toLowerCase();
      if (s.includes('insert into payment_rule')) {
        const idx = paymentRules.findIndex((r) => r.app_id === args[0] && (r.area_id ?? null) === (args[1] ?? null));
        const row = {
          app_id: args[0], area_id: args[1], enabled_methods: args[2],
          cod_min_amount: args[3], cod_max_amount: args[4], advance_pct: args[5],
          tip_options: args[6], fee_label: args[7], payment_retry_max: args[8],
          pay_after_service_enabled: args[9], is_active: true,
        };
        if (idx >= 0) paymentRules[idx] = row; else paymentRules.push(row);
        return 1;
      }
      if (s.includes('insert into booking_rule')) {
        const idx = bookingRules.findIndex((r) => r.app_id === args[0]);
        const row = {
          app_id: args[0], lead_time_minutes: args[1], same_day_cutoff_time: args[2],
          max_advance_days: args[3], max_bookings_per_customer_per_day: args[4],
          min_order_value: args[5], slot_length_minutes: args[6], slot_visibility_hours: args[7],
          serviceability_message: args[8], reschedule_max: args[9], is_active: true,
        };
        if (idx >= 0) bookingRules[idx] = row; else bookingRules.push(row);
        return 1;
      }
      if (s.includes('insert into feature_flag_rollout')) {
        const idx = flagRollouts.findIndex((f) => f.flag_key === args[0] && f.app_id === args[1]);
        const row = {
          flag_key: args[0], app_id: args[1], rollout_pct: args[2],
          min_app_version: args[3], max_app_version: args[4], target_areas: args[5],
          target_cohorts: args[6], kill_switch_versions: args[7],
          scheduled_on_at: args[8], scheduled_off_at: args[9], is_enabled: args[10], reason: args[11],
        };
        if (idx >= 0) flagRollouts[idx] = row; else flagRollouts.push(row);
        return 1;
      }
      if (s.includes('insert into trust_display_rule')) {
        trustRule = {
          id: 'default', show_photo: args[0], show_rating: args[1], show_job_count: args[2],
          show_badges: args[3], show_kyc_verified: args[4], min_rating_to_display: args[5],
          min_jobs_to_show_count: args[6],
        };
        return 1;
      }
      if (s.includes('insert into job_offer_config')) {
        jobOfferConfig = {
          id: 'default', offer_expiry_seconds: args[0], offer_mode: args[1],
          max_concurrent_jobs: args[2], rejection_penalty_points: args[3],
          reason_catalog: args[5],
        };
        return 1;
      }
      if (s.includes('insert into payout_schedule_config')) {
        payoutConfig = { id: 'default', schedule: args[0], min_payout: args[1], bank_change_cooling_days: args[2] };
        return 1;
      }
      if (s.includes('update withdrawal_request')) {
        const w = withdrawals.find((x) => x.id === args[3]);
        if (w) { w.status = args[0]; w.reviewed_by = args[1]; w.review_note = args[2]; }
        return 1;
      }
      if (s.includes('update bank_change_request')) {
        const b = bankChanges.find((x) => x.id === args[4]);
        if (b) { b.status = args[0]; b.cooling_expires_at = args[3]; }
        return 1;
      }
      if (s.includes('insert into worker_safety_config')) {
        safetyConfig = {
          id: 'default', geofence_checkin_radius_meters: args[0], selfie_checkin_required: args[1],
          mock_location_block: args[2], sos_numbers: args[3], sos_message: args[4],
        };
        return 1;
      }
      if (s.includes('update worker_mock_location_flag')) {
        const m = mockFlags.find((x) => x.id === args[1]);
        if (m) m.resolved = true;
        return 1;
      }
      if (s.includes('update integration_health')) {
        const it = integrations.find((x) => x.integration_key === args[args.length - 1]);
        if (it) {
          if (s.includes('test_send_last_at')) { it.test_send_result = args[0]; it.status = 'HEALTHY'; }
          else { if (args[0]) it.masked_key = args[0]; if (args[1]) it.status = args[1]; }
        }
        return 1;
      }
      if (s.includes('update scheduler_job')) {
        const j = schedulerJobs.find((x) => x.id === args[0]);
        if (j) {
          if (s.includes('failure_count=0')) { j.failure_count = 0; j.dead_letter_count = 0; }
          j.run_now_requested = true;
        }
        return 1;
      }
      if (s.includes('insert into config_lifecycle_history')) {
        configHistories.push({ config_key: args[0], version: args[1], values_snapshot: JSON.parse(args[2]), published_by: args[3], publish_reason: args[4] });
        return 1;
      }
      if (s.includes('insert into config_lifecycle')) {
        const idx = configLifecycles.findIndex((c) => c.config_key === args[0]);
        const row = {
          config_key: args[0], draft_values: JSON.parse(args[1]), status: 'DRAFT',
          scheduled_publish_at: args[2], approve_required: args[3], version: 1, published_values: {},
        };
        if (idx >= 0) configLifecycles[idx] = { ...configLifecycles[idx], ...row }; else configLifecycles.push(row);
        return 1;
      }
      if (s.includes('update config_lifecycle set approved_by')) {
        const c = configLifecycles.find((x) => x.config_key === args[1]);
        if (c) c.approved_by = args[0];
        return 1;
      }
      if (s.includes('update config_lifecycle set published_values=draft_values')) {
        const c = configLifecycles.find((x) => x.config_key === args[4]);
        if (c) { c.published_values = c.draft_values; c.status = 'PUBLISHED'; c.version = args[0]; c.rollback_token = args[1]; }
        return 1;
      }
      if (s.includes('update config_lifecycle set published_values=$1')) {
        const c = configLifecycles.find((x) => x.config_key === args[2]);
        if (c) { c.published_values = JSON.parse(args[0]); c.version = args[1]; }
        return 1;
      }
      if (s.includes('insert into discovery_control')) {
        discoveryControl = {
          id: 'default', popular_searches: args[0], trending_searches: args[1],
          synonyms: JSON.parse(args[2]), featured_service_ids: args[3], area_visibility: JSON.parse(args[6]),
        };
        return 1;
      }
      if (s.includes('insert into cms_robots_config')) {
        cmsRobots = { id: 'default', robots_txt: args[0], sitemap_xml: args[1] };
        return 1;
      }
      if (s.includes('update app_coverage_item')) {
        const c = coverageItems.find((x) => x.id === args[3]);
        if (c) { c.status = 'ADMIN-CONTROLLED'; c.config_key = args[0]; }
        return 1;
      }
      return 1;
    },
    $queryRaw: async (strings: TemplateStringsArray, ...values: any[]) => {
      const sql = strings.reduce((acc, s, i) => acc + s + (i < values.length ? `$${i + 1}` : ''), '');
      return mockPrisma.$queryRawUnsafe(sql, ...values);
    },
    $executeRaw: async (strings: TemplateStringsArray, ...values: any[]) => {
      const sql = strings.reduce((acc, s, i) => acc + s + (i < values.length ? `$${i + 1}` : ''), '');
      return mockPrisma.$executeRawUnsafe(sql, ...values);
    },
  };

  beforeAll(async () => {
    app = await buildApp(mockPrisma);
    const secret = getEnv().JWT_SECRET;
    superToken = signJwt({ userId: 'sa_1', role: 'SUPER_ADMIN', name: 'Super Admin', isSuperAdmin: true }, secret, 3600);
    adminToken = signJwt({ userId: 'ad_1', role: 'ADMIN', name: 'Main Admin', isSuperAdmin: false }, secret, 3600);
    supportToken = signJwt({ userId: 'sp_1', role: 'SUPPORT', name: 'Support Agent', isSuperAdmin: false }, secret, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Payment rules: admin write -> public endpoint -> server enforcement + RBAC 403', async () => {
    const deny = await app.inject({
      method: 'PUT', url: '/api/v1/admin/payment-rules',
      headers: { authorization: `Bearer ${supportToken}` },
      payload: { appId: 'CUSTOMER_APP', enabledMethods: ['UPI'], reason: 'No COD' },
    });
    expect(deny.statusCode).toBe(403);

    const noReason = await app.inject({
      method: 'PUT', url: '/api/v1/admin/payment-rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { appId: 'CUSTOMER_APP', enabledMethods: ['UPI'] },
    });
    expect(noReason.statusCode).toBe(400);

    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/payment-rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { appId: 'CUSTOMER_APP', enabledMethods: ['UPI'], codMinAmount: 100, codMaxAmount: 2000, feeLabel: 'Service Fee', reason: 'Disable COD temporarily' },
    });
    expect(ok.statusCode).toBe(200);

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/payment-rules/CUSTOMER_APP' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data[0].enabled_methods).toEqual(['UPI']);

    const check = await enforcePaymentRules(mockPrisma, { appId: 'CUSTOMER_APP', paymentMethod: 'COD', amountRupees: 500 });
    expect(check.allowed).toBe(false);
    expect(check.code).toBe('PAYMENT_METHOD_DISABLED');
  });

  it('2. Booking rules: admin write -> public endpoint -> server enforcement', async () => {
    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/booking-rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { appId: 'CUSTOMER_APP', leadTimeMinutes: 120, minOrderValue: 299, maxAdvanceDays: 14, reason: 'Peak capacity' },
    });
    expect(ok.statusCode).toBe(200);

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/booking-rules/CUSTOMER_APP' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.min_order_value).toBe(299);

    const minFail = await enforceBookingRules(mockPrisma, { appId: 'CUSTOMER_APP', subtotalRupees: 150 });
    expect(minFail.allowed).toBe(false);
    expect(minFail.code).toBe('MIN_ORDER_NOT_MET');
  });

  it('3. Feature flag rollouts: admin write -> public evaluation with kill switch & %', async () => {
    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/feature-flag-rollouts/instant_checkout',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { appId: 'CUSTOMER_APP', rolloutPct: 100, killSwitchVersions: ['1.0.0'], isEnabled: true, reason: 'Rollout' },
    });
    expect(ok.statusCode).toBe(200);

    const killed = await app.inject({ method: 'GET', url: '/api/v1/public/feature-flags/evaluate?appId=CUSTOMER_APP&appVersion=1.0.0' });
    expect(killed.statusCode).toBe(200);
    expect(killed.json().data.instant_checkout).toBe(false);

    const live = await app.inject({ method: 'GET', url: '/api/v1/public/feature-flags/evaluate?appId=CUSTOMER_APP&appVersion=2.0.0' });
    expect(live.json().data.instant_checkout).toBe(true);
  });

  it('4. Trust display rules: admin write -> public endpoint', async () => {
    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/trust-display-rules',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { showPhoto: true, showRating: true, minRatingToDisplay: 4.2, reason: 'Quality threshold' },
    });
    expect(ok.statusCode).toBe(200);

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/trust-display-rules' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.min_rating_to_display).toBe(4.2);
  });

  it('5. Job offer engine: admin write -> public endpoint -> offer expiry policy', async () => {
    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/job-offer-config',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { offerExpirySeconds: 45, offerMode: 'BROADCAST', maxConcurrentJobs: 3, rejectionPenaltyPoints: 2, reason: 'Faster dispatch' },
    });
    expect(ok.statusCode).toBe(200);

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/job-offer-config' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.offer_expiry_seconds).toBe(45);

    const policy = await getActiveJobOfferPolicy(mockPrisma);
    expect(policy.offerExpirySeconds).toBe(45);
    expect(policy.offerMode).toBe('BROADCAST');
  });

  it('6. Earnings/withdrawals: idempotency on approve + conflict on reject + bank cooling + RBAC', async () => {
    const deny = await app.inject({
      method: 'POST', url: '/api/v1/admin/withdrawals/wd_1/review',
      headers: { authorization: `Bearer ${supportToken}` },
      payload: { action: 'APPROVE', reason: 'test' },
    });
    expect(deny.statusCode).toBe(403);

    const first = await app.inject({
      method: 'POST', url: '/api/v1/admin/withdrawals/wd_1/review',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'APPROVE', reason: 'Verified payout', idempotencyKey: 'ik_wd_1' },
    });
    expect(first.statusCode).toBe(200);
    expect(first.json().idempotent).toBe(false);

    const second = await app.inject({
      method: 'POST', url: '/api/v1/admin/withdrawals/wd_1/review',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'APPROVE', reason: 'Verified payout', idempotencyKey: 'ik_wd_1' },
    });
    expect(second.statusCode).toBe(200);
    expect(second.json().idempotent).toBe(true);

    const conflict = await app.inject({
      method: 'POST', url: '/api/v1/admin/withdrawals/wd_1/review',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'REJECT', reason: 'Oops' },
    });
    expect(conflict.statusCode).toBe(409);

    const bankOk = await app.inject({
      method: 'POST', url: '/api/v1/admin/bank-change-requests/bc_1/review',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'APPROVE', reason: 'Bank verified' },
    });
    expect(bankOk.statusCode).toBe(200);
    expect(bankOk.json().data.coolingExpiresAt).toBeTruthy();
  });

  it('7. Worker safety & mock location flags: admin write -> public endpoint -> resolve flag', async () => {
    const ok = await app.inject({
      method: 'PUT', url: '/api/v1/admin/worker-safety-config',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { geofenceCheckinRadiusMeters: 200, selfieCheckinRequired: true, mockLocationBlock: true, sosNumbers: ['112', '100'], reason: 'Tighten geofence' },
    });
    expect(ok.statusCode).toBe(200);

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/worker-safety-config' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.geofence_checkin_radius_meters).toBe(200);
    expect(pub.json().data.selfie_checkin_required).toBe(true);

    const res = await app.inject({
      method: 'POST', url: '/api/v1/admin/mock-location-flags/mf_1/resolve',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });
    expect(res.statusCode).toBe(200);
  });

  it('8. Worker content: announcements, training videos, SOPs, FAQs -> public endpoint', async () => {
    await app.inject({ method: 'POST', url: '/api/v1/admin/worker-announcements', headers: { authorization: `Bearer ${adminToken}` }, payload: { title: 'Monsoon Bonus', body: 'Extra Rs 100' } });
    await app.inject({ method: 'POST', url: '/api/v1/admin/worker-training-videos', headers: { authorization: `Bearer ${adminToken}` }, payload: { title: 'AC Safety', url: 'https://cdn.example/ac.mp4' } });
    await app.inject({ method: 'POST', url: '/api/v1/admin/worker-sops', headers: { authorization: `Bearer ${adminToken}` }, payload: { title: 'PPE SOP', content: 'Wear gloves' } });
    await app.inject({ method: 'POST', url: '/api/v1/admin/worker-faqs', headers: { authorization: `Bearer ${adminToken}` }, payload: { question: 'When is payout?', answer: 'Every Friday' } });

    const pub = await app.inject({ method: 'GET', url: '/api/v1/public/worker-content' });
    expect(pub.statusCode).toBe(200);
    expect(pub.json().data.announcements.length).toBeGreaterThanOrEqual(1);
    expect(pub.json().data.videos.length).toBeGreaterThanOrEqual(1);
    expect(pub.json().data.sops.length).toBeGreaterThanOrEqual(1);
    expect(pub.json().data.faqs.length).toBeGreaterThanOrEqual(1);
  });

  it('9. Integrations health & Scheduler jobs: test-send, run-now, retry DLQ', async () => {
    const testSend = await app.inject({
      method: 'POST', url: '/api/v1/admin/integration-health/SMS/test-send',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });
    expect(testSend.statusCode).toBe(200);
    expect(testSend.json().data.result).toContain('OK');

    const runNow = await app.inject({
      method: 'POST', url: '/api/v1/admin/scheduler-jobs/sj_1/run-now',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });
    expect(runNow.statusCode).toBe(200);

    const retry = await app.inject({
      method: 'POST', url: '/api/v1/admin/scheduler-jobs/sj_1/retry',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });
    expect(retry.statusCode).toBe(200);
  });

  it('10. Config lifecycle: draft -> approval gate -> publish -> rollback (SUPER_ADMIN only)', async () => {
    await app.inject({
      method: 'PUT', url: '/api/v1/admin/config-lifecycle/checkout_rules/draft',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { draftValues: { codMaxAmount: 8000 }, approveRequired: true },
    });

    const unapprovedPub = await app.inject({
      method: 'POST', url: '/api/v1/admin/config-lifecycle/checkout_rules/publish',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Try early' },
    });
    expect(unapprovedPub.statusCode).toBe(403);

    await app.inject({
      method: 'POST', url: '/api/v1/admin/config-lifecycle/checkout_rules/approve',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {},
    });

    const pub = await app.inject({
      method: 'POST', url: '/api/v1/admin/config-lifecycle/checkout_rules/publish',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Approved release' },
    });
    expect(pub.statusCode).toBe(200);
    const token = pub.json().data.rollbackToken;

    const rbDeny = await app.inject({
      method: 'POST', url: '/api/v1/admin/config-lifecycle/checkout_rules/rollback',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { rollbackToken: token, reason: 'Revert' },
    });
    expect(rbDeny.statusCode).toBe(403);

    const rbOk = await app.inject({
      method: 'POST', url: '/api/v1/admin/config-lifecycle/checkout_rules/rollback',
      headers: { authorization: `Bearer ${superToken}` },
      payload: { rollbackToken: token, reason: 'Revert' },
    });
    expect(rbOk.statusCode).toBe(200);
  });

  it('11. Discovery control, CMS robots/sitemap, and Coverage map convert + AuditLog actorName', async () => {
    await app.inject({
      method: 'PUT', url: '/api/v1/admin/discovery-control',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { popularSearches: ['AC Repair'], trendingSearches: ['Geyser'], reason: 'Winter push' },
    });
    const pubDisc = await app.inject({ method: 'GET', url: '/api/v1/public/discovery-control' });
    expect(pubDisc.statusCode).toBe(200);
    expect(pubDisc.json().data.trending_searches).toEqual(['Geyser']);

    await app.inject({
      method: 'PUT', url: '/api/v1/admin/cms-robots',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { robotsTxt: 'User-agent: *\nDisallow: /admin', sitemapXml: '<urlset><url><loc>https://fixkaro.in/</loc></url></urlset>', reason: 'SEO update' },
    });
    const robots = await app.inject({ method: 'GET', url: '/api/v1/public/robots.txt' });
    expect(robots.statusCode).toBe(200);
    expect(robots.body).toContain('Disallow: /admin');

    const conv = await app.inject({
      method: 'POST', url: '/api/v1/admin/app-coverage/cov_1/convert',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { configKey: 'min_order_value', adminModule: 'booking_rules', reason: 'Converted' },
    });
    expect(conv.statusCode).toBe(200);

    expect(auditLogs.length).toBeGreaterThan(0);
    expect(auditLogs[0].actorName).toBeTruthy();
  });
});
