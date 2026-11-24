import { describe, it, expect, beforeEach } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { BookingStatus, PaymentStatus } from '@prisma/client';

describe('Money Correctness Tests', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockBookings: any[] = [];
  let mockPayments: any[] = [];
  let mockPaymentEvents: any[] = [];
  let mockPaymentRefunds: any[] = [];
  let mockWebhookEventLogs: any[] = [];
  let mockAuditLogs: any[] = [];
  let mockFinancialLedger: any[] = [];
  let mockCustomerProfiles: any[] = [];
  let mockUsers: any[] = [];

  const mockPrisma: any = {
    $transaction: async (fn: any) => fn(mockPrisma),

    user: {
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id || u.phone === where.phone) ?? null,
    },

    customerProfile: {
      findUnique: async ({ where }: any) => mockCustomerProfiles.find(c => c.userId === where.userId || c.id === where.id) ?? null,
    },

    booking: {
      findUnique: async ({ where }: any) => mockBookings.find(b => b.id === where.id) ?? null,
      findFirst: async ({ where }: any) => {
        return mockBookings.find(b => {
          if (where.id && b.id !== where.id) return false;
          if (where.status && b.status !== where.status) return false;
          if (where.status?.in && !where.status.in.includes(b.status)) return false;
          return true;
        }) ?? null;
      },
      findMany: async ({ where, include }: any) => {
        const results = mockBookings.filter(b => {
          if (where?.status?.in && !where.status.in.includes(b.status)) return false;
          if (where?.createdAt?.lt && new Date(b.createdAt) >= where.createdAt.lt) return false;
          return true;
        });
        if (include?.payments) {
          return results.map(b => ({
            ...b,
            payments: mockPayments.filter(p => p.bookingId === b.id && (!include.payments.where?.status?.in || include.payments.where.status.in.includes(p.status)))
          }));
        }
        return results;
      },
      update: async ({ where, data }: any) => {
        const b = mockBookings.find(x => x.id === where.id);
        if (b) Object.assign(b, data);
        return b;
      },
      count: async () => mockBookings.length,
    },

    payment: {
      findFirst: async ({ where }: any) => {
        return mockPayments.find(p => {
          if (where?.OR) {
            return where.OR.some((cond: any) => {
              if (cond.gatewayOrderId && p.gatewayOrderId === cond.gatewayOrderId) return true;
              if (cond.gatewayPaymentId && p.gatewayPaymentId === cond.gatewayPaymentId) return true;
              return false;
            });
          }
          if (where?.bookingId && p.bookingId !== where.bookingId) return false;
          if (where?.status && p.status !== where.status) return false;
          return true;
        }) ?? null;
      },
      findMany: async ({ where }: any) => {
        return mockPayments.filter(p => {
          if (where?.bookingId && p.bookingId !== where.bookingId) return false;
          if (where?.status?.in && !where.status.in.includes(p.status)) return false;
          return true;
        });
      },
      update: async ({ where, data }: any) => {
        const p = mockPayments.find(x => x.id === where.id);
        if (p) Object.assign(p, data);
        return p;
      },
      updateMany: async ({ where, data }: any) => {
        const targets = mockPayments.filter(p => {
          if (p.id !== where.id) return false;
          if (where?.status?.not && p.status === where.status.not) return false;
          return true;
        });
        targets.forEach(p => Object.assign(p, data));
        return { count: targets.length };
      },
    },

    paymentEvent: {
      create: async ({ data }: any) => {
        const ev = { id: `pe-${mockPaymentEvents.length + 1}`, ...data };
        mockPaymentEvents.push(ev);
        return ev;
      },
    },

    paymentRefund: {
      findMany: async ({ where }: any) => {
        return mockPaymentRefunds.filter(r => {
          if (where?.paymentId && r.paymentId !== where.paymentId) return false;
          if (where?.status?.in && !where.status.in.includes(r.status)) return false;
          return true;
        });
      },
      create: async ({ data }: any) => {
        const r = { id: `ref-${mockPaymentRefunds.length + 1}`, ...data };
        mockPaymentRefunds.push(r);
        return r;
      },
      update: async ({ where, data }: any) => {
        const r = mockPaymentRefunds.find(x => x.id === where.id);
        if (r) Object.assign(r, data);
        return r;
      },
      upsert: async ({ where, update, create }: any) => {
        const r = mockPaymentRefunds.find(x => x.gatewayRefundId === where.gatewayRefundId);
        if (r) { Object.assign(r, update); return r; }
        const nr = { id: `ref-${mockPaymentRefunds.length + 1}`, ...create };
        mockPaymentRefunds.push(nr);
        return nr;
      },
    },

    webhookEventLog: {
      findUnique: async ({ where }: any) => {
        return mockWebhookEventLogs.find(e =>
          e.gateway === where.gateway_eventId?.gateway &&
          e.eventId === where.gateway_eventId?.eventId
        ) ?? null;
      },
      create: async ({ data }: any) => {
        const existing = mockWebhookEventLogs.find(e => e.gateway === data.gateway && e.eventId === data.eventId);
        if (existing) {
          const err: any = new Error('Unique constraint failed');
          err.code = 'P2002';
          throw err;
        }
        const ev = { id: `wh-${mockWebhookEventLogs.length + 1}`, ...data };
        mockWebhookEventLogs.push(ev);
        return ev;
      },
      update: async ({ where, data }: any) => {
        const ev = mockWebhookEventLogs.find(e => e.id === where.id);
        if (ev) Object.assign(ev, data);
        return ev;
      },
    },

    auditLog: {
      create: async ({ data }: any) => {
        const log = { id: `al-${mockAuditLogs.length + 1}`, ...data };
        mockAuditLogs.push(log);
        return log;
      },
      findMany: async () => mockAuditLogs,
    },

    financialLedger: {
      create: async ({ data }: any) => {
        const entry = { id: `fl-${mockFinancialLedger.length + 1}`, ...data };
        mockFinancialLedger.push(entry);
        return entry;
      },
    },

    workerProfile: { findUnique: async () => null },
    serviceArea: { findFirst: async () => ({ id: 'sa-1', pincode: '110001' }) },
  };

  beforeEach(async () => {
    mockBookings = [];
    mockPayments = [];
    mockPaymentEvents = [];
    mockPaymentRefunds = [];
    mockWebhookEventLogs = [];
    mockAuditLogs = [];
    mockFinancialLedger = [];
    mockUsers = [{ id: 'usr-1', role: 'CUSTOMER', phone: '9876543210' }];
    mockCustomerProfiles = [{ id: 'cp-1', userId: 'usr-1' }];

    app = buildApp(mockPrisma as any);
  });

  const webhookSecret = 'rzp_webhook_secret_dev_32_chars';

  function makeSignature(body: string): string {
    return crypto.createHmac('sha256', webhookSecret).update(body).digest('hex');
  }

  function capturedWebhookBody(orderId: string, paymentId: string, amount: number): string {
    return JSON.stringify({
      event: 'payment.captured',
      payload: {
        payment: {
          entity: { id: paymentId, order_id: orderId, amount }
        }
      }
    });
  }

  it('captured webhook confirms booking and creates ledger entry', async () => {
    mockBookings.push({ id: 'bk-1', status: BookingStatus.PENDING_PAYMENT, customerId: 'cp-1', customer: { userId: 'usr-1' }, createdAt: new Date() });
    mockPayments.push({ id: 'pay-1', bookingId: 'bk-1', gatewayOrderId: 'order_abc', gatewayPaymentId: null, amountPaise: 50000n, status: PaymentStatus.CREATED, booking: mockBookings[0] });

    const body = capturedWebhookBody('order_abc', 'pay_xyz', 50000);
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(200);
    const data = JSON.parse(res.body);
    expect(data.success).toBe(true);
    expect(mockPayments[0].status).toBe(PaymentStatus.CAPTURED);
    expect(mockBookings[0].status).toBe(BookingStatus.CONFIRMED);
    expect(mockFinancialLedger.length).toBeGreaterThan(0);
  });

  it('failed payment webhook marks PAYMENT_FAILED and releases slot', async () => {
    mockBookings.push({ id: 'bk-2', status: BookingStatus.PENDING_PAYMENT, customerId: 'cp-1', customer: { userId: 'usr-1' }, createdAt: new Date() });
    mockPayments.push({ id: 'pay-2', bookingId: 'bk-2', gatewayOrderId: 'order_fail', gatewayPaymentId: null, amountPaise: 50000n, status: PaymentStatus.CREATED, booking: mockBookings[0] });

    const body = JSON.stringify({ event: 'payment.failed', payload: { payment: { entity: { id: 'pay_fail', order_id: 'order_fail' } } } });
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(200);
    expect(mockPayments[0].status).toBe(PaymentStatus.FAILED);
    expect(mockBookings[0].status).toBe(BookingStatus.PAYMENT_FAILED);
  });

  it('duplicate webhook replay returns 200 replayed=true without reprocessing', async () => {
    mockBookings.push({ id: 'bk-3', status: BookingStatus.CONFIRMED, customerId: 'cp-1', customer: { userId: 'usr-1' }, createdAt: new Date() });
    mockPayments.push({ id: 'pay-3', bookingId: 'bk-3', gatewayOrderId: 'order_dup', gatewayPaymentId: 'pay_dup', amountPaise: 30000n, status: PaymentStatus.CAPTURED, booking: mockBookings[0] });
    mockWebhookEventLogs.push({ id: 'wh-existing', gateway: 'RAZORPAY', eventId: 'pay_dup_payment.captured', eventType: 'payment.captured', status: 'PROCESSED' });

    const body = capturedWebhookBody('order_dup', 'pay_dup', 30000);
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'x-razorpay-event-id': 'pay_dup_payment.captured', 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(200);
    const data = JSON.parse(res.body);
    expect(data.data.replayed).toBe(true);
  });

  it('bad signature is rejected with 400 INVALID_SIGNATURE', async () => {
    const body = capturedWebhookBody('order_x', 'pay_x', 10000);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': 'invalid_signature_hex', 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(400);
    const data = JSON.parse(res.body);
    expect(data.error.code).toBe('INVALID_SIGNATURE');
  });

  it('amount mismatch returns 400 AMOUNT_MISMATCH', async () => {
    mockBookings.push({ id: 'bk-5', status: BookingStatus.PENDING_PAYMENT, customerId: 'cp-1', customer: { userId: 'usr-1' }, createdAt: new Date() });
    mockPayments.push({ id: 'pay-5', bookingId: 'bk-5', gatewayOrderId: 'order_amt', gatewayPaymentId: null, amountPaise: 50000n, status: PaymentStatus.CREATED, booking: mockBookings[0] });

    const body = capturedWebhookBody('order_amt', 'pay_amt', 1);
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(400);
    expect(JSON.parse(res.body).error.code).toBe('AMOUNT_MISMATCH');
  });

  it('missing signature header returns 400 MISSING_SIGNATURE', async () => {
    const body = capturedWebhookBody('order_nosig', 'pay_nosig', 10000);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(400);
    expect(JSON.parse(res.body).error.code).toBe('MISSING_SIGNATURE');
  });

  it('expire-unpaid bookings transitions stale PENDING_PAYMENT bookings to PAYMENT_FAILED', async () => {
    const adminToken = signJwt({ userId: 'usr-admin', role: 'ADMIN' }, jwtSecret);
    const staleDate = new Date(Date.now() - 20 * 60 * 1000);
    mockBookings.push({ id: 'bk-stale', status: BookingStatus.PENDING_PAYMENT, customerId: 'cp-1', customer: { userId: 'usr-1' }, createdAt: staleDate });
    mockPayments.push({ id: 'pay-stale', bookingId: 'bk-stale', status: 'CREATED', amountPaise: 50000n });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/expire-unpaid',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(res.statusCode).toBe(200);
    const data = JSON.parse(res.body);
    expect(data.data.expired).toBeGreaterThanOrEqual(1);
  });
});
