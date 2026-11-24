import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { PrismaClient, UserRole } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt, verifyJwt, hashPassword } from '../src/utils/crypto.js';
import { getTestOtp } from '../src/services/sms.service.js';

function decodeJwtPayload(token: string): any {
  return JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'));
}

function forgeToken(payload: any, secret: string): string {
  const header = { alg: 'HS256', typ: 'JWT' };
  const h = Buffer.from(JSON.stringify(header)).toString('base64url');
  const p = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = crypto.createHmac('sha256', secret).update(`${h}.${p}`).digest('base64url');
  return `${h}.${p}.${sig}`;
}

describe('Security Compatibility: Customer, Worker & Admin Token Rotation, Iss/Aud & Role Separation', () => {
  let app: FastifyInstance;
  const prisma = new PrismaClient();
  const env = getEnv();

  const customerPhone = '+919911223344';
  const workerPhone = '+919922334455';
  const adminPhone = '+919933445566';
  const adminEmail = 'security_compat_admin@fixkaro.in';
  const adminPassword = 'AdminPassword#2026';

  let customerUserId: string;
  let workerUserId: string;
  let adminUserId: string;

  beforeAll(async () => {
    app = await buildApp(prisma);
    await app.ready();

    // Clean up any existing test records
    await prisma.otpVerification.deleteMany({
      where: { phone: { in: [customerPhone, workerPhone, adminPhone] } }
    });
    await prisma.user.deleteMany({
      where: {
        OR: [
          { phone: { in: [customerPhone, workerPhone, adminPhone] } },
          { email: adminEmail }
        ]
      }
    });

    // Create customer user
    const customer = await prisma.user.create({
      data: {
        phone: customerPhone,
        role: UserRole.CUSTOMER,
        customerProfile: {
          create: { fullName: 'Compat Customer', referralCode: 'COMPAT123' }
        }
      }
    });
    customerUserId = customer.id;

    // Create worker user
    const worker = await prisma.user.create({
      data: {
        phone: workerPhone,
        role: UserRole.WORKER,
        workerProfile: {
          create: {
            fullName: 'Compat Worker',
            address: '123 Tech Lane',
            city: 'Patna',
            pincode: '800001',
            isOnline: true
          }
        }
      }
    });
    workerUserId = worker.id;

    // Create admin user
    const passwordHash = hashPassword(adminPassword);
    const admin = await prisma.user.create({
      data: {
        phone: adminPhone,
        email: adminEmail,
        role: UserRole.ADMIN,
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Compat Admin',
            department: 'Security',
            passwordHash,
            passwordResetRequired: false
          }
        }
      }
    });
    adminUserId = admin.id;
  });

  afterAll(async () => {
    const userIds = [customerUserId, workerUserId, adminUserId].filter(Boolean);
    if (userIds.length > 0) {
      await prisma.refreshToken.deleteMany({
        where: { userId: { in: userIds } }
      });
      await prisma.user.deleteMany({
        where: { id: { in: userIds } }
      });
    }
    await prisma.otpVerification.deleteMany({
      where: { phone: { in: [customerPhone, workerPhone, adminPhone] } }
    });
    await app.close();
  });

  it('Worker login, role separation and access to worker endpoints', async () => {
    // Clear cooldown / rate limit
    await prisma.otpVerification.deleteMany({ where: { phone: workerPhone } });
    await prisma.rateLimitRecord.deleteMany({
      where: {
        key: {
          in: [
            `otp:req:phone:${workerPhone}`,
            `otp:verify:phone:${workerPhone}`,
            'otp:req:ip:127.0.0.1',
            'otp:verify:ip:127.0.0.1'
          ]
        }
      }
    });

    // 1. Worker OTP login
    const reqOtp = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: workerPhone }
    });
    expect(reqOtp.statusCode).toBe(200);

    const otp = getTestOtp(workerPhone)!;
    expect(otp).toBeDefined();

    // Verify OTP via worker auth route
    const verifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      payload: { phone: workerPhone, otp }
    });
    expect(verifyRes.statusCode).toBe(200);
    const workerBody = verifyRes.json();
    const workerAccessToken = workerBody.data.tokens.accessToken;
    const workerRefreshToken = workerBody.data.tokens.refreshToken;
    expect(workerAccessToken).toBeDefined();
    expect(workerRefreshToken).toBeDefined();

    // Verify JWT payload has pinned claims
    const decoded = decodeJwtPayload(workerAccessToken);
    expect(decoded.role).toBe('WORKER');
    expect(decoded.iss).toBe('fixkaro-auth');
    expect(decoded.aud).toBe('fixkaro-api');

    // 2. Worker calls worker endpoint
    const profileRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${workerAccessToken}` }
    });
    expect(profileRes.statusCode).toBe(200);

    // 3. Worker token receives 403 on admin endpoint
    const adminRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${workerAccessToken}` }
    });
    expect(adminRes.statusCode).toBe(403);
  });

  it('Admin password login, role separation and access to admin endpoints', async () => {
    await prisma.rateLimitRecord.deleteMany({
      where: { key: 'admin:login:ip:127.0.0.1' }
    });

    const loginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: { identifier: adminEmail, password: adminPassword }
    });
    expect(loginRes.statusCode).toBe(200);
    const body = loginRes.json();
    const adminToken = body.data.tokens.accessToken;
    expect(adminToken).toBeDefined();

    // Verify JWT claims
    const decoded = decodeJwtPayload(adminToken);
    expect(decoded.role).toBe('ADMIN');
    expect(decoded.iss).toBe('fixkaro-auth');
    expect(decoded.aud).toBe('fixkaro-api');

    // Admin calls admin endpoint
    const dashRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(dashRes.statusCode).toBe(200);

    // Admin token receives 403 on worker endpoints (role separation)
    const workerRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(workerRes.statusCode).toBe(403);
  });

  it('Customer login and role isolation from admin/worker routes', async () => {
    // Clear cooldown / rate limit
    await prisma.otpVerification.deleteMany({ where: { phone: customerPhone } });
    await prisma.rateLimitRecord.deleteMany({
      where: {
        key: {
          in: [
            `otp:req:phone:${customerPhone}`,
            `otp:verify:phone:${customerPhone}`,
            'otp:req:ip:127.0.0.1',
            'otp:verify:ip:127.0.0.1'
          ]
        }
      }
    });

    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: customerPhone }
    });
    const otp = getTestOtp(customerPhone)!;

    const verifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: customerPhone, otp }
    });
    expect(verifyRes.statusCode).toBe(200);
    const customerToken = verifyRes.json().data.tokens.accessToken;

    const decoded = decodeJwtPayload(customerToken);
    expect(decoded.role).toBe('CUSTOMER');
    expect(decoded.iss).toBe('fixkaro-auth');
    expect(decoded.aud).toBe('fixkaro-api');

    // Customer calling worker profile -> 403
    const workerRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(workerRes.statusCode).toBe(403);

    // Customer calling admin dashboard -> 403
    const adminRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(adminRes.statusCode).toBe(403);
  });

  it('Token rotation on refresh and reuse revocation', async () => {
    // Clear cooldown / rate limit
    await prisma.otpVerification.deleteMany({ where: { phone: customerPhone } });
    await prisma.rateLimitRecord.deleteMany({
      where: {
        key: {
          in: [
            `otp:req:phone:${customerPhone}`,
            `otp:verify:phone:${customerPhone}`,
            'otp:req:ip:127.0.0.1',
            'otp:verify:ip:127.0.0.1'
          ]
        }
      }
    });

    await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: customerPhone }
    });
    const otp = getTestOtp(customerPhone)!;

    const verifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: customerPhone, otp }
    });
    expect(verifyRes.statusCode).toBe(200);
    const { refreshToken: originalRefreshToken } = verifyRes.json().data.tokens;

    // Refresh token once -> rotates
    const refresh1 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: originalRefreshToken }
    });
    expect(refresh1.statusCode).toBe(200);
    const { accessToken: newAccess, refreshToken: rotatedRefreshToken } = refresh1.json().data;
    expect(rotatedRefreshToken).not.toBe(originalRefreshToken);
    expect(newAccess).toBeDefined();

    // Verify rotated token works for a second refresh
    const refresh2 = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: rotatedRefreshToken }
    });
    expect(refresh2.statusCode).toBe(200);

    // Reusing the original refresh token triggers reuse detection -> 401
    const reuseAttempt = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: originalRefreshToken }
    });
    expect(reuseAttempt.statusCode).toBe(401);
    expect(reuseAttempt.json().error.code).toBe('INVALID_REFRESH_TOKEN');
  });

  it('Rejects tokens with mismatched issuer or audience', async () => {
    const now = Math.floor(Date.now() / 1000);
    // Bad issuer
    const badIssToken = forgeToken(
      { userId: customerUserId, role: 'CUSTOMER', iss: 'attacker-issuer', aud: 'fixkaro-api', iat: now, exp: now + 900 },
      env.JWT_SECRET
    );
    const resBadIss = await app.inject({
      method: 'GET',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${badIssToken}` }
    });
    expect(resBadIss.statusCode).toBe(401);

    // Bad audience
    const badAudToken = forgeToken(
      { userId: customerUserId, role: 'CUSTOMER', iss: 'fixkaro-auth', aud: 'attacker-aud', iat: now, exp: now + 900 },
      env.JWT_SECRET
    );
    const resBadAud = await app.inject({
      method: 'GET',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${badAudToken}` }
    });
    expect(resBadAud.statusCode).toBe(401);
  });
});
