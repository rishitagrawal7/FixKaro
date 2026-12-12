import { describe, it, expect, afterEach } from 'vitest';
import { consumeDbRateLimit, checkOtpResendCooldown } from '../src/services/rate-limit.service.js';

function makeMockPrisma(points = 2, recentOtpAgeMs = 5000) {
  return {
    rateLimitRecord: {
      findUnique: async () => ({
        key: 'k1',
        points,
        expireAt: new Date(Date.now() + 60_000),
      }),
      update: async () => ({ points: points + 1 }),
      upsert: async () => ({ points: 1 }),
    },
    otpVerification: {
      findFirst: async () => ({
        createdAt: new Date(Date.now() - recentOtpAgeMs),
      }),
    },
  } as any;
}

describe('Test-only rate-limit env overrides guard', () => {
  const origNodeEnv = process.env.NODE_ENV;
  const origDbUrl = process.env.DATABASE_URL;
  const origMult = process.env.TEST_RATE_LIMIT_MULTIPLIER;
  const origCooldown = process.env.TEST_DISABLE_OTP_COOLDOWN;

  afterEach(() => {
    process.env.NODE_ENV = origNodeEnv;
    process.env.DATABASE_URL = origDbUrl;
    if (origMult === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER;
    else process.env.TEST_RATE_LIMIT_MULTIPLIER = origMult;
    if (origCooldown === undefined) delete process.env.TEST_DISABLE_OTP_COOLDOWN;
    else process.env.TEST_DISABLE_OTP_COOLDOWN = origCooldown;
  });

  it('refuses TEST_RATE_LIMIT_MULTIPLIER and TEST_DISABLE_OTP_COOLDOWN when NODE_ENV=production', async () => {
    process.env.NODE_ENV = 'production';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_load';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '10000';
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';

    const prisma = makeMockPrisma(2, 5000);
    const rl = await consumeDbRateLimit(prisma, 'k1', 2, 60_000);
    expect(rl.allowed).toBe(false);

    const cd = await checkOtpResendCooldown(prisma, '+919999000003', 60);
    expect(cd.allowed).toBe(false);
    expect(cd.retryAfter).toBeGreaterThan(0);
  });

  it('refuses overrides when DATABASE_URL is not an allowed test DB even if NODE_ENV=test', async () => {
    process.env.NODE_ENV = 'test';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_prod';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '10000';
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';

    const prisma = makeMockPrisma(2, 5000);
    const rl = await consumeDbRateLimit(prisma, 'k1', 2, 60_000);
    expect(rl.allowed).toBe(false);

    const cd = await checkOtpResendCooldown(prisma, '+919999000003', 60);
    expect(cd.allowed).toBe(false);
  });

  it('allows overrides when NODE_ENV=test and DATABASE_URL is an allowed test DB', async () => {
    process.env.NODE_ENV = 'test';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_load';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '10000';
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';

    const prisma = makeMockPrisma(2, 5000);
    const rl = await consumeDbRateLimit(prisma, 'k1', 2, 60_000);
    expect(rl.allowed).toBe(true);

    const cd = await checkOtpResendCooldown(prisma, '+919999000003', 60);
    expect(cd.allowed).toBe(true);
  });

  it('refuses overrides for a test-named database on another host', async () => {
    process.env.NODE_ENV = 'test';
    process.env.DATABASE_URL = 'postgresql://app:pw@db.example.com:5432/fixkaro_test_load';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '10000';
    process.env.TEST_DISABLE_OTP_COOLDOWN = 'true';

    const prisma = makeMockPrisma(2, 5000);
    expect((await consumeDbRateLimit(prisma, 'k1', 2, 60_000)).allowed).toBe(false);
    expect((await checkOtpResendCooldown(prisma, '+919999000003', 60)).allowed).toBe(false);
  });

  it('refuses overrides when NODE_ENV is development or unset, even on a local test DB', async () => {
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_load';
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '10000';
    for (const env of ['development', undefined]) {
      if (env === undefined) delete process.env.NODE_ENV; else process.env.NODE_ENV = env;
      expect((await consumeDbRateLimit(makeMockPrisma(2, 5000), 'k1', 2, 60_000)).allowed).toBe(false);
    }
  });
});
