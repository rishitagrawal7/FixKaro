import crypto from 'node:crypto';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { getTestOtp } from '../src/services/sms.service.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { TRUECALLER_FLAG, TruecallerClient, TruecallerUserInfo, setTruecallerClientForTesting } from '../src/services/truecaller.service.js';

/**
 * The professional app's sign-in (by OTP and by Truecaller) must never change what an account is.
 * A customer's number stays a customer, with their data; an admin or staff number is turned away.
 */
describe('Professional sign-in never changes an account\'s role', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-6);
  const phone = (n: string) => `+9172${tag}${n}`;                 // +91, 72 + 6 digits + 2 = 10 digits
  const digits = (n: string) => phone(n).slice(1);
  const users: string[] = [];
  const saved = { cooldown: process.env.TEST_DISABLE_OTP_COOLDOWN, multiplier: process.env.TEST_RATE_LIMIT_MULTIPLIER };
  let app: FastifyInstance;
  let profile: TruecallerUserInfo = {};
  const fake: TruecallerClient = {
    async exchangeCode() { return { accessToken: 'mock-token' }; },
    async fetchUserInfo() { return profile; }
  };

  const ip = () => `10.${crypto.randomInt(255)}.${crypto.randomInt(255)}.${crypto.randomInt(1, 255)}`;
  const post = (url: string, payload: object) => app.inject({ method: 'POST', url, payload, headers: { 'x-forwarded-for': ip() } });
  const roleOf = async (n: string) => (await prisma.user.findUnique({ where: { phone: phone(n) } }))?.role;

  const otpLogin = async (who: 'worker' | 'customer', n: string) => {
    const base = who === 'worker' ? '/api/v1/worker/auth' : '/api/v1/auth';
    await post(`${base}/request-otp`, { phone: phone(n) });
    const otp = getTestOtp(phone(n));
    expect(otp, `no OTP for ${n}`).toBeDefined();
    return post(`${base}/verify-otp`, { phone: phone(n), otp });
  };
  const truecallerLogin = async (who: 'worker' | 'customer', n: string) => {
    profile = { sub: 'tc', phone_number: digits(n), phone_number_country_code: 'IN', phone_number_verified: true };
    const base = who === 'worker' ? '/api/v1/worker/auth/truecaller' : '/api/v1/auth/truecaller';
    const state = (await post(`${base}/state`, {})).json().data.state;
    return post(`${base}/verify`, { authorizationCode: 'mock-code-123456', state, codeVerifier: crypto.randomBytes(32).toString('base64url') });
  };

  /** A customer with real data attached, so "kept intact" can be checked. */
  const makeCustomer = async (n: string) => {
    const user = await prisma.user.create({
      data: { phone: phone(n), role: 'CUSTOMER', customerProfile: { create: { fullName: `Customer ${n}`, referralCode: `RS${tag}${n}` } } },
      include: { customerProfile: true }
    });
    users.push(user.id);
    await prisma.address.create({ data: { customerId: user.customerProfile!.id, houseFlat: '1', streetArea: 'Road', city: 'Gwalior', pincode: '474001' } });
    return user;
  };
  const customerIntact = async (id: string) => {
    const user = await prisma.user.findUniqueOrThrow({ where: { id }, include: { customerProfile: { include: { addresses: true } }, workerProfile: true } });
    return { role: user.role, hasCustomerProfile: !!user.customerProfile, addresses: user.customerProfile?.addresses.length, hasWorkerProfile: !!user.workerProfile };
  };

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
    await prisma.featureFlag.upsert({ where: { key: TRUECALLER_FLAG }, update: { enabled: true }, create: { key: TRUECALLER_FLAG, enabled: true, label: 'Login with Truecaller', category: 'FEATURE' } });
  });

  afterEach(() => { setTruecallerClientForTesting(null); });

  afterAll(async () => {
    resetEnvForTesting();
    if (saved.cooldown === undefined) delete process.env.TEST_DISABLE_OTP_COOLDOWN; else process.env.TEST_DISABLE_OTP_COOLDOWN = saved.cooldown;
    if (saved.multiplier === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER; else process.env.TEST_RATE_LIMIT_MULTIPLIER = saved.multiplier;
    const found = await prisma.user.findMany({ where: { phone: { startsWith: `+9172${tag}` } }, select: { id: true } });
    const ids = [...new Set([...users, ...found.map((u) => u.id)])];
    await prisma.auditLog.deleteMany({ where: { OR: [{ actorId: { in: ids } }, { entityId: { in: ids } }] } });
    await prisma.rateLimitRecord.deleteMany({ where: { OR: [{ key: { startsWith: 'tc:' } }, { key: { contains: `9172${tag}` } }] } });
    await prisma.otpVerification.deleteMany({ where: { phone: { startsWith: `+9172${tag}` } } });
    await prisma.refreshToken.deleteMany({ where: { userId: { in: ids } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.address.deleteMany({ where: { customer: { userId: { in: ids } } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } }).catch(() => {});
    await prisma.featureFlag.deleteMany({ where: { key: TRUECALLER_FLAG } });
    await app.close();
    await prisma.$disconnect();
  });

  it('turns a customer\'s number away from the professional OTP login, and keeps their data', async () => {
    const customer = await makeCustomer('01');
    const res = await otpLogin('worker', '01');
    expect([res.statusCode, res.json().error?.code], res.body).toEqual([409, 'PHONE_REGISTERED_AS_CUSTOMER']);
    expect(res.body).not.toContain('accessToken');
    expect(await customerIntact(customer.id)).toEqual({ role: 'CUSTOMER', hasCustomerProfile: true, addresses: 1, hasWorkerProfile: false });
    expect(await prisma.refreshToken.count({ where: { userId: customer.id } })).toBe(0);
  });

  it('does the same for the professional Truecaller login', async () => {
    const customer = await makeCustomer('02');
    const res = await truecallerLogin('worker', '02');
    expect([res.statusCode, res.json().error?.code], res.body).toEqual([409, 'PHONE_REGISTERED_AS_CUSTOMER']);
    expect(await customerIntact(customer.id)).toEqual({ role: 'CUSTOMER', hasCustomerProfile: true, addresses: 1, hasWorkerProfile: false });
  });

  it('stays a customer however many times it is tried, and can still sign in as a customer', async () => {
    const customer = await makeCustomer('03');
    for (let i = 0; i < 3; i++) {
      expect((await otpLogin('worker', '03')).statusCode).toBe(409);
      expect((await truecallerLogin('worker', '03')).statusCode).toBe(409);
      expect(await roleOf('03')).toBe('CUSTOMER');
    }
    const back = await otpLogin('customer', '03');
    expect([back.statusCode, back.json().data?.user?.role], back.body).toEqual([200, 'CUSTOMER']);
    expect((await customerIntact(customer.id)).addresses).toBe(1);
  });

  it('stays a customer when ten professional sign-ins arrive at once', async () => {
    const customer = await makeCustomer('04');
    const results = await Promise.all(Array.from({ length: 10 }, () => truecallerLogin('worker', '04')));
    expect(results.map((r) => r.statusCode)).toEqual(Array(10).fill(409));
    expect(await customerIntact(customer.id)).toMatchObject({ role: 'CUSTOMER', hasCustomerProfile: true });
  }, 60000);

  it('creates a new professional once, without an error, when sign-ins for a new number arrive at once', async () => {
    const results = await Promise.all(Array.from({ length: 10 }, () => truecallerLogin('worker', '05')));
    expect(results.map((r) => r.statusCode), results.find((r) => r.statusCode >= 500)?.body).toEqual(Array(10).fill(200));
    expect(await prisma.user.count({ where: { phone: phone('05') } })).toBe(1);
    expect(await roleOf('05')).toBe('WORKER');
  }, 60000);

  it('never turns a new number into two kinds of account when a customer and a professional sign in at once', async () => {
    const results = await Promise.all([
      ...Array.from({ length: 4 }, () => truecallerLogin('customer', '06')),
      ...Array.from({ length: 4 }, () => truecallerLogin('worker', '06'))
    ]);
    expect(results.filter((r) => r.statusCode >= 500).map((r) => r.body)).toEqual([]);
    expect(await prisma.user.count({ where: { phone: phone('06') } })).toBe(1);
    const role = await roleOf('06');
    // Whoever got there first decides, and the role never changes afterwards
    for (let i = 0; i < 2; i++) expect(await roleOf('06')).toBe(role);
    const customerSide = results.slice(0, 4);
    const workerSide = results.slice(4);
    if (role === 'CUSTOMER') {
      expect(workerSide.every((r) => r.statusCode === 409)).toBe(true);
      expect(customerSide.every((r) => r.statusCode === 200 && r.json().data.user.role === 'CUSTOMER')).toBe(true);
    } else {
      // The professional got there first: no customer request may be handed a session
      expect(customerSide.every((r) => r.statusCode === 409 && !r.body.includes('accessToken'))).toBe(true);
      expect(workerSide.every((r) => r.statusCode === 200 && r.json().data.user.role === 'WORKER')).toBe(true);
    }
  }, 60000);

  it('turns a professional\'s number away from the customer OTP and Truecaller logins, with no session', async () => {
    const worker = await prisma.user.create({ data: { phone: phone('10'), role: 'WORKER' } });
    users.push(worker.id);
    for (let i = 0; i < 2; i++) {
      for (const res of [await otpLogin('customer', '10'), await truecallerLogin('customer', '10')]) {
        expect([res.statusCode, res.json().error?.code], res.body).toEqual([409, 'PHONE_REGISTERED_AS_WORKER']);
        expect(res.body).not.toContain('accessToken');
      }
    }
    expect(await roleOf('10')).toBe('WORKER');
    expect(await prisma.refreshToken.count({ where: { userId: worker.id } })).toBe(0);
    expect(await prisma.customerProfile.count({ where: { userId: worker.id } })).toBe(0);
    // ...and the professional can still use the professional app
    expect((await otpLogin('worker', '10')).statusCode).toBe(200);
  });

  it('gives a new customer number one account when customer sign-ins arrive at once', async () => {
    const results = await Promise.all(Array.from({ length: 8 }, () => truecallerLogin('customer', '11')));
    expect(results.map((r) => r.statusCode), results.find((r) => r.statusCode >= 400)?.body).toEqual(Array(8).fill(200));
    expect(await prisma.user.count({ where: { phone: phone('11') } })).toBe(1);
    expect(await roleOf('11')).toBe('CUSTOMER');
  }, 60000);

  it('keeps admin and staff out of the professional app, by OTP and by Truecaller', async () => {
    for (const [n, role] of [['07', 'ADMIN'], ['08', 'STAFF']] as const) {
      const user = await prisma.user.create({ data: { phone: phone(n), role } });
      users.push(user.id);
      for (const res of [await otpLogin('worker', n), await truecallerLogin('worker', n)]) {
        expect([res.statusCode, res.json().error?.code], `${role} ${res.body}`).toEqual([403, 'ADMIN_LOGIN_REQUIRED']);
        expect(res.body).not.toContain('accessToken');
      }
      expect(await roleOf(n)).toBe(role);
      expect(await prisma.refreshToken.count({ where: { userId: user.id } })).toBe(0);
    }
  });

  it('still signs a professional in, new or returning, by OTP and by Truecaller', async () => {
    const first = await otpLogin('worker', '09');
    expect([first.statusCode, first.json().data?.user?.role], first.body).toEqual([200, 'WORKER']);
    const again = await truecallerLogin('worker', '09');
    expect([again.statusCode, again.json().data?.user?.id], again.body).toEqual([200, first.json().data.user.id]);
    expect(await roleOf('09')).toBe('WORKER');
  });
});
