import { describe, expect, it, afterEach } from 'vitest';
import Fastify from 'fastify';
import { devOtpRoutes } from '../src/routes/dev.routes.js';
import { getEnv } from '../src/config/env.js';

describe('POST /dev/payments/sign-dev-order safety & dev signing', () => {
  const originalEnv = { ...process.env };

  afterEach(() => {
    process.env = { ...originalEnv };
  });

  it('signs order_dev_* orders in non-production dev gateway mode and rejects live order IDs', async () => {
    const app = Fastify();
    await app.register(devOtpRoutes);
    await app.ready();

    const badRes = await app.inject({
      method: 'POST',
      url: '/dev/payments/sign-dev-order',
      payload: { orderId: 'order_live_12345' },
    });
    expect(badRes.statusCode).toBe(400);

    const okRes = await app.inject({
      method: 'POST',
      url: '/dev/payments/sign-dev-order',
      payload: { orderId: 'order_dev_abc_123' },
    });
    expect(okRes.statusCode).toBe(200);
    const json = okRes.json();
    expect(json.success).toBe(true);
    expect(json.data.razorpayOrderId).toBe('order_dev_abc_123');
    expect(json.data.razorpayPaymentId).toMatch(/^pay_dev_/);
    expect(json.data.razorpaySignature).toMatch(/^[a-f0-9]{64}$/);
    await app.close();
  });

  it('refuses with 403 when PAYMENT_GATEWAY_PROVIDER is razorpay or NODE_ENV is production', async () => {
    const env = getEnv();
    const prevProvider = env.PAYMENT_GATEWAY_PROVIDER;
    const prevNodeEnv = env.NODE_ENV;

    const app = Fastify();
    await app.register(devOtpRoutes);
    await app.ready();

    try {
      (env as any).PAYMENT_GATEWAY_PROVIDER = 'razorpay';
      const rzpRes = await app.inject({
        method: 'POST',
        url: '/dev/payments/sign-dev-order',
        payload: { orderId: 'order_dev_abc_123' },
      });
      expect(rzpRes.statusCode).toBe(403);

      (env as any).PAYMENT_GATEWAY_PROVIDER = 'dev';
      (env as any).NODE_ENV = 'production';
      const prodRes = await app.inject({
        method: 'POST',
        url: '/dev/payments/sign-dev-order',
        payload: { orderId: 'order_dev_abc_123' },
      });
      expect(prodRes.statusCode).toBe(403);
    } finally {
      (env as any).PAYMENT_GATEWAY_PROVIDER = prevProvider;
      (env as any).NODE_ENV = prevNodeEnv;
      await app.close();
    }
  });
});
