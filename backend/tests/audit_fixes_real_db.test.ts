import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { getTestOtp } from '../src/services/sms.service.js';
import { isFeatureEnabled } from '../src/services/feature-flag.service.js';
import { STEP_UP_FLAG } from '../src/services/step-up.service.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { istDate } from '../src/utils/ist.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** The audit fixes: held web bookings, admin session control, fail-closed NODE_ENV, worker revoke, payout delete, unknown flags. */
describe('audit fixes', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const pincode = `6${tag.slice(-5)}`;
  const saved = { cooldown: process.env.TEST_DISABLE_OTP_COOLDOWN, multiplier: process.env.TEST_RATE_LIMIT_MULTIPLIER };
  let app: FastifyInstance;
  const userIds: string[] = [];
  let serviceId = ''; let categoryId = '';
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const send = (method: 'GET' | 'POST' | 'PATCH' | 'DELETE', url: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), ...headers } });
  const auth = (token: string) => ({ authorization: `Bearer ${token}` });
  const jwt = (payload: Record<string, unknown>) => signJwt(payload as any, getEnv().JWT_SECRET, 3600);
  const setFlag = (key: string, enabled: boolean) =>
    prisma.featureFlag.upsert({ where: { key }, update: { enabled }, create: { key, enabled, label: key, category: 'FEATURE' } });

  /** A customer with an address, and both kinds of session: the phone app's and a browser's. */
  const makeCustomer = async () => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER' } });
    userIds.push(user.id);
    const profile = await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'Audit Customer', referralCode: `AU${tag}${userIds.length}`.slice(0, 20) } });
    const address = await prisma.address.create({ data: { customerId: profile.id, houseFlat: '7', streetArea: 'Audit Road', city: 'Gwalior', pincode } });
    const session = async (clientKind: 'app' | 'web') => {
      const sid = crypto.randomUUID();
      await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid, clientKind, deviceLabel: clientKind === 'web' ? 'Web: Chrome on Windows' : 'Pixel', verifiedAt: new Date() } });
      return jwt({ userId: user.id, role: 'CUSTOMER', sid, ck: clientKind });
    };
    return { userId: user.id, profileId: profile.id, addressId: address.id, appToken: await session('app'), webToken: await session('web') };
  };
  const bookBody = (addressId: string) => {
    const tomorrow = istDate(new Date(), 1);
    return { items: [{ serviceId, quantity: 1 }], addressId, paymentMethod: 'COD', scheduledStartTime: new Date(`${tomorrow}T11:00:00+05:30`).toISOString() };
  };

  beforeAll(async () => {
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '100';
    app = buildApp(prisma);
    await app.ready();
    categoryId = (await prisma.serviceCategory.create({ data: { name: `Audit ${tag}`, slug: `audit-${tag}` } as any })).id;
    serviceId = (await prisma.service.create({ data: { categoryId, title: `Audit service ${tag}`, basePricePaise: 49900n, durationMinutes: 60 } as any })).id;
    await prisma.serviceArea.create({ data: { pincode, cityName: 'Gwalior', areaName: 'Audit area', isExpressSupported: true } });
  }, 60000);

  beforeEach(async () => {
    await prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'web:booking:' } } });
    await prisma.featureFlag.deleteMany({ where: { key: STEP_UP_FLAG } });
  });

  afterAll(async () => {
    if (saved.cooldown === undefined) delete process.env.TEST_DISABLE_OTP_COOLDOWN; else process.env.TEST_DISABLE_OTP_COOLDOWN = saved.cooldown;
    if (saved.multiplier === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER; else process.env.TEST_RATE_LIMIT_MULTIPLIER = saved.multiplier;
    const profiles = (await prisma.customerProfile.findMany({ where: { userId: { in: userIds } }, select: { id: true } })).map((p) => p.id);
    const bookings = (await prisma.booking.findMany({ where: { customerId: { in: profiles } }, select: { id: true } })).map((b) => b.id);
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingInternalNote', 'bookingTimeline'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: bookings } } }).catch(() => {});
    }
    await prisma.webBookingHold.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [...bookings, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: bookings } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: userIds } } });
    await prisma.stepUpProof.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.otpVerification.deleteMany({ where: { phone: { in: (await prisma.user.findMany({ where: { id: { in: userIds } }, select: { phone: true } })).map((u) => u.phone) } } });
    await prisma.address.deleteMany({ where: { customerId: { in: profiles } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: profiles } } });
    await prisma.serviceArea.deleteMany({ where: { pincode } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    await app.close();
    await prisma.$disconnect();
  });

  describe('1. a browser session cannot make a confirmed booking', () => {
    it('relayed QR: the browser asks, nothing is booked or dispatched, the owner sees it in the app and can reject it', async () => {
      const victim = await makeCustomer();
      const res = await send('POST', '/api/v1/bookings', bookBody(victim.addressId), auth(victim.webToken));
      expect([res.statusCode, res.json().data?.status], res.body).toEqual([202, 'PENDING_APP_CONFIRM']);
      expect(await prisma.booking.count({ where: { customerId: victim.profileId } })).toBe(0);
      // Nobody could have been sent: no booking, and nothing for a professional to accept
      const list = await send('GET', '/api/v1/customer/web-bookings', undefined, auth(victim.appToken));
      expect(list.json().data).toHaveLength(1);
      expect(list.json().data[0].services[0].title).toBe(`Audit service ${tag}`);
      // The browser cannot see or confirm its own request
      const holdId = res.json().data.holdId as string;
      for (const [method, url] of [['GET', '/api/v1/customer/web-bookings'], ['POST', `/api/v1/customer/web-bookings/${holdId}/confirm`], ['POST', `/api/v1/customer/web-bookings/${holdId}/reject`]] as const) {
        const denied = await send(method, url, method === 'POST' ? {} : undefined, auth(victim.webToken));
        expect([denied.statusCode, denied.json().error?.code], url).toEqual([403, 'WEB_SESSION_RESTRICTED']);
      }
      const reject = await send('POST', `/api/v1/customer/web-bookings/${holdId}/reject`, {}, auth(victim.appToken));
      expect(reject.statusCode, reject.body).toBe(200);
      expect((await send('GET', '/api/v1/customer/web-bookings', undefined, auth(victim.appToken))).json().data).toHaveLength(0);
      expect(await prisma.booking.count({ where: { customerId: victim.profileId } })).toBe(0);
      // A rejected request cannot be confirmed afterwards
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(victim.appToken))).statusCode).toBe(404);
    });

    it('the owner confirms in the app: the booking is made once, by the normal path, and a repeat makes no second one', async () => {
      const owner = await makeCustomer();
      const held = await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken));
      const holdId = held.json().data.holdId as string;
      const confirm = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      expect([confirm.statusCode, confirm.json().success], confirm.body).toEqual([201, true]);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(1);
      expect((await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).status).toBe('CONFIRMED');
      const again = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      expect(again.statusCode).toBe(404);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(1);
    });

    it('two confirmations at once make exactly one booking', async () => {
      const owner = await makeCustomer();
      const holdId = (await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken))).json().data.holdId as string;
      const results = await Promise.all(Array.from({ length: 6 }, () => send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken))));
      expect(results.filter((r) => r.statusCode < 300)).toHaveLength(1);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(1);
    }, 60000);

    it('confirming re-checks everything now: the price is today\'s price, and a slot or address that is gone refuses it and leaves the request waiting', async () => {
      const owner = await makeCustomer();
      const held = await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken));
      const holdId = held.json().data.holdId as string;
      // The held request carries no price: it is worked out when confirmed
      expect(JSON.stringify((await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).payload)).not.toMatch(/price|total|amount/i);
      // The professional's service is paused: confirming is refused by the normal checks
      await prisma.service.update({ where: { id: serviceId }, data: { isActive: false } });
      const refused = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      await prisma.service.update({ where: { id: serviceId }, data: { isActive: true } });
      expect(refused.statusCode, refused.body).toBeGreaterThanOrEqual(400);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(0);
      expect((await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).status).toBe('PENDING_APP_CONFIRM');
      // A start time that has passed since is refused too
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { payload: { ...(await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).payload as object, scheduledStartTime: new Date(Date.now() - 3600_000).toISOString() } } });
      const past = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      expect(past.statusCode, past.body).toBeGreaterThanOrEqual(400);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(0);
      // The address was deleted in between
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { payload: { ...(await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).payload as object, scheduledStartTime: bookBody(owner.addressId).scheduledStartTime, addressId: crypto.randomUUID() } } });
      const noAddress = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      expect(noAddress.statusCode, noAddress.body).toBeGreaterThanOrEqual(400);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(0);
      // And with a price change before a good confirmation, the booking uses the new price
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { payload: bookBody(owner.addressId) } });
      await prisma.service.update({ where: { id: serviceId }, data: { basePricePaise: 59900n } });
      const ok = await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken));
      await prisma.service.update({ where: { id: serviceId }, data: { basePricePaise: 49900n } });
      expect(ok.statusCode, ok.body).toBe(201);
      const booking = await prisma.booking.findFirstOrThrow({ where: { customerId: owner.profileId } });
      expect(JSON.stringify(booking, (_k, v) => (typeof v === 'bigint' ? v.toString() : v))).toContain('59900');
    }, 60000);

    it('"Not me" is written to the audit log with who did it', async () => {
      const owner = await makeCustomer();
      const holdId = (await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken))).json().data.holdId as string;
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/reject`, {}, auth(owner.appToken))).statusCode).toBe(200);
      const audits = await prisma.auditLog.findMany({ where: { entityId: holdId }, orderBy: { createdAt: 'asc' } });
      expect(audits.map((a) => [a.action, a.actorId])).toEqual([['WEB_BOOKING_HELD', owner.userId], ['WEB_BOOKING_REJECTED', owner.userId]]);
    });

    it('a confirmation that was started but never finished becomes waiting again after two minutes', async () => {
      const owner = await makeCustomer();
      const holdId = (await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken))).json().data.holdId as string;
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { status: 'CONFIRMING', resolvedAt: new Date() } });
      expect((await send('GET', '/api/v1/customer/web-bookings', undefined, auth(owner.appToken))).json().data).toHaveLength(0);
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { resolvedAt: new Date(Date.now() - 3 * 60_000) } });
      expect((await send('GET', '/api/v1/customer/web-bookings', undefined, auth(owner.appToken))).json().data).toHaveLength(1);
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken))).statusCode).toBe(201);
    }, 60000);

    it('an expired request cannot be confirmed and is not listed', async () => {
      const owner = await makeCustomer();
      const holdId = (await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken))).json().data.holdId as string;
      const hold = await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } });
      expect(hold.expiresAt.getTime() - Date.now()).toBeLessThanOrEqual(15 * 60_000 + 5000);
      expect(hold.expiresAt.getTime() - Date.now()).toBeGreaterThan(14 * 60_000);
      await prisma.webBookingHold.update({ where: { id: holdId }, data: { expiresAt: new Date(Date.now() - 1000) } });
      expect((await send('GET', '/api/v1/customer/web-bookings', undefined, auth(owner.appToken))).json().data).toHaveLength(0);
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(owner.appToken))).statusCode).toBe(404);
      expect(await prisma.booking.count({ where: { customerId: owner.profileId } })).toBe(0);
    });

    it('another customer cannot see, confirm or reject it', async () => {
      const owner = await makeCustomer();
      const other = await makeCustomer();
      const holdId = (await send('POST', '/api/v1/bookings', bookBody(owner.addressId), auth(owner.webToken))).json().data.holdId as string;
      expect((await send('GET', '/api/v1/customer/web-bookings', undefined, auth(other.appToken))).json().data).toHaveLength(0);
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/confirm`, {}, auth(other.appToken))).statusCode).toBe(404);
      expect((await send('POST', `/api/v1/customer/web-bookings/${holdId}/reject`, {}, auth(other.appToken))).statusCode).toBe(404);
      expect(await prisma.booking.count({ where: { customerId: { in: [owner.profileId, other.profileId] } } })).toBe(0);
      expect((await prisma.webBookingHold.findUniqueOrThrow({ where: { id: holdId } })).status).toBe('PENDING_APP_CONFIRM');
    });

    it('a request needs one of the customer\'s own addresses, and only a few can wait at once; the app books at once', async () => {
      const a = await makeCustomer();
      const b = await makeCustomer();
      const foreign = await send('POST', '/api/v1/bookings', bookBody(b.addressId), auth(a.webToken));
      expect([foreign.statusCode, foreign.json().error?.code]).toEqual([404, 'ADDRESS_NOT_FOUND']);
      const codes: number[] = [];
      for (let i = 0; i < 5; i++) codes.push((await send('POST', '/api/v1/bookings', bookBody(a.addressId), auth(a.webToken))).statusCode);
      expect(codes).toEqual([202, 202, 202, 429, 429]);
      // The same request from the phone app is a real booking straight away
      const direct = await send('POST', '/api/v1/bookings', bookBody(b.addressId), auth(b.appToken));
      expect(direct.statusCode, direct.body).toBe(201);
    }, 60000);
  });

  describe('2. admin sessions', () => {
    it('lists a customer\'s sessions and devices, ends one or all, with a reason, audited; others are refused', async () => {
      const customer = await makeCustomer();
      const admin = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN', adminUser: { create: { fullName: 'Audit Admin', department: 'OPERATIONS' } } } as any });
      userIds.push(admin.id);
      const adminToken = jwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true, sessionId: crypto.randomUUID() });

      const list = await send('GET', `/api/v1/admin/customers/${customer.profileId}/sessions`, undefined, auth(adminToken));
      expect(list.statusCode, list.body).toBe(200);
      expect(list.json().data.map((s: { deviceLabel: string }) => s.deviceLabel).sort()).toEqual(['Pixel', 'Web: Chrome on Windows']);
      expect(list.body).not.toContain('tokenHash');

      const web = list.json().data.find((s: { clientKind: string }) => s.clientKind === 'web');
      const noReason = await send('PATCH', `/api/v1/admin/customers/${customer.profileId}/sessions/revoke`, { sessionId: web.sessionId }, auth(adminToken));
      expect(noReason.statusCode).toBe(400);
      const one = await send('PATCH', `/api/v1/admin/customers/${customer.profileId}/sessions/revoke`, { sessionId: web.sessionId, reason: 'relayed QR reported' }, auth(adminToken));
      expect([one.statusCode, one.json().data?.ended], one.body).toEqual([200, 1]);
      expect((await send('GET', '/api/v1/profile', undefined, auth(customer.webToken))).json().error?.code).toBe('SESSION_ENDED');
      expect((await send('GET', '/api/v1/profile', undefined, auth(customer.appToken))).statusCode).toBe(200);

      const all = await send('PATCH', `/api/v1/admin/customers/${customer.profileId}/sessions/revoke`, { reason: 'lost phone' }, auth(adminToken));
      expect([all.statusCode, all.json().data?.ended]).toEqual([200, 1]);
      expect((await send('GET', '/api/v1/profile', undefined, auth(customer.appToken))).json().error?.code).toBe('SESSION_ENDED');
      const audits = await prisma.auditLog.findMany({ where: { actorId: admin.id, action: { startsWith: 'ADMIN_SESSION' } } });
      expect(audits.map((a) => a.action).sort()).toEqual(['ADMIN_SESSIONS_REVOKED_ALL', 'ADMIN_SESSION_REVOKED']);
      expect(JSON.stringify(audits)).toContain('lost phone');

      // A customer, a worker or a signed-out caller cannot use any of it; a worker is not reachable by the customer route
      const other = await makeCustomer();
      for (const token of [other.appToken, undefined]) {
        const headers = token ? auth(token) : {};
        expect((await send('GET', `/api/v1/admin/customers/${customer.profileId}/sessions`, undefined, headers)).statusCode).toBeGreaterThanOrEqual(401);
        expect((await send('PATCH', `/api/v1/admin/customers/${customer.profileId}/sessions/revoke`, { reason: 'x'.repeat(5) }, headers)).statusCode).toBeGreaterThanOrEqual(401);
      }
      const worker = await prisma.user.create({ data: { phone: uniquePhone(), role: 'WORKER', workerProfile: { create: { fullName: 'Audit Worker' } } } });
      userIds.push(worker.id);
      expect((await send('GET', `/api/v1/admin/customers/${worker.id}/sessions`, undefined, auth(adminToken))).statusCode).toBe(404);
      expect((await send('GET', `/api/v1/admin/workers/${worker.id}/sessions`, undefined, auth(adminToken))).statusCode).toBe(200);
    });
  });

  describe('3. an unset NODE_ENV is production', () => {
    const run = (nodeEnv: string | undefined) => {
      const env: NodeJS.ProcessEnv = { ...process.env };
      delete env.NODE_ENV; delete env.CI;
      if (nodeEnv) env.NODE_ENV = nodeEnv;
      // From an empty folder, so no .env file can set it
      const cwd = os.tmpdir();
      const module = pathToFileURL(path.resolve(__dirname, '../src/config/env.ts')).href;
      const code = `import(${JSON.stringify(module)}).then((m) => { try { m.getEnv(); console.log('RESULT ok ' + process.env.NODE_ENV); } catch (e) { console.log('RESULT refused ' + process.env.NODE_ENV); } })`;
      const tsx = pathToFileURL(createRequire(import.meta.url).resolve('tsx')).href;
      const out = spawnSync(process.execPath, ['--import', tsx, '-e', code], { cwd, env, encoding: 'utf8', timeout: 60000 });
      return (out.stdout.match(/RESULT .*/) ?? ['no result: ' + out.stderr.slice(0, 200)])[0];
    };

    it('without NODE_ENV the production guard runs and refuses to start on development settings', () => {
      expect(run(undefined)).toBe('RESULT refused production');
    });

    it('only an explicit development or test setting opens the development paths', () => {
      expect(run('development')).toBe('RESULT ok development');
      expect(run('staging')).toMatch(/^no result|^RESULT refused/); // not one of the three allowed values
    });
  });

  describe('4. revoking a worker session ends that device only', () => {
    const login = async (phone: string, device: string) => {
      await send('POST', '/api/v1/worker/auth/request-otp', { phone });
      const res = await send('POST', '/api/v1/worker/auth/verify-otp', { phone, otp: getTestOtp(phone) }, { 'x-device-id': device });
      expect(res.statusCode, res.body).toBe(200);
      const d = res.json().data;
      userIds.push(d.user.id);
      return { token: d.tokens.accessToken as string, refresh: d.tokens.refreshToken as string, userId: d.user.id as string, device };
    };
    const sid = (token: string) => JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString()).sid as string;
    const refresh = (r: string, device: string) => send('POST', '/api/v1/auth/refresh', { refreshToken: r }, { 'x-device-id': device });

    it('the revoked device simply has to sign in again; the worker\'s other device stays signed in', async () => {
      const phone = uniquePhone();
      const phoneApp = await login(phone, 'device-worker-aaaa-1');
      const tablet = await login(phone, 'device-worker-bbbb-2');
      const revoke = await send('POST', '/api/v1/worker/account/sessions/revoke', { sessionId: (await prisma.refreshToken.findFirstOrThrow({ where: { userId: tablet.userId, deviceId: tablet.device, isRevoked: false } })).id }, auth(phoneApp.token));
      expect(revoke.statusCode, revoke.body).toBe(200);
      const late = await refresh(tablet.refresh, tablet.device);
      expect([late.statusCode, late.json().error?.code]).toEqual([401, 'INVALID_REFRESH_TOKEN']);
      // Not read as theft: the phone app is untouched
      expect((await send('GET', '/api/v1/worker/account/sessions', undefined, auth(phoneApp.token))).statusCode).toBe(200);
      expect((await refresh(phoneApp.refresh, phoneApp.device)).statusCode).toBe(200);
    });

    it('"sign out other devices" keeps this one and does not trigger the theft sweep either', async () => {
      const phone = uniquePhone();
      const first = await login(phone, 'device-worker-cccc-1');
      const second = await login(phone, 'device-worker-dddd-2');
      expect((await send('POST', '/api/v1/worker/account/sessions/revoke-others', {}, auth(second.token))).statusCode).toBe(200);
      expect((await refresh(first.refresh, first.device)).statusCode).toBe(401);
      expect((await refresh(second.refresh, second.device)).statusCode).toBe(200);
    });

    it('real reuse of a rotated token still ends every session', async () => {
      const phone = uniquePhone();
      const a = await login(phone, 'device-worker-eeee-1');
      const b = await login(phone, 'device-worker-ffff-2');
      const rotated = await refresh(a.refresh, a.device);
      expect(rotated.statusCode).toBe(200);
      // The old token is shown again: that is theft
      expect((await refresh(a.refresh, a.device)).statusCode).toBe(401);
      expect((await refresh(b.refresh, b.device)).statusCode).toBe(401);
      expect(await prisma.refreshToken.count({ where: { userId: a.userId, isRevoked: false } })).toBe(0);
    });
  });

  describe('5. payout destinations and unknown flags', () => {
    it('deleting a payout destination needs step-up when the flag is on, and works as before when off', async () => {
      const phone = uniquePhone();
      await send('POST', '/api/v1/worker/auth/request-otp', { phone });
      const res = await send('POST', '/api/v1/worker/auth/verify-otp', { phone, otp: getTestOtp(phone) }, { 'x-device-id': 'device-worker-gggg-1' });
      const token = res.json().data.tokens.accessToken as string;
      const workerId = res.json().data.user.id as string;
      userIds.push(workerId);
      const method = await prisma.workerPaymentMethod.create({ data: { workerId, type: 'UPI', details: `x${tag}@upi`, maskedDetails: 'x***@upi', isDefault: true } as any });
      await setFlag(STEP_UP_FLAG, true);
      const denied = await send('DELETE', `/api/v1/worker/payments/methods/${method.id}`, undefined, auth(token));
      expect([denied.statusCode, denied.json().error?.code]).toEqual([403, 'STEP_UP_REQUIRED']);
      expect(await prisma.workerPaymentMethod.count({ where: { id: method.id } })).toBe(1);
      await setFlag(STEP_UP_FLAG, false);
      const allowed = await send('DELETE', `/api/v1/worker/payments/methods/${method.id}`, undefined, auth(token));
      expect(allowed.statusCode, allowed.body).toBeLessThan(300);
    });

    it('a flag key nobody registered is OFF, and says so once', async () => {
      const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
      const key = `unregistered_flag_${tag}`;
      try {
        expect(await isFeatureEnabled(prisma, key)).toBe(false);
        expect(await isFeatureEnabled(prisma, key)).toBe(false);
        expect(warn.mock.calls.filter((c) => String(c[0]).includes(key))).toHaveLength(1);
        // A flag that is registered keeps its own default, and a stored value still wins
        expect(await isFeatureEnabled(prisma, 'login_truecaller_enabled')).toBe(false);
        expect(await isFeatureEnabled(prisma, 'new_bookings_enabled')).toBe(true);
      } finally {
        warn.mockRestore();
      }
    });
  });
});
