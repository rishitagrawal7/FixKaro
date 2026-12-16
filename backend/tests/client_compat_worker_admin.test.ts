import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { hashPassword, hashValue, verifyJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';

describe('Client Compatibility: Worker & Admin Auth, Token Rotation, Issuer/Audience, Role Separation', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  const testWorkerPhone = '+919876543210';
  const testAdminEmail = 'client.compat.admin@fixkaro.in';
  const testAdminPassword = 'StrongAdminPass@2026';
  let workerUserId: string;
  let adminUserId: string;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();

    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);

    // Clean up stale rate limits and users from prior test files
    await prisma.rateLimitRecord.deleteMany({
      where: {
        key: { in: [`otp:verify:phone:${testWorkerPhone}`, 'otp:verify:ip:127.0.0.1'] }
      }
    }).catch(() => {});
    await prisma.user.deleteMany({
      where: {
        OR: [{ phone: testWorkerPhone }, { email: testAdminEmail }]
      }
    });

    // Create test WORKER user
    const workerUser = await prisma.user.create({
      data: {
        phone: testWorkerPhone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Compat Test Worker',
            isOnline: true
          }
        }
      }
    });
    workerUserId = workerUser.id;

    // Create test ADMIN user
    const adminUser = await prisma.user.create({
      data: {
        phone: '+919876543211',
        email: testAdminEmail,
        role: UserRole.ADMIN,
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Compat Test Admin',
            department: 'Engineering',
            passwordHash: hashPassword(testAdminPassword),
            passwordResetRequired: false
          }
        }
      }
    });
    adminUserId = adminUser.id;
  });

  afterAll(async () => {
    await prisma.user.deleteMany({
      where: {
        OR: [{ phone: testWorkerPhone }, { email: testAdminEmail }]
      }
    });
    await prisma.$disconnect();
    await app.close();
  });

  describe('Worker Authentication & Role Separation', () => {
    let workerAccessToken: string;
    let workerRefreshToken: string;

    it('creates OTP and verifies worker login with issuer/aud claims', async () => {
      const otpCode = '123456';
      await prisma.otpVerification.create({
        data: {
          phone: testWorkerPhone,
          otpHash: hashValue(otpCode),
          expiresAt: new Date(Date.now() + 5 * 60 * 1000)
        }
      });

      const res = await app.inject({
        method: 'POST',
        // A professional signs in through the professional app's endpoint, not the customer one
        url: '/api/v1/worker/auth/verify-otp',
        payload: {
          phone: testWorkerPhone,
          otp: otpCode
        }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);
      expect(body.data.user.role).toBe('WORKER');

      workerAccessToken = body.data.tokens.accessToken;
      workerRefreshToken = body.data.tokens.refreshToken;
      expect(workerAccessToken).toBeDefined();
      expect(workerRefreshToken).toBeDefined();

      const claims = verifyJwt(workerAccessToken, getEnv().JWT_SECRET);
      expect(claims.iss).toBe('fixkaro-auth');
      expect(claims.aud).toBe('fixkaro-api');
      expect(claims.role).toBe('WORKER');
      expect(claims.sub).toBe(workerUserId);
    });

    it('allows worker to access worker profile endpoint', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/profile',
        headers: {
          authorization: `Bearer ${workerAccessToken}`
        }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);
      expect(body.data.fullName).toBe('Compat Test Worker');
    });

    it('rejects worker accessing admin endpoints with 403 Forbidden', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: {
          authorization: `Bearer ${workerAccessToken}`
        }
      });

      expect(res.statusCode).toBe(403);
      const body = res.json();
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('FORBIDDEN');
    });

    it('rotates refresh token on refresh and revokes previous token', async () => {
      const refreshRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: {
          refreshToken: workerRefreshToken
        }
      });

      expect(refreshRes.statusCode).toBe(200);
      const body = refreshRes.json();
      expect(body.success).toBe(true);
      const newAccessToken = body.data.accessToken;
      const newRefreshToken = body.data.refreshToken;

      expect(newAccessToken).toBeDefined();
      expect(newRefreshToken).toBeDefined();
      expect(newRefreshToken).not.toBe(workerRefreshToken);

      const replayRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: {
          refreshToken: workerRefreshToken
        }
      });

      expect(replayRes.statusCode).toBe(401);
    });
  });

  describe('Admin Authentication & Role Separation', () => {
    let adminAccessToken: string;
    let adminRefreshToken: string;

    it('authenticates admin with password and returns pinned claims', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/auth/login',
        payload: {
          identifier: testAdminEmail,
          password: testAdminPassword
        }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);
      expect(body.data.user.role).toBe('ADMIN');

      adminAccessToken = body.data.tokens.accessToken;
      adminRefreshToken = body.data.tokens.refreshToken;

      const claims = verifyJwt(adminAccessToken, getEnv().JWT_SECRET);
      expect(claims.iss).toBe('fixkaro-auth');
      expect(claims.aud).toBe('fixkaro-api');
      expect(claims.role).toBe('ADMIN');
      expect(claims.sub).toBe(adminUserId);
    });

    it('allows admin to access admin me and dashboard endpoints', async () => {
      const meRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/me',
        headers: {
          authorization: `Bearer ${adminAccessToken}`
        }
      });
      expect(meRes.statusCode).toBe(200);
      expect(meRes.json().success).toBe(true);

      const dashRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: {
          authorization: `Bearer ${adminAccessToken}`
        }
      });
      expect(dashRes.statusCode).toBe(200);
      expect(dashRes.json().success).toBe(true);
    });

    it('rejects admin accessing worker-only profile endpoint with 403 Forbidden', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/profile',
        headers: {
          authorization: `Bearer ${adminAccessToken}`
        }
      });

      expect(res.statusCode).toBe(403);
      expect(res.json().success).toBe(false);
    });

    it('rotates admin refresh token and enforces single-use', async () => {
      const refreshRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: {
          refreshToken: adminRefreshToken
        }
      });

      expect(refreshRes.statusCode).toBe(200);
      const body = refreshRes.json();
      expect(body.success).toBe(true);
      const newRefreshToken = body.data.refreshToken;
      expect(newRefreshToken).not.toBe(adminRefreshToken);

      const replayRes = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/refresh',
        payload: {
          refreshToken: adminRefreshToken
        }
      });
      expect(replayRes.statusCode).toBe(401);
    });
  });
});
