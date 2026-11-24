import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { setEnvForTesting, resetEnvForTesting } from '../src/config/env.js';
import { consumeDbRateLimit } from '../src/services/rate-limit.service.js';
import { createRateLimiter } from '../src/middleware/rate-limit.middleware.js';

describe('Production Rate Limiting (No In-Memory Fallback)', () => {
  const originalNodeEnv = process.env.NODE_ENV;

  beforeEach(() => {
    resetEnvForTesting();
  });

  afterEach(() => {
    process.env.NODE_ENV = originalNodeEnv;
    resetEnvForTesting();
  });

  it('refuses to start buildApp in production when neither RateLimitRecord nor REDIS_URL is configured', () => {
    setEnvForTesting({
      NODE_ENV: 'production',
      CORS_ORIGINS: 'https://fixkaro.in',
      CORS_ORIGIN: 'https://fixkaro.in',
      JWT_SECRET: 'prod_strong_secret_key_that_is_over_32_characters_long',
      TRUST_PROXY: '1',
      RAZORPAY_KEY_ID: 'rzp_live_123456',
      RAZORPAY_KEY_SECRET: 'rzp_live_secret_1234567890123456',
      RAZORPAY_WEBHOOK_SECRET: 'rzp_live_webhook_1234567890123456',
      SMS_PROVIDER: 'production',
      SMS_GATEWAY_URL: 'https://sms.example.com/send',
      SMS_API_KEY: 'live_sms_key',
      PAYMENT_GATEWAY_PROVIDER: 'razorpay',
      DATABASE_URL: 'postgresql://user:pass@db.example.com:5432/fixkaro_prod?sslmode=require',
      REDIS_URL: undefined,
    });

    expect(() => buildApp(undefined)).toThrow(/Rate limiting requires a DB-backed store/);
    expect(() => buildApp({} as any)).toThrow(/Rate limiting requires a DB-backed store/);
  });

  it('starts buildApp in production when DB-backed RateLimitRecord is present', () => {
    setEnvForTesting({
      NODE_ENV: 'production',
      CORS_ORIGINS: 'https://fixkaro.in',
      CORS_ORIGIN: 'https://fixkaro.in',
      JWT_SECRET: 'prod_strong_secret_key_that_is_over_32_characters_long',
      TRUST_PROXY: '1',
      RAZORPAY_KEY_ID: 'rzp_live_123456',
      RAZORPAY_KEY_SECRET: 'rzp_live_secret_1234567890123456',
      RAZORPAY_WEBHOOK_SECRET: 'rzp_live_webhook_1234567890123456',
      SMS_PROVIDER: 'production',
      SMS_GATEWAY_URL: 'https://sms.example.com/send',
      SMS_API_KEY: 'live_sms_key',
      PAYMENT_GATEWAY_PROVIDER: 'razorpay',
      DATABASE_URL: 'postgresql://user:pass@db.example.com:5432/fixkaro_prod?sslmode=require',
      REDIS_URL: undefined,
    });

    const mockPrisma: any = {
      rateLimitRecord: {
        findUnique: async () => null,
        update: async () => ({ points: 1, expireAt: new Date(Date.now() + 60000) }),
        upsert: async () => ({ points: 1, expireAt: new Date(Date.now() + 60000) }),
      },
    };

    const app = buildApp(mockPrisma);
    expect(app).toBeDefined();
  });

  it('consumeDbRateLimit throws in production when DB fails instead of falling back to memory', async () => {
    process.env.NODE_ENV = 'production';
    const brokenPrisma: any = {
      rateLimitRecord: {
        findUnique: async () => {
          throw new Error('DB connection lost');
        },
      },
    };

    await expect(
      consumeDbRateLimit(brokenPrisma, 'prod-key-1', 5, 60000)
    ).rejects.toThrow('DB connection lost');
  });

  it('createRateLimiter uses DB RateLimitRecord in production and returns 503 if store fails', async () => {
    process.env.NODE_ENV = 'production';
    const records = new Map<string, { points: number; expireAt: Date }>();

    const mockPrisma: any = {
      rateLimitRecord: {
        findUnique: async ({ where }: any) => records.get(where.key) ?? null,
        update: async ({ where }: any) => {
          const rec = records.get(where.key)!;
          rec.points += 1;
          return rec;
        },
        upsert: async ({ where, create }: any) => {
          const rec = { points: create.points, expireAt: create.expireAt };
          records.set(where.key, rec);
          return rec;
        },
      },
    };

    const limiter = createRateLimiter({ maxRequests: 2, windowMs: 60000 });
    const makeReply = () => {
      const headers: Record<string, any> = {};
      let statusCode = 200;
      let sentBody: any = null;
      return {
        headers,
        get statusCode() { return statusCode; },
        get sentBody() { return sentBody; },
        header(k: string, v: any) { headers[k] = v; return this; },
        status(code: number) {
          statusCode = code;
          return { send: (b: any) => { sentBody = b; return b; } };
        },
      };
    };

    const req: any = {
      ip: '1.2.3.4',
      routeOptions: { url: '/api/v1/auth/request-otp' },
      body: {},
      id: 'req-1',
      server: { prisma: mockPrisma },
    };

    const r1 = makeReply();
    await limiter(req, r1 as any);
    expect(r1.statusCode).toBe(200);
    expect(records.size).toBe(1);

    const r2 = makeReply();
    await limiter(req, r2 as any);
    expect(r2.statusCode).toBe(200);

    const r3 = makeReply();
    await limiter(req, r3 as any);
    expect(r3.statusCode).toBe(429);
    expect(r3.sentBody.error.code).toBe('RATE_LIMIT_EXCEEDED');

    // Now break DB store — must return 503, not fall back to memory
    req.server.prisma = {
      rateLimitRecord: {
        findUnique: async () => { throw new Error('DB down'); },
      },
    };
    const r4 = makeReply();
    await limiter(req, r4 as any);
    expect(r4.statusCode).toBe(503);
    expect(r4.sentBody.error.code).toBe('RATE_LIMIT_STORE_UNAVAILABLE');
  });
});
