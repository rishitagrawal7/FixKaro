import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { hashPassword } from '../src/utils/crypto.js';

describe('Admin Conventional Password Authentication API', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let testAdminUserId: string;
  const testPhone = '+919999988888';
  const testEmail = 'ops.test@fixkaro.in';
  const testPassword = 'StrongAdminPassword@2026';

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();
    await prisma.rateLimitRecord.deleteMany({
      where: { key: 'admin:login:ip:127.0.0.1' }
    });

    // Clean up any existing test user
    await prisma.user.deleteMany({
      where: {
        OR: [{ phone: testPhone }, { email: testEmail }]
      }
    });

    // Create test ADMIN user with scrypt hashed password
    const user = await prisma.user.create({
      data: {
        phone: testPhone,
        email: testEmail,
        role: UserRole.ADMIN,
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Test Automation Admin',
            department: 'Operations',
            passwordHash: hashPassword(testPassword),
            passwordResetRequired: false
          }
        }
      }
    });
    testAdminUserId = user.id;
  });

  afterAll(async () => {
    await prisma.user.deleteMany({
      where: {
        OR: [{ phone: testPhone }, { email: testEmail }]
      }
    });
    await prisma.$disconnect();
    await app.close();
  });

  it('rejects login with missing password or identifier', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: { identifier: testEmail }
    });
    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
  });

  it('rejects login with non-existent administrative account with generic error', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: 'nonexistent@fixkaro.in',
        password: 'SomePassword123'
      }
    });
    expect(res.statusCode).toBe(401);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('rejects login with incorrect password with generic error', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testEmail,
        password: 'WrongPassword@999'
      }
    });
    expect(res.statusCode).toBe(401);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('successfully logs in with valid email + password and receives valid JWT tokens', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testEmail,
        password: testPassword
      }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.user.role).toBe('ADMIN');
    expect(body.data.user.email).toBe(testEmail);
    expect(body.data.tokens.accessToken).toBeDefined();
    expect(body.data.tokens.tokenType).toBe('Bearer');
  });

  it('successfully logs in using registered phone as identifier', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testPhone,
        password: testPassword
      }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.user.phone).toBe(testPhone);
  });

  it('allows authenticated admin to change password and login with new password', async () => {
    // 1. Login to obtain access token
    const loginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testEmail,
        password: testPassword
      }
    });
    const { accessToken } = JSON.parse(loginRes.body).data.tokens;

    // 2. Change password
    const newPassword = 'NewSecretAdminPassword@2026';
    const changeRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/change-password',
      headers: {
        authorization: `Bearer ${accessToken}`
      },
      payload: {
        currentPassword: testPassword,
        newPassword
      }
    });
    expect(changeRes.statusCode).toBe(200);

    // 3. Old password should fail
    const oldLoginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testEmail,
        password: testPassword
      }
    });
    expect(oldLoginRes.statusCode).toBe(401);

    // 4. New password should succeed
    const newLoginRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/auth/login',
      payload: {
        identifier: testEmail,
        password: newPassword
      }
    });
    expect(newLoginRes.statusCode).toBe(200);
  });
});
