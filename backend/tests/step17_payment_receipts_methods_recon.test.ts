import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, PaymentStatus, BookingStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

let app: FastifyInstance;
let custToken: string;
let otherUserToken: string;
let adminToken: string;

const suffix = Date.now().toString().slice(-6);
let ownerUserId: string;
let otherUserId: string;
let adminUserId: string;
let ownerProfileId: string;
let capturedPaymentId: string;
let bookingId1: string;
let bookingId2: string;
let savedMethodId: string;

beforeAll(async () => {
  const env = getEnv();
  app = buildApp(prisma);
  await app.ready();

  const ownerUser = await prisma.user.create({
    data: { phone: `+91980${suffix}1`, role: UserRole.CUSTOMER, isActive: true },
  });
  ownerUserId = ownerUser.id;

  const ownerProfile = await prisma.customerProfile.create({
    data: { userId: ownerUserId, fullName: 'Test Owner', referralCode: `OWN${suffix}` },
  });
  ownerProfileId = ownerProfile.id;

  const otherUser = await prisma.user.create({
    data: { phone: `+91980${suffix}2`, role: UserRole.CUSTOMER, isActive: true },
  });
  otherUserId = otherUser.id;
  await prisma.customerProfile.create({
    data: { userId: otherUserId, fullName: 'Other User', referralCode: `OTH${suffix}` },
  });

  const adminUser = await prisma.user.create({
    data: { phone: `+91980${suffix}3`, role: UserRole.ADMIN, isActive: true },
  });
  adminUserId = adminUser.id;

  const address = await prisma.address.create({
    data: {
      customerId: ownerProfileId,
      houseFlat: '1A', streetArea: 'Park St', city: 'Kolkata', state: 'West Bengal',
      pincode: '700001', label: 'HOME', isDefault: true,
    },
  });

  const booking1 = await prisma.booking.create({
    data: {
      bookingReference: `FXK-BK-S17A-${suffix}`,
      customerId: ownerProfileId,
      addressId: address.id,
      status: BookingStatus.COMPLETED,
      totalPaise: 50000n,
      subtotalPaise: 50000n,
      discountPaise: 0n,
      taxPaise: 0n,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
    },
  });
  bookingId1 = booking1.id;

  const booking2 = await prisma.booking.create({
    data: {
      bookingReference: `FXK-BK-S17B-${suffix}`,
      customerId: ownerProfileId,
      addressId: address.id,
      status: BookingStatus.COMPLETED,
      totalPaise: 30000n,
      subtotalPaise: 30000n,
      discountPaise: 0n,
      taxPaise: 0n,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
    },
  });
  bookingId2 = booking2.id;

  // Captured payment owned by ownerUserId
  const capturedPay = await prisma.payment.create({
    data: {
      bookingId: bookingId1,
      amountPaise: 50000n,
      status: PaymentStatus.CAPTURED,
      gatewayOrderId: `order_rzp_s17_${suffix}`,
      gatewayPaymentId: `pay_rzp_s17_${suffix}`,
      gateway: 'RAZORPAY',
    },
  });
  capturedPaymentId = capturedPay.id;

  // Failed payment
  await prisma.payment.create({
    data: {
      bookingId: bookingId2,
      amountPaise: 30000n,
      status: PaymentStatus.FAILED,
      gatewayOrderId: `order_rzp_s17_fail_${suffix}`,
      gateway: 'RAZORPAY',
    },
  });

  custToken = signJwt({ userId: ownerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  otherUserToken = signJwt({ userId: otherUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  adminToken = signJwt({ userId: adminUserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  try {
    await prisma.paymentReceipt.deleteMany({ where: { paymentId: capturedPaymentId } }).catch(() => {});
    await prisma.paymentReconciliation.deleteMany({ where: { paymentId: capturedPaymentId } }).catch(() => {});
    await prisma.customerPaymentMethod.deleteMany({ where: { customerId: ownerProfileId } }).catch(() => {});
    await prisma.payment.deleteMany({ where: { bookingId: { in: [bookingId1, bookingId2] } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: [bookingId1, bookingId2] } } });
    await prisma.booking.deleteMany({ where: { id: { in: [bookingId1, bookingId2] } } });
    await prisma.address.deleteMany({ where: { customerId: ownerProfileId } });
    await prisma.customerProfile.deleteMany({ where: { id: ownerProfileId } });
    await prisma.customerProfile.deleteMany({ where: { referralCode: `OTH${suffix}` } });
    await prisma.user.deleteMany({ where: { id: { in: [ownerUserId, otherUserId, adminUserId] } } });
  } catch (_) {}
  await prisma.$disconnect();
  await app.close();
});

describe('Phase 6 — Payment Receipts, Saved Methods & Reconciliation', () => {
  // -- RECEIPTS -------------------------------------------------------------
  it('generates receipt for captured payment', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(201);
    const data = res.json().data;
    expect(data.receiptNumber).toMatch(/^INV-FXK-/);
    expect(Number(data.amountPaise)).toBe(50000);

    const receipts = await prisma.paymentReceipt.count({ where: { paymentId: capturedPaymentId } });
    expect(receipts).toBe(1);
  });

  it('returns existing receipt on duplicate request — idempotent', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);

    const receipts = await prisma.paymentReceipt.count({ where: { paymentId: capturedPaymentId } });
    expect(receipts).toBe(1); // no duplicate
  });

  it('rejects receipt generation for failed payment', async () => {
    const failedPay = await prisma.payment.findFirst({
      where: { bookingId: bookingId2, status: PaymentStatus.FAILED },
    });
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/payments/${failedPay!.id}/receipt`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('UNPAID_PAYMENT');
  });

  it('rejects receipt from a different customer (ownership enforcement)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${otherUserToken}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it('returns 404 for unknown payment', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/payments/00000000-0000-4000-8000-000000000999/receipt',
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(404);
  });

  // -- SAVED PAYMENT METHODS ------------------------------------------------
  it('returns empty saved methods list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/payments/saved-methods',
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toEqual([]);
  });

  it('adds a saved payment method with masked details', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/saved-methods',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { methodType: 'card', maskedDetails: 'Visa ending 4242', isDefault: true },
    });
    expect(res.statusCode).toBe(201);
    savedMethodId = res.json().data.id;

    const methods = await prisma.customerPaymentMethod.findMany({ where: { customerId: ownerProfileId } });
    expect(methods.length).toBe(1);
    expect(methods[0].isDefault).toBe(true);
  });

  it('rejects adding raw card number (security gate)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/saved-methods',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { methodType: 'card', maskedDetails: '4111111111111111' },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('SECURITY_VIOLATION');
  });

  it('sets a method as default', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/payments/saved-methods/${savedMethodId}/default`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
  });

  it('removes a saved payment method', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: `/api/v1/payments/saved-methods/${savedMethodId}`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);

    const methods = await prisma.customerPaymentMethod.findMany({ where: { customerId: ownerProfileId } });
    expect(methods.length).toBe(0);
  });

  // -- RECONCILIATION -------------------------------------------------------
  it('rejects payment reconciliation when requested by customer (requires ADMIN/STAFF role)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/reconcile',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe('FORBIDDEN');
  });

  it('reconciles a matched captured payment (ADMIN)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/reconcile',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.status).toBe('MATCHED');

    const recons = await prisma.paymentReconciliation.count({ where: { paymentId: capturedPaymentId } });
    expect(recons).toBe(1);
  });

  it('reconciliation is idempotent - no duplicate record on second call', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/reconcile',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(200);

    const recons = await prisma.paymentReconciliation.count({ where: { paymentId: capturedPaymentId } });
    expect(recons).toBe(1);
  });

  it('returns 404 reconciling unknown payment (ADMIN)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/reconcile',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: '00000000-0000-4000-8000-000000000999' },
    });
    expect(res.statusCode).toBe(404);
  });
});
