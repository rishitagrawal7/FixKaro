import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { PaymentStatus, BookingStatus } from '@prisma/client';

function generateTestUuid(prefix: string): string {
  const hash = crypto.createHash('md5').update(prefix).digest('hex');
  return `${hash.substring(0, 8)}-${hash.substring(8, 12)}-4${hash.substring(13, 16)}-8${hash.substring(17, 20)}-${hash.substring(20, 32)}`;
}

class Step16MockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  paymentEvents: any[] = [];
  paymentRefunds: any[] = [];
  _financialLedger: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId) || null
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      let customer = b.customer;
      if (!customer && include?.customer) {
        customer = this.customerProfiles.find(c => c.id === b.customerId);
      }
      let payments = b.payments || [];
      if (include?.payments) {
        payments = this.payments.filter(p => p.bookingId === b.id);
      }
      return { ...b, customer, payments };
    },
    findMany: async ({ where, include, orderBy }: any = {}) => {
      let list = this.bookings.filter(b => b.customerId === where.customerId);
      if (include?.payments) {
        list = list.map(b => ({
          ...b,
          payments: this.payments.filter(p => p.bookingId === b.id).map(p => ({
            ...p,
            refunds: include.payments.include?.refunds ? this.paymentRefunds.filter(r => r.paymentId === p.id) : []
          }))
        }));
      }
      return list;
    },
    update: async ({ where, data }: any) => {
      const idx = this.bookings.findIndex(b => b.id === where.id);
      if (idx >= 0) {
        this.bookings[idx] = { ...this.bookings[idx], ...data, updatedAt: new Date() };
        return this.bookings[idx];
      }
      throw new Error('Booking not found');
    }
  };

  payment = {
    findFirst: async ({ where, include }: any) => {
      const p = this.payments.find(pay => {
        if (where.gatewayOrderId && pay.gatewayOrderId === where.gatewayOrderId) return true;
        if (where.gatewayPaymentId && pay.gatewayPaymentId === where.gatewayPaymentId) return true;
        if (where.OR) {
          return where.OR.some((cond: any) =>
            (cond.gatewayOrderId && pay.gatewayOrderId === cond.gatewayOrderId) ||
            (cond.gatewayPaymentId && pay.gatewayPaymentId === cond.gatewayPaymentId)
          );
        }
        return false;
      });
      if (!p) return null;
      let booking = p.booking;
      if (include?.booking) {
        const b = this.bookings.find(b => b.id === p.bookingId);
        let customer = b?.customer;
        if (b && include.booking.include?.customer) {
          customer = this.customerProfiles.find(c => c.id === b.customerId);
        }
        booking = b ? { ...b, customer } : null;
      }
      return { ...p, booking };
    },
    create: async ({ data }: any) => {
      const rec = { id: `pay_${Date.now()}_${Math.floor(Math.random()*1000)}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this.payments.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex(p => p.id === where.id);
      if (idx >= 0) {
        this.payments[idx] = { ...this.payments[idx], ...data, updatedAt: new Date() };
        return this.payments[idx];
      }
      throw new Error('Payment not found');
    }
  };

  paymentEvent = {
    create: async ({ data }: any) => {
      const existing = this.paymentEvents.find(e => e.idempotencyKey === data.idempotencyKey);
      if (existing) {
        const err: any = new Error('Unique constraint failed on idempotency_key');
        err.code = 'P2002';
        throw err;
      }
      const rec = { id: `pevt_${Date.now()}`, ...data, processedAt: new Date() };
      this.paymentEvents.push(rec);
      return rec;
    }
  };

  paymentRefund = {
    findMany: async ({ where }: any = {}) => {
      return this.paymentRefunds.filter(r => {
        if (where.paymentId && r.paymentId !== where.paymentId) return false;
        if (where.status?.in) return where.status.in.includes(r.status);
        if (where.status) return r.status === where.status;
        return true;
      });
    },
    create: async ({ data }: any) => {
      const rec = { id: `rfnd_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this.paymentRefunds.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.paymentRefunds.findIndex(r => r.id === where.id);
      if (idx >= 0) {
        this.paymentRefunds[idx] = { ...this.paymentRefunds[idx], ...data, updatedAt: new Date() };
        return this.paymentRefunds[idx];
      }
      throw new Error('Refund not found');
    }
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const rec = { id: `ledger_${Date.now()}`, ...data, createdAt: new Date() };
      this._financialLedger.push(rec);
      return rec;
    }
  };

  auditLog = {
    create: async ({ data }: any) => {
      return { id: `audit_${Date.now()}`, ...data, createdAt: new Date() };
    }
  };

  async $transaction(fn: any) {
    return fn(this);
  }
}

describe('Phase 6 — Customer Payments & Razorpay Integration', () => {
  let app: FastifyInstance;
  let mockPrisma: Step16MockPrismaClient;
  let cust1Token: string;
  let cust2Token: string;
  let cust1UserId: string;
  let cust2UserId: string;
  let cust1ProfileId: string;
  let validBookingId: string;
  let cancelledBookingId: string;
  let createdOrderId: string;
  let createdPaymentId: string;

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step16MockPrismaClient();

    cust1UserId = generateTestUuid('pay-cust1-user');
    cust2UserId = generateTestUuid('pay-cust2-user');
    cust1ProfileId = generateTestUuid('pay-cust1-profile');
    validBookingId = generateTestUuid('pay-booking-valid');
    cancelledBookingId = generateTestUuid('pay-booking-cancel');

    mockPrisma.users.push(
      { id: cust1UserId, phone: '+919811111111', role: 'CUSTOMER' },
      { id: cust2UserId, phone: '+919822222222', role: 'CUSTOMER' }
    );

    mockPrisma.customerProfiles.push({
      id: cust1ProfileId,
      userId: cust1UserId,
      fullName: 'Customer One'
    });

    mockPrisma.bookings.push(
      {
        id: validBookingId,
        bookingReference: 'FXK-BK-1001',
        customerId: cust1ProfileId,
        status: BookingStatus.CREATED,
        subtotalPaise: 100000n,
        totalPaise: 118000n,
        customer: { id: cust1ProfileId, userId: cust1UserId }
      },
      {
        id: cancelledBookingId,
        bookingReference: 'FXK-BK-1002',
        customerId: cust1ProfileId,
        status: BookingStatus.CANCELLED,
        subtotalPaise: 50000n,
        totalPaise: 59000n,
        customer: { id: cust1ProfileId, userId: cust1UserId }
      }
    );

    app = await buildApp(mockPrisma as any);
    cust1Token = signJwt({ userId: cust1UserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    cust2Token = signJwt({ userId: cust2UserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => { await app.close(); });

  it('creates Razorpay payment order with authoritative amount', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/create-order',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: { bookingId: validBookingId }
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.bookingId).toBe(validBookingId);
    expect(data.amountPaise).toBe(118000);
    expect(data.currency).toBe('INR');
    expect(data.gatewayOrderId).toBeDefined();
    expect(data.keySecret).toBeUndefined(); // Secret NEVER returned to client

    createdOrderId = data.gatewayOrderId;
    createdPaymentId = data.paymentId;
  });

  it('customer isolation — rejects order creation when Customer 2 tries to pay Customer 1 booking', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/create-order',
      headers: { authorization: `Bearer ${cust2Token}` },
      payload: { bookingId: validBookingId }
    });
    expect(res.statusCode).toBe(403);
  });

  it('rejects order creation for CANCELLED booking', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/create-order',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: { bookingId: cancelledBookingId }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_BOOKING_STATE');
  });

  it('idempotency — reuses existing pending payment order for repeated request', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/create-order',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: { bookingId: validBookingId }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.gatewayOrderId).toBe(createdOrderId);
  });

  it('verifies payment with valid signature and captures funds', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        razorpayOrderId: createdOrderId,
        razorpayPaymentId: 'pay_rzp_test_123',
        razorpaySignature: 'mock_valid_signature'
      }
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(PaymentStatus.CAPTURED);
    expect(mockPrisma._financialLedger.length).toBe(1);
    expect(mockPrisma._financialLedger[0].entryType).toBe('CREDIT');
  });

  it('idempotent verification — repeated verification of captured payment returns success without double-crediting ledger', async () => {
    const initialLedgerCount = mockPrisma._financialLedger.length;

    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        razorpayOrderId: createdOrderId,
        razorpayPaymentId: 'pay_rzp_test_123',
        razorpaySignature: 'mock_valid_signature'
      }
    });

    expect(res.statusCode).toBe(200);
    expect(mockPrisma._financialLedger.length).toBe(initialLedgerCount); // No double credit!
  });

  it('processes refund for captured payment with authoritative limits', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        bookingId: validBookingId,
        amountPaise: 50000,
        reason: 'Partial cancellation'
      }
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PROCESSED');
    expect(mockPrisma.paymentRefunds.length).toBe(1);
    expect(mockPrisma._financialLedger.filter(l => l.entryType === 'DEBIT').length).toBe(1);
  });

  it('rejects refund when requested amount exceeds available captured amount', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        bookingId: validBookingId,
        amountPaise: 100000, // Exceeds remaining 68000
        reason: 'Excess refund request'
      }
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('INVALID_REFUND_AMOUNT');
  });

  it('fetches customer payment history with refund details', async () => {
    const res = await app.inject({
      method: 'GET', url: '/api/v1/payments/history',
      headers: { authorization: `Bearer ${cust1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const history = res.json().data;
    expect(history.length).toBe(1);
    expect(history[0].bookingReference).toBe('FXK-BK-1001');
    expect(history[0].refunds.length).toBe(1);
  });
});
