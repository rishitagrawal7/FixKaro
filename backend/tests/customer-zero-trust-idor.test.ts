import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, PaymentStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

describe('FixKaro — Customer Data Zero-Trust & Financial Security Hardening', () => {
  let app: FastifyInstance;
  const env = getEnv();

  const suffix = Date.now().toString().slice(-6);
  let userA_Id: string;
  let profileA_Id: string;
  let userB_Id: string;
  let profileB_Id: string;
  let admin_Id: string;
  let tokenA: string;
  let tokenB: string;
  let tokenAdmin: string;
  let bookingA_Id: string;
  let paymentA_Id: string;
  let addressA_Id: string;
  let createdIds: { type: string; id: string }[] = [];

  beforeAll(async () => {
    app = buildApp(prisma);
    await app.ready();

    // User A
    const userA = await prisma.user.create({
      data: { phone: `+91910${suffix}1`, role: UserRole.CUSTOMER, isActive: true },
    });
    userA_Id = userA.id;
    createdIds.push({ type: 'user', id: userA_Id });

    const profileA = await prisma.customerProfile.create({
      data: { userId: userA_Id, fullName: 'Customer Alpha', referralCode: `ALPH${suffix}` },
    });
    profileA_Id = profileA.id;

    // User B
    const userB = await prisma.user.create({
      data: { phone: `+91910${suffix}2`, role: UserRole.CUSTOMER, isActive: true },
    });
    userB_Id = userB.id;
    createdIds.push({ type: 'user', id: userB_Id });

    const profileB = await prisma.customerProfile.create({
      data: { userId: userB_Id, fullName: 'Customer Beta', referralCode: `BETA${suffix}` },
    });
    profileB_Id = profileB.id;

    // Admin
    const admin = await prisma.user.create({
      data: { phone: `+91910${suffix}3`, role: UserRole.ADMIN, isActive: true },
    });
    admin_Id = admin.id;
    createdIds.push({ type: 'user', id: admin_Id });

    // Address for Customer A
    const address = await prisma.address.create({
      data: {
        customerId: profileA_Id,
        label: 'HOME',
        houseFlat: 'Flat 101, Alpha Tower',
        streetArea: 'Sector 62',
        city: 'Noida',
        state: 'Uttar Pradesh',
        pincode: '201301',
        isDefault: true,
        isArchived: false,
      },
    });
    addressA_Id = address.id;

    // Booking for Customer A (COMPLETED)
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `FXK-BK-ALPHA-${suffix}`,
        customerId: profileA_Id,
        addressId: addressA_Id,
        status: BookingStatus.COMPLETED,
        totalPaise: 99900n,
        subtotalPaise: 99900n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(Date.now() + 3600000),
      },
    });
    bookingA_Id = booking.id;

    // Payment for Customer A (CAPTURED)
    const payment = await prisma.payment.create({
      data: {
        bookingId: bookingA_Id,
        amountPaise: 99900n,
        status: PaymentStatus.CAPTURED,
        gatewayOrderId: `order_rzp_alpha_${suffix}`,
        gatewayPaymentId: `pay_rzp_alpha_cap_${suffix}`,
        gateway: 'RAZORPAY',
      },
    });
    paymentA_Id = payment.id;

    tokenA = signJwt({ userId: userA_Id, role: UserRole.CUSTOMER }, env.JWT_SECRET, 3600);
    tokenB = signJwt({ userId: userB_Id, role: UserRole.CUSTOMER }, env.JWT_SECRET, 3600);
    tokenAdmin = signJwt({ userId: admin_Id, role: UserRole.ADMIN }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    try {
      if (paymentA_Id) await prisma.payment.deleteMany({ where: { id: paymentA_Id } });
      if (bookingA_Id) {
        await prisma.bookingItem.deleteMany({ where: { bookingId: bookingA_Id } });
        await prisma.booking.deleteMany({ where: { id: bookingA_Id } });
      }
      if (addressA_Id) await prisma.address.deleteMany({ where: { id: addressA_Id } });
      await prisma.customerPaymentMethod.deleteMany({ where: { customerId: { in: [profileA_Id, profileB_Id] } } });
      await prisma.paymentReceipt.deleteMany({ where: { payment: { bookingId: bookingA_Id } } }).catch(() => {});
      if (profileA_Id) await prisma.customerProfile.deleteMany({ where: { id: profileA_Id } });
      if (profileB_Id) await prisma.customerProfile.deleteMany({ where: { id: profileB_Id } });
      for (const { id } of createdIds.filter((x) => x.type === 'user')) {
        await prisma.user.deleteMany({ where: { id } });
      }
    } catch (_) {}
    await prisma.$disconnect();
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
      const freshBooking = await prisma.booking.create({
        data: {
          bookingReference: `FXK-BK-FRESH-${suffix}`,
          customerId: profileA_Id,
          addressId: addressA_Id,
          status: BookingStatus.CREATED,
          totalPaise: 125000n,
          subtotalPaise: 125000n,
          discountPaise: 0n,
          taxPaise: 0n,
          scheduledStartTime: new Date(Date.now() + 7200000),
          scheduledEndTime: new Date(Date.now() + 10800000),
        },
      });

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/create-order',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: {
          bookingId: freshBooking.id,
          amountPaise: 100, // Attacker tries to inject ₹1.00
        },
      });

      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      // Server authoritatively sets the amount to 125000 paise (₹1250)
      expect(data.amountPaise).toBe(125000);
      expect(data.gatewayOrderId).toBeDefined();

      // Cleanup
      await prisma.payment.deleteMany({ where: { bookingId: freshBooking.id } });
      await prisma.booking.deleteMany({ where: { id: freshBooking.id } });
    });
  });

  // ── 2. PAYMENT VERIFICATION HARDENING & IDEMPOTENCY ──────────────────────
  describe('Payment Verification Hardening', () => {
    it('rejects verification if cryptographic signature is invalid (400)', async () => {
      // Create a pending payment order
      const pendingOrderId = `order_rzp_pending_${suffix}`;
      const pendingPayment = await prisma.payment.create({
        data: {
          bookingId: bookingA_Id,
          amountPaise: 99900n,
          status: PaymentStatus.CREATED,
          gatewayOrderId: pendingOrderId,
          gateway: 'RAZORPAY',
        },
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

      await prisma.payment.deleteMany({ where: { id: pendingPayment.id } });
    });

    it('rejects Customer B trying to verify Customer A payment (403 IDOR)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${tokenB}` },
        payload: {
          razorpayOrderId: `order_rzp_alpha_${suffix}`,
          razorpayPaymentId: `pay_rzp_alpha_cap_${suffix}`,
          razorpaySignature: 'some_sig',
        },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 3. ADMINISTRATIVE RECONCILIATION ROLE GUARD ──────────────────────────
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

  // ── 4. RECEIPT GENERATION IDOR ISOLATION ─────────────────────────────────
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

  // ── 5. SAVED PAYMENT METHODS SECURITY & ISOLATION ────────────────────────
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

  // ── 6. BOOKINGS, TRACKING & REVIEWS IDOR ISOLATION ───────────────────────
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
      // Add a rating for bookingA in real DB
      await prisma.workerRating.upsert({
        where: { bookingId: bookingA_Id },
        create: { bookingId: bookingA_Id, score: 5, reviewText: 'Excellent service!', customerId: profileA_Id },
        update: {},
      }).catch(() => {});

      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${bookingA_Id}/review`,
        headers: { authorization: `Bearer ${tokenB}` },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  // ── 7. CUSTOMER ADDRESS IDOR ISOLATION ───────────────────────────────────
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
      const workerToken = signJwt({ userId: userA_Id, role: UserRole.WORKER }, getEnv().JWT_SECRET, 3600);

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
