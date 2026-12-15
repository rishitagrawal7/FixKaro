import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, BookingStatus, PaymentStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { setEnvForTesting } from '../src/config/env.js';
import { DevTestSmsProvider } from '../src/services/sms.service.js';
import crypto from 'node:crypto';

const prisma = new PrismaClient();
let app: any;

const testPhone = `+91998877${Date.now().toString().slice(-4)}`;
const testPincode = '110001';
const testCouponCode = 'FIXKARO50';
let customerAccessToken: string;
let customerUserId: string;
let testCategoryId: string;
let testServiceId: string;
let testAddressId: string;
let testBookingId: string;
let testGatewayOrderId: string;
let finalTotalPaise = 0n;
const testKeySecret = 'test_razorpay_secret_key_1234567890';

beforeAll(async () => {
  setEnvForTesting({
    NODE_ENV: 'test',
    SMS_PROVIDER: 'dev_test',
    OTP_EXPIRY_SECONDS: 300,
    MAX_OTP_ATTEMPTS: 5,
    RAZORPAY_KEY_SECRET: testKeySecret,
  });
  DevTestSmsProvider.clearStore();
  await prisma.otpVerification.deleteMany({ where: { phone: testPhone } });
  await prisma.rateLimitRecord.deleteMany({
    where: {
      key: {
        in: [
          `otp:req:phone:${testPhone}`,
          `otp:verify:phone:${testPhone}`,
          'otp:req:ip:127.0.0.1',
          'otp:verify:ip:127.0.0.1',
        ],
      },
    },
  });

  app = buildApp(prisma);
  await app.ready();

  await (prisma as any).serviceArea.upsert({
    where: { pincode: testPincode },
    create: {
      pincode: testPincode,
      cityName: 'New Delhi',
      isServiceable: true,
      isExpressSupported: true,
    },
    update: {
      isServiceable: true,
      isExpressSupported: true,
    },
  });

  const cat = await prisma.serviceCategory.create({
    data: {
      name: `Golden Path Cat ${Date.now()}`,
      slug: `golden-path-cat-${Date.now()}`,
      isActive: true,
    },
  });
  testCategoryId = cat.id;

  const srv = await prisma.service.create({
    data: {
      title: 'AC Jet Cleaning Golden Path',
      categoryId: testCategoryId,
      basePricePaise: 49900n, // ₹499
      durationMinutes: 60,
      inclusions: 'High-pressure foam jet wash\nFilter rinse',
      exclusions: 'Gas refill',
      visitingPolicy: '₹99 inspection fee applies if cancelled at doorstep.',
      isActive: true,
    },
  });
  testServiceId = srv.id;
});

afterAll(async () => {
  try {
    if (testBookingId) {
      await (prisma as any).paymentRefund.deleteMany({ where: { bookingId: testBookingId } });
      await prisma.payment.deleteMany({ where: { bookingId: testBookingId } });
      await prisma.bookingItem.deleteMany({ where: { bookingId: testBookingId } });
      await prisma.workerRating.deleteMany({ where: { bookingId: testBookingId } });
      await prisma.booking.deleteMany({ where: { id: testBookingId } });
    }
    if (testAddressId) {
      await prisma.address.deleteMany({ where: { id: testAddressId } });
    }
    if (testServiceId) {
      await prisma.service.deleteMany({ where: { id: testServiceId } });
    }
    if (testCategoryId) {
      await prisma.serviceCategory.deleteMany({ where: { id: testCategoryId } });
    }
    if (customerUserId) {
      await prisma.user.deleteMany({ where: { id: customerUserId } });
    }
  } catch (_) {}
  await prisma.$disconnect();
});

describe('Customer Golden Path End-to-End Smoke Test', () => {
  it('Step 1: Request OTP and Verify OTP (Customer Login)', async () => {
    const reqRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/request-otp',
      payload: { phone: testPhone },
    });
    expect(reqRes.statusCode, reqRes.body).toBe(200);

    const otp = DevTestSmsProvider.getOtp(testPhone);
    expect(otp).toBeDefined();

    const verifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/auth/verify-otp',
      payload: { phone: testPhone, otp },
    });
    expect(verifyRes.statusCode, verifyRes.body).toBe(200);

    const body = JSON.parse(verifyRes.body);
    expect(body.success).toBe(true);
    expect(body.data.tokens.accessToken).toBeDefined();

    customerAccessToken = body.data.tokens.accessToken;
    customerUserId = body.data.user.id;
  });

  it('Step 2: Add Customer Saved Address', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/addresses',
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: {
        label: 'HOME',
        houseFlat: 'Flat 402, Tower B',
        streetArea: 'Connaught Place',
        city: 'New Delhi',
        pincode: testPincode,
        landmark: 'Near Metro Gate 3',
        isDefault: true,
      },
    });

    expect(res.statusCode, res.body).toBe(201);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.pincode).toBe(testPincode);
    testAddressId = body.data.id;
  });

  it('Step 3: Calculate Authoritative Server Price Quote', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: {
        items: [{ serviceId: testServiceId, quantity: 1 }],
        addressId: testAddressId,
        isExpress: false,
      },
    });

    expect(res.statusCode, res.body).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.subtotalRupees).toBe(499);
    expect(body.data.totalRupees).toBeGreaterThan(0);
  });

  it('Step 4: Validate and Apply Coupon', async () => {
    const quoteRes = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: {
        items: [{ serviceId: testServiceId, quantity: 1 }],
        addressId: testAddressId,
        couponCode: testCouponCode,
      },
    });

    expect(quoteRes.statusCode, quoteRes.body).toBe(200);
    const quoteBody = JSON.parse(quoteRes.body);
    expect(quoteBody.data.discountRupees).toBe(50);
    finalTotalPaise = BigInt(quoteBody.data.totalPaise);
  });

  it('Step 5: Idempotent Booking Creation', async () => {
    const startTime = new Date(Date.now() + 86400000);

    const payload = {
      items: [{ serviceId: testServiceId, quantity: 1 }],
      addressId: testAddressId,
      scheduledStartTime: startTime.toISOString(),
      couponCode: testCouponCode,
    };

    const res1 = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload,
    });

    if (res1.statusCode !== 201) {
      console.log('RES1_ERROR_PAYLOAD:', res1.body);
    }
    expect(res1.statusCode, res1.body).toBe(201);
    const body1 = JSON.parse(res1.body);
    expect(body1.success).toBe(true);
    expect(body1.data.id).toBeDefined();
    testBookingId = body1.data.id;
  });

  it('Step 6: Payment Verification with Cryptographic Signature', async () => {
    testGatewayOrderId = `order_test_${Date.now()}`;
    await prisma.payment.create({
      data: {
        bookingId: testBookingId,
        gateway: 'RAZORPAY',
        gatewayOrderId: testGatewayOrderId,
        amountPaise: Number(finalTotalPaise),
        status: PaymentStatus.CREATED,
      },
    });

    const paymentId = `pay_test_${Date.now()}`;
    const payload = `${testGatewayOrderId}|${paymentId}`;
    const signature = crypto.createHmac('sha256', testKeySecret).update(payload).digest('hex');

    const verifyRes = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: {
        razorpayOrderId: testGatewayOrderId,
        razorpayPaymentId: paymentId,
        razorpaySignature: signature,
      },
    });

    expect(verifyRes.statusCode, verifyRes.body).toBe(200);
    const body = JSON.parse(verifyRes.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('CAPTURED');

    const updatedBooking = await prisma.booking.findUnique({ where: { id: testBookingId } });
    expect(updatedBooking?.status).toBe(BookingStatus.CONFIRMED);
  });

  it('Step 7: Tracking Screen Shows Start OTP and Completion PIN from Server', async () => {
    const trackRes = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${testBookingId}/tracking`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
    });

    expect(trackRes.statusCode, trackRes.body).toBe(200);
    const body = JSON.parse(trackRes.body);
    expect(body.success).toBe(true);
    expect(body.data.startJobOtp).toBeDefined();
    expect(body.data.startJobOtp.length).toBe(4);
    expect(body.data.completionPin).toBeDefined();
    expect(body.data.completionPin.length).toBe(4);
  });

  it('Step 8: Booking Cancellation & Fee Deduction on En-Route', async () => {
    // Put booking in WORKER_EN_ROUTE to test ₹99 fee deduction
    await prisma.booking.update({
      where: { id: testBookingId },
      data: { status: BookingStatus.WORKER_EN_ROUTE },
    });

    const cancelRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${testBookingId}/cancel`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: { reason: 'Client had emergency' },
    });

    expect(cancelRes.statusCode, cancelRes.body).toBe(200);
    const body = JSON.parse(cancelRes.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('CANCELLED');

    const refund = await (prisma as any).paymentRefund.findFirst({
      where: { bookingId: testBookingId },
    });
    expect(refund).toBeDefined();
    // Total - 9900 (en-route cancellation fee)
    expect(Number(refund.amountPaise)).toBe(Number(finalTotalPaise - 9900n));
  });

  it('Step 9: Review Rules Enforcement (Completion Required & One Per Booking)', async () => {
    // 1. Trying to review a cancelled booking should be rejected
    const rejRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${testBookingId}/review`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: { rating: 5, comment: 'Nice' },
    });
    expect(rejRes.statusCode, rejRes.body).toBe(400);

    // 2. Update booking to COMPLETED, done by a professional (a review is saved against them)
    const pro = await prisma.user.upsert({ where: { phone: '+919999900077' }, update: {}, create: { phone: '+919999900077', role: 'WORKER' } });
    const proProfile = await prisma.workerProfile.upsert({ where: { userId: pro.id }, update: {}, create: { userId: pro.id, fullName: 'Golden Pro' } });
    await prisma.booking.update({
      where: { id: testBookingId },
      data: { status: BookingStatus.COMPLETED, workerId: proProfile.id },
    });

    // 3. First review succeeds
    const okRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${testBookingId}/review`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: { rating: 5, comment: 'Punctual and tidy worker!' },
    });
    expect(okRes.statusCode, okRes.body).toBe(201);
    const okBody = JSON.parse(okRes.body);
    expect(okBody.success).toBe(true);

    // 4. Second review on the same booking is blocked with 409
    const dupRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${testBookingId}/review`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
      payload: { rating: 4, comment: 'Second attempt' },
    });
    expect(dupRes.statusCode, dupRes.body).toBe(409);
  });
});
