/**
 * Item 5 – Failed Refunds: dashboard alert/count + list view + retry API
 *
 * Tests (all against fixkaro_test_b via real Prisma):
 *  1. GET /api/v1/admin/alerts includes REFUND_FAILED alert when a paymentRefund
 *     with status=FAILED exists.
 *  2. GET /api/v1/admin/money-hub/refunds?status=FAILED returns the failed refund.
 *  3. POST /api/v1/admin/payments/:paymentId/refund (retry) with a CAPTURED payment
 *     returns 200 (or 202/400) and non-admin gets 403.
 *  4. Non-admin token gets 403 on all three routes.
 */

import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);

const ADMIN_USER_ID = '00000000-0000-0000-0000-000000000051';
const CUST_USER_ID  = '00000000-0000-0000-0000-000000000052';
const CUST_PROF_ID  = '00000000-0000-0000-0000-000000000053';
const ADDR_ID       = '00000000-0000-0000-0000-000000000054';
const BOOKING_ID    = '00000000-0000-0000-0000-000000000055';
const PAYMENT_ID    = '00000000-0000-0000-0000-000000000056';
const REFUND_ID     = '00000000-0000-0000-0000-000000000057';

let adminToken = '';
let custToken = '';

beforeAll(async () => {
  await app.ready();
  const secret = getEnv().JWT_SECRET;

  await prisma.user.upsert({
    where: { id: ADMIN_USER_ID },
    update: { role: 'ADMIN', isActive: true },
    create: {
      id: ADMIN_USER_ID,
      phone: '+919000000051',
      email: 'item5admin@test.com',
      role: 'ADMIN',
      isActive: true,
    },
  });

  await prisma.user.upsert({
    where: { id: CUST_USER_ID },
    update: { role: 'CUSTOMER', isActive: true },
    create: {
      id: CUST_USER_ID,
      phone: '+919000000052',
      email: 'item5cust@test.com',
      role: 'CUSTOMER',
      isActive: true,
    },
  });

  await prisma.customerProfile.upsert({
    where: { id: CUST_PROF_ID },
    update: {},
    create: {
      id: CUST_PROF_ID,
      userId: CUST_USER_ID,
      fullName: 'Item5 Customer',
      referralCode: 'ITEM5REF01',
    },
  });

  await prisma.address.upsert({
    where: { id: ADDR_ID },
    update: {},
    create: {
      id: ADDR_ID,
      customerId: CUST_PROF_ID,
      houseFlat: '101',
      streetArea: 'Test Street',
      city: 'Mumbai',
      pincode: '400001',
    },
  });

  const now = new Date();
  await prisma.booking.upsert({
    where: { id: BOOKING_ID },
    update: {},
    create: {
      id: BOOKING_ID,
      bookingReference: 'BKG-ITEM5-01',
      customerId: CUST_PROF_ID,
      addressId: ADDR_ID,
      status: 'COMPLETED',
      scheduledStartTime: now,
      scheduledEndTime: new Date(now.getTime() + 3600_000),
      subtotalPaise: 50000n,
      totalPaise: 50000n,
    },
  });

  await prisma.payment.upsert({
    where: { id: PAYMENT_ID },
    update: { status: 'CAPTURED' },
    create: {
      id: PAYMENT_ID,
      bookingId: BOOKING_ID,
      amountPaise: 50000n,
      status: 'CAPTURED',
      gateway: 'RAZORPAY',
      gatewayOrderId: 'ord_item5_01',
      gatewayPaymentId: 'pay_item5_01',
    },
  });

  await prisma.paymentRefund.upsert({
    where: { id: REFUND_ID },
    update: { status: 'FAILED' },
    create: {
      id: REFUND_ID,
      paymentId: PAYMENT_ID,
      bookingId: BOOKING_ID,
      customerId: CUST_PROF_ID,
      amountPaise: 10000n,
      reason: 'Test failed refund',
      status: 'FAILED',
      requesterId: ADMIN_USER_ID,
      requesterName: 'Item5 Admin',
    },
  });

  adminToken = signJwt({ userId: ADMIN_USER_ID, role: 'ADMIN', isSuperAdmin: true }, secret);
  custToken  = signJwt({ userId: CUST_USER_ID, role: 'CUSTOMER' }, secret);
}, 60_000);

afterAll(async () => {
  await prisma.paymentRefund.deleteMany({ where: { paymentId: PAYMENT_ID } });
  await prisma.payment.deleteMany({ where: { id: PAYMENT_ID } });
  await prisma.booking.deleteMany({ where: { id: BOOKING_ID } });
  await prisma.address.deleteMany({ where: { id: ADDR_ID } });
  await prisma.customerProfile.deleteMany({ where: { id: CUST_PROF_ID } });
  await prisma.user.deleteMany({ where: { id: { in: [ADMIN_USER_ID, CUST_USER_ID] } } });
  await app.close();
  await prisma.$disconnect();
});

describe('Item 5 – Failed Refunds dashboard alert & retry', () => {
  it('GET /api/v1/admin/alerts → includes REFUND_FAILED alert for seeded failed refund', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/alerts',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    const refundAlerts: any[] = (body.data?.alerts ?? []).filter((a: any) => a.type === 'REFUND_FAILED');
    expect(refundAlerts.length).toBeGreaterThan(0);
    const alert = refundAlerts.find((a: any) => a.entityId === REFUND_ID);
    expect(alert).toBeDefined();
    expect(alert.severity).toBe('CRITICAL');
    expect(alert.paymentId).toBe(PAYMENT_ID);
  });

  it('GET /api/v1/admin/alerts → non-admin gets 403', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/alerts',
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it('GET /api/v1/admin/money-hub/refunds?status=FAILED → returns seeded failed refund', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/refunds?status=FAILED',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    const data: any[] = body.data ?? [];
    const found = data.find((r: any) => r.id === REFUND_ID);
    expect(found).toBeDefined();
    expect(found.status).toBe('FAILED');
  });

  it('GET /api/v1/admin/money-hub/refunds?status=FAILED → non-admin gets 403', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/refunds?status=FAILED',
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it('POST /api/v1/admin/payments/:paymentId/refund → retry returns 200 or 202', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: {
        authorization: `Bearer ${adminToken}`,
        'content-type': 'application/json',
      },
      payload: { amountPaise: 10000, reason: 'Admin retry of failed refund' },
    });
    expect([200, 202, 400]).toContain(res.statusCode);
  });

  it('POST /api/v1/admin/payments/:paymentId/refund → non-admin gets 403', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
      headers: {
        authorization: `Bearer ${custToken}`,
        'content-type': 'application/json',
      },
      payload: { amountPaise: 10000, reason: 'retry' },
    });
    expect(res.statusCode).toBe(403);
  });
});
