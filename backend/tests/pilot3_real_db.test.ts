import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { AddressInfo } from 'node:net';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';

const stored: { path: string }[] = [];
vi.mock('../src/services/file-storage.service.js', async (original) => ({
  ...(await original<typeof import('../src/services/file-storage.service.js')>()),
  storeFile: vi.fn(async (objectPath: string) => {
    stored.push({ path: objectPath });
    return `https://storage.test/${objectPath}`;
  }),
}));

import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { consumeDbRateLimit } from '../src/services/rate-limit.service.js';
import { resetReadinessForTesting } from '../src/routes/health.js';
import { HttpTruecallerClient, TRUECALLER_FLAG, TruecallerError, issueState, setTruecallerClientForTesting } from '../src/services/truecaller.service.js';
import { cleanupCreatedPhones, uniquePhone } from './helpers/unique-values.js';

/** Backend pilot 3: key reuse, loud limiter, /ready, Truecaller failures, avatar upload, daily SMS caps. */
describe('backend pilot 3', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  let app: FastifyInstance;
  const userIds: string[] = [];
  const bookingIds: string[] = [];
  const customerIds: string[] = [];
  const profileIds: string[] = [];
  const limiterKeys: string[] = [];
  const tmpDirs: string[] = [];
  const jwt = (payload: Record<string, unknown>) => signJwt(payload as any, getEnv().JWT_SECRET, 3600);
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const call = (method: 'GET' | 'POST', url: string, token: string | null, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers } });

  const makeUser = async (role: 'WORKER' | 'CUSTOMER') => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role } });
    userIds.push(user.id);
    const sid = crypto.randomUUID();
    await prisma.refreshToken.create({ data: { userId: user.id, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: sid, clientKind: 'app' } });
    return { user, sid, token: jwt({ userId: user.id, role, sid, ck: 'app' }) };
  };
  const makeWorker = async () => {
    const base = await makeUser('WORKER');
    const profile = await prisma.workerProfile.create({ data: { userId: base.user.id, fullName: `Pilot3 Worker ${tag}`, verificationStatus: 'VERIFIED' } });
    profileIds.push(profile.id);
    return { ...base, userId: base.user.id, profileId: profile.id };
  };
  const makeCompletedBooking = async (workerProfileId: string) => {
    const user = await prisma.user.create({ data: { phone: uniquePhone(), role: 'CUSTOMER' } });
    userIds.push(user.id);
    const customer = await prisma.customerProfile.create({ data: { userId: user.id, fullName: 'Pilot3 Customer', referralCode: `P3${tag}${userIds.length}`.slice(0, 20) } });
    customerIds.push(customer.id);
    const address = await prisma.address.create({ data: { customerId: customer.id, houseFlat: '1', streetArea: 'Pilot Road', city: 'Gwalior', pincode: '474001' } });
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `P3-${tag}-${bookingIds.length}`, customerId: customer.id, addressId: address.id, workerId: workerProfileId, status: 'COMPLETED',
        scheduledStartTime: new Date(), scheduledEndTime: new Date(Date.now() + 3600000), subtotalPaise: 50000n, totalPaise: 50000n,
      },
    });
    bookingIds.push(booking.id);
    return booking.id;
  };
  const makeAdminToken = async () => {
    const admin = await prisma.user.create({ data: { phone: uniquePhone(), role: 'ADMIN', isActive: true } });
    userIds.push(admin.id);
    return jwt({ userId: admin.id, role: 'ADMIN', name: 'Pilot3 Admin', isSuperAdmin: true });
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  }, 60000);

  afterEach(() => {
    resetReadinessForTesting(null);
    setTruecallerClientForTesting(null);
    resetEnvForTesting();
    delete process.env.PILOT_CONFIG_PATH;
    delete process.env.TEST_ENFORCE_OTP_DAILY_CAPS;
    delete process.env.TEST_DISABLE_OTP_COOLDOWN;
  });

  afterAll(async () => {
    const addresses = (await prisma.address.findMany({ where: { customerId: { in: customerIds } }, select: { id: true } })).map((a) => a.id);
    for (const table of ['cashCollection', 'financialLedger', 'payment', 'bookingItem', 'bookingTimeline'] as const) {
      await (prisma as any)[table]?.deleteMany?.({ where: { bookingId: { in: bookingIds } } }).catch(() => {});
    }
    await prisma.cashSettlement.deleteMany({ where: { workerId: { in: profileIds } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ entityId: { in: [...bookingIds, ...userIds] } }, { actorId: { in: userIds } }] } });
    await prisma.booking.deleteMany({ where: { id: { in: bookingIds } } });
    await prisma.idempotencyRecord.deleteMany({ where: { userId: { in: userIds } } });
    const phones = (await prisma.user.findMany({ where: { id: { in: userIds } }, select: { phone: true } })).map((u) => u.phone);
    await prisma.otpVerification.deleteMany({ where: { phone: { in: phones } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: userIds } } });
    await prisma.address.deleteMany({ where: { id: { in: addresses } } });
    await prisma.workerProfile.deleteMany({ where: { id: { in: profileIds } } });
    await prisma.customerProfile.deleteMany({ where: { id: { in: customerIds } } });
    await prisma.rateLimitRecord.deleteMany({ where: { OR: [{ key: { in: limiterKeys } }, { key: { startsWith: `otp:day:phone:` }, expireAt: { gt: new Date() } }, { key: { startsWith: 'tc:' } }] } }).catch(() => {});
    await prisma.featureFlag.deleteMany({ where: { key: TRUECALLER_FLAG } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    for (const dir of tmpDirs) fs.rmSync(dir, { recursive: true, force: true });
    await app.close();
    await prisma.$disconnect();
  });

  describe('1. an idempotency key names one request', () => {
    it('confirm: the same key for another booking is refused and changes nothing; the same request replays', async () => {
      const worker = await makeWorker();
      const bookA = await makeCompletedBooking(worker.profileId);
      const bookB = await makeCompletedBooking(worker.profileId);
      const key = `reuse-${crypto.randomUUID()}`;
      const first = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId: bookA }, { 'idempotency-key': key });
      expect(first.statusCode, first.body).toBe(200);
      const other = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId: bookB }, { 'idempotency-key': key });
      expect([other.statusCode, other.json().error?.code]).toEqual([409, 'IDEMPOTENCY_KEY_REUSED']);
      expect(await prisma.cashCollection.count({ where: { bookingId: bookB } })).toBe(0);
      const same = await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId: bookA }, { 'idempotency-key': key });
      expect(same.body).toBe(first.body);
    });

    it('confirm: two different bookings racing on one key: one wins, the other is refused', async () => {
      const worker = await makeWorker();
      const bookA = await makeCompletedBooking(worker.profileId);
      const bookB = await makeCompletedBooking(worker.profileId);
      const key = `race-${crypto.randomUUID()}`;
      const all = await Promise.all([bookA, bookB, bookA, bookB].map((bookingId) => call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId }, { 'idempotency-key': key })));
      const ok = all.filter((r) => r.statusCode === 200);
      const refused = all.filter((r) => r.statusCode === 409);
      expect(ok.length + refused.length, all.map((r) => r.body).join(' | ')).toBe(4);
      expect(refused.every((r) => r.json().error.code === 'IDEMPOTENCY_KEY_REUSED')).toBe(true);
      expect(new Set(ok.map((r) => r.json().data.bookingId)).size).toBe(1);
      expect(await prisma.cashCollection.count({ where: { bookingId: { in: [bookA, bookB] }, status: 'CONFIRMED' } })).toBe(1);
    });

    it('settle: the same key with another amount or worker is refused, header or body key; the same request replays', async () => {
      const worker = await makeWorker();
      const second = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      expect((await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId })).statusCode).toBe(200);
      const adminToken = await makeAdminToken();
      const settle = '/api/v1/admin/cash-collection/settle';
      const body = { workerId: worker.profileId, amountPaise: 20000, method: 'CASH_DEPOSIT', reason: 'pilot3' };

      const headerKey = `h-${crypto.randomUUID()}`;
      const first = await call('POST', settle, adminToken, body, { 'idempotency-key': headerKey });
      expect(first.statusCode, first.body).toBeLessThan(300);
      const again = await call('POST', settle, adminToken, body, { 'idempotency-key': headerKey });
      expect(again.json().data.id).toBe(first.json().data.id);
      for (const changed of [{ ...body, amountPaise: 30000 }, { ...body, workerId: second.profileId }]) {
        const refused = await call('POST', settle, adminToken, changed, { 'idempotency-key': headerKey });
        expect([refused.statusCode, refused.json().error?.code]).toEqual([409, 'IDEMPOTENCY_KEY_REUSED']);
      }

      const bodyKey = `b-${crypto.randomUUID()}`;
      const viaBody = await call('POST', settle, adminToken, { ...body, idempotencyKey: bodyKey });
      expect(viaBody.statusCode, viaBody.body).toBeLessThan(300);
      const changedBody = await call('POST', settle, adminToken, { ...body, amountPaise: 10000, idempotencyKey: bodyKey });
      expect([changedBody.statusCode, changedBody.json().error?.code]).toEqual([409, 'IDEMPOTENCY_KEY_REUSED']);
      expect((await call('POST', settle, adminToken, { ...body, idempotencyKey: bodyKey })).json().data.id).toBe(viaBody.json().data.id);

      expect(await prisma.cashSettlement.count({ where: { workerId: { in: [worker.profileId, second.profileId] } } })).toBe(2);
    });

    it('settle: parallel copies with two different amounts on one key make exactly one settlement', async () => {
      const worker = await makeWorker();
      const bookingId = await makeCompletedBooking(worker.profileId);
      expect((await call('POST', '/api/v1/cash-collections/confirm', worker.token, { bookingId })).statusCode).toBe(200);
      const adminToken = await makeAdminToken();
      const key = `p-${crypto.randomUUID()}`;
      const mk = (amountPaise: number) => call('POST', '/api/v1/admin/cash-collection/settle', adminToken, { workerId: worker.profileId, amountPaise, method: 'CASH_DEPOSIT', reason: 'race' }, { 'idempotency-key': key });
      const all = await Promise.all([mk(10000), mk(20000), mk(10000), mk(20000)]);
      expect(all.map((r) => r.statusCode), all.map((r) => r.body).join(' | ')).not.toContain(500);
      expect(await prisma.cashSettlement.count({ where: { workerId: worker.profileId } })).toBe(1);
    });
  });

  describe('2. a broken limiter fails loudly', () => {
    it('an error in the limiter SQL is an error, not a quiet fall-back to the racy path', async () => {
      const broken = { $queryRaw: async () => { throw new Error('limiter sql broke'); }, rateLimitRecord: prisma.rateLimitRecord } as unknown as PrismaClient;
      const key = `pilot3:loud:${tag}`;
      limiterKeys.push(key);
      await expect(consumeDbRateLimit(broken, key, 5, 60_000)).rejects.toThrow('limiter sql broke');
    });
  });

  describe('3. /ready reports the schema', () => {
    const applied = async () => (await prisma.$queryRaw<{ migration_name: string }[]>`SELECT migration_name FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL`).map((r) => r.migration_name);
    const folder = (names: string[]) => {
      const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fixkaro-migrations-'));
      tmpDirs.push(dir);
      for (const name of names) {
        fs.mkdirSync(path.join(dir, name));
        fs.writeFileSync(path.join(dir, name, 'migration.sql'), '-- test');
      }
      return dir;
    };

    it('ready when every shipped migration is applied; /health never looks at the schema', async () => {
      resetReadinessForTesting(folder(await applied()));
      const ready = await app.inject({ method: 'GET', url: '/ready' });
      expect(ready.statusCode, ready.body).toBe(200);
      expect((await app.inject({ method: 'GET', url: '/health' })).statusCode).toBe(200);
    });

    it('503 when a shipped migration was not applied, and nothing about it is revealed', async () => {
      const missing = `29991231000000_not_applied_${tag}`;
      resetReadinessForTesting(folder([...(await applied()), missing]));
      const res = await app.inject({ method: 'GET', url: '/ready' });
      expect(res.statusCode).toBe(503);
      expect(res.body).not.toContain(missing);
      expect(res.body.toLowerCase()).not.toContain('migration');
      expect((await app.inject({ method: 'GET', url: '/health' })).statusCode).toBe(200);
    });

    it('503 while a migration is stuck half-done; ready again after it is cleared and the cache expires', async () => {
      const stuck = `29991231000001_stuck_${tag}`;
      await prisma.$executeRaw`INSERT INTO _prisma_migrations (id, checksum, migration_name, started_at, applied_steps_count) VALUES (${crypto.randomUUID()}, 'x', ${stuck}, now(), 0)`;
      try {
        resetReadinessForTesting(folder(await applied()));
        expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(503);
      } finally {
        await prisma.$executeRaw`DELETE FROM _prisma_migrations WHERE migration_name = ${stuck}`;
      }
      resetReadinessForTesting(folder(await applied()));
      expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(200);
    });

    it('a missing migrations folder: ready on the database alone, one warning in the log, nothing in the answer', async () => {
      const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
      try {
        resetReadinessForTesting(path.join(os.tmpdir(), `fixkaro-no-such-folder-${tag}`));
        const answers = [];
        for (let i = 0; i < 3; i++) answers.push(await app.inject({ method: 'GET', url: '/ready' }));
        expect(answers.map((a) => a.statusCode)).toEqual([200, 200, 200]);
        expect(answers[0].body.toLowerCase()).not.toContain('migration');
        expect(warn.mock.calls.filter((c) => String(c[0]).includes('[ready] prisma/migrations'))).toHaveLength(1);
      } finally {
        warn.mockRestore();
      }
    });

    it('an unreadable migrations folder (a file where the folder should be) is treated the same way', async () => {
      const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
      const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fixkaro-ready-file-'));
      tmpDirs.push(dir);
      const notAFolder = path.join(dir, 'migrations');
      fs.writeFileSync(notAFolder, 'x');
      try {
        resetReadinessForTesting(notAFolder);
        expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(200);
      } finally {
        warn.mockRestore();
      }
    });

    it('with the folder missing, a migration stuck half-done still takes the server out of rotation', async () => {
      const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
      const stuck = `29991231000002_stuck_${tag}`;
      await prisma.$executeRaw`INSERT INTO _prisma_migrations (id, checksum, migration_name, started_at, applied_steps_count) VALUES (${crypto.randomUUID()}, 'x', ${stuck}, now(), 0)`;
      try {
        resetReadinessForTesting(path.join(os.tmpdir(), `fixkaro-no-such-folder-${tag}`));
        expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(503);
      } finally {
        warn.mockRestore();
        await prisma.$executeRaw`DELETE FROM _prisma_migrations WHERE migration_name = ${stuck}`;
      }
    });

    it('the answer is cached for a few seconds: a change shows up only after the cache expires', async () => {
      const late = `29991231000003_stuck_${tag}`;
      resetReadinessForTesting(folder(await applied()));
      expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(200);
      await prisma.$executeRaw`INSERT INTO _prisma_migrations (id, checksum, migration_name, started_at, applied_steps_count) VALUES (${crypto.randomUUID()}, 'x', ${late}, now(), 0)`;
      try {
        // Still inside the few seconds: the earlier answer stands
        expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(200);
        // A fresh look (what the cache expiring does) sees the stuck migration
        resetReadinessForTesting(folder(await applied()));
        expect((await app.inject({ method: 'GET', url: '/ready' })).statusCode).toBe(503);
      } finally {
        await prisma.$executeRaw`DELETE FROM _prisma_migrations WHERE migration_name = ${late}`;
      }
    });
  });

  describe('4. Truecaller upstream failures', () => {
    let upstream: http.Server;
    let base = '';
    const seen = { token: 0, userinfo: 0 };
    let mode: 'ok' | 'slow' | 'down' | 'reject' = 'ok';
    const CODE = `code-${crypto.randomBytes(8).toString('hex')}`;
    const logged: string[] = [];

    beforeAll(async () => {
      upstream = http.createServer((req, res) => {
        const isToken = req.url?.includes('/v1/token');
        if (isToken) seen.token++; else seen.userinfo++;
        if (mode === 'slow') return; // never answers
        if (mode === 'down') { res.statusCode = 503; return res.end('down'); }
        if (mode === 'reject') { res.statusCode = 400; return res.end('{"error":"invalid_grant"}'); }
        res.setHeader('content-type', 'application/json');
        res.end(isToken ? JSON.stringify({ access_token: 'at' }) : JSON.stringify({ phone_number: '919000000000', phone_number_country_code: 'IN', phone_number_verified: true }));
      });
      await new Promise<void>((resolve) => upstream.listen(0, '127.0.0.1', resolve));
      base = `http://127.0.0.1:${(upstream.address() as AddressInfo).port}`;
    });
    afterAll(() => { upstream.closeAllConnections?.(); upstream.close(); });

    beforeEach(async () => {
      seen.token = 0; seen.userinfo = 0; mode = 'ok'; logged.length = 0;
      setEnvForTesting({ TRUECALLER_CLIENT_ID_CUSTOMER: 'test-client-customer', TRUECALLER_CLIENT_ID_WORKER: 'test-client-worker', TRUECALLER_API_BASE: base, TRUECALLER_TIMEOUT_MS: 300 } as any);
      setTruecallerClientForTesting(new HttpTruecallerClient());
      await prisma.featureFlag.upsert({ where: { key: TRUECALLER_FLAG }, update: { enabled: true }, create: { key: TRUECALLER_FLAG, enabled: true, label: 'Login with Truecaller', category: 'FEATURE' } });
    });

    const verify = (who: 'customer' | 'worker' = 'customer') =>
      call('POST', who === 'customer' ? '/api/v1/auth/truecaller/verify' : '/api/v1/worker/auth/truecaller/verify', null, {
        authorizationCode: CODE, state: issueState(who === 'customer' ? 'CUSTOMER' : 'WORKER'), codeVerifier: crypto.randomBytes(32).toString('base64url'),
      });

    it('the code exchange is tried once; a slow Truecaller gives a clean 503 within the time limit, no code in the answer', async () => {
      mode = 'slow';
      const started = Date.now();
      const res = await verify();
      expect([res.statusCode, res.json().error.code]).toEqual([503, 'TRUECALLER_UNAVAILABLE']);
      expect(Date.now() - started).toBeLessThan(2500);
      expect(seen.token).toBe(1);
      expect(res.body).not.toContain(CODE);
      expect(res.headers['retry-after']).toBeDefined();
    });

    it('a failing Truecaller (5xx) is a 503 for both apps, never a 500', async () => {
      mode = 'down';
      for (const who of ['customer', 'worker'] as const) {
        const res = await verify(who);
        expect([res.statusCode, res.json().error.code]).toEqual([503, 'TRUECALLER_UNAVAILABLE']);
      }
    });

    it('a rejected code is a 401 and is not retried', async () => {
      mode = 'reject';
      const res = await verify();
      expect([res.statusCode, res.json().error.code]).toEqual([401, 'TRUECALLER_VERIFICATION_FAILED']);
      expect(seen.token).toBe(1);
    });

    it('reading the profile is retried once, no more', async () => {
      const client = new HttpTruecallerClient();
      mode = 'slow';
      await expect(client.fetchUserInfo('token')).rejects.toBeInstanceOf(TruecallerError);
      expect(seen.userinfo).toBe(2);
    });

    it('while Truecaller is down the OTP login still works', async () => {
      mode = 'down';
      expect((await verify()).statusCode).toBe(503);
      const phone = uniquePhone();
      process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';
      const requested = await call('POST', '/api/v1/auth/request-otp', null, { phone, consentTimestamp: new Date().toISOString() });
      expect(requested.statusCode, requested.body).toBeLessThan(300);
    });
  });

  describe('5. worker avatar upload', () => {
    const jpeg = (size = 64) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(size, 1)]);
    const upload = (token: string, bytes: Buffer, type = 'image/jpeg') =>
      app.inject({ method: 'POST', url: '/api/v1/uploads/avatar', headers: { authorization: `Bearer ${token}`, 'content-type': type, 'x-forwarded-for': ip() }, payload: bytes });

    it('a professional can upload a photo; it is stored under their own folder', async () => {
      const worker = await makeWorker();
      stored.length = 0;
      const res = await upload(worker.token, jpeg());
      expect(res.statusCode, res.body).toBe(201);
      expect(stored).toHaveLength(1);
      expect(stored[0].path).toMatch(new RegExp(`^avatars/${worker.userId}/[0-9a-f-]{36}\\.jpg$`));
      expect(res.json().data.url).toContain(`avatars/${worker.userId}/`);
    });

    it('refuses a customer, a PDF, text pretending to be an image, and a file over 2 MB', async () => {
      const worker = await makeWorker();
      const customer = await makeUser('CUSTOMER');
      stored.length = 0;
      expect((await upload(customer.token, jpeg())).statusCode).toBe(403);
      expect((await upload(worker.token, Buffer.from('%PDF-1.4 test'), 'application/pdf')).statusCode).toBe(415);
      expect((await upload(worker.token, Buffer.from('not an image at all'))).statusCode).toBe(415);
      const big = await upload(worker.token, jpeg(2 * 1024 * 1024 + 10));
      expect([big.statusCode, big.json().error.code]).toEqual([413, 'FILE_TOO_LARGE']);
      expect(stored).toHaveLength(0);
    });

    it('needs a sign-in', async () => {
      expect((await app.inject({ method: 'POST', url: '/api/v1/uploads/avatar', headers: { 'content-type': 'image/jpeg' }, payload: jpeg() })).statusCode).toBe(401);
    });
  });

  describe('6. hard daily caps on SMS codes', () => {
    const writeConfig = (caps: object) => {
      const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'fixkaro-pilot-config-'));
      tmpDirs.push(dir);
      const file = path.join(dir, 'pilot_config.json');
      fs.writeFileSync(file, JSON.stringify({ gstPercent: 18, otpDailyCaps: caps }));
      process.env.PILOT_CONFIG_PATH = file;
    };
    const requestOtp = (phone: string, headers: Record<string, string> = {}) =>
      app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone, consentTimestamp: new Date().toISOString() }, headers: { 'x-forwarded-for': ip(), ...headers } });

    beforeEach(() => {
      process.env.TEST_ENFORCE_OTP_DAILY_CAPS = 'true';
      process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';
    });

    it('per phone: the third code in a day is refused with the configured cap', async () => {
      writeConfig({ perPhone: 2, perDevice: 50, perIp: 500 });
      const phone = uniquePhone();
      expect((await requestOtp(phone)).statusCode).toBeLessThan(300);
      expect((await requestOtp(phone)).statusCode).toBeLessThan(300);
      const third = await requestOtp(phone);
      expect([third.statusCode, third.json().error.code]).toEqual([429, 'DAILY_OTP_LIMIT']);
      expect(Number(third.headers['retry-after'])).toBeGreaterThan(0);
      expect((await requestOtp(uniquePhone())).statusCode).toBeLessThan(300);
    });

    it('per device: different numbers from one device share the cap', async () => {
      writeConfig({ perPhone: 50, perDevice: 2, perIp: 500 });
      const device = `device-${tag}-${crypto.randomUUID().slice(0, 8)}`;
      expect((await requestOtp(uniquePhone(), { 'x-device-id': device })).statusCode).toBeLessThan(300);
      expect((await requestOtp(uniquePhone(), { 'x-device-id': device })).statusCode).toBeLessThan(300);
      const third = await requestOtp(uniquePhone(), { 'x-device-id': device });
      expect([third.statusCode, third.json().error.code]).toEqual([429, 'DAILY_OTP_LIMIT']);
    });

    it('per IP address: numbers from one address share the cap', async () => {
      writeConfig({ perPhone: 50, perDevice: 50, perIp: 2 });
      const from = ip();
      const send = () => requestOtp(uniquePhone(), { 'x-forwarded-for': from });
      expect((await send()).statusCode).toBeLessThan(300);
      expect((await send()).statusCode).toBeLessThan(300);
      expect((await send()).statusCode).toBe(429);
    });

    it('a cap that is hit is visible to the admins once per window, with counts only', async () => {
      writeConfig({ perPhone: 1, perDevice: 50, perIp: 500 });
      const hits = () => prisma.auditLog.count({ where: { action: 'OTP_DAILY_CAP_HIT' } });
      const before = await hits();
      const phone = uniquePhone();
      const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
      try {
        expect((await requestOtp(phone)).statusCode).toBeLessThan(300);
        expect((await requestOtp(phone)).statusCode).toBe(429);
        expect((await requestOtp(phone)).statusCode).toBe(429);
        expect((await requestOtp(phone)).statusCode).toBe(429);
        expect(await hits()).toBe(before + 1);
        const rows = await prisma.auditLog.findMany({ where: { action: 'OTP_DAILY_CAP_HIT' }, orderBy: { createdAt: 'desc' }, take: 1 });
        expect(rows).toHaveLength(1);
        expect(rows[0].newState).toEqual({ cap: 'phone', limit: 1, windowHours: 24 });
        expect(JSON.stringify(rows[0])).not.toContain(phone.replace('+91', ''));
        expect(rows[0].ipAddress).toBeNull();
        expect(warn.mock.calls.filter((c) => String(c[0]).includes('[otp] daily cap hit: phone cap of 1'))).toHaveLength(1);
        await prisma.auditLog.deleteMany({ where: { id: { in: rows.map((r) => r.id) } } });
      } finally {
        warn.mockRestore();
      }
    });

    it('a missing or invalid setting uses the built-in default, never "no limit"', async () => {
      const { otpDailyCaps } = await import('../src/config/pilot-settings.js');
      writeConfig({ perPhone: 'lots', perDevice: -5 });
      expect(otpDailyCaps()).toEqual({ perPhone: 10, perDevice: 20, perIp: 300 });
      process.env.PILOT_CONFIG_PATH = path.join(os.tmpdir(), 'does-not-exist.json');
      expect(otpDailyCaps()).toEqual({ perPhone: 10, perDevice: 20, perIp: 300 });
    });
  });
});
