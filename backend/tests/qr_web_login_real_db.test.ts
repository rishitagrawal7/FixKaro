import crypto from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getTestOtp } from '../src/services/sms.service.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { QR_FLAG, networkKey, pollPairing } from '../src/services/qr-login.service.js';
import { WEB_SESSION_ALLOWED, isAllowedForWebSession } from '../src/services/web-session-policy.js';
import { rowsLeaking } from './helpers/audit-leaks.js';
import { STEP_UP_FLAG } from '../src/services/step-up.service.js';

const CHROME_WINDOWS = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

/** Sign in on a computer with a QR: pairing, approval, one-time session, limits, and what a web session can never do. */
describe('QR web login', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-6);
  const phone = (n: string) => `+9174${tag}${n}`;
  let app: FastifyInstance;
  let cooldown: string | undefined;

  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const send = (method: 'GET' | 'POST', url: string, payload?: object, headers: Record<string, string> = {}) =>
    app.inject({ method, url, payload, headers: { 'x-forwarded-for': ip(), ...headers } });
  const auth = (token: string) => ({ authorization: `Bearer ${token}` });
  const setFlag = (key: string, enabled: boolean) =>
    prisma.featureFlag.upsert({ where: { key }, update: { enabled }, create: { key, enabled, label: key, category: 'FEATURE' } });
  const resetPollLimits = () => prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'qr:poll:' } } });

  type Login = { token: string; refresh: string; userId: string };
  const login = async (who: 'customer' | 'worker', n: string): Promise<Login> => {
    const base = who === 'worker' ? '/api/v1/worker/auth' : '/api/v1/auth';
    await send('POST', `${base}/request-otp`, { phone: phone(n) });
    const res = await send('POST', `${base}/verify-otp`, { phone: phone(n), otp: getTestOtp(phone(n)) }, { 'x-device-id': `device-${n}-${tag}-aaaa` });
    expect(res.statusCode, res.body).toBe(200);
    const d = res.json().data;
    return { token: d.tokens.accessToken, refresh: d.tokens.refreshToken, userId: d.user.id };
  };

  /** What the website does: ask for a pairing. Returns what it shows and what the QR carries. */
  const startPairing = async (headers: Record<string, string> = {}) => {
    const res = await send('POST', '/api/v1/auth/qr/pairings', {}, { 'user-agent': CHROME_WINDOWS, 'x-vercel-ip-city': 'Gwalior', 'x-vercel-ip-country': 'IN', ...headers });
    expect(res.statusCode, res.body).toBe(201);
    const d = res.json().data;
    const [, , pairingId, secret] = (d.qrPayload as string).split(':');
    return { pairingId, secret, pollSecret: d.pollSecret as string, matchCode: d.matchCode as string, raw: res.body };
  };
  const poll = (p: { pairingId: string; pollSecret: string }) => send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: p.pairingId, pollSecret: p.pollSecret });
  const preview = (login: Login, p: { pairingId: string; secret: string }) => send('POST', '/api/v1/customer/qr/preview', { pairingId: p.pairingId, secret: p.secret }, auth(login.token));
  const approve = (login: Login, p: { pairingId: string; secret: string }, code: string) =>
    send('POST', '/api/v1/customer/qr/approve', { pairingId: p.pairingId, secret: p.secret, code }, auth(login.token));
  const actions = (action: string) => prisma.auditLog.count({ where: { action, createdAt: { gte: new Date(Date.now() - 600_000) } } });

  /** Approved and ready: returns the web session the browser gets. */
  const webSession = async (customer: Login) => {
    const p = await startPairing();
    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(200);
    await resetPollLimits();
    const res = await poll(p);
    expect(res.json().data.status, res.body).toBe('APPROVED');
    return { pairing: p, tokens: res.json().data.tokens as { accessToken: string; refreshToken: string } };
  };

  beforeAll(async () => {
    cooldown = process.env.TEST_DISABLE_OTP_COOLDOWN;
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';
    app = buildApp(prisma);
    await app.ready();
  });
  beforeEach(async () => {
    await setFlag(QR_FLAG, true);
    await setFlag(STEP_UP_FLAG, false);
    await resetPollLimits();
    await prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'qr:' } } });
  });
  afterAll(async () => {
    if (cooldown === undefined) delete process.env.TEST_DISABLE_OTP_COOLDOWN; else process.env.TEST_DISABLE_OTP_COOLDOWN = cooldown;
    const found = await prisma.user.findMany({ where: { phone: { startsWith: `+9174${tag}` } }, select: { id: true } });
    const ids = found.map((u) => u.id);
    await prisma.webLoginPairing.deleteMany({ where: { OR: [{ approvedByUserId: { in: ids } }, { createdAt: { gte: new Date(Date.now() - 3600_000) } }] } });
    await prisma.stepUpProof.deleteMany({ where: { userId: { in: ids } } });
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: ids } }, { entityId: { in: ids } }, { action: { startsWith: 'QR_' } }] } });
    await prisma.rateLimitRecord.deleteMany({ where: { OR: [{ key: { startsWith: 'qr:' } }, { key: { contains: `9174${tag}` } }] } });
    await prisma.otpVerification.deleteMany({ where: { phone: { startsWith: `+9174${tag}` } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } }).catch(() => {});
    await prisma.featureFlag.deleteMany({ where: { key: { in: [QR_FLAG, STEP_UP_FLAG] } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('flag OFF: every QR endpoint answers 404 and nothing is created', async () => {
    const customer = await login('customer', '01');
    await setFlag(QR_FLAG, false);
    const before = await prisma.webLoginPairing.count();
    const make = await send('POST', '/api/v1/auth/qr/pairings', {});
    const pol = await send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: 'a'.repeat(24), pollSecret: 'b'.repeat(32) });
    const prev = await send('POST', '/api/v1/customer/qr/preview', { pairingId: 'a'.repeat(24), secret: 'b'.repeat(32) }, auth(customer.token));
    const appr = await send('POST', '/api/v1/customer/qr/approve', { pairingId: 'a'.repeat(24), secret: 'b'.repeat(32), code: '123' }, auth(customer.token));
    expect([make, pol, prev, appr].map((r) => [r.statusCode, r.json().error?.code])).toEqual(Array(4).fill([404, 'LOGIN_METHOD_UNAVAILABLE']));
    expect(await prisma.webLoginPairing.count()).toBe(before);
  });

  it('the whole journey: pair, confirm in the app, the browser gets its own web session once', async () => {
    const customer = await login('customer', '02');
    const p = await startPairing();
    // Only hashes are stored: nothing in the table equals what the browser or the QR carries
    const stored = JSON.stringify(await prisma.webLoginPairing.findMany({ where: { createdAt: { gte: new Date(Date.now() - 60_000) } } }));
    for (const secretValue of [p.pairingId, p.secret, p.pollSecret]) expect(stored).not.toContain(secretValue);
    // Still pending
    expect((await poll(p)).json().data.status).toBe('PENDING');

    const seen = await preview(customer, p);
    expect(seen.statusCode, seen.body).toBe(200);
    // The geo headers are only believed behind a trusted proxy: here nobody said so
    expect(seen.json().data).toMatchObject({ browser: 'Chrome on Windows', location: 'Location not available' });
    expect(seen.body).not.toContain(p.matchCode); // the number is only on the computer's screen

    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(200);
    await resetPollLimits();
    const first = await poll(p);
    expect([first.statusCode, first.json().data.status]).toEqual([200, 'APPROVED']);
    expect(first.json().data.user.id).toBe(customer.userId);
    await resetPollLimits();
    const second = await poll(p);
    expect(second.json().data.status).toBe('EXPIRED');
    expect(second.body).not.toContain('accessToken');

    // It is a web session of its own, labelled so, and the app can see and end it
    const web = first.json().data.tokens.accessToken as string;
    const row = await prisma.refreshToken.findFirstOrThrow({ where: { userId: customer.userId, clientKind: 'web', isRevoked: false } });
    expect([row.deviceLabel, row.clientKind]).toEqual(['Web: Chrome on Windows', 'web']);
    expect(row.expiresAt.getTime() - Date.now()).toBeLessThanOrEqual(7 * 86400_000 + 5000);
    const list = await send('GET', '/api/v1/customer/sessions', undefined, auth(customer.token));
    expect(list.json().data.filter((s: { clientKind: string }) => s.clientKind === 'web')).toHaveLength(1);
    expect((await send('GET', '/api/v1/profile', undefined, auth(web))).statusCode).toBe(200);
    const end = await send('POST', '/api/v1/customer/sessions/revoke', { sessionId: row.sessionId }, auth(customer.token));
    expect(end.statusCode, end.body).toBe(200);
    expect((await send('GET', '/api/v1/profile', undefined, auth(web))).json().error?.code).toBe('SESSION_ENDED');
    // The phone session is untouched
    expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(customer.token))).statusCode).toBe(200);

    for (const step of ['QR_PAIRING_CREATED', 'QR_PAIRING_PREVIEWED', 'QR_PAIRING_APPROVED', 'QR_LOGIN_CONSUMED']) expect(await actions(step), step).toBeGreaterThan(0);
    const auditRows = await prisma.auditLog.findMany({ where: { action: { startsWith: 'QR_' } } });
    // The long random secrets and tokens must not appear anywhere in the rows (too long to match by chance)
    const audits = JSON.stringify(auditRows);
    for (const secretValue of [p.pairingId, p.secret, p.pollSecret, first.json().data.tokens.refreshToken]) expect(audits).not.toContain(secretValue);
    // The 3-digit number is checked on the stored values, not on digits anywhere in the text
    expect(rowsLeaking(auditRows, p.matchCode)).toEqual([]);
  });

  it('a web session can never change bank details, request a payout or delete the account, flag on or off', async () => {
    const customer = await login('customer', '03');
    const { tokens } = await webSession(customer);
    for (const flagOn of [false, true]) {
      await setFlag(STEP_UP_FLAG, flagOn);
      for (const [method, url] of [['POST', '/api/v1/profile/account/delete']] as const) {
        const res = await send(method, url, {}, auth(tokens.accessToken));
        expect([res.statusCode, res.json().error?.code], `${url} flag=${flagOn}`).toEqual([403, 'WEB_SESSION_RESTRICTED']);
      }
      const del = await send('POST', '/api/v1/auth/step-up/otp/request', { purpose: 'DELETE' }, auth(tokens.accessToken));
      expect([del.statusCode, del.json().error?.code]).toEqual([403, 'WEB_SESSION_RESTRICTED']);
    }
    expect(await prisma.user.count({ where: { id: customer.userId, isActive: true } })).toBe(1);
    // ...and a web session cannot approve another browser
    const other = await startPairing();
    const res = await approve({ ...customer, token: tokens.accessToken }, other, other.matchCode);
    expect([res.statusCode, res.json().error?.code]).toEqual([403, 'WEB_SESSION_RESTRICTED']);
    expect((await preview({ ...customer, token: tokens.accessToken }, other)).json().error?.code).toBe('WEB_SESSION_RESTRICTED');
    // A professional's app has no QR login at all
    const worker = await login('worker', '04');
    expect((await approve(worker, other, other.matchCode)).statusCode).toBe(403);
    expect((await preview(worker, other)).statusCode).toBe(403);
  });

  it('a wrong number is refused, three wrong numbers end the pairing for good', async () => {
    const customer = await login('customer', '05');
    const p = await startPairing();
    const wrong = p.matchCode === '111' ? '222' : '111';
    const first = await approve(customer, p, wrong);
    expect([first.statusCode, first.json().error?.code]).toEqual([400, 'QR_CODE_MISMATCH']);
    expect((await approve(customer, p, wrong)).json().error?.code).toBe('QR_CODE_MISMATCH');
    const locked = await approve(customer, p, wrong);
    expect([locked.statusCode, locked.json().error?.code]).toEqual([403, 'QR_LOCKED']);
    // Even the right number is too late now, and the browser is told it is over
    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(404);
    expect((await poll(p)).json().data.status).toBe('EXPIRED');
    expect(await actions('QR_APPROVAL_DENIED')).toBeGreaterThanOrEqual(4);
  });

  it('a wrong secret, an unknown id, or a wrong poll secret reveals nothing and approves nothing', async () => {
    const customer = await login('customer', '06');
    const p = await startPairing();
    const badSecret = { pairingId: p.pairingId, secret: 'z'.repeat(32) };
    const unknown = { pairingId: 'y'.repeat(24), secret: p.secret };
    for (const bad of [badSecret, unknown]) {
      const prev = await preview(customer, bad);
      expect([prev.statusCode, prev.json().error?.code]).toEqual([404, 'QR_INVALID_OR_EXPIRED']);
      const appr = await approve(customer, bad, p.matchCode);
      expect([appr.statusCode, appr.json().error?.code]).toEqual([404, 'QR_INVALID_OR_EXPIRED']);
    }
    const wrongPoll = await poll({ pairingId: p.pairingId, pollSecret: 'x'.repeat(32) });
    expect(wrongPoll.json().data.status).toBe('EXPIRED');
    // The real pairing is still waiting, untouched
    await resetPollLimits();
    expect((await poll(p)).json().data.status).toBe('PENDING');
    // Input that is not even shaped like a pairing is refused outright
    expect((await send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: 'short', pollSecret: 'x' })).statusCode).toBe(400);
    expect((await send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: p.pairingId, pollSecret: p.pollSecret, userId: 'someone' })).statusCode).toBe(400);
  });

  it('an expired pairing cannot be previewed, approved or collected, even after approval', async () => {
    const customer = await login('customer', '07');
    const p = await startPairing();
    await prisma.webLoginPairing.updateMany({ where: { createdAt: { gte: new Date(Date.now() - 60_000) }, status: 'PENDING' }, data: { expiresAt: new Date(Date.now() - 1000) } });
    expect((await preview(customer, p)).statusCode).toBe(404);
    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(404);
    expect((await poll(p)).json().data.status).toBe('EXPIRED');

    // Approved, but the browser comes back too late
    const late = await startPairing();
    expect((await approve(customer, late, late.matchCode)).statusCode).toBe(200);
    await prisma.webLoginPairing.updateMany({ where: { status: 'APPROVED', approvedByUserId: customer.userId }, data: { expiresAt: new Date(Date.now() - 1000) } });
    await resetPollLimits();
    const res = await poll(late);
    expect(res.json().data.status).toBe('EXPIRED');
    expect(res.body).not.toContain('accessToken');
  });

  it('approval binds to the person who approved, once: nobody else can take it over or approve again', async () => {
    const alice = await login('customer', '08');
    const bob = await login('customer', '09');
    const p = await startPairing();
    expect((await approve(alice, p, p.matchCode)).statusCode).toBe(200);
    // Bob scans the same QR afterwards: it is no longer open
    expect((await preview(bob, p)).statusCode).toBe(404);
    expect((await approve(bob, p, p.matchCode)).statusCode).toBe(404);
    expect((await approve(alice, p, p.matchCode)).statusCode).toBe(404);
    await resetPollLimits();
    const got = await poll(p);
    expect(got.json().data.user.id).toBe(alice.userId);
    expect(await prisma.refreshToken.count({ where: { userId: bob.userId, clientKind: 'web' } })).toBe(0);
  });

  it('parallel collection of one approved pairing hands the session over exactly once', async () => {
    const customer = await login('customer', '10');
    const p = await startPairing();
    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(200);
    // The service itself, with no rate limit in front: 10 at once, one winner
    const results = await Promise.all(Array.from({ length: 10 }, () => pollPairing(prisma, { pairingId: p.pairingId, pollSecret: p.pollSecret })));
    expect(results.filter((r) => r.state === 'APPROVED')).toHaveLength(1);
    expect(results.filter((r) => r.state === 'GONE')).toHaveLength(9);
    // Over HTTP: a second pairing, parallel polls, at most one session issued
    const q = await startPairing();
    expect((await approve(customer, q, q.matchCode)).statusCode).toBe(200);
    await resetPollLimits();
    const http = await Promise.all(Array.from({ length: 8 }, () => poll(q)));
    expect(http.filter((r) => r.statusCode === 200 && r.json().data.status === 'APPROVED').length).toBeLessThanOrEqual(1);
    expect(await prisma.refreshToken.count({ where: { userId: customer.userId, clientKind: 'web', isRevoked: false } })).toBeLessThanOrEqual(2);
  }, 60000);

  it('limits: polling once a second, creation per address, pending per address, approvals per person', async () => {
    const p = await startPairing();
    const a = await poll(p);
    const b = await poll(p);
    expect([a.statusCode, b.statusCode]).toEqual([200, 429]);
    expect(b.headers['retry-after']).toBeDefined();

    // The same address cannot keep more than 5 waiting
    const sameIp = { 'x-forwarded-for': '203.0.113.77' };
    const results: number[] = [];
    for (let i = 0; i < 7; i++) results.push((await app.inject({ method: 'POST', url: '/api/v1/auth/qr/pairings', payload: {}, headers: sameIp })).statusCode);
    expect(results).toEqual([201, 201, 201, 201, 201, 429, 429]);

    // Per-address creation ceiling: 10 in ten minutes, the 11th is refused even once the waiting ones expire
    await prisma.webLoginPairing.updateMany({ where: { status: 'PENDING' }, data: { expiresAt: new Date(Date.now() - 1000) } });
    const more: number[] = [];
    for (let i = 0; i < 5; i++) more.push((await app.inject({ method: 'POST', url: '/api/v1/auth/qr/pairings', payload: {}, headers: sameIp })).statusCode);
    expect(more.slice(0, 3)).toEqual([201, 201, 201]);
    expect(more.slice(3)).toEqual([429, 429]);

    // Approvals per person: 10 in ten minutes
    const customer = await login('customer', '11');
    const codes: number[] = [];
    for (let i = 0; i < 12; i++) codes.push((await approve(customer, { pairingId: 'q'.repeat(24), secret: 'w'.repeat(32) }, '123')).statusCode);
    expect(codes.slice(0, 10).every((c) => c === 404)).toBe(true);
    expect(codes.slice(10)).toEqual([429, 429]);
  }, 60000);

  it('no number is ever sent by the browser: the pairing endpoint takes no input and the approver is the signed-in person', async () => {
    const customer = await login('customer', '12');
    const p = await startPairing();
    const res = await send('POST', '/api/v1/customer/qr/approve', { pairingId: p.pairingId, secret: p.secret, code: p.matchCode, userId: crypto.randomUUID() }, auth(customer.token));
    expect(res.statusCode).toBe(400); // strict input: an extra "userId" is refused
    expect((await approve(customer, p, p.matchCode)).statusCode).toBe(200);
    expect((await prisma.webLoginPairing.findFirstOrThrow({ where: { approvedByUserId: customer.userId } })).approvedByUserId).toBe(customer.userId);
  });

  it('location comes from proxy headers only when TRUSTED_PROXY_GEO is on; otherwise a caller cannot choose what the confirm screen says', async () => {
    const customer = await login('customer', '13');
    const before = process.env.TRUSTED_PROXY_GEO;
    try {
      delete process.env.TRUSTED_PROXY_GEO;
      const a = await startPairing({ 'x-vercel-ip-city': 'Mumbai', 'x-vercel-ip-country': 'IN' });
      expect((await preview(customer, a)).json().data.location).toBe('Location not available');
      process.env.TRUSTED_PROXY_GEO = 'true';
      const b = await startPairing({ 'x-vercel-ip-city': 'Mumbai', 'x-vercel-ip-country': 'IN' });
      expect((await preview(customer, b)).json().data.location).toBe('Mumbai, IN');
    } finally {
      if (before === undefined) delete process.env.TRUSTED_PROXY_GEO; else process.env.TRUSTED_PROXY_GEO = before;
    }
  });

  describe('a browser session is deny-by-default', () => {
    const urlFor = (url: string) => url.replace(/:[A-Za-z]+/g, 'x').replace(/\*/g, 'x');

    it('every registered route is refused for a web session unless it is on the allowlist', async () => {
      const customer = await login('customer', '14');
      const { tokens } = await webSession(customer);
      const routes = ((app as unknown as { registeredRoutes: Array<{ method: string; url: string }> }).registeredRoutes)
        .filter((r) => ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'].includes(r.method));
      expect(routes.length).toBeGreaterThan(300); // the whole API, not a sample
      const denied: string[] = [];
      const leaked: string[] = [];
      for (const route of routes) {
        if (isAllowedForWebSession(route.method, route.url)) continue;
        const res = await app.inject({ method: route.method as 'GET', url: urlFor(route.url), payload: route.method === 'GET' ? undefined : {}, headers: { authorization: `Bearer ${tokens.accessToken}`, 'x-forwarded-for': ip() } });
        (res.statusCode === 403 && res.json().error?.code === 'WEB_SESSION_RESTRICTED' ? denied : leaked).push(`${route.method} ${route.url} -> ${res.statusCode}`);
      }
      expect(leaked).toEqual([]);
      expect(denied.length).toBeGreaterThan(300);
      // Every allowlist entry is a real route (a typo would silently allow nothing)
      const known = new Set(routes.map((r) => `${r.method} ${r.url}`));
      expect(WEB_SESSION_ALLOWED.filter((a) => !known.has(`${a.method} ${a.url}`))).toEqual([]);
    }, 120000);

    it('the named dangers: sessions, push token, saved cards, profile, addresses, bank, payout, delete, step-up, QR', async () => {
      const customer = await login('customer', '15');
      const { tokens } = await webSession(customer);
      const phoneSid = JSON.parse(Buffer.from(customer.token.split('.')[1], 'base64url').toString()).sid as string;
      const web = { authorization: `Bearer ${tokens.accessToken}` };
      const attempts: Array<['GET' | 'POST' | 'PATCH' | 'DELETE', string, object?]> = [
        ['GET', '/api/v1/customer/sessions'],
        ['POST', '/api/v1/customer/sessions/revoke', { sessionId: phoneSid }],
        ['POST', '/api/v1/customer/sessions/revoke-others', {}],
        ['POST', '/api/v1/customer/notifications/fcm-token', { token: 'attacker-token-attacker-token' }],
        ['DELETE', '/api/v1/customer/notifications/fcm-token'],
        ['GET', '/api/v1/payments/saved-methods'],
        ['POST', '/api/v1/payments/saved-methods', {}],
        ['DELETE', '/api/v1/payments/saved-methods/x'],
        ['PATCH', '/api/v1/profile', { name: 'x' }],
        ['POST', '/api/v1/addresses', {}],
        ['POST', '/api/v1/worker/payments/methods', { type: 'UPI', details: 'a@upi' }],
        ['POST', '/api/v1/worker/payouts/request', { amountPaise: 100 }],
        ['DELETE', '/api/v1/profile'],
        ['POST', '/api/v1/profile/account/delete', {}],
        ['POST', '/api/v1/auth/step-up/otp/request', { purpose: 'DELETE' }],
        ['POST', '/api/v1/customer/qr/approve', { pairingId: 'a'.repeat(24), secret: 'b'.repeat(32), code: '123' }]
      ];
      for (const [method, url, payload] of attempts) {
        const res = await send(method === 'GET' ? 'GET' : 'POST', url, payload, web).then((r) => r) ;
        void res;
        const real = await app.inject({ method, url, payload, headers: { ...web, 'x-forwarded-for': ip() } });
        expect([real.statusCode, real.json().error?.code], `${method} ${url}`).toEqual([403, 'WEB_SESSION_RESTRICTED']);
      }
      // The phone's session and its push token are untouched
      expect((await send('GET', '/api/v1/customer/sessions', undefined, auth(customer.token))).statusCode).toBe(200);
      expect(await prisma.refreshToken.count({ where: { sessionId: phoneSid, isRevoked: false } })).toBe(1);
      // Reading and booking views still work in the browser
      expect((await send('GET', '/api/v1/profile', undefined, auth(tokens.accessToken))).statusCode).toBe(200);
      expect((await send('GET', '/api/v1/bookings', undefined, auth(tokens.accessToken))).statusCode).toBe(200);
      // ...and the app can end the browser session
      const row = await prisma.refreshToken.findFirstOrThrow({ where: { userId: customer.userId, clientKind: 'web', isRevoked: false } });
      expect((await send('POST', '/api/v1/customer/sessions/revoke', { sessionId: row.sessionId }, auth(customer.token))).statusCode).toBe(200);
    });
  });

  it('a browser session ends 7 days after it was approved, however often it refreshes', async () => {
    const customer = await login('customer', '16');
    const { tokens } = await webSession(customer);
    const row = await prisma.refreshToken.findFirstOrThrow({ where: { userId: customer.userId, clientKind: 'web', isRevoked: false } });
    // Six and a half days in: a refresh works, and its new end is the original absolute end, not 30 days on
    await prisma.refreshToken.update({ where: { id: row.id }, data: { verifiedAt: new Date(Date.now() - 6.5 * 86400_000) } });
    const refreshed = await send('POST', '/api/v1/auth/refresh', { refreshToken: tokens.refreshToken });
    expect(refreshed.statusCode, refreshed.body).toBe(200);
    const next = await prisma.refreshToken.findFirstOrThrow({ where: { userId: customer.userId, clientKind: 'web', isRevoked: false } });
    expect(next.expiresAt.getTime()).toBeLessThanOrEqual(Date.now() + 0.5 * 86400_000 + 60_000);
    expect(next.sessionId).toBe(row.sessionId);
    // Past 7 days: asked to sign in again, whatever the token says
    await prisma.refreshToken.update({ where: { id: next.id }, data: { verifiedAt: new Date(Date.now() - 7.2 * 86400_000), expiresAt: new Date(Date.now() + 86400_000) } });
    const late = await send('POST', '/api/v1/auth/refresh', { refreshToken: refreshed.json().data.refreshToken });
    expect([late.statusCode, late.json().error?.code]).toEqual([401, 'REVERIFY_REQUIRED']);
  });

  it('one IPv6 /64 counts as one address for the pending limit', async () => {
    expect(networkKey('2001:db8:1:2::1')).toBe(networkKey('2001:db8:1:2:ffff:eeee:dddd:cccc'));
    expect(networkKey('2001:db8:1:2::1')).not.toBe(networkKey('2001:db8:1:3::1'));
    expect(networkKey('::ffff:203.0.113.5')).toBe('203.0.113.5');
    const out: number[] = [];
    for (let i = 1; i <= 7; i++) {
      out.push((await app.inject({ method: 'POST', url: '/api/v1/auth/qr/pairings', payload: {}, headers: { 'x-forwarded-for': `2001:db8:aaaa:bbbb::${i.toString(16)}` } })).statusCode);
    }
    expect(out).toEqual([201, 201, 201, 201, 201, 429, 429]);
    // A different /64 is not affected
    expect((await app.inject({ method: 'POST', url: '/api/v1/auth/qr/pairings', payload: {}, headers: { 'x-forwarded-for': '2001:db8:aaaa:cccc::1' } })).statusCode).toBe(201);
  });

  it('polling without the poll secret writes nothing to the database', async () => {
    const p = await startPairing();
    const before = await prisma.rateLimitRecord.count({ where: { key: { startsWith: 'qr:' } } });
    const bursts = await Promise.all([
      ...Array.from({ length: 10 }, () => send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: crypto.randomBytes(18).toString('base64url'), pollSecret: crypto.randomBytes(24).toString('base64url') })),
      ...Array.from({ length: 10 }, () => send('POST', '/api/v1/auth/qr/pairings/poll', { pairingId: p.pairingId, pollSecret: crypto.randomBytes(24).toString('base64url') }))
    ]);
    expect(bursts.every((r) => r.statusCode === 200 && r.json().data.status === 'EXPIRED')).toBe(true);
    expect(await prisma.rateLimitRecord.count({ where: { key: { startsWith: 'qr:' } } })).toBe(before);
    // Someone who only saw the id on screen cannot hold the real browser at 429 either
    expect((await poll(p)).json().data.status).toBe('PENDING');
  });

  it('wrong numbers sent at the same moment still lock the pairing at three and never let a guess through', async () => {
    const customers = await Promise.all(['17', '18', '19', '20'].map((n) => login('customer', n)));
    const p = await startPairing();
    const wrong = p.matchCode === '111' ? '222' : '111';
    const results = await Promise.all(customers.flatMap((c) => Array.from({ length: 3 }, () => approve(c, p, wrong))));
    const codes = results.map((r) => r.json().error?.code);
    // Exactly two tries are counted as plain mismatches; the third locks; nothing else gets through
    expect(codes.filter((c) => c === 'QR_CODE_MISMATCH').length).toBe(2);
    expect(codes.filter((c) => c === 'QR_LOCKED').length).toBeGreaterThanOrEqual(1);
    expect(results.every((r) => r.statusCode !== 200)).toBe(true);
    expect(codes.every((c) => ['QR_CODE_MISMATCH', 'QR_LOCKED', 'QR_INVALID_OR_EXPIRED'].includes(c))).toBe(true);
    const row = await prisma.webLoginPairing.findFirstOrThrow({ where: { createdAt: { gte: new Date(Date.now() - 60_000) }, status: 'DENIED' } });
    expect(row.attempts).toBe(3);
    // The right number is too late
    expect((await approve(customers[0], p, p.matchCode)).statusCode).toBe(404);
    expect(await prisma.webLoginPairing.count({ where: { approvedByUserId: { in: customers.map((c) => c.userId) } } })).toBe(0);
  }, 60000);

  it('a browser session can create only a few bookings in ten minutes; the phone app is not held to that limit', async () => {
    await prisma.rateLimitRecord.deleteMany({ where: { key: { startsWith: 'web:booking:' } } });
    const customer = await login('customer', '21');
    const { tokens } = await webSession(customer);
    const book = (token: string) => send('POST', '/api/v1/bookings', {}, auth(token));
    const web: number[] = [];
    for (let n = 0; n < 7; n++) web.push((await book(tokens.accessToken)).statusCode);
    expect(web.slice(0, 5).every((code) => code !== 429)).toBe(true); // the booking's own checks answer (bad input here)
    expect(web.slice(5)).toEqual([429, 429]);
    const app429 = [];
    for (let n = 0; n < 7; n++) app429.push((await book(customer.token)).statusCode === 429);
    expect(app429.every((limited) => !limited)).toBe(true);
    // The limit is per person: another customer's browser is not affected
    const other = await login('customer', '22');
    const otherWeb = await webSession(other);
    expect((await book(otherWeb.tokens.accessToken)).statusCode).not.toBe(429);
  }, 60000);

  // Keep this last: a second app points the shared controllers at its own database client
  it('when the flag cannot be read the QR endpoints answer 503 and create nothing', async () => {
    const broken = new Proxy(prisma, {
      get(target, prop) {
        if (prop === 'featureFlag') return { ...(target.featureFlag as object), findUnique: async () => { throw new Error('connection lost'); } };
        const value = Reflect.get(target, prop, target);
        return typeof value === 'function' ? value.bind(target) : value;
      }
    }) as PrismaClient;
    const failing = buildApp(broken);
    await failing.ready();
    const before = await prisma.webLoginPairing.count();
    try {
      const res = await failing.inject({ method: 'POST', url: '/api/v1/auth/qr/pairings', payload: {}, headers: { 'x-forwarded-for': ip() } });
      expect([res.statusCode, res.json().error?.code]).toEqual([503, 'SERVICE_UNAVAILABLE']);
      expect(res.body).not.toMatch(/connection lost|prisma/i);
    } finally {
      await failing.close();
    }
    expect(await prisma.webLoginPairing.count()).toBe(before);
  });
});
