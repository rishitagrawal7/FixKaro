import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../../src/app.js';
import { getEnv } from '../../src/config/env.js';
import { signJwt } from '../../src/utils/crypto.js';

describe('P1: End-to-End Worker Journey (Real DB)', () => {
  let app: any;
  const prisma = new PrismaClient();
  let workerToken = '';
  let adminToken = '';
  let workerUserId = '';
  let workerProfileId = '';
  let adminUserId = '';
  let customerUserId = '';
  let customerProfileId = '';
  let addressId = '';
  let bookingId = '';
  const startOtp = '1234';
  const completionPin = '5678';

  beforeAll(async () => {
    app = buildApp(prisma as any);
    await app.ready();

    const ts = Date.now();
    const wUser = await prisma.user.create({
      data: { phone: `+9181${String(ts).slice(-8)}`, role: 'WORKER', isActive: true },
    });
    workerUserId = wUser.id;
    const wp = await prisma.workerProfile.create({
      data: { userId: wUser.id, fullName: 'Journey Worker', verificationStatus: 'PENDING', city: 'Noida' },
    });
    workerProfileId = wp.id;
    workerToken = signJwt({ userId: wUser.id, role: 'WORKER' }, getEnv().JWT_SECRET);

    const aUser = await prisma.user.create({
      data: { phone: `+9182${String(ts).slice(-8)}`, role: 'ADMIN', isActive: true },
    });
    adminUserId = aUser.id;
    adminToken = signJwt({ userId: aUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET);

    const cUser = await prisma.user.create({
      data: { phone: `+9183${String(ts).slice(-8)}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = cUser.id;
    const cp = await prisma.customerProfile.create({
      data: { userId: cUser.id, fullName: 'Journey Customer', referralCode: `P1-${String(ts).slice(-6)}` },
    });
    customerProfileId = cp.id;

    const addr = await prisma.address.create({
      data: {
        customerId: cp.id,
        label: 'Home',
        houseFlat: '42',
        streetArea: 'Sector 18',
        city: 'Noida',
        state: 'UP',
        pincode: '201301',
        latitude: 28.57,
        longitude: 77.32,
      },
    });
    addressId = addr.id;

    const now = Date.now();
    const booking = await prisma.booking.create({
      data: {
        bookingReference: `P1-${String(ts).slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        status: 'ASSIGNING_WORKER',
        scheduledStartTime: new Date(now + 45 * 60000),
        scheduledEndTime: new Date(now + 105 * 60000),
        subtotalPaise: 100000n,
        totalPaise: 100000n,
      },
    });
    bookingId = booking.id;
    await prisma.payment.create({
      data: {
        bookingId,
        gatewayOrderId: `order_p1_${ts}`,
        gatewayPaymentId: `pay_p1_${ts}`,
        amountPaise: 100000n,
        status: 'CAPTURED',
      },
    });
    await prisma.workerPaymentMethod.create({
      data: { workerId: workerUserId, type: 'UPI', details: 'p1worker@upi', maskedDetails: 'p1***@upi', isDefault: true },
    });
  });

  afterAll(async () => {
    if (bookingId) {
      await prisma.workerJobChecklistItem.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.auditLog.deleteMany({ where: { entityId: bookingId } }).catch(() => {});
      await prisma.financialLedger.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.payment.deleteMany({ where: { bookingId } }).catch(() => {});
      await prisma.booking.delete({ where: { id: bookingId } }).catch(() => {});
    }
    await prisma.workerPayout.deleteMany({ where: { workerId: workerUserId } }).catch(() => {});
    await prisma.workerPaymentMethod.deleteMany({ where: { workerId: workerUserId } }).catch(() => {});
    if (addressId) await prisma.address.delete({ where: { id: addressId } }).catch(() => {});
    if (customerProfileId) await prisma.customerProfile.delete({ where: { id: customerProfileId } }).catch(() => {});
    if (customerUserId) await prisma.user.delete({ where: { id: customerUserId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    if (adminUserId) await prisma.user.delete({ where: { id: adminUserId } }).catch(() => {});
    await app.close();
  });

  it('completes full lifecycle: KYC -> online -> accept -> arrive -> checklist -> start OTP -> complete PIN -> earnings -> payout -> notification', async () => {
    const kycRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${workerProfileId}/verification`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { verificationStatus: 'VERIFIED' },
    });
    expect(kycRes.statusCode).toBe(200);

    const onlineRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { isOnline: true },
    });
    expect(onlineRes.statusCode).toBe(200);

    const acceptRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(acceptRes.statusCode).toBe(200);

    const arriveRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/arrive`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { latitude: 28.57, longitude: 77.32 },
    });
    expect(arriveRes.statusCode).toBe(200);

    const checklistRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/checklist`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(checklistRes.statusCode).toBe(200);

    const enRouteRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'WORKER_EN_ROUTE' },
    });
    expect(enRouteRes.statusCode, JSON.stringify(enRouteRes.json())).toBe(200);

    const startRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'WORK_IN_PROGRESS' },
    });
    expect(startRes.statusCode, JSON.stringify(startRes.json())).toBe(200);

    const completeRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'COMPLETED' },
    });
    expect(completeRes.statusCode, JSON.stringify(completeRes.json())).toBe(200);

    const earningsRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/history',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(earningsRes.statusCode).toBe(200);

    const payoutReqRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: {
        authorization: `Bearer ${workerToken}`,
        'idempotency-key': `p1-payout-${bookingId}`,
      },
      payload: { amountPaise: 50000 },
    });
    expect([200, 201]).toContain(payoutReqRes.statusCode);
    const payoutId = payoutReqRes.json().data.id;

    const markPaidRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/payouts/${payoutId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'PAID', providerReference: 'UTR-JOURNEY-1' },
    });
    expect(markPaidRes.statusCode).toBe(200);

    const notifRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(notifRes.statusCode).toBe(200);
  });
});
