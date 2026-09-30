import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PaymentStatus, BookingStatus, UserRole } from '@prisma/client';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class ZeroTrustMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  addresses: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  payments: any[] = [];
  paymentRefunds: any[] = [];
  paymentReceipts: any[] = [];
  customerPaymentMethods: any[] = [];
  paymentReconciliations: any[] = [];
  workerRatings: any[] = [];
  auditLogs: any[] = [];
  ledger: any[] = [];
  operationalGates: any[] = [];

  operationalGate = {
    findUnique: async () => null,
  };

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find((c) => c.userId === where.userId || c.id === where.id) || null,
  };

  address = {
    findUnique: async ({ where }: any) => this.addresses.find((a) => a.id === where.id) || null,
    findFirst: async ({ where }: any) => this.addresses.find((a) => a.customerId === where.customerId && (!where.isArchived || !a.isArchived)) || null,
    findMany: async ({ where }: any) => this.addresses.filter((a) => a.customerId === where.customerId && (!where.isArchived || !a.isArchived)),
    create: async ({ data }: any) => {
      const rec = { id: uuid('addr_' + Date.now()), ...data, isArchived: false, createdAt: new Date() };
      this.addresses.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.addresses.findIndex((a) => a.id === where.id);
      if (idx >= 0) {
        this.addresses[idx] = { ...this.addresses[idx], ...data };
        return this.addresses[idx];
      }
      throw new Error('Address not found');
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const a of this.addresses) {
        if (a.customerId === where.customerId) {
          Object.assign(a, data);
          count++;
        }
      }
      return { count };
    },
    delete: async ({ where }: any) => {
      const idx = this.addresses.findIndex((a) => a.id === where.id);
      if (idx >= 0) {
        const removed = this.addresses.splice(idx, 1)[0];
        return removed;
      }
      throw new Error('Address not found');
    },
    count: async () => this.addresses.length,
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find((bk) => bk.id === where.id);
      if (!b) return null;
      let customer = b.customer;
      if (!customer && include?.customer) {
        customer = this.customerProfiles.find((c) => c.id === b.customerId);
      }
      let payments = b.payments || [];
      if (include?.payments) {
        payments = this.payments.filter((p) => p.bookingId === b.id);
      }
      let address = b.address;
      if (!address && include?.address) {
        address = this.addresses.find((a) => a.id === b.addressId);
      }
      let bookingItems = b.bookingItems || [];
      if (include?.bookingItems) {
        bookingItems = this.bookingItems.filter((i) => i.bookingId === b.id);
      }
      return { ...b, customer, payments, address, bookingItems };
    },
    findMany: async ({ where }: any = {}) => {
      return this.bookings.filter((b) => !where.customerId || b.customerId === where.customerId);
    },
    update: async ({ where, data }: any) => {
      const idx = this.bookings.findIndex((b) => b.id === where.id);
      if (idx >= 0) {
        this.bookings[idx] = { ...this.bookings[idx], ...data, updatedAt: new Date() };
        return this.bookings[idx];
      }
      throw new Error('Booking not found');
    },
    count: async () => this.bookings.length,
  };

  payment = {
    findUnique: async ({ where, include }: any) => {
      const p = this.payments.find((pay) => pay.id === where.id);
      if (!p) return null;
      const booking = include?.booking
        ? await this.booking.findUnique({ where: { id: p.bookingId }, include: { customer: true } })
        : undefined;
      const refunds = include?.refunds ? this.paymentRefunds.filter((r) => r.paymentId === p.id) : [];
      const receipt = include?.receipt ? this.paymentReceipts.find((rc) => rc.paymentId === p.id) || null : null;
      return { ...p, booking, refunds, receipt };
    },
    findFirst: async ({ where, include }: any) => {
      const p = this.payments.find((pay) => {
        if (where.gatewayOrderId && pay.gatewayOrderId !== where.gatewayOrderId) return false;
        if (where.bookingId && pay.bookingId !== where.bookingId) return false;
        if (where.status && pay.status !== where.status) return false;
        return true;
      });
      if (!p) return null;
      const booking = include?.booking
        ? await this.booking.findUnique({ where: { id: p.bookingId }, include: { customer: true } })
        : undefined;
      return { ...p, booking };
    },
    create: async ({ data }: any) => {
      const rec = { id: `pay_${Date.now()}_${Math.floor(Math.random() * 1000)}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this.payments.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex((p) => p.id === where.id);
      if (idx >= 0) {
        this.payments[idx] = { ...this.payments[idx], ...data, updatedAt: new Date() };
        return this.payments[idx];
      }
      throw new Error('Payment not found');
    },
  };

  paymentReceipt = {
    create: async ({ data }: any) => {
      const rec = { id: `rcpt_${Date.now()}`, ...data, createdAt: new Date() };
      this.paymentReceipts.push(rec);
      return rec;
    },
    findUnique: async ({ where }: any) => this.paymentReceipts.find((r) => r.paymentId === where.paymentId) || null,
  };

  customerPaymentMethod = {
    findMany: async ({ where }: any) => this.customerPaymentMethods.filter((m) => m.customerId === where.customerId),
    findUnique: async ({ where }: any) => this.customerPaymentMethods.find((m) => m.id === where.id) || null,
    findFirst: async ({ where }: any) => this.customerPaymentMethods.find((m) => m.id === where.id && m.customerId === where.customerId) || null,
    create: async ({ data }: any) => {
      const rec = { id: `pm_${Date.now()}_${Math.floor(Math.random() * 1000)}`, ...data, createdAt: new Date() };
      this.customerPaymentMethods.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.customerPaymentMethods.findIndex((m) => m.id === where.id);
      if (idx >= 0) {
        this.customerPaymentMethods[idx] = { ...this.customerPaymentMethods[idx], ...data };
        return this.customerPaymentMethods[idx];
      }
      throw new Error('Method not found');
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      for (const m of this.customerPaymentMethods) {
        if (m.customerId === where.customerId) {
          Object.assign(m, data);
          count++;
        }
      }
      return { count };
    },
    delete: async ({ where }: any) => {
      const idx = this.customerPaymentMethods.findIndex((m) => m.id === where.id);
      if (idx >= 0) {
        return this.customerPaymentMethods.splice(idx, 1)[0];
      }
      throw new Error('Method not found');
    },
  };

  paymentReconciliation = {
    upsert: async ({ where, create, update }: any) => {
      const idx = this.paymentReconciliations.findIndex((r) => r.paymentId === where.paymentId);
      if (idx >= 0) {
        this.paymentReconciliations[idx] = { ...this.paymentReconciliations[idx], ...update };
        return this.paymentReconciliations[idx];
      }
      const rec = { id: `recon_${Date.now()}`, ...create, createdAt: new Date() };
      this.paymentReconciliations.push(rec);
      return rec;
    },
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const rec = { id: `ledger_${Date.now()}`, ...data, createdAt: new Date() };
      this.ledger.push(rec);
      return rec;
    },
  };

  workerRating = {
    findUnique: async ({ where }: any) => this.workerRatings.find((r) => r.bookingId === where.bookingId) || null,
    create: async ({ data }: any) => {
      const rec = { id: `rate_${Date.now()}`, ...data, createdAt: new Date() };
      this.workerRatings.push(rec);
      return rec;
    },
    aggregate: async () => ({ _avg: { score: 5.0 } }),
  };

  auditLog = {
    create: async ({ data }: any) => ({ id: `audit_${Date.now()}`, ...data, createdAt: new Date() }),
    findFirst: async ({ where }: any) => {
      return this.auditLogs.find((l) => l.entityId === where.entityId) || null;
    },
    findMany: async () => [],
  };

  async $transaction(fnOrArray: any) {
    if (typeof fnOrArray === 'function') {
      return fnOrArray(this);
    }
    const results = [];
    for (const p of fnOrArray) {
      results.push(await p);
    }
    return results;
  }
}

describe('FixKaro — Customer Data Zero-Trust & Financial Security Hardening', () => {
  let app: FastifyInstance;
  let mockPrisma: ZeroTrustMockPrisma;

  const userA_Id = uuid('user-a');
  const profileA_Id = uuid('profile-a');
  const userB_Id = uuid('user-b');
  const profileB_Id = uuid('profile-b');
  const admin_Id = uuid('admin-user');

  let tokenA: string;
  let tokenB: string;
  let tokenAdmin: string;

  const bookingA_Id = uuid('booking-a');
  const paymentA_Id = 'pay_a_captured';
  const addressA_Id = uuid('address-a');

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new ZeroTrustMockPrisma();

    // Users
    mockPrisma.users.push(
      { id: userA_Id, phone: '+919100000001', role: UserRole.CUSTOMER },
      { id: userB_Id, phone: '+919100000002', role: UserRole.CUSTOMER },
      { id: admin_Id, phone: '+919100000003', role: UserRole.ADMIN }
    );

    // Customer Profiles
    mockPrisma.customerProfiles.push(
      { id: profileA_Id, userId: userA_Id, fullName: 'Customer Alpha' },
      { id: profileB_Id, userId: userB_Id, fullName: 'Customer Beta' }
    );

    // Address of Customer A
    mockPrisma.addresses.push({
      id: addressA_Id,
      customerId: profileA_Id,
      label: 'HOME',
      houseFlat: 'Flat 101, Alpha Tower',
      streetArea: 'Sector 62',
      city: 'Noida',
      state: 'Uttar Pradesh',
      pincode: '201301',
      isDefault: true,
      isArchived: false,
    });

    // Booking of Customer A (totalPaise = 99900 => ₹999.00)
    mockPrisma.bookings.push({
      id: bookingA_Id,
      bookingReference: 'FXK-BK-ALPHA',
      customerId: profileA_Id,
      customer: { id: profileA_Id, userId: userA_Id, fullName: 'Customer Alpha' },
      addressId: addressA_Id,
      address: mockPrisma.addresses[0],
      status: BookingStatus.COMPLETED,
      totalPaise: 99900n,
      subtotalPaise: 99900n,
      discountPaise: 0n,
      taxPaise: 0n,
      scheduledStartTime: new Date(),
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    // Captured payment of Customer A
    mockPrisma.payments.push({
      id: paymentA_Id,
      bookingId: bookingA_Id,
      amountPaise: 99900n,
      status: PaymentStatus.CAPTURED,
      gatewayOrderId: 'order_rzp_alpha_01',
      gatewayPaymentId: 'pay_rzp_alpha_captured',
      gateway: 'RAZORPAY',
      currency: 'INR',
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    app = await buildApp(mockPrisma as any);

    tokenA = signJwt({ userId: userA_Id, role: UserRole.CUSTOMER }, env.JWT_SECRET, 3600);
    tokenB = signJwt({ userId: userB_Id, role: UserRole.CUSTOMER }, env.JWT_SECRET, 3600);
    tokenAdmin = signJwt({ userId: admin_Id, role: UserRole.ADMIN }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── 1. FINANCIAL & ORDER CREATION ZERO-TRUST ───────────────────────────────
  describe('Financial Order Creation Zero-Trust', () => {
    it('rejects order creation when Customer B attempts to pay for Customer A booking (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/create-order',
        headers: { authorization: `Bearer ${tokenB}` },
        payload: { bookingId: bookingA_Id },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('creates razorpay order strictly with server-authoritative amount, not trusting client', async () => {
      // Create a fresh booking for Customer A in CREATED state
      const freshBookingId = uuid('booking-fresh');
      mockPrisma.bookings.push({
        id: freshBookingId,
        bookingReference: 'FXK-BK-FRESH',
        customerId: profileA_Id,
        customer: { id: profileA_Id, userId: userA_Id },
        status: BookingStatus.CREATED,
        totalPaise: 125000n, // ₹1,250.00
        payments: [],
      });

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/create-order',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          bookingId: freshBookingId,
          amountPaise: 100, // Attacker tries to inject ₹1.00
        },
      });

      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      // Server authoritatively sets the amount to 125000 paise (₹1250)
      expect(data.amountPaise).toBe(125000);
      expect(data.gatewayOrderId).toBeDefined();
    });
  });

  // ── 2. PAYMENT VERIFICATION HARDENING & IDEMPOTENCY ─────────────────────────
  describe('Payment Verification Hardening', () => {
    it('rejects verification if cryptographic signature is invalid (400)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          razorpayOrderId: 'order_rzp_alpha_01',
          razorpayPaymentId: 'pay_rzp_alpha_captured',
          razorpaySignature: 'invalid_forged_hmac_signature',
        },
      });
      // The payment record is already CAPTURED, so it returns 200 idempotent, or 400 for fresh.
      // Let's test with a fresh payment order:
      const pendingOrderId = 'order_rzp_pending_01';
      mockPrisma.payments.push({
        id: 'pay_pending_01',
        bookingId: bookingA_Id,
        amountPaise: 99900n,
        status: PaymentStatus.CREATED,
        gatewayOrderId: pendingOrderId,
      });

      const resBadSig = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          razorpayOrderId: pendingOrderId,
          razorpayPaymentId: 'pay_fake_123',
          razorpaySignature: 'bad_signature_hash',
        },
      });
      expect(resBadSig.statusCode).toBe(400);
      expect(resBadSig.json().error.code).toBe('INVALID_SIGNATURE');
    });

    it('rejects Customer B trying to verify Customer A payment (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${tokenB}` },
        payload: {
          razorpayOrderId: 'order_rzp_alpha_01',
          razorpayPaymentId: 'pay_rzp_alpha_captured',
          razorpaySignature: 'some_sig',
        },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 3. ADMINISTRATIVE RECONCILIATION ROLE GUARD ────────────────────────────
  describe('Payment Reconciliation Role Guard', () => {
    it('denies customer access to /api/v1/payments/reconcile with 403 Forbidden', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/reconcile',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: { paymentId: paymentA_Id },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('allows ADMIN to perform payment reconciliation with 200 OK', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/reconcile',
        headers: { authorization: `Bearer ${tokenAdmin}` },
        payload: { paymentId: paymentA_Id },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('MATCHED');
    });
  });

  // ── 4. RECEIPT GENERATION IDOR ISOLATION ───────────────────────────────────
  describe('Payment Receipt IDOR Isolation', () => {
    it('denies Customer B trying to fetch Customer A payment receipt (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/payments/${paymentA_Id}/receipt`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('allows Customer A to fetch their own receipt', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/payments/${paymentA_Id}/receipt`,
        headers: { authorization: `Bearer ${tokenA}` },
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.receiptNumber).toMatch(/^INV-FXK-/);
    });
  });

  // ── 5. SAVED PAYMENT METHODS SECURITY & ISOLATION ──────────────────────────
  describe('Saved Payment Methods Security & IDOR Isolation', () => {
    let methodAId: string;

    it('rejects raw card numbers (PCI DSS credential violation)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/saved-methods',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          methodType: 'CARD',
          maskedDetails: '4111 1111 1111 1111', // Raw 16-digit card number!
        },
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('SECURITY_VIOLATION');
    });

    it('allows Customer A to save a masked payment method', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/saved-methods',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          methodType: 'CARD',
          maskedDetails: 'HDFC Visa ending in 4242',
          isDefault: true,
        },
      });
      expect(res.statusCode).toBe(201);
      methodAId = res.json().data.id;
      expect(methodAId).toBeDefined();
    });

    it('denies Customer B trying to delete Customer A saved payment method (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'DELETE',
        url: `/api/v1/payments/saved-methods/${methodAId}`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to set Customer A method as default (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/payments/saved-methods/${methodAId}/default`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 6. BOOKINGS, TRACKING & REVIEWS IDOR ISOLATION ─────────────────────────
  describe('Customer Bookings & Reviews IDOR Isolation', () => {
    it('denies Customer B trying to fetch Customer A booking details (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${bookingA_Id}`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to track worker for Customer A booking (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${bookingA_Id}/tracking`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to cancel Customer A booking (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/bookings/${bookingA_Id}/cancel`,
        headers: { authorization: `Bearer ${tokenB}` },
        payload: { reason: 'Malicious cancellation attempt' },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to reschedule Customer A booking (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/bookings/${bookingA_Id}/reschedule`,
        headers: { authorization: `Bearer ${tokenB}` },
        payload: {
          newScheduledDate: '2026-10-15',
          newScheduledSlot: '11:00 AM - 01:00 PM',
        },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to view review of Customer A booking (403 IDOR)', async () => {
      // Add rating for bookingA
      mockPrisma.workerRatings.push({
        id: 'rate_alpha',
        bookingId: bookingA_Id,
        score: 5,
        reviewText: 'Excellent service!',
        createdAt: new Date(),
      });

      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${bookingA_Id}/review`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 7. CUSTOMER ADDRESS IDOR ISOLATION ────────────────────────────────────
  describe('Customer Address Zero-Trust IDOR Isolation', () => {
    it('denies Customer B trying to update Customer A address (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/addresses/${addressA_Id}`,
        headers: { authorization: `Bearer ${tokenB}` },
        payload: { houseFlat: 'Hacked Flat 999' },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer B trying to delete Customer A address (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'DELETE',
        url: `/api/v1/addresses/${addressA_Id}`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 8. CROSS-ROLE ISOLATION TESTS (CUSTOMER <-> WORKER <-> ADMIN) ────────
  describe('Cross-Role Zero-Trust RBAC Isolation', () => {
    it('denies Customer accessing Admin dashboard or Admin me endpoint (403 Forbidden)', async () => {
      const resMe = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/me',
        headers: { authorization: `Bearer ${tokenA}` },
      });
      expect(resMe.statusCode).toBe(403);
      expect(resMe.json().error.code).toBe('FORBIDDEN');

      const resDash = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: { authorization: `Bearer ${tokenA}` },
      });
      expect(resDash.statusCode).toBe(403);
      expect(resDash.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Customer accessing Worker job endpoints (403 Forbidden)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/jobs/eligible',
        headers: { authorization: `Bearer ${tokenA}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('denies Worker token accessing Customer private booking creation and quote endpoints (403 Forbidden)', async () => {
      const workerToken = signJwt({ userId: 'worker_uuid_101', role: UserRole.WORKER }, getEnv().JWT_SECRET, 3600);

      const resQuote = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/quote',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          items: [{ serviceId: '550e8400-e29b-41d4-a716-446655440001', quantity: 1 }],
          addressId: addressA_Id,
        },
      });
      expect(resQuote.statusCode).toBe(403);
      expect(resQuote.json().error.code).toBe('FORBIDDEN');

      const resBook = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          items: [{ serviceId: '550e8400-e29b-41d4-a716-446655440001', quantity: 1 }],
          addressId: addressA_Id,
          scheduledStartTime: '2026-10-10T10:00:00Z',
        },
      });
      expect(resBook.statusCode).toBe(403);
      expect(resBook.json().error.code).toBe('FORBIDDEN');
    });
  });
});
