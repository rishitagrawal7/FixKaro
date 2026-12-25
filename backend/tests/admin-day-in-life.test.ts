import { randomUUID } from 'node:crypto';
import { existsSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { evaluateCoupon, redeemCoupon, reverseCouponForBooking } from '../src/controllers/coupon.controller.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);
const suffix = randomUUID().replace(/-/g, '').slice(0, 10).toLowerCase();
const adminId = randomUUID();
const customerId = randomUUID();
const workerId = randomUUID();
const financeId = randomUUID();
const customerProfileId = randomUUID();
const workerProfileId = randomUUID();
const addressId = randomUUID();
const categoryId = randomUUID();
const serviceId = randomUUID();
const kycId = randomUUID();
const assignedBookingId = randomUUID();
const unassignedBookingId = randomUUID();
const todayUnassignedBookingId = randomUUID();
const todayLateBookingId = randomUUID();
const todayFailedPaymentId = randomUUID();
const financePaymentId = randomUUID();
const financePaymentRetryId = randomUUID();
const todayRefundId = randomUUID();
const todaySosId = randomUUID();
const cancellationConflictBookingId = randomUUID();
const cancellationConflictPaymentId = randomUUID();
const cancellationConflictRefundId = randomUUID();
const todayTicketId = `day-life-${suffix}`;
const paymentId = randomUUID();
const payoutId = randomUUID();
const disputeId = randomUUID();
const bookingReference = `DAY${suffix.toUpperCase()}A`;
const secondBookingReference = `DAY${suffix.toUpperCase()}B`;
const refundIdempotencyKey = `day-life-refund-${suffix}`;
const cashSettlementKey = `day-life-cash-${suffix}`;
const financePaymentKey = `day-life-payment-${suffix}`;
const failedPaymentKey = `day-life-payment-retry-${suffix}`;
const adminPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const customerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const workerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
let adminToken = '';
let customerToken = '';
let financeToken = '';
let databaseGuardPassed = false;
let exportFilePath: string | null = null;
let cashSettlementId: string | null = null;
let todayCouponId: string | null = null;

describe('Real-DB admin day-in-the-life', () => {
  beforeAll(async () => {
    assertAllowedTestDatabase(getEnv().DATABASE_URL);
    databaseGuardPassed = true;
    if (getEnv().PAYMENT_GATEWAY_PROVIDER !== 'dev') {
      throw new Error('Admin day-in-the-life test requires the mocked payment gateway');
    }

    await app.ready();
    await prisma.user.create({ data: { id: adminId, phone: adminPhone, role: 'ADMIN' } });
    await prisma.user.create({ data: { id: customerId, phone: customerPhone, role: 'CUSTOMER' } });
    await prisma.user.create({ data: { id: workerId, phone: workerPhone, role: 'WORKER' } });
    await prisma.user.create({
      data: { id: financeId, phone: `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`, role: 'ADMIN' },
    });
    await prisma.customerProfile.create({
      data: { id: customerProfileId, userId: customerId, fullName: `Day Customer ${suffix}`, referralCode: `D${suffix}` },
    });
    await prisma.workerProfile.create({
      data: {
        id: workerProfileId,
        userId: workerId,
        fullName: `Day Worker ${suffix}`,
        verificationStatus: 'VERIFIED',
        isOnline: true,
      },
    });
    await prisma.address.create({
      data: {
        id: addressId,
        customerId: customerProfileId,
        houseFlat: '1',
        streetArea: 'Operations Road',
        city: 'Test City',
        pincode: '000002',
      },
    });
    await prisma.serviceCategory.create({
      data: { id: categoryId, name: `Day Category ${suffix}`, slug: `day-category-${suffix}` },
    });
    await prisma.service.create({
      data: { id: serviceId, categoryId, title: `Day Service ${suffix}`, basePricePaise: 10000n },
    });
    await prisma.workerKycDocument.create({
      data: {
        id: kycId,
        workerId,
        documentType: 'AADHAAR',
        documentNumber: `DAY-${suffix}`,
        status: 'PENDING',
      },
    });
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isSuperAdmin: true }, getEnv().JWT_SECRET);
    customerToken = signJwt({ userId: customerId, role: 'CUSTOMER' }, getEnv().JWT_SECRET);
    financeToken = signJwt({ userId: financeId, role: 'FINANCE' }, getEnv().JWT_SECRET);
  }, 60_000);

  afterAll(async () => {
    if (!databaseGuardPassed) {
      await app.close();
      await prisma.$disconnect();
      return;
    }
    if (exportFilePath && existsSync(exportFilePath)) unlinkSync(exportFilePath);
    await prisma.auditLog.deleteMany({ where: { actorId: adminId } });
    await prisma.auditLog.deleteMany({ where: { actorId: financeId } });
    await prisma.auditLog.deleteMany({ where: { actorId: customerId, entityId: todayLateBookingId } });
    await prisma.customerSupportTicket.deleteMany({ where: { id: todayTicketId } });
    await prisma.customerSosIncident.deleteMany({ where: { id: todaySosId } });
    await prisma.couponRedemption.deleteMany({ where: { bookingId: todayUnassignedBookingId } });
    if (todayCouponId) await prisma.coupon.deleteMany({ where: { id: todayCouponId } });
    await prisma.customerWalletAdjustment.deleteMany({ where: { customerId: customerProfileId } });
    await prisma.workerAdjustment.deleteMany({ where: { workerId: workerProfileId } });
    await prisma.paymentRefund.deleteMany({ where: { id: todayRefundId } });
    await prisma.paymentRefund.deleteMany({ where: { id: cancellationConflictRefundId } });
    await prisma.payment.deleteMany({ where: { id: cancellationConflictPaymentId } });
    await prisma.payment.deleteMany({ where: { id: todayFailedPaymentId } });
    await prisma.financialLedgerEntry.deleteMany({
      where: { transactionGroupId: { in: [`manual_${financePaymentId}`, `manual_${financePaymentRetryId}`] } },
    });
    await prisma.moneyIdempotencyKey.deleteMany({
      where: { idempotencyKey: { in: [financePaymentKey, failedPaymentKey] } },
    });
    await prisma.payment.deleteMany({ where: { id: { in: [financePaymentId, financePaymentRetryId] } } });
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: [todayUnassignedBookingId, todayLateBookingId] } } });
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: [assignedBookingId, unassignedBookingId] } } });
    if (cashSettlementId) {
      await prisma.financialLedger.deleteMany({ where: { description: { contains: cashSettlementId } } });
    }
    await prisma.cashSettlement.deleteMany({ where: { idempotencyKey: cashSettlementKey } });
    await prisma.cashCollection.deleteMany({ where: { bookingId: { in: [assignedBookingId, unassignedBookingId] } } });
    await prisma.paymentRefund.deleteMany({ where: { paymentId } });
    await prisma.payment.deleteMany({ where: { id: paymentId } });
    await prisma.workerPayout.deleteMany({ where: { id: payoutId } });
    await prisma.supportDispute.deleteMany({ where: { id: disputeId } });
    await prisma.workerKycDocument.deleteMany({ where: { id: kycId } });
    await prisma.bookingTimeline.deleteMany({ where: { bookingId: { in: [assignedBookingId, unassignedBookingId] } } });
    await prisma.booking.deleteMany({ where: { id: { in: [assignedBookingId, unassignedBookingId] } } });
    await prisma.booking.deleteMany({ where: { id: { in: [todayUnassignedBookingId, todayLateBookingId] } } });
    await prisma.booking.deleteMany({ where: { id: cancellationConflictBookingId } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.servicePriceHistory.deleteMany({ where: { serviceId } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: [adminId, customerId, workerId, financeId] } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('returns today operational metrics from persisted booking and queue records', async () => {
    const request = () => app.inject({
      method: 'GET',
      url: '/api/v1/admin/today',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    const before = (await request()).json().data;
    const now = new Date();
    const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const futureSlot = new Date(Math.min(
      now.getTime() + 60 * 60 * 1000,
      new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1).getTime() - 1
    ));
    const lateSlot = new Date(Math.max(dayStart.getTime() + 1, now.getTime() - 60 * 60 * 1000));

    await prisma.booking.createMany({
      data: [
        {
          id: todayUnassignedBookingId,
          bookingReference: `DAY${suffix.toUpperCase()}C`,
          customerId: customerProfileId,
          addressId,
          status: 'CONFIRMED',
          scheduledStartTime: futureSlot,
          scheduledEndTime: new Date(futureSlot.getTime() + 60 * 60 * 1000),
          subtotalPaise: 10000n,
          totalPaise: 10000n,
        },
        {
          id: todayLateBookingId,
          bookingReference: `DAY${suffix.toUpperCase()}D`,
          customerId: customerProfileId,
          addressId,
          workerId: workerProfileId,
          status: 'WORKER_EN_ROUTE',
          scheduledStartTime: lateSlot,
          scheduledEndTime: new Date(lateSlot.getTime() + 30 * 60 * 1000),
          subtotalPaise: 10000n,
          totalPaise: 10000n,
        },
      ],
    });
    await prisma.payment.create({
      data: {
        id: todayFailedPaymentId,
        bookingId: todayLateBookingId,
        gateway: 'RAZORPAY',
        gatewayOrderId: `ord_day_failed_${suffix}`,
        amountPaise: 10000n,
        status: 'FAILED',
      },
    });
    await prisma.paymentRefund.create({
      data: {
        id: todayRefundId,
        paymentId: todayFailedPaymentId,
        bookingId: todayLateBookingId,
        customerId,
        amountPaise: 1000n,
        status: 'FAILED',
      },
    });
    await prisma.customerSosIncident.create({
      data: {
        id: todaySosId,
        incidentId: `SOS-DAY-${suffix}`,
        customerId,
        customerName: `Day Customer ${suffix}`,
        status: 'ACTIVE',
      },
    });
    await prisma.customerSupportTicket.create({
      data: {
        id: todayTicketId,
        customerId,
        subject: 'Today SLA test',
        description: 'Persisted ticket used by the Today dashboard integration test.',
        category: 'SERVICE',
        status: 'OPEN',
        slaDeadline: new Date(now.getTime() - 60 * 60 * 1000),
      },
    });
    await prisma.cashCollection.create({
      data: {
        bookingId: todayUnassignedBookingId,
        workerId: workerProfileId,
        amountPaise: 8000,
        status: 'CONFIRMED',
      },
    });
    const cashRequestResponse = await app.inject({
      method: 'POST',
      url: '/api/v1/cash-collections/request',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: todayLateBookingId, amountPaise: 6000 },
    });
    expect(cashRequestResponse.statusCode).toBe(200);
    const cashRequest = await prisma.cashCollection.findUnique({
      where: { bookingId: todayLateBookingId },
    });
    expect(cashRequest?.status).toBe('PENDING_CONFIRMATION');
    // The server's booking total is recorded, not the amount the client sent
    expect(cashRequest?.amountPaise).toBe(10000);
    expect(await prisma.auditLog.findFirst({
      where: {
        actorId: customerId,
        action: 'CUSTOMER_CASH_HANDOVER_REQUESTED',
        entityId: todayLateBookingId,
      },
    })).not.toBeNull();
    const couponCode = `DAY${suffix.toUpperCase()}`;
    const couponResponse = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/coupons',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        code: couponCode,
        title: `Day coupon ${suffix}`,
        description: 'Coupon persistence integration test',
        type: 'FLAT',
        valuePaise: 1000,
        minOrderPaise: 0,
        reason: 'Day-in-life coupon persistence test',
      },
    });
    expect(couponResponse.statusCode).toBe(201);
    const couponId = couponResponse.json().data.id as string;
    todayCouponId = couponId;
    expect(await prisma.auditLog.findFirst({
      where: { actorId: adminId, action: 'CREATE_COUPON', entityId: couponId },
    })).not.toBeNull();

    const evaluated = await evaluateCoupon(prisma, couponCode, {
      userId: customerId, subtotalPaise: 10000, serviceIds: [], pincode: '474001',
    });
    expect(evaluated).toMatchObject({ ok: true, couponId, discountPaise: 1000 });
    await prisma.$transaction((tx) => redeemCoupon(tx, couponCode, {
      userId: customerId, bookingId: todayUnassignedBookingId, subtotalPaise: 10000, discountPaise: 1000,
    }));
    expect(await prisma.couponRedemption.count({
      where: { bookingId: todayUnassignedBookingId, reversedAt: null },
    })).toBe(1);
    await reverseCouponForBooking(prisma, todayUnassignedBookingId);
    expect(await prisma.couponRedemption.count({
      where: { bookingId: todayUnassignedBookingId, reversedAt: null },
    })).toBe(0);
    expect((await prisma.coupon.findUnique({ where: { id: couponId } }))?.redemptionCount).toBe(0);

    const response = await request();
    expect(response.statusCode).toBe(200);
    const today = response.json().data;
    expect(today.bookingsToday).toBe(before.bookingsToday + 2);
    expect(today.unassignedBookings).toBe(before.unassignedBookings + 1);
    expect(today.lateBookings).toBe(before.lateBookings + 1);
    expect(today.onlineWorkers).toBeGreaterThanOrEqual(1);
    expect(today.openSos).toBe(before.openSos + 1);
    expect(today.failedRefunds).toBe(before.failedRefunds + 1);
    expect(today.cashDuePaise).toBe(before.cashDuePaise + 8000);
    expect(today.pendingKyc).toBeGreaterThanOrEqual(1);
    expect(today.ticketsBreachingSla).toBe(before.ticketsBreachingSla + 1);

    const moneyOverview = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/overview?range=today',
      headers: { authorization: `Bearer ${financeToken}` },
    });
    expect(moneyOverview.statusCode).toBe(200);
    expect(moneyOverview.json().data.grossBookingValuePaise).toBeGreaterThanOrEqual(20000);
    expect(moneyOverview.json().data.alerts.failedPayments).toBeGreaterThanOrEqual(1);
    expect(moneyOverview.json().data.trend[6].gtvPaise).toBeGreaterThanOrEqual(20000);
    expect(await prisma.booking.count({ where: { id: { in: [todayUnassignedBookingId, todayLateBookingId] } } })).toBe(2);
    expect(await prisma.paymentRefund.findUnique({ where: { id: todayRefundId } })).not.toBeNull();
    expect(await prisma.customerSosIncident.findUnique({ where: { id: todaySosId } })).not.toBeNull();
    expect(await prisma.customerSupportTicket.findUnique({ where: { id: todayTicketId } })).not.toBeNull();
  }, 60_000);

  it('creates bookings, dispatches and resolves operational/money workflows with persisted evidence', async () => {
    const request = async (method: 'GET' | 'POST' | 'PATCH', url: string, payload?: object) =>
      app.inject({
        method,
        url,
        headers: { authorization: `Bearer ${adminToken}` },
        ...(payload ? { payload } : {}),
      });

    const dashboardBeforeResponse = await request('GET', '/api/v1/admin/dashboard');
    expect(dashboardBeforeResponse.statusCode).toBe(200);
    const dashboardBefore = dashboardBeforeResponse.json().data;

    const scheduledStartTime = new Date(Date.now() + 24 * 60 * 60 * 1000);
    await prisma.booking.createMany({
      data: [
        {
          id: assignedBookingId,
          bookingReference,
          customerId: customerProfileId,
          addressId,
          status: 'CONFIRMED',
          scheduledStartTime,
          scheduledEndTime: new Date(scheduledStartTime.getTime() + 60 * 60 * 1000),
          subtotalPaise: 10000n,
          totalPaise: 10000n,
        },
        {
          id: unassignedBookingId,
          bookingReference: secondBookingReference,
          customerId: customerProfileId,
          addressId,
          status: 'CONFIRMED',
          scheduledStartTime,
          scheduledEndTime: new Date(scheduledStartTime.getTime() + 60 * 60 * 1000),
          subtotalPaise: 10000n,
          totalPaise: 10000n,
        },
      ],
    });
    await prisma.payment.create({
      data: {
        id: paymentId,
        bookingId: assignedBookingId,
        gateway: 'RAZORPAY',
        gatewayOrderId: `ord_day_${suffix}`,
        gatewayPaymentId: `pay_day_${suffix}`,
        amountPaise: 10000n,
        status: 'CAPTURED',
      },
    });
    await prisma.workerPayout.create({
      data: { id: payoutId, workerId, amountPaise: 5000n, status: 'REQUESTED' },
    });
    await prisma.supportDispute.create({
      data: {
        id: disputeId,
        disputeNumber: `DSP-DAY-${suffix}`,
        bookingId: assignedBookingId,
        customerId,
        workerId,
        reason: 'Customer reported incomplete work',
      },
    });
    await prisma.cashCollection.create({
      data: { bookingId: unassignedBookingId, workerId: workerProfileId, amountPaise: 8000, status: 'CONFIRMED' },
    });

    const assignResponse = await request('POST', `/api/v1/admin/bookings/${assignedBookingId}/assign`, {
      workerId: workerProfileId,
      reason: 'Morning dispatch',
    });
    expect(assignResponse.statusCode).toBe(200);
    expect((await prisma.booking.findUnique({ where: { id: assignedBookingId } }))?.workerId).toBe(workerProfileId);
    expect((await prisma.booking.findUnique({ where: { id: unassignedBookingId } }))?.workerId).toBeNull();

    const kycResponse = await request('PATCH', `/api/v1/admin/kyc/${kycId}`, {
      status: 'VERIFIED',
      reason: 'Document reviewed',
    });
    expect(kycResponse.statusCode).toBe(200);
    expect((await prisma.workerKycDocument.findUnique({ where: { id: kycId } }))?.status).toBe('APPROVED');

    const refundResponse = await request('POST', `/api/v1/admin/payments/${paymentId}/refund`, {
      amountPaise: 1000,
      reason: 'Dispute-related partial refund',
      idempotencyKey: refundIdempotencyKey,
    });
    expect(refundResponse.statusCode).toBe(200);
    expect(await prisma.paymentRefund.count({ where: { paymentId } })).toBe(1);
    const adminRefund = await prisma.paymentRefund.findFirst({ where: { paymentId } });
    expect(adminRefund?.status).toBe('PROCESSED');
    expect(adminRefund?.gatewayRefundId).toMatch(/^rfnd_dev_/);
    expect(await prisma.financialLedger.findFirst({
      where: { bookingId: assignedBookingId, description: { contains: adminRefund!.gatewayRefundId! } },
    })).not.toBeNull();
    expect(await prisma.auditLog.findFirst({
      where: { action: 'ADMIN_PAYMENT_REFUNDED', entityId: paymentId },
    })).not.toBeNull();

    const disputeResponse = await request('POST', `/api/v1/admin/support-safety/disputes/${disputeId}/resolve`, {
      resolutionNotes: 'Partial refund issued to resolve the complaint',
      compensationPaise: 1000,
      reason: 'Refund approved after review',
    });
    expect(disputeResponse.statusCode).toBe(200);
    expect((await prisma.supportDispute.findUnique({ where: { id: disputeId } }))?.status).toBe('RESOLVED_COMPENSATED');

    for (const status of ['PROCESSING', 'PAID']) {
      const payoutResponse = await request('PATCH', `/api/v1/admin/payouts/${payoutId}/status`, {
        status,
        reason: `Day-in-life ${status.toLowerCase()}`,
        utrNumber: `UTRDAY${suffix}`,
      });
      expect(payoutResponse.statusCode).toBe(200);
    }
    expect((await prisma.workerPayout.findUnique({ where: { id: payoutId } }))?.status).toBe('PAID');

    const cashResponse = await request('POST', '/api/v1/admin/cash-collection/settle', {
      workerId: workerProfileId,
      amountPaise: 4000,
      method: 'CASH_DEPOSIT',
      idempotencyKey: cashSettlementKey,
      reason: 'End-of-day cash settlement',
    });
    expect(cashResponse.statusCode).toBe(201);
    cashSettlementId = cashResponse.json().data.id;
    const cashSettlement = await prisma.cashSettlement.findUnique({ where: { id: cashSettlementId! } });
    expect(cashSettlement?.amountPaise).toBe(4000);
    expect(await prisma.financialLedger.findFirst({
      where: { description: { contains: cashSettlementId! }, amountPaise: 4000n },
    })).not.toBeNull();
    const voidCashResponse = await request('POST', `/api/v1/admin/cash-collection/settlements/${cashSettlementId}/void`, {
      reason: 'Correcting a cash-settlement entry during reconciliation',
    });
    expect(voidCashResponse.statusCode).toBe(200);
    expect((await prisma.cashSettlement.findUnique({ where: { id: cashSettlementId! } }))?.voidedAt).not.toBeNull();
    expect(await prisma.financialLedger.count({
      where: { description: { contains: cashSettlementId! }, amountPaise: 4000n },
    })).toBe(2);

    const walletBalanceBefore = (await prisma.customerProfile.findUnique({ where: { id: customerProfileId } }))!.walletBalancePaise;
    const adjustmentResponse = await request('POST', '/api/v1/admin/financial-adjustments', {
      bookingId: unassignedBookingId,
      type: 'CUSTOMER_CREDIT',
      amountPaise: 900,
      reason: 'Day-in-life customer goodwill credit',
    });
    expect(adjustmentResponse.statusCode).toBe(201);
    const walletAdjustmentId = adjustmentResponse.json().data.id as string;
    expect((await prisma.customerProfile.findUnique({ where: { id: customerProfileId } }))?.walletBalancePaise)
      .toBe(walletBalanceBefore + 900n);
    expect(await prisma.customerWalletAdjustment.findUnique({ where: { id: walletAdjustmentId } })).not.toBeNull();
    expect(await prisma.financialLedger.findFirst({
      where: { bookingId: unassignedBookingId, description: { contains: 'Day-in-life customer goodwill credit' } },
    })).not.toBeNull();
    expect(await prisma.auditLog.findFirst({
      where: { action: 'ADMIN_FINANCIAL_ADJUSTMENT', entityId: walletAdjustmentId },
    })).not.toBeNull();
    const duplicateAdjustmentResponse = await request('POST', '/api/v1/admin/financial-adjustments', {
      bookingId: unassignedBookingId,
      type: 'CUSTOMER_CREDIT',
      amountPaise: 900,
      reason: 'Duplicate day-in-life customer goodwill credit',
    });
    expect(duplicateAdjustmentResponse.statusCode).toBe(409);

    const priceResponse = await request('PATCH', `/api/v1/admin/services/${serviceId}/price`, {
      newPricePaise: 12000,
      reason: 'Day-in-life price adjustment',
    });
    expect(priceResponse.statusCode).toBe(200);
    expect((await prisma.service.findUnique({ where: { id: serviceId } }))?.basePricePaise).toBe(12000n);

    const exportResponse = await request('POST', '/api/v1/admin/reports/export', { dataset: 'BOOKINGS', format: 'CSV' });
    expect(exportResponse.statusCode).toBe(202);
    const exportJobId = exportResponse.json().data.jobId as string;
    exportFilePath = join(process.cwd(), 'exports', `export_bookings_${exportJobId}.csv`);
    let exportStatus = 'QUEUED';
    for (let attempt = 0; attempt < 40 && exportStatus !== 'COMPLETED'; attempt++) {
      await new Promise((resolve) => setTimeout(resolve, 50));
      const statusResponse = await request('GET', `/api/v1/admin/reports/export/${exportJobId}/status`);
      expect(statusResponse.statusCode).toBe(200);
      exportStatus = statusResponse.json().data.status;
    }
    expect(exportStatus).toBe('COMPLETED');
    const downloadResponse = await request('GET', `/api/v1/admin/reports/export/${exportJobId}/download`);
    expect(downloadResponse.statusCode).toBe(200);
    expect(downloadResponse.body).toContain(bookingReference);

    const dashboardAfterResponse = await request('GET', '/api/v1/admin/dashboard');
    expect(dashboardAfterResponse.statusCode).toBe(200);
    const dashboardAfter = dashboardAfterResponse.json().data;
    expect(dashboardAfter.bookings.total).toBe(dashboardBefore.bookings.total + 2);
    expect(dashboardAfter.trustAndSafety.pendingKyc).toBe(dashboardBefore.trustAndSafety.pendingKyc - 1);

    const actions = await prisma.auditLog.findMany({
      where: { actorId: adminId },
      select: { action: true, entityId: true },
    });
    const actionNames = new Set(actions.map((entry) => entry.action));
    for (const action of [
      'ADMIN_WORKER_ASSIGNED',
      'ADMIN_KYC_VERIFIED',
      'ADMIN_PAYMENT_REFUNDED',
      'DISPUTE_RESOLVED',
      'ADMIN_PAYOUT_PROCESSING',
      'ADMIN_PAYOUT_PAID',
      'SETTLE_CASH_COLLECTION',
      'VOID_CASH_SETTLEMENT',
      'ADMIN_SERVICE_PRICE_UPDATED',
    ]) {
      expect(actionNames.has(action)).toBe(true);
    }
  }, 60_000);

  it('does not cancel a paid booking while another refund is pending', async () => {
    const scheduledStartTime = new Date(Date.now() + 24 * 60 * 60 * 1000);
    await prisma.booking.create({
      data: {
        id: cancellationConflictBookingId,
        bookingReference: `DAY${suffix.toUpperCase()}E`,
        customerId: customerProfileId,
        addressId,
        status: 'CONFIRMED',
        scheduledStartTime,
        scheduledEndTime: new Date(scheduledStartTime.getTime() + 60 * 60 * 1000),
        subtotalPaise: 10000n,
        totalPaise: 10000n,
      },
    });
    await prisma.payment.create({
      data: {
        id: cancellationConflictPaymentId,
        bookingId: cancellationConflictBookingId,
        gateway: 'RAZORPAY',
        gatewayOrderId: `ord_day_conflict_${suffix}`,
        gatewayPaymentId: `pay_day_conflict_${suffix}`,
        amountPaise: 10000n,
        status: 'CAPTURED',
      },
    });
    await prisma.paymentRefund.create({
      data: {
        id: cancellationConflictRefundId,
        paymentId: cancellationConflictPaymentId,
        bookingId: cancellationConflictBookingId,
        customerId: customerProfileId,
        amountPaise: 1000n,
        status: 'PENDING',
      },
    });

    const response = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${cancellationConflictBookingId}/cancel`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { reason: 'Cancellation refund concurrency test' },
    });

    expect(response.statusCode).toBe(409);
    expect(response.json().error.code).toBe('REFUND_IN_PROGRESS');
    expect((await prisma.booking.findUnique({ where: { id: cancellationConflictBookingId } }))?.status).toBe('CONFIRMED');
    expect(await prisma.paymentRefund.count({ where: { paymentId: cancellationConflictPaymentId } })).toBe(1);
  });

  it('keeps Money Hub payment idempotency keys atomic and bound to one payment', async () => {
    await prisma.payment.createMany({
      data: [
        {
          id: financePaymentId,
          bookingId: todayUnassignedBookingId,
          gateway: 'PAY_ON_DELIVERY',
          gatewayOrderId: `ord_day_finance_${suffix}`,
          amountPaise: 10000n,
          status: 'CREATED',
        },
        {
          id: financePaymentRetryId,
          bookingId: todayUnassignedBookingId,
          gateway: 'PAY_ON_DELIVERY',
          gatewayOrderId: `ord_day_finance_retry_${suffix}`,
          amountPaise: 10000n,
          status: 'CREATED',
        },
      ],
    });

    const failedAttempt = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/money-hub/payments/${randomUUID()}/mark-paid`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { reason: 'Retry after missing payment validation', idempotencyKey: failedPaymentKey },
    });
    expect(failedAttempt.statusCode).toBe(404);
    expect(await prisma.moneyIdempotencyKey.findUnique({ where: { idempotencyKey: failedPaymentKey } })).toBeNull();

    const markPaid = (paymentId: string, idempotencyKey: string) => app.inject({
      method: 'POST',
      url: `/api/v1/admin/money-hub/payments/${paymentId}/mark-paid`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { reason: 'Direct bank credit confirmed', idempotencyKey },
    });
    const first = await markPaid(financePaymentId, financePaymentKey);
    expect(first.statusCode).toBe(200);
    expect((await prisma.payment.findUnique({ where: { id: financePaymentId } }))?.status).toBe('CAPTURED');
    expect(await prisma.financialLedgerEntry.count({
      where: { transactionGroupId: `manual_${financePaymentId}` },
    })).toBe(2);
    expect(await prisma.auditLog.findFirst({
      where: { actorId: financeId, action: 'PAYMENT_MARKED_PAID', entityId: financePaymentId },
    })).not.toBeNull();
    expect((await prisma.moneyIdempotencyKey.findUnique({
      where: { idempotencyKey: financePaymentKey },
    }))?.entityId).toBe(financePaymentId);

    const replay = await markPaid(financePaymentId, financePaymentKey);
    expect(replay.statusCode).toBe(200);
    expect(replay.json().note).toBe('Idempotent replay');
    expect(await prisma.financialLedgerEntry.count({
      where: { transactionGroupId: `manual_${financePaymentId}` },
    })).toBe(2);

    const conflictingReplay = await markPaid(financePaymentRetryId, financePaymentKey);
    expect(conflictingReplay.statusCode).toBe(409);
    expect((await prisma.payment.findUnique({ where: { id: financePaymentRetryId } }))?.status).toBe('CREATED');
    expect(await prisma.financialLedgerEntry.count({
      where: { transactionGroupId: `manual_${financePaymentRetryId}` },
    })).toBe(0);

    // The key the refused attempt used is still free
    const retryAfterFailure = await markPaid(financePaymentRetryId, failedPaymentKey);
    expect(retryAfterFailure.statusCode).toBe(200);
    expect((await prisma.moneyIdempotencyKey.findUnique({
      where: { idempotencyKey: failedPaymentKey },
    }))?.entityId).toBe(financePaymentRetryId);
  });
});
