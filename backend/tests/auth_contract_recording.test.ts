import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, VerificationStatus } from '@prisma/client';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildApp } from '../src/app.js';
import { DevSmsProvider, DevTestSmsProvider } from '../src/services/sms.service.js';
import { hashPassword } from '../src/utils/crypto.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const FIXTURE_PATH = path.resolve(__dirname, '../../test/fixtures/auth_contract_responses.json');

type JsonShape = Record<string, unknown>;

function assertSameShape(actual: unknown, expected: unknown, trail = 'root'): void {
  if (expected === null) {
    expect(actual, `${trail} should be null or primitive`).toBe(null);
    return;
  }
  if (Array.isArray(expected)) {
    expect(Array.isArray(actual), `${trail} should be an array`).toBe(true);
    const actualArr = actual as unknown[];
    if (expected.length > 0 && actualArr.length > 0) {
      assertSameShape(actualArr[0], expected[0], `${trail}[0]`);
    }
    return;
  }
  if (typeof expected === 'object') {
    expect(typeof actual === 'object' && actual !== null && !Array.isArray(actual), `${trail} should be an object`).toBe(true);
    const actualObj = actual as JsonShape;
    const expectedObj = expected as JsonShape;
    expect(Object.keys(actualObj).sort(), `${trail} keys mismatch`).toEqual(Object.keys(expectedObj).sort());
    for (const key of Object.keys(expectedObj)) {
      assertSameShape(actualObj[key], expectedObj[key], `${trail}.${key}`);
    }
    return;
  }
  expect(typeof actual, `${trail} type mismatch`).toBe(typeof expected);
}

function getGeneratedOtp(phone: string): string | undefined {
  return DevSmsProvider.getTestOtp(phone) ?? DevTestSmsProvider.getOtp(phone);
}

describe('Auth & Profile Contract Recording (Real app.inject)', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  const customerPhone = '+919876500111';
  const workerPhone = '+919876500222';
  const adminPhone = '+919876500333';
  const adminEmail = 'contract.admin@fixkaro.in';
  const adminPassword = 'ContractAdmin@2026';

  beforeAll(async () => {
    prisma = new PrismaClient();
    app = await buildApp(prisma);

    await prisma.rateLimitRecord.deleteMany({
      where: {
        OR: [
          { key: { contains: customerPhone } },
          { key: { contains: workerPhone } },
          { key: { contains: adminPhone } },
          { key: 'admin:login:ip:127.0.0.1' },
          { key: 'otp:req:ip:127.0.0.1' },
          { key: 'otp:verify:ip:127.0.0.1' }
        ]
      }
    });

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

    await prisma.user.create({
      data: {
        phone: adminPhone,
        email: adminEmail,
        role: UserRole.ADMIN,
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Contract Test Admin',
            department: 'Operations',
            passwordHash: hashPassword(adminPassword),
            passwordResetRequired: false
          }
        }
      }
    });
  });

  afterAll(async () => {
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
    await prisma.$disconnect();
    await app.close();
  });

  it('records and verifies real backend response shapes across customer, worker, and admin auth endpoints', async () => {
    // 1. Customer send OTP
    const custReqRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: customerPhone }
    });
    expect(custReqRes.statusCode).toBe(200);
    const custReqBody = JSON.parse(custReqRes.body);
    const custOtp = getGeneratedOtp(customerPhone);
    expect(custOtp).toMatch(/^\d{6}$/);

    // 2. Customer verify OTP
    const custVerifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: customerPhone, otp: custOtp }
    });
    expect(custVerifyRes.statusCode).toBe(200);
    const custVerifyBody = JSON.parse(custVerifyRes.body);
    expect(custVerifyBody.data.user.role).toBe('CUSTOMER');
    expect(custVerifyBody.data.tokens.accessToken).toBeTypeOf('string');

    // 3. Customer profile
    const custProfileRes = await app.inject({
      method: 'GET',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${custVerifyBody.data.tokens.accessToken}` }
    });
    expect(custProfileRes.statusCode).toBe(200);
    const custProfileBody = JSON.parse(custProfileRes.body);

    // 4. Customer refresh
    const refreshRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/refresh',
      payload: { refreshToken: custVerifyBody.data.tokens.refreshToken }
    });
    expect(refreshRes.statusCode).toBe(200);
    const refreshBody = JSON.parse(refreshRes.body);

    // 5. Customer logout
    const logoutRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/logout',
      payload: { refreshToken: refreshBody.data.refreshToken }
    });
    expect(logoutRes.statusCode).toBe(200);
    const logoutBody = JSON.parse(logoutRes.body);

    // 6. Worker send OTP
    const wrkReqRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/request-otp',
      payload: { phone: workerPhone }
    });
    expect(wrkReqRes.statusCode).toBe(200);
    const wrkReqBody = JSON.parse(wrkReqRes.body);
    const wrkOtp = getGeneratedOtp(workerPhone);
    expect(wrkOtp).toMatch(/^\d{6}$/);

    // 7. Worker verify OTP
    const wrkVerifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      payload: { phone: workerPhone, otp: wrkOtp }
    });
    expect(wrkVerifyRes.statusCode).toBe(200);
    const wrkVerifyBody = JSON.parse(wrkVerifyRes.body);
    expect(wrkVerifyBody.data.user.role).toBe('WORKER');
    expect(wrkVerifyBody.data.tokens.accessToken).toBeTypeOf('string');

    // Create worker profile so GET /api/v1/worker/profile returns 200
    await prisma.workerProfile.create({
      data: {
        userId: wrkVerifyBody.data.user.id,
        fullName: 'Contract Test Worker',
        city: 'Gwalior',
        pincode: '474001',
        selectedServices: ['Plumber'],
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true
      }
    });

    // 8. Worker profile
    const wrkProfileRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${wrkVerifyBody.data.tokens.accessToken}` }
    });
    expect(wrkProfileRes.statusCode).toBe(200);
    const wrkProfileBody = JSON.parse(wrkProfileRes.body);

    // 9. Admin login
    const adminLoginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: { identifier: adminEmail, password: adminPassword }
    });
    expect(adminLoginRes.statusCode).toBe(200);
    const adminLoginBody = JSON.parse(adminLoginRes.body);

    // 10. Admin me
    const adminMeRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/me',
      headers: { authorization: `Bearer ${adminLoginBody.data.tokens.accessToken}` }
    });
    expect(adminMeRes.statusCode).toBe(200);
    const adminMeBody = JSON.parse(adminMeRes.body);

    const recorded = {
      customerRequestOtp: custReqBody,
      customerVerifyOtp: custVerifyBody,
      customerProfile: custProfileBody,
      authRefresh: refreshBody,
      authLogout: logoutBody,
      workerRequestOtp: wrkReqBody,
      workerVerifyOtp: wrkVerifyBody,
      workerProfile: wrkProfileBody,
      adminLogin: adminLoginBody,
      adminMe: adminMeBody
    };

    if (process.env.RECORD_AUTH_FIXTURES === '1' || !fs.existsSync(FIXTURE_PATH)) {
      fs.mkdirSync(path.dirname(FIXTURE_PATH), { recursive: true });
      fs.writeFileSync(FIXTURE_PATH, JSON.stringify(recorded, (k, v) => (k === 'accessToken' || k === 'refreshToken' ? `test-${k}` : v), 2) + '\n', 'utf8');
    }

    const saved = JSON.parse(fs.readFileSync(FIXTURE_PATH, 'utf8'));
    assertSameShape(recorded, saved);
  });
});
