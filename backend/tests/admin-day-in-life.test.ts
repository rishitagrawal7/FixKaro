import { randomUUID } from 'node:crypto';
import { existsSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);
const suffix = randomUUID().replace(/-/g, '').slice(0, 10).toLowerCase();
const adminId = randomUUID();
const customerId = randomUUID();
const workerId = randomUUID();
const customerProfileId = randomUUID();
const workerProfileId = randomUUID();
const addressId = randomUUID();
const categoryId = randomUUID();
const serviceId = randomUUID();
const kycId = randomUUID();
const assignedBookingId = randomUUID();
const unassignedBookingId = randomUUID();
const paymentId = randomUUID();
const payoutId = randomUUID();
const disputeId = randomUUID();
const bookingReference = `DAY${suffix.toUpperCase()}A`;
const secondBookingReference = `DAY${suffix.toUpperCase()}B`;
const refundIdempotencyKey = `day-life-refund-${suffix}`;
const cashSettlementKey = `day-life-cash-${suffix}`;
const adminPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const customerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
const workerPhone = `+91${randomUUID().replace(/\D/g, '').slice(0, 10)}`;
let adminToken = '';
let databaseGuardPassed = false;
let exportFilePath: string | null = null;
let cashSettlementId: string | null = null;

describe('Real-DB admin day-in-the-life', () => {
  beforeAll(async () => {
    const databaseName = new URL(getEnv().DATABASE_URL).pathname.replace(/^\//, '').split('/')[0];
    if (databaseName !== 'fixkaro_test_b') {
      throw new Error(`Refusing admin day-in-the-life test against database "${databaseName}"`);
    }
    databaseGuardPassed = true;
    if (getEnv().PAYMENT_GATEWAY_PROVIDER !== 'dev') {
      throw new Error('Admin day-in-the-life test requires the mocked payment gateway');
    }

    await app.ready();
    await prisma.user.create({ data: { id: adminId, phone: adminPhone, role: 'ADMIN' } });
    await prisma.user.create({ data: { id: customerId, phone: customerPhone, role: 'CUSTOMER' } });
    await prisma.user.create({ data: { id: workerId, phone: workerPhone, role: 'WORKER' } });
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
  }, 60_000);

  afterAll(async () => {
    if (!databaseGuardPassed) {
      await app.close();
      await prisma.$disconnect();
      return;
    }
    if (exportFilePath && existsSync(exportFilePath)) unlinkSync(exportFilePath);
    await prisma.auditLog.deleteMany({ where: { actorId: adminId } });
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
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.servicePriceHistory.deleteMany({ where: { serviceId } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.serviceCategory.deleteMany({ where: { id: categoryId } });
    await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
    await prisma.workerProfile.deleteMany({ where: { id: workerProfileId } });
    await prisma.user.deleteMany({ where: { id: { in: [adminId, customerId, workerId] } } });
    await app.close();
    await prisma.$disconnect();
  });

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
      data: { bookingId: unassignedBookingId, workerId: workerProfileId, amountPaise: 8000 },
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
});
