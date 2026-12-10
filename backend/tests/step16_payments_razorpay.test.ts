import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, PaymentStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import crypto from 'node:crypto';

const prisma = new PrismaClient();

describe('Phase 6 — Customer Payments & Razorpay Integration', () => {
  let app: FastifyInstance;
  let refundAdminToken: string;
  let cust1Token: string;
  let cust2Token: string;
  let cust1UserId: string;
  let cust2UserId: string;
  let cust1ProfileId: string;
  let validBookingId: string;
  let cancelledBookingId: string;
  let createdOrderId: string;

  const suffix = Date.now().toString().slice(-6);

  beforeAll(async () => {
    const env = getEnv();
    app = buildApp(prisma);
    await app.ready();

    const user1 = await prisma.user.create({
      data: { phone: `+91981${suffix}1`, role: UserRole.CUSTOMER, isActive: true },
    });
    cust1UserId = user1.id;

    const profile1 = await prisma.customerProfile.create({
      data: { userId: cust1UserId, fullName: 'Customer One', referralCode: `PAY1${suffix}` },
    });
    cust1ProfileId = profile1.id;

    const user2 = await prisma.user.create({
      data: { phone: `+91981${suffix}2`, role: UserRole.CUSTOMER, isActive: true },
    });
    cust2UserId = user2.id;

    await prisma.customerProfile.create({
      data: { userId: cust2UserId, fullName: 'Customer Two', referralCode: `PAY2${suffix}` },
    });

    const address = await prisma.address.create({
      data: {
        customerId: cust1ProfileId,
        houseFlat: '5', streetArea: 'Test Lane', city: 'Mumbai', state: 'Maharashtra',
        pincode: '400001', label: 'HOME', isDefault: true,
      },
    });

    const validBooking = await prisma.booking.create({
      data: {
        bookingReference: `FXK-BK-P16A-${suffix}`,
        customerId: cust1ProfileId,
        addressId: address.id,
        status: BookingStatus.CREATED,
        subtotalPaise: 100000n,
        totalPaise: 118000n,
        discountPaise: 0n,
        taxPaise: 18000n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    validBookingId = validBooking.id;

    const cancelledBooking = await prisma.booking.create({
      data: {
        bookingReference: `FXK-BK-P16B-${suffix}`,
        customerId: cust1ProfileId,
        addressId: address.id,
        status: BookingStatus.CANCELLED,
        subtotalPaise: 50000n,
        totalPaise: 59000n,
        discountPaise: 0n,
        taxPaise: 9000n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    cancelledBookingId = cancelledBooking.id;

    refundAdminToken = signJwt({ userId: cust1UserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
    cust1Token = signJwt({ userId: cust1UserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    cust2Token = signJwt({ userId: cust2UserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    try {
      await prisma.paymentRefund.deleteMany({ where: { payment: { bookingId: { in: [validBookingId, cancelledBookingId] } } } }).catch(() => {});
      await prisma.payment.deleteMany({ where: { bookingId: { in: [validBookingId, cancelledBookingId] } } });
      await prisma.bookingItem.deleteMany({ where: { bookingId: { in: [validBookingId, cancelledBookingId] } } });
      await prisma.booking.deleteMany({ where: { id: { in: [validBookingId, cancelledBookingId] } } });
      await prisma.address.deleteMany({ where: { customerId: cust1ProfileId } });
      await prisma.customerProfile.deleteMany({ where: { id: cust1ProfileId } });
      await prisma.customerProfile.deleteMany({ where: { referralCode: `PAY2${suffix}` } });
      await prisma.user.deleteMany({ where: { id: { in: [cust1UserId, cust2UserId] } } });
    } catch (_) {}
    await prisma.$disconnect();
    await app.close();
  });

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
    const rzpSecret = getEnv().RAZORPAY_KEY_SECRET;
    const rzpPaymentId = `pay_rzp_p16_${suffix}`;
    const sig = crypto.createHmac('sha256', rzpSecret)
      .update(`${createdOrderId}|${rzpPaymentId}`)
      .digest('hex');

    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        razorpayOrderId: createdOrderId,
        razorpayPaymentId: rzpPaymentId,
        razorpaySignature: sig,
      }
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(PaymentStatus.CAPTURED);

    // Real DB ledger check
    const ledger = await prisma.financialLedger.findFirst({
      where: { bookingId: validBookingId, entryType: 'CREDIT' },
    });
    expect(ledger).not.toBeNull();
  });

  it('idempotent verification — repeated verification of captured payment returns success without double-crediting ledger', async () => {
    const rzpSecret = getEnv().RAZORPAY_KEY_SECRET;
    const rzpPaymentId = `pay_rzp_p16_${suffix}`;
    const sig = crypto.createHmac('sha256', rzpSecret)
      .update(`${createdOrderId}|${rzpPaymentId}`)
      .digest('hex');

    const ledgerBefore = await prisma.financialLedger.count({
      where: { bookingId: validBookingId, entryType: 'CREDIT' },
    });

    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        razorpayOrderId: createdOrderId,
        razorpayPaymentId: rzpPaymentId,
        razorpaySignature: sig,
      }
    });

    expect(res.statusCode).toBe(200);
    const ledgerAfter = await prisma.financialLedger.count({
      where: { bookingId: validBookingId, entryType: 'CREDIT' },
    });
    expect(ledgerAfter).toBe(ledgerBefore); // No double credit!
  });

  it('processes refund for captured payment with authoritative limits', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${refundAdminToken}` },
      payload: {
        bookingId: validBookingId,
        amountPaise: 50000,
        reason: 'Partial cancellation'
      }
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe('PROCESSED');

    const refunds = await prisma.paymentRefund.findMany({
      where: { payment: { bookingId: validBookingId } },
    });
    expect(refunds.length).toBe(1);
    expect(await prisma.auditLog.findFirst({
      where: { action: 'PAYMENT_REFUND_PROCESSED', entityId: refunds[0].id },
    })).not.toBeNull();

    const debitLedger = await prisma.financialLedger.findFirst({
      where: { bookingId: validBookingId, entryType: 'DEBIT' },
    });
    expect(debitLedger).not.toBeNull();
  });

  it('rejects refund when requested amount exceeds available captured amount', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/payments/refund',
      headers: { authorization: `Bearer ${refundAdminToken}` },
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
    expect(history.length).toBeGreaterThanOrEqual(1);
    const thisBooking = history.find((h: any) => h.bookingReference === `FXK-BK-P16A-${suffix}`);
    expect(thisBooking).toBeDefined();
    expect(thisBooking.refunds.length).toBe(1);
  });
});
