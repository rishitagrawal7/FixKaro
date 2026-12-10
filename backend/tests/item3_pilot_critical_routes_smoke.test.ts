import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);

const ADMIN_USER_ID = '00000000-0000-0000-0000-000000000031';
const CUSTOMER_USER_ID = '00000000-0000-0000-0000-000000000032';

const PILOT_CRITICAL_GET_ROUTES = [
  '/api/v1/admin/dashboard',
  '/api/v1/admin/bookings',
  '/api/v1/admin/dispatch/board',
  '/api/v1/admin/tasks',
  '/api/v1/admin/disputes/queue',
  '/api/v1/admin/workers',
  '/api/v1/admin/kyc/review-queue',
  '/api/v1/admin/customers',
  '/api/v1/admin/payments',
  '/api/v1/admin/money-hub/refunds',
  '/api/v1/admin/payouts',
  '/api/v1/admin/cash-collection/summary',
  '/api/v1/admin/coupons',
  '/api/v1/admin/services',
  '/api/v1/admin/categories',
  '/api/v1/admin/service-areas',
  '/api/v1/admin/support/tickets',
  '/api/v1/admin/reviews/moderation-queue',
  '/api/v1/admin/notifications/reliability-metrics',
  '/api/v1/admin/announcements',
  '/api/v1/admin/controls',
  '/api/v1/admin/business-config',
  '/api/v1/admin/feature-flags',
  '/api/v1/admin/staff',
  '/api/v1/admin/permissions',
  '/api/v1/admin/audit-logs',
  '/api/v1/admin/app-control/flags',
];

describe('Item 3: Real-DB smoke test for all pilot-critical admin routes', () => {
  let adminToken = '';
  let customerToken = '';

  beforeAll(async () => {
    await app.ready();
    const secret = getEnv().JWT_SECRET;

    await prisma.user.upsert({
      where: { id: ADMIN_USER_ID },
      update: { role: 'ADMIN', isActive: true },
      create: {
        id: ADMIN_USER_ID,
        phone: '+919999000031',
        role: 'ADMIN',
        isActive: true,
      },
    });
    await prisma.user.upsert({
      where: { id: CUSTOMER_USER_ID },
      update: { role: 'CUSTOMER', isActive: true },
      create: {
        id: CUSTOMER_USER_ID,
        phone: '+919999000032',
        role: 'CUSTOMER',
        isActive: true,
      },
    });

    adminToken = signJwt({ userId: ADMIN_USER_ID, role: 'ADMIN', isSuperAdmin: true }, secret);
    customerToken = signJwt({ userId: CUSTOMER_USER_ID, role: 'CUSTOMER' }, secret);
  });

  afterAll(async () => {
    await app.close();
    await prisma.$disconnect();
  });

  it.each(PILOT_CRITICAL_GET_ROUTES)(
    '%s returns 200 for valid ADMIN and 403 for non-admin CUSTOMER',
    async (route) => {
      const adminRes = await app.inject({
        method: 'GET',
        url: route,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(
        adminRes.statusCode,
        `Expected 200 for ADMIN on ${route}, got ${adminRes.statusCode}: ${adminRes.body}`
      ).toBe(200);

      const custRes = await app.inject({
        method: 'GET',
        url: route,
        headers: { authorization: `Bearer ${customerToken}` },
      });
      expect(
        custRes.statusCode,
        `Expected 403 for CUSTOMER on ${route}, got ${custRes.statusCode}: ${custRes.body}`
      ).toBe(403);
    }
  );
});
