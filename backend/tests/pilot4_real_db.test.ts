import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterAll, afterEach, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { istDate } from '../src/utils/ist.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Backend pilot 4: the pilot-health endpoint, the daily cash reconciliation and the race tests. */
describe('backend pilot 4', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `7${tag.slice(-5)}`;
  let app: FastifyInstance;
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  const customerIds: string[] = [];
  const profileIds: string[] = [];
  const auditIds: string[] = [];
  const tmpDirs: string[] = [];
  let categoryId = '';
  let serviceId = '';
  let adminToken = '';
  const jwt = (payload: Record<string, unknown>) => signJwt(payload as any, getEnv().JWT_SECRET, 3600);
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST', url: string, token: string | null, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers } });
  const config = (values: object) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fixkaro-pilot4-'));
    tmpDirs.push(dir);
    const file = path.join(dir, 'pilot_config.json');
    fs.writeFileSync(file, JSON.stringify({ gstPercent: 18, ...values }));
    process.env.PILOT_CONFIG_PATH = file;
  };

  const makeUser = async (role: 'WORKER' | 'CUSTOMER' | 'ADMIN') => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role, ...(role === 'ADMIN' ? { isActive: true } : {}) } });
    userIds.push(user.id);
    const sid = crypto.randomUUID();
    if (role !== 'ADMIN') {
      await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid, clientKind: 'app' } });
    }
    return { user, sid, token: role === 'ADMIN' ? jwt({ userId: user.id, role, name: 'Pilot4 Admin', isSuperAdmin: true }) : jwt({ userId: user.id, role, sid, ck: 'app' }) };
  };
  const makeWorker = async (name = `Pilot4 Worker ${tag}`) => {
    const base = await makeUser('WORKER');
    const profile = await prisma.workerProfile.create({ data: { userId: base.user.id, fullName: name, verificationStatus: 'VERIFIED' } });
    profileIds.push(profile.id);
    return { ...base, userId: base.user.id, profileId: profile.id, phone: base.user.phone };
  };
  const makeCustomer = async () => {
    const base = await makeUser('CUSTOMER');
    const profile = await prisma.customerProfile.create({ data: { userId: base.user.id, fullName: 'Pilot4 Customer', referralCode: `P4${tag}${userIds.length}`.slice(0, 20) } });
    customerIds.push(profile.id);
    const address = await prisma.address.create({ data: { customerId: profile.id, houseFlat: '9', streetArea: 'Pilot4 Road', city: 'Gwalior', pincode } });
    return { ...base, customerId: profile.id, addressId: address.id };
  };
  let seq = 0;
  const makeBooking = async (
    customer: { customerId: string; addressId: string },
    data: { status: any; workerId?: string | null; completedAt?: Date; cancelledAt?: Date; createdAt?: Date; totalPaise?: bigint }
  ) => {
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `P4-${tag}-${seq++}`, customerId: customer.customerId, addressId: customer.addressId,
        scheduledStartTime: new Date(Date.now() + 3600_000), scheduledEndTime: new Date(Date.now() + 7200_000),
        subtotalPaise: data.totalPaise ?? 50000n, totalPaise: data.totalPaise ?? 50000n,
        status: data.status, workerId: data.workerId ?? null, completedAt: data.completedAt, cancelledAt: data.cancelledAt,
        ...(data.createdAt ? { createdAt: data.createdAt } : {}),
      },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const audit = async (data: { action: string; entityId?: string; createdAt?: Date; newState?: object }) => {
    const row = await prisma.auditLog.create({ data: { action: data.action, entityType: 'Booking', entityId: data.entityId ?? null, newState: data.newState as any, ...(data.createdAt ? { createdAt: data.createdAt } : {}) } });
    auditIds.push(row.id);
    return row.id;
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
    adminToken = (await makeUser('ADMIN')).token;
    categoryId = (await prisma.serviceCategory.create({ data: { name: `P4 ${tag}`, slug: `p4-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `P4 service ${tag}`, basePricePaise: 49900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'P4 area', isExpressSupported: true } });
  }, 60000);

  afterEach(() => { delete process.env.PILOT_CONFIG_PATH; });

  afterAll(async () => {
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingTimeline'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: bookingIds } } }).catch(() => {});
    }
    const holdUsers = userIds;
    await prisma.webBookingHold.deleteMany({ where: { userId: { in: holdUsers } } }).catch(() => {});
    await prisma.cashSettlement.deleteMany({ where: { workerId: { in: profileIds } } });
    await prisma.customerSupportTicket.deleteMany({ where: { customerId: { in: userIds } } });
    await prisma.supportDispute.deleteMany({ where: { OR: [{ bookingId: { in: bookingIds } }, { customerId: { in: customerIds } }] } }).catch(() => {});
    await prisma.dataExportLog.deleteMany({ where: { actorId: { in: userIds } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ id: { in: auditIds } }, { entityId: { in: [...bookingIds, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: bookingIds } } });
    await prisma.idempotencyRecord.deleteMany({ where: { userId: { in: userIds } } });
    const addresses = (await prisma.address.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((a) => a.id);
    const phones = (await prisma.user.findMany({ where: { id: { in: userIds } }, select: { phone: true } })).map((u) => u.phone);
    await prisma.otpVerification.deleteMany({ where: { phone: { in: phones } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.address.deleteMany({ where: { id: { in: addresses } } });
    await prisma.workerProfile.deleteMany({ where: { id: { in: profileIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: customerIds } } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    for (const dir of tmpDirs) fs.rmSync(dir, { recursive: true, force: true });
    await app.close();
    await prisma.$disconnect();
  });

  describe('1. pilot health', () => {
    const health = async () => (await call('GET', '/api/v1/admin/diagnostics/pilot-health', adminToken)).json().data;
    const trigger = (data: any, key: string) => data.triggers.find((t: any) => t.key === key);

    it('needs an admin: no sign-in is 401, a customer or worker is refused', async () => {
      expect((await call('GET', '/api/v1/admin/diagnostics/pilot-health', null)).statusCode).toBe(401);
      const customer = await makeCustomer();
      const worker = await makeWorker();
      expect([401, 403]).toContain((await call('GET', '/api/v1/admin/diagnostics/pilot-health', customer.token)).statusCode);
      expect([401, 403]).toContain((await call('GET', '/api/v1/admin/diagnostics/pilot-health', worker.token)).statusCode);
    });

    it('answers with every runbook trigger: value, threshold, breached; counts only, no personal data', async () => {
      const worker = await makeWorker('Pilot4 Named Worker');
      const customer = await makeCustomer();
      await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
      const res = await call('GET', '/api/v1/admin/diagnostics/pilot-health', adminToken);
      expect(res.statusCode, res.body).toBe(200);
      const data = res.json().data;
      expect(data.triggers.map((t: any) => t.key)).toEqual([
        'p0_manual', 'cash_mismatch_today', 'cash_mismatch_amount_today', 'cancel_fail_first20', 'cancel_fail_last24h', 'worker_complaints_today', 'login_fail_truecaller_15m', 'login_fail_otp_15m',
      ]);
      for (const t of data.triggers) {
        expect(t).toHaveProperty('threshold');
        expect(typeof t.breached).toBe('boolean');
        expect(t.window).toBeTruthy();
      }
      expect(trigger(data, 'p0_manual')).toMatchObject({ value: null, threshold: 'manual', breached: false });
      expect(data.thresholds).toMatchObject({ cashMismatchPerDay: 2, cancelFailPctFirst20: 30, workerComplaintsPerDay: 3, loginFailPct15m: 20 });
      for (const secret of [worker.phone, worker.phone.replace('+91', ''), 'Pilot4 Named Worker', worker.userId, worker.profileId, customer.user.phone]) {
        expect(res.body, secret).not.toContain(secret);
      }
    });

    it('is read-only: asking twice changes nothing in the database', async () => {
      const count = async () => [await prisma.auditLog.count(), await prisma.booking.count(), await prisma.cashCollection.count(), await prisma.idempotencyRecord.count()];
      await health();
      const before = await count();
      await health();
      await health();
      expect(await count()).toEqual(before);
    });

    it('thresholds come from pilot_config.json and decide "breached"', async () => {
      const customer = await makeCustomer();
      const worker = await makeWorker();
      // Complaints today: one more than the baseline trips a threshold set at the baseline
      config({ pilotHealth: { workerComplaintsPerDay: 100000 } });
      const baseline = trigger(await health(), 'worker_complaints_today').value as number;
      const bookingId = await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
      await prisma.customerSupportTicket.create({ data: { customerId: customer.user.id, bookingId, subject: 'late', description: 'p4', category: 'SERVICE_QUALITY', raisedByRole: 'CUSTOMER' } });
      config({ pilotHealth: { workerComplaintsPerDay: baseline } });
      const tripped = trigger(await health(), 'worker_complaints_today');
      expect([tripped.value, tripped.threshold, tripped.breached]).toEqual([baseline + 1, baseline, true]);
      config({ pilotHealth: { workerComplaintsPerDay: baseline + 1 } });
      expect(trigger(await health(), 'worker_complaints_today').breached).toBe(false);
    });

    it('cancelled and failed bookings in the last 24 hours, with a minimum sample so one cancel cannot trip it', async () => {
      const customer = await makeCustomer();
      config({ pilotHealth: { cancelFailPctLast24h: 0, cancelFailMinSample: 100000 } });
      await makeBooking(customer, { status: 'CANCELLED', cancelledAt: new Date() });
      await makeBooking(customer, { status: 'PAYMENT_FAILED' });
      const small = trigger(await health(), 'cancel_fail_last24h');
      expect(small.value).toBeGreaterThan(0);
      expect(small.breached).toBe(false);
      config({ pilotHealth: { cancelFailPctLast24h: 0, cancelFailMinSample: 1 } });
      expect(trigger(await health(), 'cancel_fail_last24h').breached).toBe(true);
      config({ pilotHealth: { cancelFailPctLast24h: 100, cancelFailMinSample: 1 } });
      expect(trigger(await health(), 'cancel_fail_last24h').breached).toBe(false);
      const data = await health();
      expect(data.info.bookings.last24h.cancelled).toBeGreaterThanOrEqual(1);
      expect(data.info.bookings.last24h.failed).toBeGreaterThanOrEqual(1);
    });

    it('login failures in the last 15 minutes, Truecaller and OTP separately', async () => {
      config({ pilotHealth: { loginFailPct15m: 0, loginMinAttempts15m: 100000 } });
      for (let i = 0; i < 3; i++) await audit({ action: 'TRUECALLER_LOGIN_FAILED' });
      await audit({ action: 'TRUECALLER_LOGIN_SUCCEEDED' });
      const phone = uniquePhone();
      await prisma.otpVerification.create({ data: { phone, otpHash: 'x', attempts: 2, isUsed: false, expiresAt: new Date(Date.now() + 60000) } });
      await prisma.otpVerification.create({ data: { phone, otpHash: 'y', attempts: 0, isUsed: true, expiresAt: new Date(Date.now() + 60000) } });
      const quiet = await health();
      expect(trigger(quiet, 'login_fail_truecaller_15m').breached).toBe(false);
      expect(quiet.info.login.truecaller15m.failed).toBeGreaterThanOrEqual(3);
      expect(quiet.info.login.otp15m.failed).toBeGreaterThanOrEqual(1);
      expect(quiet.info.login.otp15m.succeeded).toBeGreaterThanOrEqual(1);
      config({ pilotHealth: { loginFailPct15m: 0, loginMinAttempts15m: 1 } });
      const loud = await health();
      expect(trigger(loud, 'login_fail_truecaller_15m').breached).toBe(true);
      expect(trigger(loud, 'login_fail_otp_15m').breached).toBe(true);
      config({ pilotHealth: { loginFailPct15m: 100, loginMinAttempts15m: 1 } });
      expect(trigger(await health(), 'login_fail_truecaller_15m').breached).toBe(false);
      await prisma.otpVerification.deleteMany({ where: { phone } });
    });

    it('shows cap hits, open support tickets, pending web-booking holds and the readiness history', async () => {
      const customer = await makeCustomer();
      const before = await health();
      await audit({ action: 'OTP_DAILY_CAP_HIT', newState: { cap: 'phone', limit: 10, windowHours: 24 } });
      await prisma.customerSupportTicket.create({ data: { customerId: customer.user.id, subject: 'open', description: 'p4', category: 'GENERAL', raisedByRole: 'CUSTOMER' } });
      await prisma.webBookingHold.create({ data: { userId: customer.user.id, payload: {}, summary: {}, status: 'PENDING_APP_CONFIRM', expiresAt: new Date(Date.now() + 600_000) } });
      for (let i = 0; i < 3; i++) await app.inject({ method: 'GET', url: '/ready' });
      const after = await health();
      expect(after.info.otpDailyCapHits.today).toBe(before.info.otpDailyCapHits.today + 1);
      expect(after.info.otpDailyCapHits.byCapToday.phone).toBe((before.info.otpDailyCapHits.byCapToday.phone ?? 0) + 1);
      expect(after.info.support.openTickets).toBe(before.info.support.openTickets + 1);
      expect(after.info.webBookingHoldsPending).toBe(before.info.webBookingHoldsPending + 1);
      expect(after.info.ready.checks).toBeGreaterThanOrEqual(before.info.ready.checks + 3);
      expect(JSON.stringify(after.info.ready)).not.toMatch(/migration/i);
    });
  });

  describe('2. daily cash reconciliation', () => {
    const today = () => istDate(new Date());
    const report = async (query: string) => call('GET', `/api/v1/admin/cash-collection/reconciliation${query}`, adminToken);

    /** One worker with six jobs completed today, one of each kind. */
    const scenario = async () => {
      const worker = await makeWorker('=Pilot4 Reco Worker');
      const customer = await makeCustomer();
      const now = new Date();
      const done = { status: 'COMPLETED', workerId: worker.profileId, completedAt: now } as const;
      const matched = await makeBooking(customer, done);
      await prisma.cashCollection.create({ data: { bookingId: matched, workerId: worker.profileId, amountPaise: 50000, status: 'CONFIRMED' } });
      await audit({ action: 'CUSTOMER_CASH_HANDOVER_REQUESTED', entityId: matched });
      const workerOnly = await makeBooking(customer, done);
      await prisma.cashCollection.create({ data: { bookingId: workerOnly, workerId: worker.profileId, amountPaise: 50000, status: 'CONFIRMED' } });
      const customerOnly = await makeBooking(customer, done);
      await prisma.cashCollection.create({ data: { bookingId: customerOnly, workerId: worker.profileId, amountPaise: 50000, status: 'PENDING_CONFIRMATION' } });
      await audit({ action: 'CUSTOMER_CASH_HANDOVER_REQUESTED', entityId: customerOnly, createdAt: new Date(Date.now() - 3 * 3600_000) });
      const differs = await makeBooking(customer, done);
      await prisma.cashCollection.create({ data: { bookingId: differs, workerId: worker.profileId, amountPaise: 40000, status: 'CONFIRMED' } });
      await audit({ action: 'CUSTOMER_CASH_HANDOVER_REQUESTED', entityId: differs });
      const online = await makeBooking(customer, done);
      await prisma.payment.create({ data: { bookingId: online, amountPaise: 50000n, status: 'CAPTURED', gateway: 'RAZORPAY', gatewayOrderId: `o_${tag}_${seq}`, gatewayPaymentId: `p_${tag}_${seq}` } });
      const unconfirmed = await makeBooking(customer, { ...done, completedAt: new Date(Date.now() - 30 * 3600_000) });
      await prisma.cashCollection.create({ data: { bookingId: unconfirmed, workerId: worker.profileId, amountPaise: 50000, status: 'PENDING_CONFIRMATION' } });
      return { worker, customer };
    };

    it('needs an admin; validates dates, range and format', async () => {
      expect((await call('GET', '/api/v1/admin/cash-collection/reconciliation', null)).statusCode).toBe(401);
      const customer = await makeCustomer();
      expect([401, 403]).toContain((await call('GET', '/api/v1/admin/cash-collection/reconciliation', customer.token)).statusCode);
      for (const query of ['?date=2026-13-45', '?date=tomorrow', '?from=2026-01-10&to=2026-01-01', '?from=2026-01-01&to=2026-03-01', '?format=xml']) {
        const res = await report(query);
        expect([res.statusCode, res.json().error?.code], query).toEqual([400, 'INVALID_INPUT']);
      }
    });

    it('per worker per day: jobs, expected, customer- and worker-confirmed, mismatches, worker-only, unconfirmed over 24 h', async () => {
      const { worker } = await scenario();
      const from = istDate(new Date(Date.now() - 2 * 86400_000));
      const res = await report(`?from=${from}&to=${today()}`);
      expect(res.statusCode, res.body).toBe(200);
      const rows = (res.json().data.rows as any[]).filter((r) => r.workerId === worker.profileId);
      const todayRow = rows.find((r) => r.day === today());
      const oldRow = rows.find((r) => r.day !== today());
      expect(todayRow).toMatchObject({
        jobsCompleted: 5, cashJobs: 4, cashExpectedPaise: 50000 + 50000 + 50000 + 40000,
        customerConfirmed: { count: 3, paise: 50000 * 2 + 40000 },
        workerConfirmed: { count: 3, paise: 50000 + 50000 + 40000 },
        mismatches: { count: 2, amountDiffers: 1, customerSaysPaidWorkerNotConfirmed: 1, paise: 10000 + 50000 },
        workerOnlyConfirmations: 1,
        unconfirmedOver24h: { count: 0, paise: 0 },
      });
      expect(todayRow.workerName).toBe('=Pilot4 Reco Worker');
      expect(oldRow).toMatchObject({ jobsCompleted: 1, cashJobs: 1, cashExpectedPaise: 50000, unconfirmedOver24h: { count: 1, paise: 50000 } });
      expect(res.json().data.totals.mismatches).toBeGreaterThanOrEqual(2);
    });

    it('masks phone numbers in JSON and CSV, escapes spreadsheet formulas, and logs a CSV export', async () => {
      const { worker } = await scenario();
      const json = await report(`?date=${today()}`);
      expect(json.body).not.toContain(worker.phone);
      expect(json.body).not.toContain(worker.phone.replace('+91', ''));
      const csv = await report(`?date=${today()}&format=csv`);
      expect(csv.statusCode).toBe(200);
      expect(csv.headers['content-type']).toContain('text/csv');
      expect(csv.headers['content-disposition']).toContain('cash-reconciliation-');
      const lines = csv.body.trim().split('\r\n');
      expect(lines[0]).toBe('day,worker_id,worker_name,worker_phone_masked,jobs_completed,cash_jobs,cash_expected_paise,cash_expected_rupees,customer_confirmed_count,customer_confirmed_paise,worker_confirmed_count,worker_confirmed_paise,mismatches,mismatch_paise,mismatch_amount_differs,mismatch_customer_paid_worker_not_confirmed,worker_only_confirmations,unconfirmed_over_24h_count,unconfirmed_over_24h_paise,worker_unsettled_over_24h_paise');
      const mine = lines.find((l) => l.includes(worker.profileId))!;
      expect(mine).toContain("'=Pilot4 Reco Worker");
      expect(mine).toContain(',190000,1900.00,');
      expect(csv.body).not.toContain(worker.phone);
      expect(mine).toContain(`${worker.phone.slice(-4)}`);
      expect(await prisma.dataExportLog.count({ where: { module: 'cash_collection', reportType: 'CASH_RECONCILIATION' } })).toBeGreaterThanOrEqual(1);
    });

    it('cash a worker confirmed more than 24 hours ago and nobody settled shows as unsettled', async () => {
      const worker = await makeWorker();
      const customer = await makeCustomer();
      const bookingId = await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
      await prisma.cashCollection.create({ data: { bookingId, workerId: worker.profileId, amountPaise: 50000, status: 'CONFIRMED', collectedAt: new Date(Date.now() - 30 * 3600_000) } });
      const row = (await report(`?date=${today()}`)).json().data.rows.find((r: any) => r.workerId === worker.profileId);
      expect(row.workerUnsettledOver24hPaise).toBe(50000);
      await prisma.cashSettlement.create({ data: { workerId: worker.profileId, amountPaise: 20000, method: 'CASH_DEPOSIT', idempotencyKey: `p4-${crypto.randomUUID()}` } });
      const after = (await report(`?date=${today()}`)).json().data.rows.find((r: any) => r.workerId === worker.profileId);
      expect(after.workerUnsettledOver24hPaise).toBe(30000);
    });

    it('a customer who paid in full online and also in cash is a mismatch, even though nothing is "due" any more', async () => {
      const worker = await makeWorker();
      const customer = await makeCustomer();
      const bookingId = await makeBooking(customer, { status: 'COMPLETED', workerId: worker.profileId, completedAt: new Date() });
      await prisma.payment.create({ data: { bookingId, amountPaise: 50000n, status: 'CAPTURED', gateway: 'RAZORPAY', gatewayOrderId: `dbl_${tag}_${seq}`, gatewayPaymentId: `dblp_${tag}_${seq}` } });
      await prisma.cashCollection.create({ data: { bookingId, workerId: worker.profileId, amountPaise: 50000, status: 'CONFIRMED' } });
      const res = await report(`?date=${today()}`);
      expect(res.json().data.truncated).toBe(false);
      const row = res.json().data.rows.find((r: any) => r.workerId === worker.profileId);
      expect(row.mismatches).toMatchObject({ count: 1, amountDiffers: 1, paise: 50000 });
    });

    it('feeds the pilot-health cash mismatch trigger', async () => {
      config({ pilotHealth: { cashMismatchPerDay: 100000 } });
      const read = async () => (await call('GET', '/api/v1/admin/diagnostics/pilot-health', adminToken)).json().data.triggers.find((t: any) => t.key === 'cash_mismatch_today');
      const base = (await read()).value as number;
      await scenario();
      config({ pilotHealth: { cashMismatchPerDay: base + 1 } });
      const after = await read();
      expect([after.value, after.breached]).toEqual([base + 2, true]);
      // The rupee trigger: this scenario adds 600 rupees of mismatch (100 amount difference, 500 unconfirmed handover)
      const rupees = async () => (await call('GET', '/api/v1/admin/diagnostics/pilot-health', adminToken)).json().data.triggers.find((t: any) => t.key === 'cash_mismatch_amount_today');
      config({ pilotHealth: { cashMismatchRupeesPerDay: 100000 } });
      const rupeesBase = (await rupees()).value as number;
      await scenario();
      config({ pilotHealth: { cashMismatchRupeesPerDay: rupeesBase + 599 } });
      const loud = await rupees();
      expect([loud.value, loud.breached]).toEqual([rupeesBase + 600, true]);
      config({ pilotHealth: { cashMismatchRupeesPerDay: rupeesBase + 600 } });
      expect((await rupees()).breached).toBe(false);
    });
  });
});
