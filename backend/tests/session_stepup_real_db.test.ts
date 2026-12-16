import crypto from 'node:crypto';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { resetEnvForTesting, setEnvForTesting, getEnv } from '../src/config/env.js';
import { getTestOtp } from '../src/services/sms.service.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { TRUECALLER_FLAG, TruecallerClient, TruecallerUserInfo, setTruecallerClientForTesting } from '../src/services/truecaller.service.js';
import { STEP_UP_FLAG } from '../src/services/step-up.service.js';

/** Sessions, remembered devices and step-up proofs. */
describe('Sessions and step-up', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-6);
  const phone = (n: string) => `+9173${tag}${n}`;
  const digits = (n: string) => phone(n).slice(1);
  const saved = { cooldown: process.env.TEST_DISABLE_OTP_COOLDOWN, multiplier: process.env.TEST_RATE_LIMIT_MULTIPLIER };
  let app: FastifyInstance;
  let profile: TruecallerUserInfo = {};
  const fake: TruecallerClient = {
    async exchangeCode() { return { accessToken: 'mock-token' }; },
    async fetchUserInfo() { return profile; }
  };

  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const send = (method: 'GET' | 'POST', url: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), ...headers } });
  const auth = (token: string, extra: Record<string, string> = {}) => ({ authorization: `Bearer ${token}`, ...extra });
  const setFlag = (key: string, enabled: boolean) =>
    prisma.featureFlag.upsert({ where: { key }, update: { enabled }, create: { key, enabled, label: key, category: 'FEATURE' } });

  type Login = { token: string; refresh: string; userId: string; sid: string };
  const loginOtp = async (who: 'customer' | 'worker', n: string, device?: { id: string; label?: string }): Promise<Login> => {
    const base = who === 'worker' ? '/api/v1/worker/auth' : '/api/v1/auth';
    const headers: Record<string, string> = device ? { 'x-device-id': device.id, ...(device.label ? { 'x-device-label': device.label } : {}) } : {};
    await send('POST', `${base}/request-otp`, { phone: phone(n) }, headers);
    const res = await send('POST', `${base}/verify-otp`, { phone: phone(n), otp: getTestOtp(phone(n)) }, headers);
    expect(res.statusCode, res.body).toBe(200);
    const d = res.json().data;
    const sid = JSON.parse(Buffer.from(d.tokens.accessToken.split('.')[1], 'base64url').toString()).sid;
    return { token: d.tokens.accessToken, refresh: d.tokens.refreshToken, userId: d.user.id, sid };
  };
  const refresh = (login: Login, deviceId?: string) =>
    send('POST', '/api/v1/auth/refresh', { refreshToken: login.refresh }, deviceId ? { 'x-device-id': deviceId } : {});

  const proofFor = async (login: Login, n: string, purpose: string) => {
    profile = { sub: 'tc', phone_number: digits(n), phone_number_country_code: 'IN', phone_number_verified: true };
    const state = (await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose }, auth(login.token))).json().data?.state;
    return send('POST', '/api/v1/auth/step-up/truecaller/verify', {
      purpose, state, authorizationCode: 'mock-code-123456', codeVerifier: crypto.randomBytes(32).toString('base64url')
    }, auth(login.token));
  };
  const proofOf = async (login: Login, n: string, purpose: string): Promise<string> => {
    const res = await proofFor(login, n, purpose);
    expect(res.statusCode, res.body).toBe(200);
    return res.json().data.proof;
  };
  let upi = 0;
  const addUpi = (login: Login, proof?: string) =>
    send('POST', '/api/v1/worker/payments/methods', { type: 'UPI', details: `t${tag}${++upi}@upi` }, auth(login.token, proof ? { 'x-step-up-proof': proof } : {}));
  const actions = async (userId: string, action: string) => prisma.auditLog.count({ where: { actorId: userId, action } });

  beforeAll(async () => {
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '100';
    app = buildApp(prisma);
    await app.ready();
  });
  beforeEach(async () => {
    resetEnvForTesting();
    setEnvForTesting({ TRUECALLER_CLIENT_ID_CUSTOMER: 'test-client-customer', TRUECALLER_CLIENT_ID_WORKER: 'test-client-worker' });
    setTruecallerClientForTesting(fake);
    await setFlag(TRUECALLER_FLAG, true);
    await setFlag(STEP_UP_FLAG, false);
  });
  afterEach(() => { setTruecallerClientForTesting(null); });
  afterAll(async () => {
    resetEnvForTesting();
    if (saved.cooldown === undefined) delete process.env.TEST_DISABLE_OTP_COOLDOWN; else process.env.TEST_DISABLE_OTP_COOLDOWN = saved.cooldown;
    if (saved.multiplier === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER; else process.env.TEST_RATE_LIMIT_MULTIPLIER = saved.multiplier;
    const found = await prisma.user.findMany({ where: { phone: { startsWith: `+9173${tag}` } }, select: { id: true } });
    const ids = found.map((u) => u.id);
    await prisma.stepUpProof.deleteMany({ where: { userId: { in: ids } } });
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: { in: ids } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: ids } }, { entityId: { in: ids } }] } });
    await prisma.rateLimitRecord.deleteMany({ where: { OR: [{ key: { startsWith: 'tc:' } }, { key: { startsWith: 'su:' } }, { key: { contains: `9173${tag}` } }] } });
    await prisma.otpVerification.deleteMany({ where: { phone: { startsWith: `+9173${tag}` } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.address.deleteMany({ where: { customer: { userId: { in: ids } } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } }).catch(() => {});
    await prisma.featureFlag.deleteMany({ where: { key: { in: [TRUECALLER_FLAG, STEP_UP_FLAG] } } });
    await app.close();
    await prisma.$disconnect();
  });

  describe('professional sessions', () => {
    it('"sign out other devices" keeps the app that asked signed in', async () => {
      const first = await loginOtp('worker', '33', { id: 'device-aaaaaaab-1' });
      const second = await loginOtp('worker', '33', { id: 'device-aaaaaaac-2' });
      const res = await send('POST', '/api/v1/worker/account/sessions/revoke-others', {}, auth(second.token));
      expect(res.statusCode, res.body).toBe(200);
      expect((await send('GET', '/api/v1/worker/account/sessions', undefined, auth(second.token))).statusCode).toBe(200);
      expect((await send('GET', '/api/v1/worker/account/sessions', undefined, auth(first.token))).statusCode).toBe(401);
    });
  });

  describe('customer sessions', () => {
    it('lists only the person\'s own sessions with device names, marks the current one, and ends one on request', async () => {
      const phoneA = await loginOtp('customer', '01', { id: 'device-aaaaaaaa-1', label: 'Pixel 8 (Android 15)' });
      const tablet = await loginOtp('customer', '01', { id: 'device-bbbbbbbb-2', label: 'Tab S9' });
      const stranger = await loginOtp('customer', '02', { id: 'device-cccccccc-3' });

      const list = await send('GET', '/api/v1/customer/sessions', undefined, auth(phoneA.token));
      expect(list.statusCode, list.body).toBe(200);
      const rows = list.json().data as Array<{ sessionId: string; deviceLabel: string; current: boolean }>;
      expect(rows.map((r) => r.deviceLabel).sort()).toEqual(['Pixel 8 (Android 15)', 'Tab S9']);
      expect(rows.find((r) => r.current)?.sessionId).toBe(phoneA.sid);
      expect(JSON.stringify(rows)).not.toContain(stranger.sid);
      expect(JSON.stringify(rows)).not.toContain('tokenHash');

      // Someone else's session cannot be ended: it looks like it does not exist, and stays alive
      const foreign = await send('POST', '/api/v1/customer/sessions/revoke', { sessionId: stranger.sid }, auth(phoneA.token));
      expect([foreign.statusCode, foreign.json().error?.code]).toEqual([404, 'NOT_FOUND']);
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(stranger.token))).statusCode).toBe(200);

      const ended = await send('POST', '/api/v1/customer/sessions/revoke', { sessionId: tablet.sid }, auth(phoneA.token));
      expect(ended.statusCode, ended.body).toBe(200);
      const after = await send('GET', '/api/v1/customer/sessions', undefined, auth(tablet.token));
      expect([after.statusCode, after.json().error?.code]).toEqual([401, 'SESSION_ENDED']);
      expect((await refresh(tablet)).statusCode).toBe(401);
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(phoneA.token))).statusCode).toBe(200);
      expect(await actions(phoneA.userId, 'SESSION_REVOKED')).toBe(1);
    });

    it('"sign out everywhere else" keeps the current session only', async () => {
      const one = await loginOtp('customer', '03', { id: 'device-dddddddd-1' });
      const two = await loginOtp('customer', '03', { id: 'device-eeeeeeee-2' });
      const res = await send('POST', '/api/v1/customer/sessions/revoke-others', {}, auth(two.token));
      expect([res.statusCode, res.json().data?.ended]).toEqual([200, 1]);
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(one.token))).statusCode).toBe(401);
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(two.token))).statusCode).toBe(200);
    });

    it('stores the device on the session and keeps the same session through refreshes', async () => {
      const login = await loginOtp('customer', '04', { id: 'device-ffffffff-1', label: '  Pixel <b>8</b>\n' });
      const row = await prisma.refreshToken.findFirstOrThrow({ where: { userId: login.userId, isRevoked: false } });
      expect([row.deviceId, row.deviceLabel, row.clientKind, row.sessionId]).toEqual(['device-ffffffff-1', 'Pixel b 8 /b', 'app', login.sid]);
      const next = await refresh(login, 'device-ffffffff-1');
      expect(next.statusCode, next.body).toBe(200);
      const sid = JSON.parse(Buffer.from(next.json().data.accessToken.split('.')[1], 'base64url').toString()).sid;
      expect(sid).toBe(login.sid);
      expect(await prisma.refreshToken.count({ where: { userId: login.userId, isRevoked: false, sessionId: login.sid } })).toBe(1);
    });
  });

  describe('older sessions made before this change', () => {
    it('"sign out everywhere else" also ends sessions that have no session id, and the 90 days count from creation', async () => {
      const current = await loginOtp('customer', '30', { id: 'device-yyyyyyyy-1' });
      const legacy = await prisma.refreshToken.create({
        data: { userId: current.userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000) }
      });
      const res = await send('POST', '/api/v1/customer/sessions/revoke-others', {}, auth(current.token));
      expect([res.statusCode, res.json().data?.ended]).toEqual([200, 1]);
      expect(await prisma.refreshToken.count({ where: { id: legacy.id } })).toBe(0);
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(current.token))).statusCode).toBe(200);
    });

    it('an old session with no verification time still ends 90 days after it was made, across refreshes', async () => {
      const login = await loginOtp('customer', '31');
      await prisma.refreshToken.updateMany({ where: { userId: login.userId }, data: { verifiedAt: null, createdAt: new Date(Date.now() - 100 * 86400_000) } });
      const res = await refresh(login);
      expect([res.statusCode, res.json().error?.code]).toEqual([401, 'REVERIFY_REQUIRED']);
    });
  });

  describe('remembered device', () => {
    it('a refresh from another device asks for a new sign-in and ends that session', async () => {
      const login = await loginOtp('customer', '05', { id: 'device-gggggggg-1' });
      const stolen = await refresh(login, 'device-hhhhhhhh-9');
      expect([stolen.statusCode, stolen.json().error?.code]).toEqual([401, 'REVERIFY_REQUIRED']);
      expect((await refresh(login, 'device-gggggggg-1')).statusCode).toBe(401);
      expect(await actions(login.userId, 'SESSION_REVERIFY_REQUIRED')).toBe(1);
    });

    it('a refresh with no device id is treated as a new device when the session had one', async () => {
      const login = await loginOtp('customer', '06', { id: 'device-iiiiiiii-1' });
      expect((await refresh(login)).json().error?.code).toBe('REVERIFY_REQUIRED');
    });

    it('carries on within 90 days and asks for a new sign-in after', async () => {
      const young = await loginOtp('customer', '07', { id: 'device-jjjjjjjj-1' });
      await prisma.refreshToken.updateMany({ where: { userId: young.userId }, data: { verifiedAt: new Date(Date.now() - 89 * 86400_000) } });
      expect((await refresh(young, 'device-jjjjjjjj-1')).statusCode).toBe(200);

      const old = await loginOtp('customer', '08', { id: 'device-kkkkkkkk-1' });
      await prisma.refreshToken.updateMany({ where: { userId: old.userId }, data: { verifiedAt: new Date(Date.now() - 91 * 86400_000) } });
      const res = await refresh(old, 'device-kkkkkkkk-1');
      expect([res.statusCode, res.json().error?.code]).toEqual([401, 'REVERIFY_REQUIRED']);
    });
  });

  describe('step-up with the flag OFF', () => {
    it('changes nothing: bank details save without a proof and the step-up endpoints are not there', async () => {
      const worker = await loginOtp('worker', '10', { id: 'device-llllllll-1' });
      const res = await addUpi(worker);
      expect(res.statusCode, res.body).toBeLessThan(300);
      const start = await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose: 'BANK' }, auth(worker.token));
      expect([start.statusCode, start.json().error?.code]).toEqual([404, 'STEP_UP_UNAVAILABLE']);
    });
  });

  describe('step-up with the flag ON', () => {
    beforeEach(async () => { await setFlag(STEP_UP_FLAG, true); });

    it('refuses bank details without a proof, accepts one proof once, and logs both', async () => {
      const worker = await loginOtp('worker', '11', { id: 'device-mmmmmmmm-1' });
      const denied = await addUpi(worker);
      expect([denied.statusCode, denied.json().error?.code]).toEqual([403, 'STEP_UP_REQUIRED']);

      const proof = await proofOf(worker, '11', 'BANK');
      const ok = await addUpi(worker, proof);
      expect(ok.statusCode, ok.body).toBeLessThan(300);
      const reused = await addUpi(worker, proof);
      expect([reused.statusCode, reused.json().error?.code]).toEqual([403, 'STEP_UP_INVALID']);
      expect(await actions(worker.userId, 'STEP_UP_ISSUED')).toBe(1);
      expect(await actions(worker.userId, 'STEP_UP_CONSUMED')).toBe(1);
      expect(await actions(worker.userId, 'STEP_UP_DENIED')).toBeGreaterThanOrEqual(2);
      const stored = await prisma.stepUpProof.findFirstOrThrow({ where: { userId: worker.userId } });
      expect(stored.tokenHash).not.toBe(proof);
    });

    it('a proof is for one purpose only', async () => {
      const worker = await loginOtp('worker', '12', { id: 'device-nnnnnnnn-1' });
      const payoutProof = await proofOf(worker, '12', 'PAYOUT');
      const res = await addUpi(worker, payoutProof);
      expect([res.statusCode, res.json().error?.code]).toEqual([403, 'STEP_UP_INVALID']);
      const payout = await send('POST', '/api/v1/worker/payouts/request', { amountPaise: 100 }, auth(worker.token, { 'x-step-up-proof': 'x'.repeat(30) }));
      expect(payout.json().error?.code).toBe('STEP_UP_INVALID');
    });

    it('an expired proof is refused', async () => {
      const worker = await loginOtp('worker', '13', { id: 'device-oooooooo-1' });
      const proof = await proofOf(worker, '13', 'BANK');
      await prisma.stepUpProof.updateMany({ where: { userId: worker.userId }, data: { expiresAt: new Date(Date.now() - 1000) } });
      expect((await addUpi(worker, proof)).json().error?.code).toBe('STEP_UP_INVALID');
    });

    it('another person\'s proof, or the same person\'s proof from another session, is refused', async () => {
      const first = await loginOtp('worker', '14', { id: 'device-pppppppp-1' });
      const other = await loginOtp('worker', '15', { id: 'device-qqqqqqqq-1' });
      const otherProof = await proofOf(other, '15', 'BANK');
      expect((await addUpi(first, otherProof)).json().error?.code).toBe('STEP_UP_INVALID');

      const second = await loginOtp('worker', '14', { id: 'device-rrrrrrrr-2' });
      const secondProof = await proofOf(second, '14', 'BANK');
      expect((await addUpi(first, secondProof)).json().error?.code).toBe('STEP_UP_INVALID');
      // ...and the proof still works where it belongs
      expect((await addUpi(second, secondProof)).statusCode).toBeLessThan(300);
    });

    it('lets exactly one of many parallel requests use a proof', async () => {
      const worker = await loginOtp('worker', '16', { id: 'device-ssssssss-1' });
      const proof = await proofOf(worker, '16', 'BANK');
      const results = await Promise.all(Array.from({ length: 8 }, () => addUpi(worker, proof)));
      const passed = results.filter((r) => r.statusCode < 300 || r.json().error?.code !== 'STEP_UP_INVALID');
      expect(passed).toHaveLength(1);
      expect(await prisma.stepUpProof.count({ where: { userId: worker.userId, consumedAt: { not: null } } })).toBe(1);
    }, 60000);

    it('a proof must come from the account\'s own number, state is single use and tied to its purpose', async () => {
      const worker = await loginOtp('worker', '17', { id: 'device-tttttttt-1' });
      profile = { sub: 'tc', phone_number: digits('18'), phone_number_country_code: 'IN', phone_number_verified: true };
      const state = (await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose: 'BANK' }, auth(worker.token))).json().data.state;
      const body = (purpose: string) => ({ purpose, state, authorizationCode: 'mock-code-123456', codeVerifier: crypto.randomBytes(32).toString('base64url') });
      // A state asked for BANK cannot be spent on PAYOUT
      const wrongPurpose = await send('POST', '/api/v1/auth/step-up/truecaller/verify', body('PAYOUT'), auth(worker.token));
      expect([wrongPurpose.statusCode, wrongPurpose.json().error?.code]).toEqual([400, 'INVALID_STATE']);
      // Another number than the account's own
      const state2 = (await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose: 'BANK' }, auth(worker.token))).json().data.state;
      const mismatch = await send('POST', '/api/v1/auth/step-up/truecaller/verify', { ...body('BANK'), state: state2 }, auth(worker.token));
      expect([mismatch.statusCode, mismatch.json().error?.code]).toEqual([403, 'STEP_UP_NUMBER_MISMATCH']);
      // That state is spent now
      const replay = await send('POST', '/api/v1/auth/step-up/truecaller/verify', { ...body('BANK'), state: state2 }, auth(worker.token));
      expect(replay.json().error?.code).toBe('INVALID_STATE');
      // An unverified number never counts
      profile = { sub: 'tc', phone_number: digits('17'), phone_number_country_code: 'IN', phone_number_verified: false };
      const state3 = (await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose: 'BANK' }, auth(worker.token))).json().data.state;
      const unverified = await send('POST', '/api/v1/auth/step-up/truecaller/verify', { ...body('BANK'), state: state3 }, auth(worker.token));
      expect(unverified.json().error?.code).toBe('STEP_UP_NUMBER_MISMATCH');
      expect(await prisma.stepUpProof.count({ where: { userId: worker.userId } })).toBe(0);
    });

    it('an OTP to the account\'s own number can confirm too, and a wrong OTP cannot', async () => {
      const worker = await loginOtp('worker', '19', { id: 'device-uuuuuuuu-1' });
      const req = await send('POST', '/api/v1/auth/step-up/otp/request', { purpose: 'PAYOUT' }, auth(worker.token));
      expect(req.statusCode, req.body).toBe(200);
      const wrong = await send('POST', '/api/v1/auth/step-up/otp/verify', { purpose: 'PAYOUT', otp: '000000' }, auth(worker.token));
      expect(wrong.statusCode).toBe(400);
      const ok = await send('POST', '/api/v1/auth/step-up/otp/verify', { purpose: 'PAYOUT', otp: getTestOtp(phone('19')) }, auth(worker.token));
      expect(ok.statusCode, ok.body).toBe(200);
      expect(ok.json().data.proof).toBeTruthy();
    });

    it('a browser session can never confirm or use these actions', async () => {
      const worker = await loginOtp('worker', '20', { id: 'device-vvvvvvvv-1' });
      const webSid = crypto.randomUUID();
      await prisma.refreshToken.create({ data: { userId: worker.userId, tokenHash: crypto.randomBytes(16).toString('hex'), expiresAt: new Date(Date.now() + 86400_000), sessionId: webSid, clientKind: 'web', verifiedAt: new Date() } });
      const webToken = signJwt({ userId: worker.userId, role: 'WORKER', sid: webSid, ck: 'web' }, getEnv().JWT_SECRET, 900);
      // Since the browser-session allowlist (qr-web-login) the refusal comes earlier, as WEB_SESSION_RESTRICTED; still a 403 and still nothing issued
      const start = await send('POST', '/api/v1/auth/step-up/truecaller/state', { purpose: 'BANK' }, auth(webToken));
      expect([start.statusCode, start.json().error?.code]).toEqual([403, 'WEB_SESSION_RESTRICTED']);
      // Even a proof earned in the app is no use from the browser
      const appProof = await proofOf(worker, '20', 'BANK');
      const res = await addUpi({ ...worker, token: webToken }, appProof);
      expect([res.statusCode, res.json().error?.code]).toEqual([403, 'WEB_SESSION_RESTRICTED']);
    });

    it('the professional\'s permanent deletion request is guarded too', async () => {
      const worker = await loginOtp('worker', '32', { id: 'device-zzzzzzzz-1' });
      const res = await send('POST', '/api/v1/worker/account/deletion-request', {}, auth(worker.token));
      expect([res.statusCode, res.json().error?.code]).toEqual([403, 'STEP_UP_REQUIRED']);
      expect(await prisma.user.count({ where: { id: worker.userId, isActive: true } })).toBe(1);
    });

    it('protects account deletion and the professional\'s deactivation too', async () => {
      const customer = await loginOtp('customer', '21', { id: 'device-wwwwwwww-1' });
      const del = await send('POST', '/api/v1/profile/account/delete', {}, auth(customer.token));
      expect([del.statusCode, del.json().error?.code]).toEqual([403, 'STEP_UP_REQUIRED']);
      const worker = await loginOtp('worker', '22', { id: 'device-xxxxxxxx-1' });
      const deact = await send('POST', '/api/v1/worker/account/deactivate', {}, auth(worker.token));
      expect([deact.statusCode, deact.json().error?.code]).toEqual([403, 'STEP_UP_REQUIRED']);
    });

    // Keep this last: building a second app points the shared controllers at its database client
    it('when the flag cannot be read the guarded action stops with 503 and nothing is saved', async () => {
      const worker = await loginOtp('worker', '34', { id: 'device-aaaaaaad-1' });
      // The same app, but a database that fails when asked about the flag
      const broken = new Proxy(prisma, {
        get(target, prop) {
          if (prop === 'featureFlag') {
            return { ...(target.featureFlag as object), findUnique: async () => { throw new Error('connection lost'); } };
          }
          const value = Reflect.get(target, prop, target);
          return typeof value === 'function' ? value.bind(target) : value;
        }
      }) as PrismaClient;
      const failing = buildApp(broken);
      await failing.ready();
      try {
        const res = await failing.inject({
          method: 'POST', url: '/api/v1/worker/payments/methods',
          payload: { type: 'UPI', details: `t${tag}down@upi` },
          headers: { 'x-forwarded-for': ip(), authorization: `Bearer ${worker.token}` }
        });
        expect([res.statusCode, res.json().error?.code], res.body).toEqual([503, 'SERVICE_UNAVAILABLE']);
        expect(res.body).not.toMatch(/connection lost|prisma/i);
      } finally {
        await failing.close();
      }
      expect(await prisma.workerPaymentMethod.count({ where: { workerId: worker.userId } })).toBe(0);
    });
  });
});
