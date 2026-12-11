import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, PaymentStatus, UserRole } from '@prisma/client';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { setEnvForTesting, getEnv } from '../src/config/env.js';
import { DevTestSmsProvider } from '../src/services/sms.service.js';
import { signJwt } from '../src/utils/crypto.js';
import { generateAuthoritativeBookingOtps } from '../src/services/service-otp.service.js';

const prisma = new PrismaClient();
let app: any;

const uniqueSuffix = Date.now().toString().slice(-6);
const customerPhone = `+919876${uniqueSuffix}`;
const workerPhone = `+919875${uniqueSuffix}`;
const testPincode = '110001';
const testKeySecret = 'test_razorpay_secret_key_1234567890';
const testCouponCode = `CROSSAPP${Date.now()}`;

let customerToken = '';
let customerUserId = '';
let workerToken = '';
let workerUserId = '';
let workerProfileId = '';
let adminToken = '';
let adminUserId = '';
let testCategoryId = '';
let testServiceId = '';
let testAddressId = '';
let testBookingId = '';
let testCouponId = '';
let startJobOtp = '';
let completionPin = '';
let payoutId = '';
let finalTotalPaise = 0;

describe('Cross-App Full Lifecycle E2E Test (Customer -> Worker -> Admin)', () => {
  beforeAll(async () => {
    setEnvForTesting({
      NODE_ENV: 'test',
      SMS_PROVIDER: 'dev_test',
      OTP_EXPIRY_SECONDS: 300,
      MAX_OTP_ATTEMPTS: 10,
      RAZORPAY_KEY_SECRET: testKeySecret,
    });
    DevTestSmsProvider.clearStore();

    app = buildApp(prisma);
    await app.ready();

    await (prisma as any).serviceArea.upsert({
      where: { pincode: testPincode },
      create: { pincode: testPincode, cityName: 'New Delhi', isServiceable: true, isExpressSupported: true },
      update: { isServiceable: true, isExpressSupported: true },
    });

    const coupon = await prisma.coupon.create({
      data: {
        code: testCouponCode,
        title: 'Cross-app E2E discount',
        description: 'Coupon fixture for the cross-app lifecycle test',
        type: 'FLAT',
        valuePaise: 5000,
        minOrderPaise: 29900,
        perUserLimit: 5,
      },
    });
    testCouponId = coupon.id;

    const cat = await prisma.serviceCategory.create({
      data: { name: `CrossApp Cat ${uniqueSuffix}`, slug: `cross-app-cat-${uniqueSuffix}`, isActive: true },
    });
    testCategoryId = cat.id;

    const srv = await prisma.service.create({
      data: {
        title: `CrossApp Service ${uniqueSuffix}`,
        categoryId: testCategoryId,
        basePricePaise: 59900n,
        durationMinutes: 60,
        isActive: true,
      },
    });
    testServiceId = srv.id;

    // Seed admin user
    const adminUser = await prisma.user.create({
      data: { phone: `+919000${uniqueSuffix}`, role: UserRole.ADMIN },
    });
    adminUserId = adminUser.id;
    adminToken = signJwt({ userId: adminUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET, { expiresIn: '1h', issuer: 'fixkaro-auth', audience: 'fixkaro-api' });

    // Seed worker user & profile (initially PENDING verification & offline)
    const workerUser = await prisma.user.create({
      data: { phone: workerPhone, role: UserRole.WORKER },
    });
    workerUserId = workerUser.id;
    const workerProfile = await prisma.workerProfile.create({
      data: {
        userId: workerUser.id,
        fullName: 'Lifecycle Worker',
        city: 'New Delhi',
        verificationStatus: 'PENDING',
        isOnline: false,
      },
    });
    workerProfileId = workerProfile.id;
    workerToken = signJwt({ userId: workerUser.id, role: 'WORKER' }, getEnv().JWT_SECRET, { expiresIn: '1h', issuer: 'fixkaro-auth', audience: 'fixkaro-api' });
  });

  afterAll(async () => {
    try {
      if (testBookingId) {
        await prisma.workerRating.deleteMany({ where: { bookingId: testBookingId } });
        await prisma.payment.deleteMany({ where: { bookingId: testBookingId } });
        await prisma.bookingItem.deleteMany({ where: { bookingId: testBookingId } });
        await prisma.booking.deleteMany({ where: { id: testBookingId } });
      }
      if (payoutId) await prisma.payout.deleteMany({ where: { id: payoutId } });
      if (testAddressId) await prisma.address.deleteMany({ where: { id: testAddressId } });
      if (workerProfileId) await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
      if (workerUserId) await prisma.user.deleteMany({ where: { id: workerUserId } });
      if (customerUserId) await prisma.user.deleteMany({ where: { id: customerUserId } });
      if (adminUserId) await prisma.user.deleteMany({ where: { id: adminUserId } });
      if (testServiceId) await prisma.service.deleteMany({ where: { id: testServiceId } });
      if (testCategoryId) await prisma.serviceCategory.deleteMany({ where: { id: testCategoryId } });
    } catch (_) {}
    if (testCouponId) {
      await prisma.couponRedemption.deleteMany({ where: { couponId: testCouponId } });
      await prisma.coupon.deleteMany({ where: { id: testCouponId } });
    }
    await prisma.$disconnect();
    await app.close();
  });

  it('runs complete cross-app lifecycle from customer OTP login to admin payout & audit log', async () => {
    // 1. Customer OTP login
    const reqOtp = await app.inject({ method: 'POST', url: '/api/v1/auth/request-otp', payload: { phone: customerPhone } });
    expect(reqOtp.statusCode).toBe(200);
    const otp = DevTestSmsProvider.getOtp(customerPhone)!;
    expect(otp).toBeDefined();

    const verifyOtp = await app.inject({ method: 'POST', url: '/api/v1/auth/verify-otp', payload: { phone: customerPhone, otp } });
    expect(verifyOtp.statusCode).toBe(200);
    const verifyBody = JSON.parse(verifyOtp.body);
    customerToken = verifyBody.data.tokens.accessToken;
    customerUserId = verifyBody.data.user.id;

    // 2. Customer adds address
    const addrRes = await app.inject({
      method: 'POST',
      url: '/api/v1/addresses',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { label: 'HOME', houseFlat: '101', streetArea: 'CP', city: 'New Delhi', pincode: testPincode, isDefault: true },
    });
    expect(addrRes.statusCode).toBe(201);
    testAddressId = JSON.parse(addrRes.body).data.id;

    // 3. Quote + 4. Coupon
    const quoteRes = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { items: [{ serviceId: testServiceId, quantity: 1 }], addressId: testAddressId, couponCode: testCouponCode },
    });
    expect(quoteRes.statusCode, `quote response: ${quoteRes.body}`).toBe(200);
    const quoteBody = JSON.parse(quoteRes.body);
    expect(quoteBody.data.discountRupees).toBe(50);
    finalTotalPaise = Number(quoteBody.data.totalPaise);

    // 5. Booking creation
    const bookRes = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: testServiceId, quantity: 1 }],
        addressId: testAddressId,
        scheduledStartTime: new Date(Date.now() + 86400000).toISOString(),
        couponCode: testCouponCode,
      },
    });
    expect(bookRes.statusCode).toBe(201);
    testBookingId = JSON.parse(bookRes.body).data.id;

    // 6. Payment verification
    const orderId = `order_e2e_${uniqueSuffix}`;
    const paymentId = `pay_e2e_${uniqueSuffix}`;
    await prisma.payment.create({
      data: { bookingId: testBookingId, gateway: 'RAZORPAY', gatewayOrderId: orderId, amountPaise: finalTotalPaise, status: PaymentStatus.CREATED },
    });
    const sig = crypto.createHmac('sha256', testKeySecret).update(`${orderId}|${paymentId}`).digest('hex');
    const payRes = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/verify',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: testBookingId, razorpayOrderId: orderId, razorpayPaymentId: paymentId, razorpaySignature: sig },
    });
    expect(payRes.statusCode).toBe(200);
    expect(JSON.parse(payRes.body).data.status).toBe('CAPTURED');

    // 7. Admin approves worker KYC
    const kycRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${workerProfileId}/verification`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { verificationStatus: 'VERIFIED' },
    });
    expect(kycRes.statusCode).toBe(200);

    // 8. Worker goes online
    const availRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { isOnline: true },
    });
    expect(availRes.statusCode).toBe(200);

    // 9. Worker accepts job
    const acceptRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${testBookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(acceptRes.statusCode).toBe(200);

    // Generate authoritative OTPs for job start / completion (accepting a job issues fresh codes)
    const otps = await generateAuthoritativeBookingOtps(prisma, testBookingId);
    startJobOtp = otps.startJobOtp;
    completionPin = otps.completionPin;

    // 10. En route -> 11. Start with OTP -> 12. Complete with PIN
    for (const step of [
      { status: 'WORKER_EN_ROUTE' },
      { status: 'WORK_IN_PROGRESS', startJobOtp },
      { status: 'COMPLETED', completionPin },
    ]) {
      const stRes = await app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${testBookingId}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: step,
      });
      if (stRes.statusCode !== 200) {
        throw new Error(`Status ${step.status} failed (${stRes.statusCode}): ${stRes.body}`);
      }
      expect(stRes.statusCode).toBe(200);
    }

    // 14. Customer submits review
    const revRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${testBookingId}/review`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { rating: 5, comment: 'Great work!' },
    });
    expect([200, 201]).toContain(revRes.statusCode);

    // 15. Worker earnings updated
    const earnRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/history',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(earnRes.statusCode).toBe(200);
    const earnBody = JSON.parse(earnRes.body);
    expect(earnBody.success).toBe(true);
    expect(earnBody.data.summary.availableBalancePaise).toBeGreaterThan(0);

    // 16. Worker payout request
    const methodRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payments/methods',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { type: 'UPI', details: `e2e${uniqueSuffix}@upi`, isDefault: true },
    });
    expect(methodRes.statusCode).toBe(201);
    const payoutAmountPaise = Math.min(25000, earnBody.data.summary.availableBalancePaise);
    const payoutReq = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: payoutAmountPaise, method: 'UPI', idempotencyKey: `idem-e2e-${uniqueSuffix}` },
    });
    expect([200, 201]).toContain(payoutReq.statusCode);
    payoutId = JSON.parse(payoutReq.body).data.id;

    // 17. Admin marks payout PAID
    const adminPayRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/payouts/${payoutId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PAID', utrNumber: `UTR${uniqueSuffix}` },
    });
    expect(adminPayRes.statusCode).toBe(200);
    expect(JSON.parse(adminPayRes.body).data.status).toBe('PAID');

    // 18. Audit log entries exist
    const audits = await prisma.auditLog.findMany({
      where: { entityId: workerProfileId },
      orderBy: { createdAt: 'desc' },
    });
    expect(audits.length).toBeGreaterThanOrEqual(1);
    await prisma.workerPaymentMethod.deleteMany({ where: { details: `e2e${uniqueSuffix}@upi` } });
  });
});
