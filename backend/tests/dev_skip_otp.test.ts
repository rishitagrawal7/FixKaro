import { describe, it, expect, beforeAll, afterAll, beforeEach, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';

describe('DEV_SKIP_OTP guard & behavior', () => {
  const prisma = new PrismaClient();
  const originalEnv = { ...process.env };

  beforeAll(async () => {
    await prisma.$connect();
  });

  afterAll(async () => {
    process.env = { ...originalEnv };
    await prisma.$disconnect();
  });

  beforeEach(() => {
    vi.resetModules();
    process.env = {
      ...originalEnv,
      NODE_ENV: 'test',
      DATABASE_URL: 'postgresql://postgres:freefire%40321@localhost:5432/fixkaro_test_b?schema=public',
    };
    delete process.env.DEV_SKIP_OTP;
  });

  it('requires valid OTP when DEV_SKIP_OTP is off (wrong code rejected)', async () => {
    process.env.DEV_SKIP_OTP = 'false';
    const { buildApp } = await import('../src/app.js');
    const app = buildApp(prisma);
    await app.ready();

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: '+919999000001', otp: '000000' },
    });

    expect(res.statusCode).toBe(400);
    await app.close();
  });

  it('allows demo phones (+919999000001, +919999000002, +919999000003) to login with real tokens when DEV_SKIP_OTP=true on fixkaro_test_b', async () => {
    process.env.DEV_SKIP_OTP = 'true';
    const { buildApp } = await import('../src/app.js');
    const app = buildApp(prisma);
    await app.ready();

    const adminRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: '+919999000001', otp: '000000' },
    });
    expect(adminRes.statusCode).toBe(200);
    const adminBody = JSON.parse(adminRes.payload);
    expect(adminBody.success).toBe(true);
    expect(adminBody.data.tokens.accessToken).toBeTruthy();
    expect(adminBody.data.tokens.refreshToken).toBeTruthy();

    const customerRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: '+919999000003', otp: '000000' },
    });
    expect(customerRes.statusCode).toBe(200);
    const customerBody = JSON.parse(customerRes.payload);
    expect(customerBody.success).toBe(true);
    expect(customerBody.data.tokens.accessToken).toBeTruthy();

    const workerRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      payload: { phone: '+919999000002', otp: '000000' },
    });
    expect(workerRes.statusCode).toBe(200);
    const workerBody = JSON.parse(workerRes.payload);
    expect(workerBody.success).toBe(true);
    expect(workerBody.data.tokens.accessToken).toBeTruthy();
    expect(workerBody.data.tokens.refreshToken).toBeTruthy();

    await app.close();
  });

  it('still requires OTP for non-demo phones even when DEV_SKIP_OTP=true', async () => {
    process.env.DEV_SKIP_OTP = 'true';
    const { buildApp } = await import('../src/app.js');
    const app = buildApp(prisma);
    await app.ready();

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: '+919876543210', otp: '000000' },
    });
    expect(res.statusCode).toBe(400);

    const workerRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      payload: { phone: '+919876543210', otp: '000000' },
    });
    expect(workerRes.statusCode).toBe(400);

    await app.close();
  });

  it('refuses to start (throws) if DEV_SKIP_OTP=true in production or against non-fixkaro_test_b DB', async () => {
    process.env.DEV_SKIP_OTP = 'true';
    process.env.NODE_ENV = 'production';
    const { getEnv } = await import('../src/config/env.js');
    expect(() => getEnv()).toThrow(/DEV_SKIP_OTP/i);

    vi.resetModules();
    process.env.NODE_ENV = 'development';
    process.env.DEV_SKIP_OTP = 'true';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro?schema=public';
    const { getEnv: getEnvWrongDb } = await import('../src/config/env.js');
    expect(() => getEnvWrongDb()).toThrow(/SAFETY GUARD/i);
  });
});
