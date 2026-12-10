import crypto from 'node:crypto';
import { describe, it, expect, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('FixKaro Production 4 Tasks Verification Test Suite', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;
  const webhookSecret = env.RAZORPAY_WEBHOOK_SECRET || env.RAZORPAY_KEY_SECRET;

  let mockDeviceTokens: any[] = [];
  let mockWebhookLogs: any[] = [];
  let mockPayments: any[] = [];
  let mockCategories: any[] = [];
  let mockServices: any[] = [];
  let mockFeatureFlags: any[] = [];

  const mockPrisma: any = {
    deviceFcmToken: {
      findUnique: async ({ where }: any) => mockDeviceTokens.find(d => d.userId === where.userId),
      upsert: async ({ where, update, create }: any) => {
        let entry = mockDeviceTokens.find(d => d.userId === where.userId);
        if (entry) {
          Object.assign(entry, update);
        } else {
          entry = { id: `dt-${mockDeviceTokens.length + 1}`, ...create };
          mockDeviceTokens.push(entry);
        }
        return entry;
      },
    },
    webhookEventLog: {
      findUnique: async ({ where }: any) => {
        const { gateway, eventId } = where.gateway_eventId || {};
        return mockWebhookLogs.find(w => w.gateway === gateway && w.eventId === eventId);
      },
      create: async ({ data }: any) => {
        const exists = mockWebhookLogs.find(w => w.gateway === data.gateway && w.eventId === data.eventId);
        if (exists) {
          const err: any = new Error('Unique constraint failed on the fields: (`gateway`,`event_id`)');
          err.code = 'P2002';
          throw err;
        }
        const record = { id: `wh-${mockWebhookLogs.length + 1}`, ...data };
        mockWebhookLogs.push(record);
        return record;
      }
    },
    serviceCategory: {
      findMany: async () => mockCategories,
    },
    service: {
      findMany: async () => mockServices,
    },
    featureFlag: {
      findMany: async () => mockFeatureFlags,
    },
    payment: {
      findFirst: async () => mockPayments[0],
      update: async () => ({}),
      updateMany: async () => ({ count: 1 }),
    },
    paymentEvent: {
      create: async () => ({}),
    },
    financialLedger: {
      create: async () => ({}),
    },
    booking: {
      findUnique: async () => ({
        id: 'book-1',
        status: 'PENDING_PAYMENT',
        customer: { id: 'cust-prof-1', userId: 'cust-uuid-1' }
      }),
      update: async () => ({ id: 'book-1', status: 'CONFIRMED' }),
    },
    user: {
      findUnique: async () => null,
    },
    auditLog: {
      create: async () => ({}),
    },
    $transaction: async (cb: any) => cb(mockPrisma),
  };

  beforeEach(() => {
    mockDeviceTokens = [];
    mockWebhookLogs = [];
    mockPayments = [{
      id: 'pay-1',
      bookingId: 'book-1',
      gateway: 'RAZORPAY',
      gatewayOrderId: 'order_123',
      gatewayPaymentId: 'pay_123',
      amountPaise: BigInt(50000),
      status: 'INITIATED'
    }];
    mockCategories = [{ id: 'cat-1', name: 'Plumbing', slug: 'plumbing', isActive: true }];
    mockServices = [{
      id: 'srv-1',
      categoryId: 'cat-1',
      title: 'Pipe Repair',
      basePricePaise: BigInt(49900),
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      category: { id: 'cat-1', name: 'Plumbing', slug: 'plumbing' }
    }];
    mockFeatureFlags = [];

    app = buildApp(mockPrisma);
  });

  const getCustomerToken = () => signJwt({ userId: 'cust-uuid-1', role: 'CUSTOMER' }, jwtSecret);
  const getWorkerToken = () => signJwt({ userId: 'work-uuid-1', role: 'WORKER' }, jwtSecret);

  function signPayload(bodyStr: string): string {
    return crypto.createHmac('sha256', webhookSecret).update(bodyStr).digest('hex');
  }

  // ── TASK 1: FCM Token Persistence ──────────────────────────────────────
  it('Task #1 (Customer): registerCustomerFcmTokenHandler persists token in database via upsert', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/notifications/fcm-token',
      headers: { authorization: `Bearer ${getCustomerToken()}` },
      payload: { token: 'fcm-cust-token-xyz123' }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(mockDeviceTokens.length).toBe(1);
    expect(mockDeviceTokens[0].userId).toBe('cust-uuid-1');
    expect(mockDeviceTokens[0].token).toBe('fcm-cust-token-xyz123');
    expect(mockDeviceTokens[0].userType).toBe('CUSTOMER');
  });

  it('Task #1 (Worker): registerWorkerFcmTokenHandler persists token in database via upsert', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/notifications/fcm-token',
      headers: { authorization: `Bearer ${getWorkerToken()}` },
      payload: { token: 'fcm-worker-token-abc987' }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(mockDeviceTokens.length).toBe(1);
    expect(mockDeviceTokens[0].userId).toBe('work-uuid-1');
    expect(mockDeviceTokens[0].token).toBe('fcm-worker-token-abc987');
    expect(mockDeviceTokens[0].userType).toBe('WORKER');
  });

  // ── TASK 2: Razorpay Webhook Replay Protection ─────────────────────────
  it('Task #2: First webhook execution processes and records to WebhookEventLog', async () => {
    const payload = {
      event: 'payment.captured',
      event_id: 'evt_razorpay_unique_1',
      payload: {
        payment: { entity: { id: 'pay_123', order_id: 'order_123', amount: 50000 } }
      }
    };
    const bodyStr = JSON.stringify(payload);
    const signature = signPayload(bodyStr);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'content-type': 'application/json',
        'x-razorpay-signature': signature,
        'x-razorpay-event-id': 'evt_razorpay_unique_1'
      },
      payload: bodyStr
    });

    expect(res.statusCode).toBe(200);
    const log = mockWebhookLogs.find(w => w.eventId === 'evt_razorpay_unique_1');
    expect(log).toBeDefined();
    expect(log?.gateway).toBe('RAZORPAY');
  });

  it('Task #2: Duplicate webhook delivery is intercepted idempotently without duplicate processing', async () => {
    mockWebhookLogs.push({
      id: 'wh-existing-1',
      gateway: 'RAZORPAY',
      eventId: 'evt_razorpay_duplicate_1',
      eventType: 'payment.captured',
      status: 'PROCESSED'
    });

    const payload = {
      event: 'payment.captured',
      event_id: 'evt_razorpay_duplicate_1',
      payload: {
        payment: { entity: { id: 'pay_123', order_id: 'order_123', amount: 50000 } }
      }
    };
    const bodyStr = JSON.stringify(payload);
    const signature = signPayload(bodyStr);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'content-type': 'application/json',
        'x-razorpay-signature': signature,
        'x-razorpay-event-id': 'evt_razorpay_duplicate_1'
      },
      payload: bodyStr
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.replayed).toBe(true);
  });

  // ── TASK 3: Cache-Control & ETag on Public Catalog / Config ─────────────
  it('Task #3: GET /api/v1/categories emits Cache-Control and ETag, handles 304 Not Modified', async () => {
    const res1 = await app.inject({ method: 'GET', url: '/api/v1/categories' });
    expect(res1.statusCode).toBe(200);
    expect(res1.headers['cache-control']).toContain('public');
    expect(res1.headers['cache-control']).toContain('max-age=300');
    const etag = res1.headers['etag'];
    expect(etag).toBeDefined();

    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/categories',
      headers: { 'if-none-match': etag }
    });
    expect(res2.statusCode).toBe(304);
    expect(res2.payload).toBe('');
  });

  it('Task #3: GET /api/v1/services emits Cache-Control and ETag, handles 304 Not Modified', async () => {
    const res1 = await app.inject({ method: 'GET', url: '/api/v1/services' });
    expect(res1.statusCode).toBe(200);
    expect(res1.headers['cache-control']).toContain('public');
    expect(res1.headers['cache-control']).toContain('max-age=180');
    const etag = res1.headers['etag'];
    expect(etag).toBeDefined();

    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/services',
      headers: { 'if-none-match': etag }
    });
    expect(res2.statusCode).toBe(304);
  });

  it('Task #3: GET /api/v1/config/flags emits Cache-Control and ETag, handles 304 Not Modified', async () => {
    const res1 = await app.inject({ method: 'GET', url: '/api/v1/config/flags' });
    expect(res1.statusCode).toBe(200);
    expect(res1.headers['cache-control']).toContain('public');
    expect(res1.headers['cache-control']).toContain('max-age=60');
    const etag = res1.headers['etag'];
    expect(etag).toBeDefined();

    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/config/flags',
      headers: { 'if-none-match': etag }
    });
    expect(res2.statusCode).toBe(304);
  });
});
