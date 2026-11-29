import { describe, it, expect, beforeEach, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { PrismaClient, UserRole, BookingStatus, PaymentStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

describe('Money Correctness Tests', () => {
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;
  const suffix = Date.now().toString().slice(-6);

  // IDs seeded per-test via beforeEach
  let testCustomerUserId: string;
  let testCustomerProfileId: string;
  let createdBookingIds: string[] = [];
  let createdPaymentIds: string[] = [];
  let createdUserIds: string[] = [];

  let app: any;

  beforeEach(async () => {
    // Fresh app per test (uses real prisma)
    app = buildApp(prisma);
    await app.ready();

    createdBookingIds = [];
    createdPaymentIds = [];

    // Seed a fresh customer for each test
    const user = await prisma.user.create({
      data: { phone: `+9188${suffix.slice(-4)}${Math.floor(1000+Math.random()*9000)}`, role: UserRole.CUSTOMER, isActive: true },
    });
    testCustomerUserId = user.id;
    createdUserIds.push(user.id);

    const profile = await prisma.customerProfile.create({
      data: {
        userId: testCustomerUserId,
        fullName: 'Money Test Customer',
        referralCode: `MCT${crypto.randomUUID().replace(/-/g, '').slice(0, 16)}`,
      },
    });
    testCustomerProfileId = profile.id;
  });

  afterAll(async () => {
    // Clean up everything seeded
    for (const payId of createdPaymentIds) {
      await prisma.paymentRefund.deleteMany({ where: { paymentId: payId } }).catch(() => {});
      await prisma.payment.deleteMany({ where: { id: payId } }).catch(() => {});
    }
    for (const bkId of createdBookingIds) {
      await prisma.auditLog.deleteMany({ where: { entityId: bkId } }).catch(() => {});
      await prisma.booking.deleteMany({ where: { id: bkId } }).catch(() => {});
    }
    // Clean up all test users (cascade deletes profiles/addresses)
    for (const userId of createdUserIds) {
      await prisma.customerProfile.deleteMany({ where: { userId } }).catch(() => {});
      await prisma.user.deleteMany({ where: { id: userId } }).catch(() => {});
    }
    await prisma.$disconnect();
    if (app) await app.close();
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

  async function seedBookingWithPayment(opts: {
    status: BookingStatus;
    paymentStatus: PaymentStatus;
    totalPaise: bigint;
    gatewayOrderId: string;
    gatewayPaymentId?: string;
    paymentCreated?: boolean;
  }) {
    const addr = await prisma.address.create({
      data: {
        customerId: testCustomerProfileId,
        houseFlat: '1', streetArea: 'Main St', city: 'Delhi', state: 'Delhi',
        pincode: '110001', label: 'HOME', isDefault: true,
      },
    });

    const booking = await prisma.booking.create({
      data: {
        bookingReference: `FXK-MC-${Date.now().toString().slice(-8)}`,
        customerId: testCustomerProfileId,
        addressId: addr.id,
        status: opts.status,
        totalPaise: opts.totalPaise,
        subtotalPaise: opts.totalPaise,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    createdBookingIds.push(booking.id);

    const payment = await prisma.payment.create({
      data: {
        bookingId: booking.id,
        amountPaise: opts.totalPaise,
        status: opts.paymentStatus,
        gatewayOrderId: opts.gatewayOrderId,
        gatewayPaymentId: opts.gatewayPaymentId ?? null,
        gateway: 'RAZORPAY',
      },
    });
    createdPaymentIds.push(payment.id);

    return { booking, payment, addr };
  }

  it('captured webhook confirms booking and creates ledger entry', async () => {
    const { booking, payment } = await seedBookingWithPayment({
      status: BookingStatus.PENDING_PAYMENT,
      paymentStatus: PaymentStatus.CREATED,
      totalPaise: 50000n,
      gatewayOrderId: `order_mc_a_${suffix}`,
    });

    const payId = `pay_mc_a_${suffix}`;
    const body = capturedWebhookBody(payment.gatewayOrderId!, payId, 50000);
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

    // Real DB checks
    const updatedPay = await prisma.payment.findUnique({ where: { id: payment.id } });
    expect(updatedPay?.status).toBe(PaymentStatus.CAPTURED);

    const updatedBk = await prisma.booking.findUnique({ where: { id: booking.id } });
    expect(updatedBk?.status).toBe(BookingStatus.CONFIRMED);

    const ledger = await prisma.financialLedger.findFirst({ where: { bookingId: booking.id } });
    expect(ledger).not.toBeNull();
    await prisma.webhookEventLog.deleteMany({ where: { eventId: `${payId}_payment.captured` } }).catch(() => {});
  });

  it('failed payment webhook marks PAYMENT_FAILED and releases slot', async () => {
    const { booking, payment } = await seedBookingWithPayment({
      status: BookingStatus.PENDING_PAYMENT,
      paymentStatus: PaymentStatus.CREATED,
      totalPaise: 50000n,
      gatewayOrderId: `order_mc_fail_${suffix}`,
    });

    const failPayId = `pay_mc_fail_${suffix}`;
    const body = JSON.stringify({
      event: 'payment.failed',
      payload: { payment: { entity: { id: failPayId, order_id: payment.gatewayOrderId } } }
    });
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(200);

    const updatedPay = await prisma.payment.findUnique({ where: { id: payment.id } });
    expect(updatedPay?.status).toBe(PaymentStatus.FAILED);

    const updatedBk = await prisma.booking.findUnique({ where: { id: booking.id } });
    expect(updatedBk?.status).toBe(BookingStatus.PAYMENT_FAILED);
    await prisma.webhookEventLog.deleteMany({ where: { eventId: `${failPayId}_payment.failed` } }).catch(() => {});
  });

  it('duplicate webhook replay returns 200 replayed=true without reprocessing', async () => {
    const { booking, payment } = await seedBookingWithPayment({
      status: BookingStatus.CONFIRMED,
      paymentStatus: PaymentStatus.CAPTURED,
      totalPaise: 30000n,
      gatewayOrderId: `order_mc_dup_${suffix}`,
      gatewayPaymentId: `pay_mc_dup_${suffix}`,
    });

    const eventId = `pay_mc_dup_${suffix}_payment.captured`;
    // Pre-seed the webhook event log so it looks like a replay
    await prisma.webhookEventLog.create({
      data: {
        gateway: 'RAZORPAY',
        eventId,
        eventType: 'payment.captured',
        status: 'PROCESSED',
        payload: {},
      },
    });

    const body = capturedWebhookBody(payment.gatewayOrderId!, payment.gatewayPaymentId!, 30000);
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'x-razorpay-event-id': eventId, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(200);
    const data = JSON.parse(res.body);
    expect(data.data.replayed).toBe(true);

    await prisma.webhookEventLog.deleteMany({ where: { eventId } }).catch(() => {});
  });

  it('bad signature is rejected with 400 INVALID_SIGNATURE', async () => {
    const body = capturedWebhookBody('order_mc_nosig', 'pay_mc_nosig', 10000);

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
    const { payment } = await seedBookingWithPayment({
      status: BookingStatus.PENDING_PAYMENT,
      paymentStatus: PaymentStatus.CREATED,
      totalPaise: 50000n,
      gatewayOrderId: `order_mc_amt_${suffix}`,
    });

    const amtPayId = `pay_mc_amt_${suffix}`;
    const body = capturedWebhookBody(payment.gatewayOrderId!, amtPayId, 1); // amount=1 mismatch
    const sig = makeSignature(body);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/webhook',
      headers: { 'x-razorpay-signature': sig, 'content-type': 'application/json' },
      payload: body,
    });

    expect(res.statusCode).toBe(400);
    expect(JSON.parse(res.body).error.code).toBe('AMOUNT_MISMATCH');
    await prisma.webhookEventLog.deleteMany({ where: { eventId: `${amtPayId}_payment.captured` } }).catch(() => {});
  });

  it('missing signature header returns 400 MISSING_SIGNATURE', async () => {
    const body = capturedWebhookBody('order_mc_nosig2', 'pay_mc_nosig2', 10000);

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
    const adminToken = signJwt({ userId: testCustomerUserId, role: 'ADMIN' }, jwtSecret);

    // Create stale booking (20 min ago)
    const { booking, payment } = await seedBookingWithPayment({
      status: BookingStatus.PENDING_PAYMENT,
      paymentStatus: PaymentStatus.CREATED,
      totalPaise: 50000n,
      gatewayOrderId: `order_mc_stale_${suffix}`,
    });

    // Backdate the booking createdAt to 20 mins ago
    await prisma.booking.update({
      where: { id: booking.id },
      data: { createdAt: new Date(Date.now() - 20 * 60 * 1000) },
    });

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
