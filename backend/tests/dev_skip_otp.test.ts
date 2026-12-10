import { describe, it, expect, beforeAll, afterAll, beforeEach, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';

describe('DEV_SKIP_OTP guard & behavior', () => {
  const prisma = new PrismaClient();
  const originalEnv = { ...process.env };
  const activeDbUrl =
    originalEnv.DATABASE_URL ||
    'postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public';

  beforeAll(async () => {
    await prisma.$connect();
  });

  afterAll(async () => {
    await prisma.rateLimitRecord.deleteMany({
      where: {
        key: {
          in: [
            'otp:verify:phone:+919999000001',
            'otp:verify:phone:+919999000002',
            'otp:verify:phone:+919999000003',
            'otp:verify:phone:+919800000999',
            'otp:verify:ip:127.0.0.1',
          ],
        },
      },
    }).catch(() => {});
    process.env = { ...originalEnv };
    await prisma.$disconnect();
  });

  beforeEach(() => {
    vi.resetModules();
    process.env = {
      ...originalEnv,
      NODE_ENV: 'test',
      DATABASE_URL: activeDbUrl,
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

  it('allows demo phones (+919999000001, +919999000002, +919999000003) to login with real tokens when DEV_SKIP_OTP=true', async () => {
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
      payload: { phone: '+919800000999', otp: '000000' },
    });
    expect(res.statusCode).toBe(400);

    const workerRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/auth/verify-otp',
      payload: { phone: '+919800000999', otp: '000000' },
    });
    expect(workerRes.statusCode).toBe(400);

    await app.close();
  });

  it('refuses to start (throws) in production, refuses non-allowed DBs, and allows fixkaro_ci only when CI=true', async () => {
    process.env.DEV_SKIP_OTP = 'true';
    process.env.NODE_ENV = 'production';
    const { getEnv } = await import('../src/config/env.js');
    expect(() => getEnv()).toThrow(/DEV_SKIP_OTP/i);

    // Non-CI: fixkaro_ci must be refused
    vi.resetModules();
    process.env.NODE_ENV = 'development';
    process.env.CI = 'false';
    process.env.DEV_SKIP_OTP = 'true';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_ci?schema=public';
    const { getEnv: getEnvNonCi } = await import('../src/config/env.js');
    expect(() => getEnvNonCi()).toThrow(/SAFETY GUARD/i);

    // CI=true: fixkaro_ci is allowed
    vi.resetModules();
    process.env.NODE_ENV = 'test';
    process.env.CI = 'true';
    process.env.DEV_SKIP_OTP = 'true';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_ci?schema=public';
    const { getEnv: getEnvCi } = await import('../src/config/env.js');
    expect(getEnvCi().DEV_SKIP_OTP).toBe(true);

    // CI=true: any other DB (e.g. fixkaro or fixkaro_prod) is STILL refused
    vi.resetModules();
    process.env.NODE_ENV = 'test';
    process.env.CI = 'true';
    process.env.DEV_SKIP_OTP = 'true';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_prod?schema=public';
    const { getEnv: getEnvOtherDb } = await import('../src/config/env.js');
    expect(() => getEnvOtherDb()).toThrow(/SAFETY GUARD/i);

    // The live database is refused too
    vi.resetModules();
    process.env.NODE_ENV = 'development';
    process.env.CI = 'false';
    process.env.DEV_SKIP_OTP = 'true';
    process.env.DATABASE_URL = 'postgresql://postgres:test@localhost:5432/fixkaro?schema=public';
    const { getEnv: getEnvWrongDb } = await import('../src/config/env.js');
    expect(() => getEnvWrongDb()).toThrow(/SAFETY GUARD/i);
  });
});
