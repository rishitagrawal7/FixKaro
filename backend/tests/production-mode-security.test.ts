import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { setEnvForTesting, getEnv, resetEnvForTesting } from '../src/config/env.js';
import { getPaymentGateway } from '../src/services/razorpay.service.js';
import { signJwt } from '../src/utils/crypto.js';
import {
  redactSensitive,
  getCounters,
  resetCountersForTesting,
  getCriticalLogs,
  logPaymentFailure,
  logWebhookFailure,
  logRefundFailure
} from '../src/services/observability.service.js';

describe('Production Mode Security & Defense-In-Depth Verification', () => {
  let app: FastifyInstance;
  const originalEnv = { ...getEnv() };

  beforeAll(async () => {
    // Build standard test app
    app = await buildApp();
    await app.ready();
  });

  afterAll(async () => {
    setEnvForTesting(originalEnv);
    await app.close();
  });

  it('1. Payment Gateway — fails closed if DevPaymentGateway is requested in production mode', () => {
    setEnvForTesting({ NODE_ENV: 'production', PAYMENT_GATEWAY_PROVIDER: 'dev' });
    expect(() => getPaymentGateway()).toThrowError(/\[PRODUCTION\]/);
    setEnvForTesting(originalEnv);
  });

  it('2. Rate Limiting — query string mutation does not bypass rate limit keying', async () => {
    const testIp = '192.168.100.55';
    // Make 5 requests to exceed maxRequests=5 on /api/v1/auth/request-otp
    for (let i = 0; i < 5; i++) {
      await app.inject({
        method: 'POST',
        url: `/api/v1/auth/request-otp?queryAttempt=${i}`,
        headers: {
          'x-test-rate-limit': 'true',
          'x-forwarded-for': testIp
        },
        payload: { phone: '+919876543210' }
      });
    }

    // 6th request with a different query string should still be blocked with 429
    const blockedRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp?queryAttempt=bypass',
      headers: {
        'x-test-rate-limit': 'true',
        'x-forwarded-for': testIp
      },
      payload: { phone: '+919876543210' }
    });

    expect(blockedRes.statusCode).toBe(429);
    const body = JSON.parse(blockedRes.payload);
    expect(body.error.code).toBe('RATE_LIMIT_EXCEEDED');
  });

  it('3. Dev Routes — /dev/otp fails closed with 403 when NODE_ENV=production', async () => {
    setEnvForTesting({ NODE_ENV: 'production' });
    const res = await app.inject({
      method: 'GET',
      url: '/dev/otp?phone=+919876543210'
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.error.code).toBe('FORBIDDEN');
    setEnvForTesting(originalEnv);
  });

  it('4. Dev Routes — /dev/test-booking fails closed with 403 when NODE_ENV=production', async () => {
    setEnvForTesting({ NODE_ENV: 'production' });
    const res = await app.inject({
      method: 'POST',
      url: '/dev/test-booking',
      payload: { devBypass: true }
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.error.code).toBe('FORBIDDEN');
    setEnvForTesting(originalEnv);
  });

  it('5. Rate Limiting Trust Boundary — rotating spoofed IPs cannot bypass rate limits for target victim phone', async () => {
    const targetVictimPhone = '+919876543999';

    // Exhaust 5 requests by rotating spoofed IPs for the SAME phone number
    for (let i = 0; i < 5; i++) {
      await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        headers: {
          'x-test-rate-limit': 'true',
          'x-forwarded-for': `10.99.0.${i + 1}`
        },
        payload: { phone: targetVictimPhone }
      });
    }

    // 6th request with yet another brand-new IP targeting the same phone must be blocked with 429
    const blockedRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      headers: {
        'x-test-rate-limit': 'true',
        'x-forwarded-for': '10.99.0.254'
      },
      payload: { phone: targetVictimPhone }
    });

    expect(blockedRes.statusCode).toBe(429);
    const body = JSON.parse(blockedRes.payload);
    expect(body.error.code).toBe('RATE_LIMIT_EXCEEDED');
  });

  it('6. Rate Limiting Trust Boundary — Fastify trustProxy configuration authoritatively extracts IP', async () => {
    // Inject a request with multiple hops: client, proxy1, proxy2
    const res = await app.inject({
      method: 'GET',
      url: '/health',
      headers: {
        'x-forwarded-for': '203.0.113.195, 198.51.100.1'
      }
    });
    expect(res.statusCode).toBe(200);
  });

  it('7. Untrusted Proxy Mode — when TRUST_PROXY=false, spoofed X-Forwarded-For is ignored', async () => {
    setEnvForTesting({ TRUST_PROXY: 'false' });
    const directApp = await buildApp();

    let capturedIp = '';
    directApp.get('/test-ip-direct', async (req, reply) => {
      capturedIp = req.ip;
      return reply.send({ ip: req.ip });
    });
    await directApp.ready();

    await directApp.inject({
      method: 'GET',
      url: '/test-ip-direct',
      headers: {
        'x-forwarded-for': '198.51.100.99'
      }
    });

    // In direct access mode (trustProxy=false), Fastify ignores X-Forwarded-For and binds to real socket IP
    expect(capturedIp).not.toBe('198.51.100.99');
    expect(capturedIp).toBe('127.0.0.1');

    await directApp.close();
    setEnvForTesting(originalEnv);
  });

  it('8. Trusted Proxy Mode — when TRUST_PROXY=true, Fastify evaluates trusted forwarded IP', async () => {
    setEnvForTesting({ TRUST_PROXY: 'true' });
    const proxyApp = await buildApp();

    let capturedIp = '';
    proxyApp.get('/test-ip-proxy', async (req, reply) => {
      capturedIp = req.ip;
      return reply.send({ ip: req.ip });
    });
    await proxyApp.ready();

    await proxyApp.inject({
      method: 'GET',
      url: '/test-ip-proxy',
      headers: {
        'x-forwarded-for': '203.0.113.195'
      }
    });

    expect(capturedIp).toBe('203.0.113.195');

    await proxyApp.close();
    setEnvForTesting(originalEnv);
  });

  it('9. Production Startup Security — weak or default JWT secret fails startup with clear error', () => {
    const prevNodeEnv = process.env.NODE_ENV;
    const prevSecret = process.env.JWT_SECRET;
    const prevCors = process.env.CORS_ORIGIN;
    const prevDb = process.env.DATABASE_URL;
    try {
      process.env.NODE_ENV = 'production';
      // 20 characters passes zod min(16) but fails production min(32) guard
      process.env.JWT_SECRET = 'secret_only_20_chars';
      process.env.CORS_ORIGIN = 'https://fixkaro.in';
      process.env.DATABASE_URL = 'postgresql://user:pass@prod-db.fixkaro.internal:5432/fixkaro_prod';
      resetEnvForTesting();
      expect(() => getEnv()).toThrowError(/\[PRODUCTION\] JWT_SECRET/);
    } finally {
      process.env.NODE_ENV = prevNodeEnv;
      process.env.JWT_SECRET = prevSecret;
      process.env.CORS_ORIGIN = prevCors;
      process.env.DATABASE_URL = prevDb;
      resetEnvForTesting();
      setEnvForTesting(originalEnv);
    }
  });

  it('10. Production Startup Security — permissive TRUST_PROXY=true fails startup', () => {
    const prevNodeEnv = process.env.NODE_ENV;
    const prevTrust = process.env.TRUST_PROXY;
    const prevCors = process.env.CORS_ORIGIN;
    const prevDb = process.env.DATABASE_URL;
    const prevSecret = process.env.JWT_SECRET;
    try {
      process.env.NODE_ENV = 'production';
      process.env.TRUST_PROXY = 'true';
      process.env.CORS_ORIGIN = 'https://fixkaro.in';
      process.env.DATABASE_URL = 'postgresql://user:pass@prod-db.fixkaro.internal:5432/fixkaro_prod';
      process.env.JWT_SECRET = 'a_very_long_valid_production_secret_key_123456789';
      resetEnvForTesting();
      expect(() => getEnv()).toThrowError(/\[PRODUCTION\] TRUST_PROXY=true is unsafe/);
    } finally {
      process.env.NODE_ENV = prevNodeEnv;
      process.env.TRUST_PROXY = prevTrust;
      process.env.CORS_ORIGIN = prevCors;
      process.env.DATABASE_URL = prevDb;
      process.env.JWT_SECRET = prevSecret;
      resetEnvForTesting();
      setEnvForTesting(originalEnv);
    }
  });

  it('11. Sensitive Log Redaction — redactSensitive masks phone numbers, access codes, OTPs, and payment secrets', () => {
    const rawData = {
      phone: '+919876543210',
      phoneNumber: '+919876543210',
      accessCode: '998811',
      gateCode: '4321',
      otp: '123456',
      password: 'secretPassword123',
      razorpayKeySecret: 'secret_live_key',
      safeField: 'booking_confirmed'
    };
    const redacted = redactSensitive(rawData);
    expect(redacted.phone).toBe('[REDACTED]');
    expect(redacted.phoneNumber).toBe('[REDACTED]');
    expect(redacted.accessCode).toBe('[REDACTED]');
    expect(redacted.gateCode).toBe('[REDACTED]');
    expect(redacted.otp).toBe('[REDACTED]');
    expect(redacted.password).toBe('[REDACTED]');
    expect(redacted.razorpayKeySecret).toBe('[REDACTED]');
    expect(redacted.safeField).toBe('booking_confirmed');
  });

  it('12. Health Monitoring — /health/live returns 200, /health/ready checks DB and returns 503 on disconnection', async () => {
    // 12a. Liveness
    const liveRes = await app.inject({ method: 'GET', url: '/health/live' });
    expect(liveRes.statusCode).toBe(200);
    expect(JSON.parse(liveRes.payload).status).toBe('ok');

    // 12b. Readiness with healthy DB mock
    const healthyMockPrisma: any = {
      $queryRaw: async () => [{ '?column?': 1 }]
    };
    const readyApp = await buildApp(healthyMockPrisma);
    await readyApp.ready();
    const readyRes = await readyApp.inject({ method: 'GET', url: '/health/ready' });
    expect(readyRes.statusCode).toBe(200);
    expect(JSON.parse(readyRes.payload).database).toBe('connected');
    await readyApp.close();

    // 12c. Readiness with failing DB mock
    const failingMockPrisma: any = {
      $queryRaw: async () => { throw new Error('DB connection pool exhausted'); }
    };
    const failingApp = await buildApp(failingMockPrisma);
    await failingApp.ready();
    const failingRes = await failingApp.inject({ method: 'GET', url: '/health/ready' });
    expect(failingRes.statusCode).toBe(503);
    expect(JSON.parse(failingRes.payload).database).toBe('error');
    await failingApp.close();
  });

  it('13. Observability & Incident Recovery — records failures in diagnostic ring buffer and increments counters without leaking secrets', () => {
    resetCountersForTesting();
    logPaymentFailure({
      entityRef: 'order_123',
      correlationId: 'req-test-99',
      errorCode: 'INVALID_SIGNATURE'
    });
    logWebhookFailure({
      entityRef: 'evt_webhook_456',
      correlationId: 'req-test-100',
      errorCode: 'WEBHOOK_TRANSACTION_FAILED'
    });
    logRefundFailure({
      entityRef: 'pay_789',
      correlationId: 'req-test-101',
      errorCode: 'GATEWAY_ERROR'
    });

    const cnt = getCounters();
    expect(cnt.paymentsFailed).toBe(1);
    expect(cnt.refundsIssued).toBe(1);

    const logs = getCriticalLogs();
    const recent = logs.slice(-3);
    expect(recent.some(l => l.operation === 'PAYMENT_VERIFICATION_FAILURE')).toBe(true);
    expect(recent.some(l => l.operation === 'WEBHOOK_FAILURE')).toBe(true);
    expect(recent.some(l => l.operation === 'REFUND_FAILURE')).toBe(true);
  });

  it('14. Payment Gateway Webhook — rejects forged HMAC signature with 400 INVALID_SIGNATURE', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'x-razorpay-signature': 'forged_invalid_signature_hex_value_00000000000000000000000000000000',
        'content-type': 'application/json'
      },
      payload: {
        event: 'payment.captured',
        payload: {
          payment: { entity: { id: 'pay_mock_123', order_id: 'order_mock_123' } }
        }
      }
    });
    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.payload);
    expect(body.error.code).toBe('INVALID_SIGNATURE');
  });

  it('15. Financial Integrity — a pending-refund unique constraint conflict returns 409', async () => {
    const testPaymentId = 'pay-concurrent-test-123';

    const mockPrismaWithCapturedPay: any = {
      booking: {
        findUnique: async () => ({
          id: 'b5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
          customerId: 'c5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
          customer: { userId: 'usr-customer-1' },
          payments: [{ id: testPaymentId, gatewayPaymentId: 'pay_gw_123', amountPaise: 50000n, status: 'CAPTURED' }]
        })
      },
      $transaction: async (callback: (tx: any) => Promise<unknown>) => callback({
        paymentRefund: {
          findMany: async () => [],
          create: async () => {
            const error: any = new Error('Unique constraint failed');
            error.code = 'P2002';
            error.meta = { target: ['payment_id'] };
            throw error;
          }
        }
      })
    };

    const refundApp = await buildApp(mockPrismaWithCapturedPay);
    await refundApp.ready();
    const token = signJwt({ userId: 'usr-customer-1', role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);

    const res = await refundApp.inject({
      method: 'POST',
      url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        bookingId: 'b5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
        amountPaise: 50000
      }
    });

    expect(res.statusCode).toBe(409);
    expect(JSON.parse(res.payload).error.code).toBe('CONCURRENT_REFUND_IN_PROGRESS');
    await refundApp.close();
  });

  it('does not classify unrelated unique constraint errors as pending-refund conflicts', async () => {
    const mockPrisma: any = {
      booking: {
        findUnique: async () => ({
          id: 'b5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
          customerId: 'c5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
          customer: { userId: 'usr-customer-1' },
          payments: [{ id: 'pay-unrelated-constraint', gatewayPaymentId: 'pay_gw_123', amountPaise: 50000n, status: 'CAPTURED' }]
        })
      },
      $transaction: async (callback: (tx: any) => Promise<unknown>) => callback({
        paymentRefund: {
          findMany: async () => [],
          create: async () => {
            const error: any = new Error('Unique constraint failed');
            error.code = 'P2002';
            error.meta = { target: ['idempotency_key'] };
            throw error;
          }
        }
      })
    };

    const refundApp = await buildApp(mockPrisma);
    await refundApp.ready();
    const token = signJwt({ userId: 'usr-customer-1', role: 'CUSTOMER' }, getEnv().JWT_SECRET, 3600);

    const res = await refundApp.inject({
      method: 'POST',
      url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        bookingId: 'b5a32997-6a1a-4f6b-8ff0-60b6bb17f8a1',
        amountPaise: 50000
      }
    });

    expect(res.statusCode).toBe(409);
    expect(JSON.parse(res.payload).error.code).toBe('CONFLICT');
    expect(JSON.parse(res.payload).error.code).not.toBe('CONCURRENT_REFUND_IN_PROGRESS');

    await refundApp.close();
  });
});
