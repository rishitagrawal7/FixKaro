import crypto from 'node:crypto';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { PrismaClient, UserRole } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, setEnvForTesting } from '../src/config/env.js';
import { hashPassword, hashValue, signJwt } from '../src/utils/crypto.js';
import { CLEARED_JOB_CODES } from '../src/services/service-otp.service.js';
import { encryptTotpSecret, generateTotpSecret } from '../src/utils/totp.helper.js';

const env = getEnv();
const prisma = new PrismaClient();
const run = Date.now();
const phone = (n: number) => `+917${String(run).slice(-8)}${n}`;
const PASSWORD = 'Correct-Horse-9';

/** RFC 6238 code, computed independently of the code under test. */
function totpCode(base32: string, step = 0): string {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = [...base32].map((ch) => alphabet.indexOf(ch).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g)!.map((b) => parseInt(b, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30000) + step));
  const mac = crypto.createHmac('sha1', key).update(counter).digest();
  const offset = mac[mac.length - 1] & 15;
  return String((mac.readUInt32BE(offset) & 0x7fffffff) % 1_000_000).padStart(6, '0');
}

let app: FastifyInstance;
const userIds: string[] = [];

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();
});

afterAll(async () => {
  await prisma.adminTotp.deleteMany({ where: { adminUserId: { in: userIds } } });
  await prisma.auditLog.deleteMany({ where: { actorId: { in: userIds } } });
  await prisma.otpVerification.deleteMany({ where: { phone: { startsWith: phone(0).slice(0, -1) } } });
  await prisma.user.deleteMany({ where: { id: { in: userIds } } });
  await app.close();
  await prisma.$disconnect();
});

describe('Admin login', () => {
  let admin: { id: string; phone: string };

  beforeEach(async () => {
    await prisma.rateLimitRecord.deleteMany({ where: { key: { contains: '127.0.0.1' } } });
    const n = userIds.length % 7;
    await prisma.user.deleteMany({ where: { phone: phone(n) } });
    const user = await prisma.user.create({
      data: {
        phone: phone(n),
        role: UserRole.ADMIN,
        adminUser: {
          create: { fullName: `Sec Admin ${run} ${n}`, department: 'Ops', passwordHash: hashPassword(PASSWORD), passwordResetRequired: false }
        }
      }
    });
    admin = { id: user.id, phone: user.phone };
    userIds.push(user.id);
  });

  const login = (payload: object = {}) =>
    app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: { identifier: admin.phone, password: PASSWORD, ...payload }
    });

  async function enable2fa(): Promise<string> {
    const secret = generateTotpSecret();
    await prisma.adminTotp.create({
      data: { adminUserId: admin.id, secret: encryptTotpSecret(secret, env.JWT_SECRET), isEnabled: true }
    });
    return secret;
  }

  it.each(['/api/v1/auth/verify-otp', '/api/v1/worker/auth/verify-otp'])(
    'a correct phone OTP gives an admin no session through %s',
    async (url) => {
      for (const role of [UserRole.ADMIN, UserRole.STAFF]) {
        await prisma.user.update({ where: { id: admin.id }, data: { role } });
        await prisma.otpVerification.create({
          data: { phone: admin.phone, otpHash: hashValue('123456'), expiresAt: new Date(Date.now() + 60000) }
        });
        const res = await app.inject({ method: 'POST', url, payload: { phone: admin.phone, otp: '123456' } });
        expect(res.statusCode).toBe(403);
        expect(res.json().error.code).toBe('ADMIN_LOGIN_REQUIRED');
        expect(await prisma.refreshToken.count({ where: { userId: admin.id } })).toBe(0);
        expect((await prisma.user.findUnique({ where: { id: admin.id } }))?.role).toBe(role);
      }
    }
  );

  it('signs in with a password when 2FA is off', async () => {
    expect((await login()).statusCode).toBe(200);
  });

  it('demands a code when 2FA is on, and accepts each code once', async () => {
    const secret = await enable2fa();
    const noCode = await login();
    expect(noCode.statusCode).toBe(403);
    expect(noCode.json().error.code).toBe('TOTP_REQUIRED');

    const code = totpCode(secret);
    const results = await Promise.all([login({ totpCode: code }), login({ totpCode: code })]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([200, 403]);
    expect((await login({ totpCode: code })).json().error.code).toBe('INVALID_TOTP');
  });

  it('never reveals the 2FA step without the right password', async () => {
    await enable2fa();
    const res = await login({ password: 'wrong-password' });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe('INVALID_CREDENTIALS');
  });

  it('locks the account after five wrong codes', async () => {
    const secret = await enable2fa();
    const real = new Set([-1, 0, 1, 2].map((s) => totpCode(secret, s)));
    const wrong = ['000000', '111111', '222222', '333333', '444444', '555555'].find((c) => !real.has(c))!;
    for (let i = 0; i < 5; i++) expect((await login({ totpCode: wrong })).statusCode).toBe(403);
    expect((await login({ totpCode: totpCode(secret) })).statusCode).toBe(423);
  });

  it('cannot have its own 2FA reset by a session alone, nor by a non-super admin', async () => {
    await enable2fa();
    const reset = (token: string) =>
      app.inject({
        method: 'POST',
        url: `/api/v1/admin/governance/totp/${admin.id}/reset`,
        headers: { authorization: `Bearer ${token}` },
        payload: { reason: 'lost phone' }
      });
    const self = signJwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, env.JWT_SECRET);
    const plain = signJwt({ userId: crypto.randomUUID(), role: 'ADMIN', isSuperAdmin: false }, env.JWT_SECRET);
    expect((await reset(self)).statusCode).toBe(403);
    expect((await reset(plain)).statusCode).toBe(403);
    expect((await prisma.adminTotp.findUnique({ where: { adminUserId: admin.id } }))?.isEnabled).toBe(true);
  });

  it('needs a live code to turn 2FA off', async () => {
    const secret = await enable2fa();
    const token = signJwt({ userId: admin.id, role: 'SUPER_ADMIN', isSuperAdmin: true }, env.JWT_SECRET);
    const disable = (code?: string) =>
      app.inject({
        method: 'DELETE',
        url: '/api/v1/admin/governance/totp',
        headers: { authorization: `Bearer ${token}` },
        payload: { token: code }
      });
    expect((await disable()).statusCode).toBe(400);
    expect((await prisma.adminTotp.findUnique({ where: { adminUserId: admin.id } }))?.isEnabled).toBe(true);
    expect((await disable(totpCode(secret))).statusCode).toBe(200);
    expect((await prisma.adminTotp.findUnique({ where: { adminUserId: admin.id } }))?.isEnabled).toBe(false);
  });
});

describe('Job OTPs', () => {
  let customerId: string;
  let customerToken: string;
  let workerToken: string;
  let customerProfileId: string;
  let workerProfileId: string;
  let otherProfileId: string;
  let addressId: string;
  let bookingId: string;
  let reference: string;

  beforeAll(async () => {
    const customer = await prisma.user.create({
      data: { phone: phone(8), role: 'CUSTOMER', customerProfile: { create: { fullName: 'Otp Customer', referralCode: `OTP${String(run).slice(-8)}` } } },
      include: { customerProfile: true }
    });
    const worker = await prisma.user.create({
      data: { phone: phone(9), role: 'WORKER', workerProfile: { create: { fullName: 'Otp Worker', verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    const other = await prisma.user.create({
      data: { phone: phone(7), role: 'WORKER', workerProfile: { create: { fullName: 'Other Worker', verificationStatus: 'VERIFIED' } } },
      include: { workerProfile: true }
    });
    otherProfileId = other.workerProfile!.id;
    userIds.push(other.id, customer.id, worker.id);
    customerId = customer.id;
    customerProfileId = customer.customerProfile!.id;
    workerProfileId = worker.workerProfile!.id;
    customerToken = signJwt({ userId: customer.id, role: 'CUSTOMER' }, env.JWT_SECRET);
    workerToken = signJwt({ userId: worker.id, role: 'WORKER' }, env.JWT_SECRET);
    addressId = (await prisma.address.create({
      data: { customerId: customerProfileId, label: 'HOME', houseFlat: '1', streetArea: 'Test', city: 'Gwalior', pincode: '474001' }
    })).id;
  });

  beforeEach(async () => {
    reference = `OTP${run}${Math.floor(Math.random() * 900 + 100)}`;
    bookingId = (await prisma.booking.create({
      data: {
        bookingReference: reference,
        customerId: customerProfileId,
        addressId,
        workerId: workerProfileId,
        status: 'WORKER_EN_ROUTE',
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(Date.now() + 3600000),
        subtotalPaise: 50000n,
        totalPaise: 50000n
      }
    })).id;
  });

  afterEach(async () => {
    setEnvForTesting({ NODE_ENV: 'test' });
    const ledgers = await prisma.financialLedger.findMany({ where: { bookingId }, select: { id: true } });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: [bookingId, ...ledgers.map((l) => l.id)] } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId } });
    await prisma.cashCollection.deleteMany({ where: { bookingId } });
    await prisma.booking.deleteMany({ where: { id: bookingId } });
  });

  afterAll(async () => {
    await prisma.address.deleteMany({ where: { id: addressId } });
  });

  const view = async (path = '', token = customerToken) =>
    app.inject({ method: 'GET', url: `/api/v1/bookings/${bookingId}${path}`, headers: { authorization: `Bearer ${token}` } });
  const codes = async () => (await view()).json().data as { startJobOtp: string; completionPin: string };
  const setStatus = (payload: object) =>
    app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload
    });
  const wrong = (code: string) => (code === '1234' ? '4321' : '1234');

  it('cannot be worked out from the booking reference', async () => {
    const res = await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: reference.slice(-4) });
    expect(res.statusCode).toBe(400);
    // Nothing was issued yet, so that guess cost no attempt
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.startOtpAttempts).toBe(0);
  });

  it('is shown to the customer, never to the worker, and is stored only hashed or encrypted', async () => {
    const { startJobOtp, completionPin } = await codes();
    expect(startJobOtp).toMatch(/^\d{4}$/);
    expect(completionPin).toMatch(/^\d{4}$/);
    const tracking = (await view('/tracking')).json().data;
    expect(tracking).toMatchObject({ startJobOtp, completionPin });

    const job = await app.inject({ method: 'GET', url: `/api/v1/worker/jobs/${bookingId}`, headers: { authorization: `Bearer ${workerToken}` } });
    const workerTracking = await view('/tracking', workerToken);
    for (const body of [job.body, workerTracking.body]) {
      expect(body).not.toContain('startJobOtp');
      expect(body).not.toContain('completionPin');
    }
    const row = await prisma.booking.findUnique({ where: { id: bookingId } });
    expect(row?.startJobOtpHash).toBe(hashValue(startJobOtp));
    expect(row?.startJobOtpEnc).not.toContain(startJobOtp + ':');
  });

  it('gives every simultaneous viewer the same codes', async () => {
    const seen = await Promise.all(Array.from({ length: 6 }, codes));
    expect(new Set(seen.map((s) => `${s.startJobOtp}-${s.completionPin}`)).size).toBe(1);
  });

  it('runs the whole job, and the PIN stays the same after the start OTP is used', async () => {
    const before = await codes();
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: before.startJobOtp })).statusCode).toBe(200);
    expect((await codes()).completionPin).toBe(before.completionPin);
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.startOtpVerified).toBe(true);
    expect((await setStatus({ status: 'COMPLETED', completionPin: wrong(before.completionPin) })).statusCode).toBe(400);
    expect((await setStatus({ status: 'COMPLETED', completionPin: before.completionPin })).statusCode).toBe(200);
    expect((await codes()).startJobOtp).toBeUndefined();
  });

  it('allows three guesses in total, even in parallel', async () => {
    const { startJobOtp } = await codes();
    await Promise.all(Array.from({ length: 8 }, () => setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: wrong(startJobOtp) })));
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.startOtpAttempts).toBe(3);
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp })).json().error.code).toBe('MAX_OTP_ATTEMPTS_EXCEEDED');
    // Looking at the booking again must not reset the limit
    await codes();
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp })).statusCode).toBe(400);
  });

  it('gives the customer new codes 15 minutes after a lock', async () => {
    const first = await codes();
    for (let i = 0; i < 3; i++) await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: wrong(first.startJobOtp) });
    await prisma.auditLog.updateMany({
      where: { entityId: bookingId, action: 'START_JOB_OTP_FAILED' },
      data: { createdAt: new Date(Date.now() - 16 * 60000) }
    });
    const second = await codes();
    expect(second.completionPin).toBe(first.completionPin);
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: second.startJobOtp })).statusCode).toBe(200);
  });

  it('gives a replaced worker no access, and the next worker fresh codes', async () => {
    const first = await codes();
    const workerId = userIds[userIds.length - 1];
    await prisma.auditLog.create({
      data: { actorId: workerId, action: 'WORKER_ACCEPTED_JOB', entityType: 'Booking', entityId: bookingId, newState: { workerUserId: workerId } }
    });
    await prisma.booking.update({ where: { id: bookingId }, data: { workerId: otherProfileId, ...CLEARED_JOB_CODES } });
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp: first.startJobOtp })).statusCode).toBe(403);
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.startOtpAttempts).toBe(0);
    expect((await codes()).startJobOtp).toMatch(/^\d{4}$/);
  });

  it('does not spend the code on a step that is not allowed yet', async () => {
    const { startJobOtp } = await codes();
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'ASSIGNED' } });
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp })).json().error.code).toBe('INVALID_TRANSITION');
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.startOtpVerified).toBe(false);
  });

  it('requires both codes in production, with no way round the start OTP', async () => {
    const { startJobOtp, completionPin } = await codes();
    setEnvForTesting({ NODE_ENV: 'production' });
    expect((await setStatus({ status: 'WORK_IN_PROGRESS' })).json().error.code).toBe('MISSING_START_JOB_OTP');

    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'ASSIGNED' } });
    await prisma.auditLog.create({
      data: { action: 'WORKER_ACCEPTED_JOB', entityType: 'Booking', entityId: bookingId, newState: { workerUserId: userIds[userIds.length - 1] } }
    });
    await app.inject({
      method: 'PATCH',
      url: `/api/v1/bookings/${bookingId}/progress`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { progress: 'IN_PROGRESS' }
    });
    expect((await prisma.booking.findUnique({ where: { id: bookingId } }))?.status).toBe('ASSIGNED');

    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'WORKER_EN_ROUTE' } });
    expect((await setStatus({ status: 'WORK_IN_PROGRESS', startJobOtp })).statusCode).toBe(200);
    expect((await setStatus({ status: 'COMPLETED' })).json().error.code).toBe('MISSING_COMPLETION_PIN');
    expect((await setStatus({ status: 'COMPLETED', completionPin })).statusCode).toBe(200);
  });
});
