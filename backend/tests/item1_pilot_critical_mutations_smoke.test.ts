/**
 * Item 1 – Real-DB smoke tests for pilot-critical admin mutations (POST/PATCH/DELETE)
 *
 * Against fixkaro_test_b via real Prisma:
 *  - Valid ADMIN token (and OPS/FINANCE/STAFF where RBAC applies)
 *  - Non-admin CUSTOMER token (403)
 *  - Disallowed RBAC role token (403)
 *  - Asserts HTTP response, DB state change, and AuditLog entry
 */

import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);

const ADMIN_ID   = '00000000-0000-0000-0000-000000000101';
const CUST_ID    = '00000000-0000-0000-0000-000000000102';
const OPS_ID     = '00000000-0000-0000-0000-000000000103';
const FINANCE_ID = '00000000-0000-0000-0000-000000000104';
const STAFF_ID   = '00000000-0000-0000-0000-000000000105';
const WRK_USR_ID = '00000000-0000-0000-0000-000000000106';
const WRK_PRF_ID = '00000000-0000-0000-0000-000000000107';
const KYC_DOC_ID = '00000000-0000-0000-0000-000000000108';
const CUST_PRF_ID= '00000000-0000-0000-0000-000000000109';
const ADDR_ID    = '00000000-0000-0000-0000-000000000110';
const BOOKING_ID = '00000000-0000-0000-0000-000000000111';
const PAYMENT_ID = '00000000-0000-0000-0000-000000000112';
const PAYOUT_ID  = '00000000-0000-0000-0000-000000000113';
const CAT_ID     = '00000000-0000-0000-0000-000000000114';
const SVC_ID     = '00000000-0000-0000-0000-000000000115';

const TEST_PINCODE = '499991';
const TEST_COUPON_CODE = 'ITEM1MUTATE10';

let adminToken = '';
let custToken = '';
let opsToken = '';
let financeToken = '';
let staffToken = '';

let createdCouponId = '';
let createdAreaId = '';

beforeAll(async () => {
  await app.ready();
  const secret = getEnv().JWT_SECRET;

  const users = [
    { id: ADMIN_ID,   phone: '+919100000101', email: 'i1admin@test.com',   role: 'ADMIN' },
    { id: CUST_ID,    phone: '+919100000102', email: 'i1cust@test.com',    role: 'CUSTOMER' },
    { id: OPS_ID,     phone: '+919100000103', email: 'i1ops@test.com',     role: 'STAFF' },
    { id: FINANCE_ID, phone: '+919100000104', email: 'i1finance@test.com', role: 'STAFF' },
    { id: STAFF_ID,   phone: '+919100000105', email: 'i1staff@test.com',   role: 'STAFF' },
    { id: WRK_USR_ID, phone: '+919100000106', email: 'i1worker@test.com',  role: 'WORKER' },
  ];

  for (const u of users) {
    await prisma.user.upsert({
      where: { id: u.id },
      update: { role: u.role as any, isActive: true },
      create: { id: u.id, phone: u.phone, email: u.email, role: u.role as any, isActive: true },
    });
  }

  await prisma.workerProfile.upsert({
    where: { id: WRK_PRF_ID },
    update: { verificationStatus: 'VERIFIED', isOnline: true },
    create: {
      id: WRK_PRF_ID,
      userId: WRK_USR_ID,
      fullName: 'Item1 Worker',
      verificationStatus: 'VERIFIED',
      isOnline: true,
    },
  });

  await prisma.workerKycDocument.upsert({
    where: { id: KYC_DOC_ID },
    update: { status: 'PENDING', rejectionReason: null },
    create: {
      id: KYC_DOC_ID,
      workerId: WRK_USR_ID,
      documentType: 'AADHAAR',
      documentNumber: 'XXXX1234',
      status: 'PENDING',
    },
  });

  await prisma.customerProfile.upsert({
    where: { id: CUST_PRF_ID },
    update: {},
    create: {
      id: CUST_PRF_ID,
      userId: CUST_ID,
      fullName: 'Item1 Customer',
      referralCode: 'I1CUSTREF01',
    },
  });

  await prisma.address.upsert({
    where: { id: ADDR_ID },
    update: {},
    create: {
      id: ADDR_ID,
      customerId: CUST_PRF_ID,
      houseFlat: '12',
      streetArea: 'MG Road',
      city: 'Gwalior',
      pincode: '474001',
    },
  });

  const now = new Date();
  await prisma.booking.upsert({
    where: { id: BOOKING_ID },
    update: { status: 'CONFIRMED', workerId: null },
    create: {
      id: BOOKING_ID,
      bookingReference: 'BKG-ITEM1-MUT',
      customerId: CUST_PRF_ID,
      addressId: ADDR_ID,
      status: 'CONFIRMED',
      scheduledStartTime: now,
      scheduledEndTime: new Date(now.getTime() + 3600_000),
      subtotalPaise: 50000n,
      totalPaise: 50000n,
    },
  });

  await prisma.payment.upsert({
    where: { id: PAYMENT_ID },
    update: { status: 'CAPTURED', amountPaise: 50000n },
    create: {
      id: PAYMENT_ID,
      bookingId: BOOKING_ID,
      amountPaise: 50000n,
      status: 'CAPTURED',
      gateway: 'RAZORPAY',
      gatewayOrderId: 'ord_item1_mut_01',
      gatewayPaymentId: 'pay_item1_mut_01',
    },
  });

  await prisma.workerPayout.upsert({
    where: { id: PAYOUT_ID },
    update: { status: 'REQUESTED', failureReason: null },
    create: {
      id: PAYOUT_ID,
      workerId: WRK_PRF_ID,
      amountPaise: 20000n,
      status: 'REQUESTED',
    },
  });

  await prisma.serviceCategory.upsert({
    where: { id: CAT_ID },
    update: {},
    create: {
      id: CAT_ID,
      name: 'Item1 Cat',
      slug: 'item1-cat',
    },
  });

  await prisma.service.upsert({
    where: { id: SVC_ID },
    update: { basePricePaise: 49900n },
    create: {
      id: SVC_ID,
      categoryId: CAT_ID,
      title: 'Item1 Service',
      basePricePaise: 49900n,
    },
  });

  await prisma.coupon.deleteMany({ where: { code: TEST_COUPON_CODE } });
  await prisma.serviceArea.deleteMany({ where: { pincode: TEST_PINCODE } });

  adminToken   = signJwt({ userId: ADMIN_ID,   role: 'ADMIN', isSuperAdmin: true }, secret);
  custToken    = signJwt({ userId: CUST_ID,    role: 'CUSTOMER' }, secret);
  opsToken     = signJwt({ userId: OPS_ID,     role: 'OPS' }, secret);
  financeToken = signJwt({ userId: FINANCE_ID, role: 'FINANCE' }, secret);
  staffToken   = signJwt({ userId: STAFF_ID,   role: 'STAFF' }, secret);
}, 60_000);

afterAll(async () => {
  await prisma.auditLog.deleteMany({
    where: { actorId: { in: [ADMIN_ID, OPS_ID, FINANCE_ID, STAFF_ID] } },
  });
  await prisma.platformControlHistory.deleteMany({ where: { actorId: ADMIN_ID } });
  if (createdCouponId) {
    await prisma.coupon.deleteMany({ where: { id: createdCouponId } });
  }
  await prisma.coupon.deleteMany({ where: { code: TEST_COUPON_CODE } });
  if (createdAreaId) {
    await prisma.serviceArea.deleteMany({ where: { id: createdAreaId } });
  }
  await prisma.serviceArea.deleteMany({ where: { pincode: TEST_PINCODE } });
  await prisma.servicePriceHistory.deleteMany({ where: { serviceId: SVC_ID } });
  await prisma.service.deleteMany({ where: { id: SVC_ID } });
  await prisma.serviceCategory.deleteMany({ where: { id: CAT_ID } });
  await prisma.workerPayout.deleteMany({ where: { id: PAYOUT_ID } });
  await prisma.financialLedger.deleteMany({ where: { bookingId: BOOKING_ID } });
  await prisma.paymentRefund.deleteMany({ where: { paymentId: PAYMENT_ID } });
  await prisma.payment.deleteMany({ where: { id: PAYMENT_ID } });
  await prisma.bookingTimeline.deleteMany({ where: { bookingId: BOOKING_ID } });
  await prisma.booking.deleteMany({ where: { id: BOOKING_ID } });
  await prisma.address.deleteMany({ where: { id: ADDR_ID } });
  await prisma.customerProfile.deleteMany({ where: { id: CUST_PRF_ID } });
  await prisma.workerKycDocument.deleteMany({ where: { id: KYC_DOC_ID } });
  await prisma.workerProfile.deleteMany({ where: { id: WRK_PRF_ID } });
  await prisma.user.deleteMany({
    where: { id: { in: [ADMIN_ID, CUST_ID, OPS_ID, FINANCE_ID, STAFF_ID, WRK_USR_ID] } },
  });
  await app.close();
  await prisma.$disconnect();
});

describe('Item 1 – Pilot-Critical Admin Mutations Smoke Tests (Real DB)', () => {
  it('1. KYC approve/reject: ADMIN & OPS succeed, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/kyc/${KYC_DOC_ID}`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { status: 'VERIFIED' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/kyc/${KYC_DOC_ID}`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { status: 'VERIFIED' },
    });
    expect(finRes.statusCode).toBe(403);

    // Approve with OPS
    const approveRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/kyc/${KYC_DOC_ID}`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { status: 'VERIFIED' },
    });
    expect(approveRes.statusCode).toBe(200);
    const approvedDoc = await prisma.workerKycDocument.findUnique({ where: { id: KYC_DOC_ID } });
    expect(approvedDoc?.status).toBe('APPROVED');

    // Reject with ADMIN
    const rejectRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/kyc/${KYC_DOC_ID}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'REJECTED', rejectionReason: 'Blurry ID photo' },
    });
    expect(rejectRes.statusCode).toBe(200);
    const rejectedDoc = await prisma.workerKycDocument.findUnique({ where: { id: KYC_DOC_ID } });
    expect(rejectedDoc?.status).toBe('REJECTED');

    const logs = await prisma.auditLog.findMany({
      where: { entityId: KYC_DOC_ID, action: { in: ['ADMIN_KYC_VERIFIED', 'ADMIN_KYC_REJECTED'] } },
    });
    expect(logs.length).toBeGreaterThanOrEqual(2);
  });

  it('2. Worker suspend/reactivate: ADMIN & OPS succeed, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${WRK_PRF_ID}/account-status`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { action: 'SUSPEND', reason: 'test' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${WRK_PRF_ID}/account-status`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { action: 'SUSPEND', reason: 'test' },
    });
    expect(finRes.statusCode).toBe(403);

    // Suspend with OPS
    const suspendRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${WRK_PRF_ID}/account-status`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { action: 'SUSPEND', reason: 'Policy violation check' },
    });
    expect(suspendRes.statusCode).toBe(200);
    const suspended = await prisma.workerProfile.findUnique({ where: { id: WRK_PRF_ID } });
    expect(suspended?.verificationStatus).toBe('SUSPENDED');
    expect(suspended?.isOnline).toBe(false);

    // Reactivate with ADMIN
    const reactivateRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${WRK_PRF_ID}/account-status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'REACTIVATE', reason: 'Cleared' },
    });
    expect(reactivateRes.statusCode).toBe(200);
    const reactivated = await prisma.workerProfile.findUnique({ where: { id: WRK_PRF_ID } });
    expect(reactivated?.verificationStatus).toBe('VERIFIED');

    const logs = await prisma.auditLog.findMany({
      where: { entityId: WRK_PRF_ID, action: { in: ['ADMIN_WORKER_SUSPENDED', 'ADMIN_WORKER_REACTIVATEED'] } },
    });
    expect(logs.length).toBeGreaterThanOrEqual(2);
  });

  it('3. Force-reassign / assign booking: OPS & ADMIN succeed, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BOOKING_ID}/assign`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { workerId: WRK_PRF_ID, reason: 'Manual dispatch' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BOOKING_ID}/assign`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { workerId: WRK_PRF_ID, reason: 'Manual dispatch' },
    });
    expect(finRes.statusCode).toBe(403);

    const assignRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BOOKING_ID}/assign`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { workerId: WRK_PRF_ID, reason: 'OPS dispatch assign' },
    });
    expect(assignRes.statusCode).toBe(200);

    const booking = await prisma.booking.findUnique({ where: { id: BOOKING_ID } });
    expect(booking?.workerId).toBe(WRK_PRF_ID);
    expect(booking?.status).toBe('ASSIGNED');

    const log = await prisma.auditLog.findFirst({
      where: { entityId: BOOKING_ID, action: 'ADMIN_WORKER_ASSIGNED' },
    });
    expect(log).toBeTruthy();
  });

  it('3a. Dispatch assignment persists the worker and audit record on the booking', async () => {
    const previous = await prisma.booking.findUnique({ where: { id: BOOKING_ID } });
    await prisma.booking.update({
      where: { id: BOOKING_ID },
      data: { status: 'CONFIRMED', workerId: null },
    });

    try {
      const forbidden = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/dispatch/assign',
        headers: { authorization: `Bearer ${custToken}` },
        payload: { bookingId: BOOKING_ID, workerId: WRK_PRF_ID, reason: 'Unauthorized attempt' },
      });
      expect(forbidden.statusCode).toBe(403);

      const invalid = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/dispatch/assign',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { bookingId: BOOKING_ID, workerId: WRK_PRF_ID },
      });
      expect(invalid.statusCode).toBe(400);

      const boardResponse = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dispatch/board',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(boardResponse.statusCode).toBe(200);
      const boardData = boardResponse.json().data;
      const dispatchBooking = boardData.unassignedBookings.find((booking: any) => booking.id === BOOKING_ID);
      expect(dispatchBooking).toBeDefined();
      // Suggestions are the best 20; everyone else is listed once, for the whole board
      const suggested = dispatchBooking.suggestedWorkers.find((worker: any) => worker.workerId === WRK_PRF_ID);
      const suggestion = suggested ?? boardData.workerWorkload.find((worker: any) => worker.workerId === WRK_PRF_ID);
      expect(suggestion).toMatchObject({
        currentJobs: expect.any(Number),
        activeJobCount: expect.any(Number),
        maxConcurrentJobs: expect.any(Number),
      });
      if (suggested) expect(suggested.distanceKm).toBeNull();

      const response = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/dispatch/assign',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          bookingId: BOOKING_ID,
          workerId: WRK_PRF_ID,
          reason: 'Real database dispatch regression test',
        },
      });

      expect(response.statusCode).toBe(200);
      const booking = await prisma.booking.findUnique({ where: { id: BOOKING_ID } });
      expect(booking?.workerId).toBe(WRK_PRF_ID);
      expect(booking?.status).toBe('ASSIGNED');
      const log = await prisma.auditLog.findFirst({
        where: { entityId: BOOKING_ID, action: 'ADMIN_WORKER_ASSIGNED', actorId: OPS_ID },
        orderBy: { createdAt: 'desc' },
      });
      expect(log?.newState).toMatchObject({ workerId: WRK_PRF_ID, reason: 'Real database dispatch regression test' });
    } finally {
      await prisma.booking.update({
        where: { id: BOOKING_ID },
        data: { status: previous!.status, workerId: previous!.workerId },
      });
    }
  });

  it('4. Refund issue and retry: ADMIN & FINANCE succeed, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { amountPaise: 5000, reason: 'Partial refund' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { amountPaise: 5000, reason: 'Partial refund' },
    });
    expect(opsRes.statusCode).toBe(403);

    // Issue partial refund via FINANCE (<= refundApprovalLimitPaise)
    const finRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { amountPaise: 5000, reason: 'Finance partial refund' },
    });
    expect(finRes.statusCode).toBe(200);

    // Retry / second partial refund via ADMIN
    const retryRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { amountPaise: 5000, reason: 'Admin retry refund' },
    });
    expect(retryRes.statusCode).toBe(200);

    const refunds = await prisma.paymentRefund.findMany({ where: { paymentId: PAYMENT_ID } });
    expect(refunds.length).toBeGreaterThanOrEqual(2);

    const log = await prisma.auditLog.findFirst({
      where: { entityId: PAYMENT_ID, action: 'ADMIN_PAYMENT_REFUNDED' },
    });
    expect(log).toBeTruthy();
  });

  it('5. Payout approve/reject/mark-paid/retry: FINANCE & ADMIN succeed, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { status: 'PROCESSING' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { status: 'PROCESSING' },
    });
    expect(opsRes.statusCode).toBe(403);

    // Approve (PROCESSING)
    const procRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { status: 'PROCESSING', reason: 'Approved batch' },
    });
    expect(procRes.statusCode).toBe(200);

    // Reject (FAILED)
    const failRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { status: 'FAILED', reason: 'Bank IFSC mismatch' },
    });
    expect(failRes.statusCode).toBe(200);

    // A failed payout stays failed; the retry is a new request
    const revived = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PROCESSING', reason: 'Retry payout' },
    });
    expect(revived.statusCode).toBe(409);
    await prisma.workerPayout.update({ where: { id: PAYOUT_ID }, data: { status: 'REQUESTED' } });
    const retryRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PROCESSING', reason: 'Retry payout' },
    });
    expect(retryRes.statusCode).toBe(200);

    const paidRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PAID', reason: 'UTR settled', utrNumber: 'UTR-ITEM1-1' },
    });
    expect(paidRes.statusCode).toBe(200);

    const payout = await prisma.workerPayout.findUnique({ where: { id: PAYOUT_ID } });
    expect(payout?.status).toBe('PAID');

    const logs = await prisma.auditLog.findMany({
      where: { entityId: PAYOUT_ID, action: { in: ['ADMIN_PAYOUT_PROCESSING', 'ADMIN_PAYOUT_FAILED', 'ADMIN_PAYOUT_PAID'] } },
    });
    expect(logs.length).toBeGreaterThanOrEqual(4);
  });

  it('6. Coupon create/toggle: ADMIN & FINANCE succeed, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/coupons',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { code: TEST_COUPON_CODE, title: 'Smoke', type: 'FLAT_PAISE', valuePaise: 5000, reason: 'test' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/coupons',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { code: TEST_COUPON_CODE, title: 'Smoke', type: 'FLAT_PAISE', valuePaise: 5000, reason: 'test' },
    });
    expect(opsRes.statusCode).toBe(403);

    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/coupons',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: {
        code: TEST_COUPON_CODE,
        title: 'Item1 Smoke Coupon',
        description: 'Smoke test discount',
        type: 'FLAT',
        valuePaise: 5000,
        minOrderPaise: 10000,
        reason: 'Item 1 smoke test',
      },
    });
    expect(createRes.statusCode).toBe(201);
    createdCouponId = createRes.json().data.id;
    expect(createdCouponId).toBeTruthy();

    // Toggle to INACTIVE
    const toggleRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/coupons/${createdCouponId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'INACTIVE', reason: 'Toggle off in smoke test' },
    });
    expect(toggleRes.statusCode).toBe(200);

    const coupon = await prisma.coupon.findUnique({ where: { id: createdCouponId } });
    expect(coupon?.status).toBe('INACTIVE');

    const logs = await prisma.auditLog.findMany({
      where: { entityId: createdCouponId, action: { in: ['CREATE_COUPON', 'UPDATE_COUPON'] } },
    });
    expect(logs.length).toBe(2);
  });

  it('7. Service price update: ADMIN succeeds, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/services/${SVC_ID}/price`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { newPricePaise: 55000, reason: 'Price check' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/services/${SVC_ID}/price`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { newPricePaise: 55000, reason: 'Price check' },
    });
    expect(opsRes.statusCode).toBe(403);

    const adminRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/services/${SVC_ID}/price`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { newPricePaise: 55000, reason: 'Item 1 smoke price update' },
    });
    expect(adminRes.statusCode).toBe(200);

    const svc = await prisma.service.findUnique({ where: { id: SVC_ID } });
    expect(Number(svc?.basePricePaise)).toBe(55000);

    const log = await prisma.auditLog.findFirst({
      where: { entityId: SVC_ID, action: 'ADMIN_SERVICE_PRICE_UPDATED' },
    });
    expect(log).toBeTruthy();
  });

  it('8. Zone/pincode create: ADMIN & OPS succeed, STAFF/FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Smoke Zone' },
    });
    expect(custRes.statusCode).toBe(403);

    const staffRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Smoke Zone' },
    });
    expect(staffRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Smoke Zone' },
    });
    expect(finRes.statusCode).toBe(403);

    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-areas',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { pincode: TEST_PINCODE, areaName: 'Item1 Smoke Zone', isEnabled: true },
    });
    expect(createRes.statusCode).toBe(201);
    createdAreaId = createRes.json().data.id;

    const area = await prisma.serviceArea.findUnique({ where: { id: createdAreaId } });
    expect(area?.pincode).toBe(TEST_PINCODE);

    const log = await prisma.auditLog.findFirst({
      where: { entityId: createdAreaId, action: 'ADMIN_SERVICE_AREA_CREATED' },
    });
    expect(log).toBeTruthy();
  });

  it('9. Feature-flag toggle: ADMIN succeeds, CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/promotional_sections_enabled',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { enabled: false },
    });
    expect(custRes.statusCode).toBe(403);

    const toggleOff = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/promotional_sections_enabled',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { enabled: false },
    });
    expect(toggleOff.statusCode).toBe(200);

    const flag = await prisma.featureFlag.findUnique({ where: { key: 'promotional_sections_enabled' } });
    expect(flag?.enabled).toBe(false);

    // Restore to true
    const toggleOn = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/promotional_sections_enabled',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { enabled: true },
    });
    expect(toggleOn.statusCode).toBe(200);

    const log = await prisma.auditLog.findFirst({
      where: { actorId: ADMIN_ID, action: 'FEATURE_FLAG_CHANGED', entityType: 'FeatureFlag' },
    });
    expect(log).toBeTruthy();
  });

  it('10. App-config/maintenance toggle: ADMIN succeeds, STAFF/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { maintenanceMode: true },
    });
    expect(custRes.statusCode).toBe(403);

    const staffRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { maintenanceMode: true },
    });
    expect(staffRes.statusCode).toBe(403);

    const onRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { maintenanceMode: true, reason: 'Item 1 maintenance test' },
    });
    expect(onRes.statusCode).toBe(200);

    const cfgOn = await prisma.platformControlConfig.findFirst();
    expect(cfgOn?.maintenanceMode).toBe(true);

    // Restore maintenanceMode to false
    const offRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { maintenanceMode: false, reason: 'Restore after Item 1 test' },
    });
    expect(offRes.statusCode).toBe(200);

    const log = await prisma.auditLog.findFirst({
      where: { actorId: ADMIN_ID, action: 'UPDATE_PLATFORM_CONTROLS', entityType: 'PLATFORM_CONTROL' },
    });
    expect(log).toBeTruthy();
  });
});
