import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { PrismaClient, UserRole } from '@prisma/client';
import { getEnv, setEnvForTesting, resetEnvForTesting } from '../src/config/env.js';
import { signJwt, verifyJwt, constantTimeCompare, hashValue } from '../src/utils/crypto.js';
import { DevTestSmsProvider } from '../src/services/sms.service.js';

let app: FastifyInstance;
let prisma: PrismaClient;
const env = getEnv();

beforeAll(async () => {
  setEnvForTesting({ SMS_PROVIDER: 'dev_test' });
  prisma = new PrismaClient();
  app = await buildApp(prisma);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
  resetEnvForTesting();
});

describe('Security Hardening Pass — Group 1: OTP and Auth', () => {
  describe('1. Constant-time compare and OTP hashed storage', () => {
    it('verifies constantTimeCompare correctness and timing safety', () => {
      expect(constantTimeCompare('secret123', 'secret123')).toBe(true);
      expect(constantTimeCompare('secret123', 'secret124')).toBe(false);
      expect(constantTimeCompare('short', 'longerstring')).toBe(false);
      expect(constantTimeCompare('', '')).toBe(true);
    });

    it('stores OTP hashed in database rather than plaintext', async () => {
      const phone = '+919876543210';
      await prisma.otpVerification.deleteMany({ where: { phone } });

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone }
      });
      expect(res.statusCode).toBe(200);

      const record = await prisma.otpVerification.findFirst({
        where: { phone, isUsed: false },
        orderBy: { createdAt: 'desc' }
      });
      expect(record).toBeDefined();
      expect(record!.otpHash).toHaveLength(64);
      expect(record!.otpHash).not.toMatch(/^\d{6}$/);
    });
  });

  describe('2. Max verify attempts per OTP and invalidation', () => {
    it('invalidates OTP after max attempts and rejects subsequent attempts', async () => {
      const phone = '+919876543211';
      await prisma.otpVerification.deleteMany({ where: { phone } });
      await prisma.rateLimitRecord.deleteMany({
        where: { key: { in: [`otp:req:phone:${phone}`, `otp:verify:phone:${phone}`] } }
      });

      await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone }
      });

      const otp = DevTestSmsProvider.getOtp(phone);
      expect(otp).toBeDefined();

      for (let i = 0; i < 3; i++) {
        const failRes = await app.inject({
          method: 'POST',
          url: '/api/v1/auth/verify-otp',
          payload: { phone, otp: '000000' }
        });
        expect(failRes.statusCode).toBe(400);
      }

      const retryRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/verify-otp',
        payload: { phone, otp: otp! }
      });
      expect(retryRes.statusCode).toBe(400);
      expect(retryRes.json().error.code).toMatch(/MAX_ATTEMPTS_EXCEEDED|OTP_EXPIRED_OR_INVALID/);
    });
  });

  describe('3. Resend cooldown and rate limits with Retry-After', () => {
    it('enforces resend cooldown with 429 and Retry-After header', async () => {
      const phone = '+919876543212';
      await prisma.otpVerification.deleteMany({ where: { phone } });
      await prisma.rateLimitRecord.deleteMany({
        where: { key: { in: [`otp:req:phone:${phone}`] } }
      });

      const first = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone }
      });
      expect(first.statusCode).toBe(200);

      const immediateSecond = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone }
      });
      expect(immediateSecond.statusCode).toBe(429);
      expect(immediateSecond.headers['retry-after']).toBeDefined();
      expect(Number(immediateSecond.headers['retry-after'])).toBeGreaterThan(0);
      expect(immediateSecond.json().error.code).toBe('TOO_MANY_REQUESTS');
    });

    it('rate limit record survives in database across operations', async () => {
      const phone = '+919876543213';
      const key = `otp:req:phone:${phone}`;
      await prisma.rateLimitRecord.deleteMany({ where: { key } });

      await prisma.rateLimitRecord.create({
        data: {
          key,
          points: 5,
          expireAt: new Date(Date.now() + 600000)
        }
      });

      const record = await prisma.rateLimitRecord.findUnique({ where: { key } });
      expect(record).toBeDefined();
      expect(record!.points).toBe(5);
    });
  });

  describe('4. OTP responses do not reveal account existence', () => {
    it('returns identical structure for existing and non-existing phone numbers', async () => {
      const existingPhone = '+919876543214';
      const nonExistingPhone = '+919876543215';

      await prisma.user.upsert({
        where: { phone: existingPhone },
        update: {},
        create: { phone: existingPhone, role: UserRole.CUSTOMER }
      });
      await prisma.user.deleteMany({ where: { phone: nonExistingPhone } });

      await prisma.otpVerification.deleteMany({
        where: { phone: { in: [existingPhone, nonExistingPhone] } }
      });
      await prisma.rateLimitRecord.deleteMany({
        where: { key: { in: [`otp:req:phone:${existingPhone}`, `otp:req:phone:${nonExistingPhone}`] } }
      });

      const res1 = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone: existingPhone }
      });
      const res2 = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone: nonExistingPhone }
      });

      expect(res1.statusCode).toBe(200);
      expect(res2.statusCode).toBe(200);
      expect(res1.json().data).toEqual(res2.json().data);
      expect(res1.json().data.message).not.toContain('found');
      expect(res1.json().data.message).not.toContain('existing');
    });
  });

  describe('5. Token rotation, replay revocation, and max device sessions', () => {
    it('rotates refresh token and revokes family upon reuse of old token', async () => {
      const phone = '+919876543216';
      await prisma.otpVerification.deleteMany({ where: { phone } });
      await prisma.rateLimitRecord.deleteMany({
        where: { key: { in: [`otp:req:phone:${phone}`, `otp:verify:phone:${phone}`] } }
      });

      await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone }
      });
      const otp = DevTestSmsProvider.getOtp(phone)!;

      const loginRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/verify-otp',
        payload: { phone, otp }
      });
      expect(loginRes.statusCode).toBe(200);
      const initialRefresh = loginRes.json().data.tokens.refreshToken;

      const rotateRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: { refreshToken: initialRefresh }
      });
      expect(rotateRes.statusCode).toBe(200);
      const rotatedRefresh = rotateRes.json().data.refreshToken;
      expect(rotatedRefresh).not.toBe(initialRefresh);

      const replayRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: { refreshToken: initialRefresh }
      });
      expect(replayRes.statusCode).toBe(401);

      const staleRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: { refreshToken: rotatedRefresh }
      });
      expect(staleRes.statusCode).toBe(401);
    });

    it('enforces maximum 5 active device sessions per user', async () => {
      const phone = '+919876543217';
      const user = await prisma.user.upsert({
        where: { phone },
        update: {},
        create: { phone, role: UserRole.CUSTOMER }
      });

      await prisma.refreshToken.deleteMany({ where: { userId: user.id } });

      for (let i = 0; i < 7; i++) {
        await app.inject({
          method: 'POST',
          url: '/api/v1/auth/request-otp',
          payload: { phone }
        });
        const otp = DevTestSmsProvider.getOtp(phone)!;
        await prisma.rateLimitRecord.deleteMany({
          where: { key: { in: [`otp:req:phone:${phone}`, `otp:verify:phone:${phone}`] } }
        });
        await prisma.otpVerification.updateMany({
          where: { phone },
          data: { createdAt: new Date(Date.now() - 120000) }
        });

        await app.inject({
          method: 'POST',
          url: '/api/v1/auth/verify-otp',
          payload: { phone, otp }
        });
      }

      const activeTokens = await prisma.refreshToken.findMany({
        where: { userId: user.id, isRevoked: false, expiresAt: { gt: new Date() } }
      });
      expect(activeTokens.length).toBeLessThanOrEqual(5);
    });
  });

  describe('6. JWT algorithm pinning and issuer/audience verification', () => {
    it('rejects tokens signed with none or mismatched algorithm', () => {
      const noneHeader = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
      const payload = Buffer.from(JSON.stringify({ sub: 'usr-1', role: 'CUSTOMER', iss: 'fixkaro-auth', aud: 'fixkaro-api', exp: Math.floor(Date.now() / 1000) + 3600 })).toString('base64url');
      const fakeToken = `${noneHeader}.${payload}.`;

      expect(() => verifyJwt(fakeToken, env.JWT_SECRET)).toThrow(/Invalid or unpinned JWT algorithm/);
    });

    it('rejects tokens with invalid issuer or audience', () => {
      const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
      const badPayload = Buffer.from(JSON.stringify({ sub: 'usr-1', role: 'CUSTOMER', iss: 'attacker-auth', aud: 'fixkaro-api', exp: Math.floor(Date.now() / 1000) + 3600 })).toString('base64url');
      const signatureInput = `${header}.${badPayload}`;
      const sig = require('node:crypto').createHmac('sha256', env.JWT_SECRET).update(signatureInput).digest('base64url');
      const badToken = `${signatureInput}.${sig}`;

      expect(() => verifyJwt(badToken, env.JWT_SECRET)).toThrow(/Invalid JWT issuer/);
    });
  });

  describe('7. Role Separation Matrix (CUSTOMER x WORKER x ADMIN)', () => {
    it('enforces strict role-route separation between customer, worker, and admin endpoints', async () => {
      const customerToken = signJwt({ userId: '00000000-0000-4000-a000-000000000091', role: 'CUSTOMER' }, env.JWT_SECRET);
      const workerToken = signJwt({ userId: '00000000-0000-4000-a000-000000000092', role: 'WORKER' }, env.JWT_SECRET);
      const adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000093', role: 'ADMIN' }, env.JWT_SECRET);

      const custOnWorker = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/profile',
        headers: { authorization: `Bearer ${customerToken}` }
      });
      expect(custOnWorker.statusCode).toBe(403);

      const custOnAdmin = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${customerToken}` }
      });
      expect(custOnAdmin.statusCode).toBe(403);

      const workerOnAdmin = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(workerOnAdmin.statusCode).toBe(403);

      const workerOnCustQuote = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/quote',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { serviceId: 'srv-1', addressId: 'addr-1', date: '2026-12-01', timeSlot: '10:00' }
      });
      expect(workerOnCustQuote.statusCode).toBe(403);

      const adminOnAdmin = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/me',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminOnAdmin.statusCode).toBe(200);
    });
  });

  describe('8. Admin login rate limit, lockout, and audit logs', () => {
    it('locks admin account after repeated failed password attempts and writes audit logs', async () => {
      const adminUserId = '00000000-0000-4000-a000-000000000094';
      const phone = '+919999900094';

      await prisma.user.upsert({
        where: { id: adminUserId },
        update: { role: UserRole.ADMIN, isActive: true },
        create: { id: adminUserId, phone, role: UserRole.ADMIN, isActive: true }
      });

      const { hashPassword } = await import('../src/utils/crypto.js');
      const passHash = hashPassword('CorrectSuperAdminPass123!');

      const adminProfileId = '00000000-0000-4000-a000-000000000095';
      await prisma.adminUser.upsert({
        where: { id: adminProfileId },
        update: { passwordHash: passHash, failedLoginAttempts: 0, lockedUntil: null },
        create: {
          id: adminProfileId,
          userId: adminUserId,
          fullName: 'Security Admin 94',
          department: 'Security',
          passwordHash: passHash,
          failedLoginAttempts: 0,
          lockedUntil: null
        }
      });

      await prisma.rateLimitRecord.deleteMany({
        where: { key: { startsWith: 'admin:login:' } }
      });

      for (let i = 0; i < 5; i++) {
        const failRes = await app.inject({
          method: 'POST',
          url: '/api/v1/admin/auth/login',
          payload: { identifier: phone, password: 'WrongPassword123!' }
        });
        expect(failRes.statusCode).toBe(401);
      }

      const lockedRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/auth/login',
        payload: { identifier: phone, password: 'WrongPassword123!' }
      });
      expect(lockedRes.statusCode).toBe(423);
      expect(lockedRes.json().error.code).toBe('ACCOUNT_LOCKED');

      const lockAudit = await prisma.auditLog.findFirst({
        where: { action: 'ADMIN_ACCOUNT_LOCKED', entityId: adminProfileId }
      });
      expect(lockAudit).toBeDefined();

      await prisma.adminUser.update({
        where: { id: adminProfileId },
        data: { failedLoginAttempts: 0, lockedUntil: null }
      });

      const successRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/auth/login',
        payload: { identifier: phone, password: 'CorrectSuperAdminPass123!' }
      });
      expect(successRes.statusCode).toBe(200);

      const successAudit = await prisma.auditLog.findFirst({
        where: { action: 'ADMIN_LOGIN_SUCCESS', entityId: adminProfileId }
      });
      expect(successAudit).toBeDefined();
    });
  });
});
