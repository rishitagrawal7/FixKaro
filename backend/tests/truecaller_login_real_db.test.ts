import crypto from 'node:crypto';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import {
  TRUECALLER_FLAG, TruecallerClient, TruecallerError, TruecallerUserInfo, issueState, setTruecallerClientForTesting
} from '../src/services/truecaller.service.js';

/** Truecaller 1-tap login on the real database; only Truecaller's own servers are replaced. */
describe('Truecaller login', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-6);
  const phone = (n: string) => `+9170${tag}${n}`;                      // +91, then 70 + 6 digits + 2 = 10 digits
  const digits = (n: string) => phone(n).slice(1);                     // 9170xxxxxxxx (what Truecaller returns)
  const createdUsers: string[] = [];
  let app: FastifyInstance;

  const ACCESS_TOKEN = 'mock-access-token-' + crypto.randomBytes(8).toString('hex');
  const CODE = 'mock-auth-code-' + crypto.randomBytes(8).toString('hex');
  const VERIFIER = crypto.randomBytes(32).toString('base64url'); // 43 chars
  let profile: TruecallerUserInfo = {};
  let exchangeResult: 'OK' | 'REJECTED' | 'UNAVAILABLE' = 'OK';
  const calls = { exchange: 0, userinfo: 0 };
  const fake: TruecallerClient = {
    async exchangeCode() {
      calls.exchange++;
      if (exchangeResult !== 'OK') throw new TruecallerError(exchangeResult);
      return { accessToken: ACCESS_TOKEN };
    },
    async fetchUserInfo(token) {
      calls.userinfo++;
      expect(token).toBe(ACCESS_TOKEN);
      return profile;
    }
  };

  const flag = (enabled: boolean) => prisma.featureFlag.upsert({
    where: { key: TRUECALLER_FLAG }, update: { enabled }, create: { key: TRUECALLER_FLAG, enabled, label: 'Login with Truecaller', category: 'FEATURE' }
  });
  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const post = (url: string, payload: object, from = ip()) =>
    app.inject({ method: 'POST', url, payload, headers: { 'x-forwarded-for': from } });
  const path = (who: 'customer' | 'worker', step: 'state' | 'verify') =>
    who === 'customer' ? `/api/v1/auth/truecaller/${step}` : `/api/v1/worker/auth/truecaller/${step}`;
  const freshState = async (who: 'customer' | 'worker' = 'customer', from?: string) =>
    (await post(path(who, 'state'), {}, from)).json().data.state as string;
  const login = async (who: 'customer' | 'worker', state: string, from?: string, extra: object = {}) =>
    post(path(who, 'verify'), { authorizationCode: CODE, state, codeVerifier: VERIFIER, ...extra }, from);
  const verified = (n: string, more: Partial<TruecallerUserInfo> = {}) => {
    profile = { sub: 'tc-sub', phone_number: digits(n), phone_number_country_code: 'IN', phone_number_verified: true, ...more };
  };
  const remember = async (n: string) => {
    const user = await prisma.user.findUnique({ where: { phone: phone(n) } });
    if (user) createdUsers.push(user.id);
    return user;
  };

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();
  });

  beforeEach(async () => {
    resetEnvForTesting();
    setEnvForTesting({ TRUECALLER_CLIENT_ID_CUSTOMER: 'test-client-customer', TRUECALLER_CLIENT_ID_WORKER: 'test-client-worker' });
    setTruecallerClientForTesting(fake);
    await flag(true);
    exchangeResult = 'OK';
    calls.exchange = 0; calls.userinfo = 0;
    profile = {};
  });

  afterEach(() => { setTruecallerClientForTesting(null); });

  afterAll(async () => {
    resetEnvForTesting();
    const ids = [...new Set(createdUsers)];
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: ids } }, { action: { startsWith: 'TRUECALLER_LOGIN' }, createdAt: { gt: new Date(Date.now() - 3600000) } }] } });
    await prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'tc:' } } });
    await prisma.featureFlag.deleteMany({ where: { key: TRUECALLER_FLAG } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('signs a customer in with the number Truecaller verified, and the tokens work', async () => {
    verified('01');
    const res = await login('customer', await freshState());
    expect(res.statusCode, res.body).toBe(200);
    const { user, tokens } = res.json().data;
    expect(user).toMatchObject({ phone: phone('01'), role: 'CUSTOMER' });
    createdUsers.push(user.id);
    const me = await app.inject({ method: 'GET', url: '/api/v1/profile', headers: { authorization: `Bearer ${tokens.accessToken}` } });
    expect(me.statusCode, me.body).toBe(200);
    const audit = await prisma.auditLog.findFirstOrThrow({ where: { action: 'TRUECALLER_LOGIN_SUCCEEDED', entityId: user.id } });
    expect(JSON.stringify(audit.newState)).not.toContain(CODE);
    expect(JSON.stringify(audit.newState)).not.toContain(phone('01'));
    // Like the OTP sign-up, the terms the person accepted on this screen are on record
    expect(await prisma.auditLog.count({ where: { action: 'TERMS_CONSENT', actorId: user.id } })).toBe(1);
  });

  it('is the same account as the OTP login for that number', async () => {
    const existing = await prisma.user.create({ data: { phone: phone('02'), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Existing', referralCode: `TC${tag}2` } } } });
    createdUsers.push(existing.id);
    verified('02');
    const res = await login('customer', await freshState());
    expect(res.json().data.user.id).toBe(existing.id);
  });

  it('never takes the phone number from the app', async () => {
    verified('03');
    const res = await login('customer', await freshState(), undefined, { phone: phone('99') });
    expect(res.statusCode).toBe(400);
    expect(await prisma.user.count({ where: { phone: { in: [phone('99'), phone('03')] } } })).toBe(0);
    expect(calls.exchange).toBe(0);
  });

  it('signs a worker in through the worker endpoints, with the same rules as the OTP login', async () => {
    verified('04');
    const res = await login('worker', await freshState('worker'));
    expect(res.statusCode, res.body).toBe(200);
    expect(res.json().data.user).toMatchObject({ phone: phone('04'), role: 'WORKER' });
    expect(res.json().data.isRegistered).toBe(false);
    createdUsers.push(res.json().data.user.id);
    // Signing in again finds the same worker
    const again = await login('worker', await freshState('worker'));
    expect(again.json().data.user.id).toBe(res.json().data.user.id);

    // A suspended worker cannot sign in, by Truecaller or by anything else
    const suspended = await prisma.user.create({
      data: { phone: phone('05'), role: 'WORKER', workerProfile: { create: { fullName: 'Suspended', verificationStatus: 'SUSPENDED', accountStatus: 'SUSPENDED', selectedServices: [] } } }
    });
    createdUsers.push(suspended.id);
    verified('05');
    const refused = await login('worker', await freshState('worker'));
    expect([refused.statusCode, refused.json().error.code]).toEqual([403, 'WORKER_SUSPENDED']);
    expect(refused.body).not.toContain('accessToken');
  });

  it('refuses a number Truecaller does not mark as verified', async () => {
    for (const info of [{ phone_number_verified: false }, { phone_number_verified: undefined }, { phone_number: undefined }] as Partial<TruecallerUserInfo>[]) {
      verified('06', info);
      const res = await login('customer', await freshState());
      expect(res.statusCode, JSON.stringify(info)).toBe(401);
    }
    expect(await prisma.user.count({ where: { phone: phone('06') } })).toBe(0);
  });

  it('refuses a state that is wrong, from the other app, expired or already used', async () => {
    verified('07');
    const good = await freshState();
    const tampered = good.slice(0, -3) + (good.endsWith('aaa') ? 'bbb' : 'aaa');
    const expired = issueState('CUSTOMER', Date.now() - 10 * 60000);
    const forWorker = await freshState('worker');
    for (const bad of ['x'.repeat(30), tampered, expired, forWorker]) {
      const res = await login('customer', bad);
      expect(res.statusCode, bad).toBe(400);
      expect(res.json().error.code).toBe('INVALID_STATE');
    }
    expect(calls.exchange).toBe(0);
    expect((await login('customer', good)).statusCode).toBe(200);
    const replay = await login('customer', good);
    expect([replay.statusCode, replay.json().error.code]).toEqual([400, 'INVALID_STATE']);
    expect(calls.exchange).toBe(1);
    await remember('07');
  });

  it('lets one state through once even when sent ten times at once', async () => {
    verified('08');
    const state = await freshState();
    const results = await Promise.all(Array.from({ length: 10 }, () => login('customer', state)));
    expect(results.filter((r) => r.statusCode === 200)).toHaveLength(1);
    expect(calls.exchange).toBe(1);
    await remember('08');
  });

  it('says so when Truecaller rejects the code or cannot be reached', async () => {
    verified('09');
    exchangeResult = 'REJECTED';
    const rejected = await login('customer', await freshState());
    expect([rejected.statusCode, rejected.json().error.code]).toEqual([401, 'TRUECALLER_VERIFICATION_FAILED']);
    exchangeResult = 'UNAVAILABLE';
    const down = await login('customer', await freshState());
    expect([down.statusCode, down.json().error.code]).toEqual([503, 'TRUECALLER_UNAVAILABLE']);
    expect(await prisma.user.count({ where: { phone: phone('09') } })).toBe(0);
    expect(await prisma.auditLog.count({ where: { action: 'TRUECALLER_LOGIN_FAILED' } })).toBeGreaterThan(0);
  });

  it('is not there while the flag is off, or while the app has no client ID', async () => {
    verified('10');
    const state = await freshState();
    await flag(false);
    for (const who of ['customer', 'worker'] as const) {
      for (const step of ['state', 'verify'] as const) {
        const res = step === 'state' ? await post(path(who, 'state'), {}) : await login(who, state);
        expect([res.statusCode, res.json().error.code], `${who} ${step}`).toEqual([404, 'LOGIN_METHOD_UNAVAILABLE']);
      }
    }
    await flag(true);
    setEnvForTesting({ TRUECALLER_CLIENT_ID_CUSTOMER: '' });
    expect((await post(path('customer', 'state'), {})).json().error.code).toBe('LOGIN_METHOD_UNAVAILABLE');
    expect(calls.exchange).toBe(0);
  });

  it('keeps admin and staff out, like the OTP login', async () => {
    for (const [n, role] of [['11', 'ADMIN'], ['12', 'STAFF']] as const) {
      const staff = await prisma.user.create({ data: { phone: phone(n), role } });
      createdUsers.push(staff.id);
      verified(n);
      const res = await login('customer', await freshState());
      expect([res.statusCode, res.json().error.code], role).toEqual([403, 'ADMIN_LOGIN_REQUIRED']);
      expect(res.body).not.toContain('accessToken');
      const asWorker = await login('worker', await freshState('worker'));
      expect(asWorker.statusCode, role).toBe(403);
      expect(await prisma.refreshToken.count({ where: { userId: staff.id } })).toBe(0);
    }
  });

  it('limits attempts per address and per number', async () => {
    const address = ip();
    const state = await freshState('customer', address);
    const codes: number[] = [];
    for (let i = 0; i < 21; i++) codes.push((await login('customer', state, address)).statusCode);
    expect(codes.slice(0, 20).includes(429)).toBe(false);
    expect(codes[20]).toBe(429);

    verified('13');
    const statuses: number[] = [];
    for (let i = 0; i < 11; i++) statuses.push((await login('customer', await freshState())).statusCode);
    expect(statuses.slice(0, 10)).toEqual(Array(10).fill(200));
    expect(statuses[10]).toBe(429);
    await remember('13');
  });

  it('turns every format of an Indian number into +91, and refuses anything else', async () => {
    const n = '14';
    for (const raw of [digits(n), `+${digits(n)}`, digits(n).slice(2)]) {
      verified(n, { phone_number: raw });
      const res = await login('customer', await freshState());
      expect(res.statusCode, raw).toBe(200);
      expect(res.json().data.user.phone).toBe(phone(n));
    }
    await remember(n);
    for (const bad of [{ phone_number: '12345' }, { phone_number: '5551234567' }, { phone_number: digits('15'), phone_number_country_code: 'US' }]) {
      verified('15', bad);
      const res = await login('customer', await freshState());
      expect([res.statusCode, res.json().error.code], JSON.stringify(bad)).toEqual([422, 'UNSUPPORTED_PHONE_NUMBER']);
    }
    expect(await prisma.user.count({ where: { phone: phone('15') } })).toBe(0);
  });

  it('puts no code, verifier, token or state in the logs', async () => {
    const seen: string[] = [];
    const out = vi.spyOn(process.stdout, 'write').mockImplementation((chunk: any) => { seen.push(String(chunk)); return true; });
    const err = vi.spyOn(process.stderr, 'write').mockImplementation((chunk: any) => { seen.push(String(chunk)); return true; });
    const log = vi.spyOn(console, 'log').mockImplementation((...a: any[]) => { seen.push(a.join(' ')); });
    const errLog = vi.spyOn(console, 'error').mockImplementation((...a: any[]) => { seen.push(a.join(' ')); });
    let state = '';
    try {
      verified('16');
      state = await freshState();
      await login('customer', state);
      exchangeResult = 'REJECTED';
      await login('customer', await freshState());
    } finally {
      out.mockRestore(); err.mockRestore(); log.mockRestore(); errLog.mockRestore();
    }
    const everything = seen.join('\n');
    for (const secret of [CODE, VERIFIER, ACCESS_TOKEN, state, digits('16')]) expect(everything).not.toContain(secret);
    await remember('16');
  });
});
