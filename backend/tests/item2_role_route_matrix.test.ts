/**
 * Item 2 – Role x Route Matrix (Real DB)
 *
 * Tests every pilot-critical admin route (read & mutation) against all 9 identities:
 *   ADMIN, SUPER_ADMIN, OPS, FINANCE, STAFF, DEACTIVATED_STAFF, CUSTOMER, WORKER, NO_TOKEN
 * and asserts expected HTTP status from a single permissions table.
 */

import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

const prisma = new PrismaClient();
const app = buildApp(prisma);

type RoleKey =
  | 'SUPER_ADMIN'
  | 'ADMIN'
  | 'OPS'
  | 'FINANCE'
  | 'STAFF'
  | 'DEACTIVATED_STAFF'
  | 'CUSTOMER'
  | 'WORKER'
  | 'NO_TOKEN';

// IDs (dedicated range 00000000-0000-0000-0000-0000000003xx)
const SUPER_ADMIN_ID = '00000000-0000-0000-0000-000000000301';
const ADMIN_ID       = '00000000-0000-0000-0000-000000000302';
const OPS_ID         = '00000000-0000-0000-0000-000000000303';
const FINANCE_ID     = '00000000-0000-0000-0000-000000000304';
const STAFF_ID       = '00000000-0000-0000-0000-000000000305';
const DEACT_STAFF_ID = '00000000-0000-0000-0000-000000000306';
const CUST_ID        = '00000000-0000-0000-0000-000000000307';
const WRK_ID         = '00000000-0000-0000-0000-000000000308';

const WRK_PRF_ID     = '00000000-0000-0000-0000-000000000311';
const KYC_DOC_ID     = '00000000-0000-0000-0000-000000000312';
const CUST_PRF_ID    = '00000000-0000-0000-0000-000000000313';
const ADDR_ID        = '00000000-0000-0000-0000-000000000314';
const CAT_ID         = '00000000-0000-0000-0000-000000000315';
const SRV_ID         = '00000000-0000-0000-0000-000000000316';
const BOOKING_ID     = '00000000-0000-0000-0000-000000000317';
const PAYMENT_ID     = '00000000-0000-0000-0000-000000000318';
const PAYOUT_ID      = '00000000-0000-0000-0000-000000000319';
const DISPUTE_ID     = '00000000-0000-0000-0000-000000000320';
const REVIEW_MOD_ID  = '00000000-0000-0000-0000-000000000321';
const CASH_COL_ID    = '00000000-0000-0000-0000-000000000322';

interface RouteMatrixEntry {
  name: string;
  method: 'GET' | 'POST' | 'PATCH' | 'PUT';
  url: string;
  body?: (role: RoleKey, seq: number) => Record<string, any>;
  // Allowed roles among the 5 admin/staff roles. Others in admin/staff get 403.
  // DEACTIVATED_STAFF & NO_TOKEN always expect 401; CUSTOMER & WORKER always expect 403.
  allowed: Array<'SUPER_ADMIN' | 'ADMIN' | 'OPS' | 'FINANCE' | 'STAFF'>;
  successStatus?: number;
}

const ROUTE_MATRIX: RouteMatrixEntry[] = [
  // ─── READS (27 pilot-critical GET routes) ───────────────────────────────
  { name: 'GET dashboard',           method: 'GET', url: '/api/v1/admin/dashboard',                         allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'STAFF'] },
  { name: 'GET global-search',       method: 'GET', url: '/api/v1/admin/global-search?q=matrix-search',      allowed: ['SUPER_ADMIN', 'ADMIN', 'STAFF'] },
  { name: 'GET bookings',            method: 'GET', url: '/api/v1/admin/bookings',                          allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET dispatch/board',      method: 'GET', url: '/api/v1/admin/dispatch/board',                    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'] },
  { name: 'GET tasks',               method: 'GET', url: '/api/v1/admin/tasks',                             allowed: ['SUPER_ADMIN', 'ADMIN'] },
  { name: 'GET disputes/queue',      method: 'GET', url: '/api/v1/admin/disputes/queue',                    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET workers',             method: 'GET', url: '/api/v1/admin/workers',                           allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET kyc/review-queue',    method: 'GET', url: '/api/v1/admin/kyc/review-queue',                  allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'] },
  { name: 'GET customers',           method: 'GET', url: '/api/v1/admin/customers',                         allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET payments',            method: 'GET', url: '/api/v1/admin/payments',                          allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET money-hub/refunds',   method: 'GET', url: '/api/v1/admin/money-hub/refunds',                 allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET payouts',             method: 'GET', url: '/api/v1/admin/payouts',                           allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET cash-collection/sum', method: 'GET', url: '/api/v1/admin/cash-collection/summary',           allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET coupons',             method: 'GET', url: '/api/v1/admin/coupons',                           allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET services',            method: 'GET', url: '/api/v1/admin/services',                          allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET categories',          method: 'GET', url: '/api/v1/admin/categories',                        allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET service-areas',       method: 'GET', url: '/api/v1/admin/service-areas',                     allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'] },
  { name: 'GET support/tickets',     method: 'GET', url: '/api/v1/admin/support/tickets',                   allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET reviews/mod-queue',   method: 'GET', url: '/api/v1/admin/reviews/moderation-queue',          allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET notif/metrics',       method: 'GET', url: '/api/v1/admin/notifications/reliability-metrics', allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'] },
  { name: 'GET announcements',       method: 'GET', url: '/api/v1/admin/announcements',                     allowed: ['SUPER_ADMIN', 'ADMIN', 'STAFF'] },
  { name: 'GET controls',            method: 'GET', url: '/api/v1/admin/controls',                          allowed: ['SUPER_ADMIN'] },
  { name: 'GET business-config',     method: 'GET', url: '/api/v1/admin/business-config',                   allowed: ['SUPER_ADMIN', 'ADMIN'] },
  { name: 'GET feature-flags',       method: 'GET', url: '/api/v1/admin/feature-flags',                     allowed: ['SUPER_ADMIN'] },
  { name: 'GET staff',               method: 'GET', url: '/api/v1/admin/staff',                             allowed: ['SUPER_ADMIN', 'ADMIN'] },
  { name: 'GET permissions',         method: 'GET', url: '/api/v1/admin/permissions',                       allowed: ['SUPER_ADMIN', 'ADMIN'] },
  { name: 'GET audit-logs',          method: 'GET', url: '/api/v1/admin/audit-logs',                        allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'] },
  { name: 'GET app-control/flags',   method: 'GET', url: '/api/v1/admin/app-control/flags',                 allowed: ['SUPER_ADMIN', 'ADMIN'] },

  // ─── MUTATIONS (pilot-critical POST/PATCH/PUT) ──────────────────────────
  {
    name: 'PATCH kyc/:id',
    method: 'PATCH',
    url: `/api/v1/admin/kyc/${KYC_DOC_ID}`,
    body: () => ({ status: 'VERIFIED', reason: 'Matrix test' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'],
  },
  {
    name: 'PATCH workers/:id/account-status',
    method: 'PATCH',
    url: `/api/v1/admin/workers/${WRK_PRF_ID}/account-status`,
    body: () => ({ action: 'REACTIVATE', reason: 'Matrix test' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'],
  },
  {
    name: 'POST bookings/:id/assign',
    method: 'POST',
    url: `/api/v1/admin/bookings/${BOOKING_ID}/assign`,
    body: () => ({ workerId: WRK_PRF_ID, reason: 'Matrix assign' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'],
  },
  {
    name: 'POST payments/:id/refund',
    method: 'POST',
    url: `/api/v1/admin/payments/${PAYMENT_ID}/refund`,
    body: () => ({ amountPaise: 1000, reason: 'Matrix refund' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'],
  },
  {
    name: 'PATCH payouts/:id/status',
    method: 'PATCH',
    url: `/api/v1/admin/payouts/${PAYOUT_ID}/status`,
    body: () => ({ status: 'PROCESSING', reason: 'Matrix payout' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'],
  },
  {
    name: 'POST coupons',
    method: 'POST',
    url: '/api/v1/admin/coupons',
    body: (role, seq) => ({
      code: `MTX${role.slice(0, 3)}${Date.now().toString(36).slice(-4)}${seq}`,
      title: `Matrix Coupon ${seq}`,
      description: `Matrix coupon for role ${role}`,
      type: 'FLAT',
      valuePaise: 5000,
      minOrderPaise: 0,
      reason: 'Matrix coupon test',
    }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'],
    successStatus: 201,
  },
  {
    name: 'PATCH services/:id/price',
    method: 'PATCH',
    url: `/api/v1/admin/services/${SRV_ID}/price`,
    body: () => ({ basePricePaise: 59900, reason: 'Matrix price' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'],
  },
  {
    name: 'POST service-areas',
    method: 'POST',
    url: '/api/v1/admin/service-areas',
    body: (role, seq) => ({
      pincode: String(500000 + ((Date.now() + seq * 131 + role.charCodeAt(0) * 17) % 400000)),
      city: 'Indore',
      areaName: `Matrix Zone ${role} ${seq}`,
      isActive: true,
    }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'],
    successStatus: 201,
  },
  {
    name: 'PATCH feature-flags/:key',
    method: 'PATCH',
    url: '/api/v1/admin/feature-flags/new_bookings_enabled',
    body: () => ({ enabled: true }),
    allowed: ['SUPER_ADMIN'],
  },
  {
    name: 'PATCH disputes/:id/status',
    method: 'PATCH',
    url: `/api/v1/admin/disputes/${DISPUTE_ID}/status`,
    body: () => ({ status: 'IN_PROGRESS', resolutionNotes: 'Matrix dispute' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'],
  },
  {
    name: 'POST announcements',
    method: 'POST',
    url: '/api/v1/admin/announcements',
    body: (role, seq) => ({ title: `Matrix Ann ${role} ${seq}`, body: 'Matrix test body' }),
    allowed: ['SUPER_ADMIN', 'ADMIN'],
    successStatus: 201,
  },
  {
    name: 'POST communications/campaigns',
    method: 'POST',
    url: '/api/v1/admin/communications/campaigns',
    body: (role, seq) => ({
      name: `Matrix Camp ${role} ${seq}`,
      targetAudience: 'CUSTOMERS',
      channels: ['PUSH'],
      title: 'Matrix Offer',
      messageBody: 'Matrix campaign message body',
      reason: 'Matrix test',
    }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'STAFF'],
    successStatus: 201,
  },
  {
    name: 'PATCH customers/:id/status',
    method: 'PATCH',
    url: `/api/v1/admin/customers/${CUST_PRF_ID}/status`,
    body: () => ({ status: 'ACTIVE', reason: 'Matrix customer' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS'],
  },
  {
    name: 'POST cash-collection/settle',
    method: 'POST',
    url: '/api/v1/admin/cash-collection/settle',
    body: (role, seq) => ({
      workerId: WRK_PRF_ID,
      amountPaise: 1000,
      method: 'UPI',
      idempotencyKey: `mtx_settle_${role}_${seq}_${Date.now()}`,
      reason: 'Matrix settle',
    }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'FINANCE'],
  },
  {
    name: 'POST support-safety/reviews/:id/moderate',
    method: 'POST',
    url: `/api/v1/admin/support-safety/reviews/${REVIEW_MOD_ID}/moderate`,
    body: () => ({ moderationStatus: 'APPROVED', adminNotes: 'Matrix mod', reason: 'Matrix test' }),
    allowed: ['SUPER_ADMIN', 'ADMIN', 'OPS', 'STAFF'],
  },
  {
    name: 'POST services',
    method: 'POST',
    url: '/api/v1/admin/services',
    body: (role, seq) => ({
      categoryId: CAT_ID,
      title: `Matrix Service ${role} ${seq}`,
      basePricePaise: 49900,
      durationMinutes: 45,
    }),
    allowed: ['SUPER_ADMIN', 'ADMIN'],
    successStatus: 201,
  },
];

describe('Item 2: Role x Route Matrix (Real DB)', () => {
  const tokens: Record<RoleKey, string> = {
    SUPER_ADMIN: '',
    ADMIN: '',
    OPS: '',
    FINANCE: '',
    STAFF: '',
    DEACTIVATED_STAFF: '',
    CUSTOMER: '',
    WORKER: '',
    NO_TOKEN: '',
  };

  beforeAll(async () => {
    await app.ready();
    const secret = getEnv().JWT_SECRET;

    const upsertUser = (id: string, phone: string, role: any, isActive = true) =>
      prisma.user.upsert({
        where: { id },
        update: { role, isActive },
        create: { id, phone, role, isActive },
      });

    await upsertUser(SUPER_ADMIN_ID, '+919999000301', 'ADMIN', true);
    await upsertUser(ADMIN_ID,       '+919999000302', 'ADMIN', true);
    await upsertUser(OPS_ID,         '+919999000303', 'STAFF', true);
    await upsertUser(FINANCE_ID,     '+919999000304', 'STAFF', true);
    await upsertUser(STAFF_ID,       '+919999000305', 'STAFF', true);
    await upsertUser(DEACT_STAFF_ID, '+919999000306', 'STAFF', false);
    await upsertUser(CUST_ID,        '+919999000307', 'CUSTOMER', true);
    await upsertUser(WRK_ID,         '+919999000308', 'WORKER', true);

    const ensureRole = async (name: string) =>
      prisma.role.upsert({
        where: { name },
        update: {},
        create: { name, description: `${name} role` },
      });

    const roleSuper   = await ensureRole('SUPER_ADMIN');
    const roleAdmin   = await ensureRole('ADMIN');
    const roleOps     = await ensureRole('OPS');
    const roleFinance = await ensureRole('FINANCE');

    const ensureAdminUser = async (userId: string, dept: string, roleId?: string) => {
      const au = await prisma.adminUser.upsert({
        where: { userId },
        update: { department: dept },
        create: { userId, fullName: dept, department: dept },
      });
      await prisma.adminUserRole.deleteMany({ where: { adminUserId: au.id } });
      if (roleId) {
        await prisma.adminUserRole.create({ data: { adminUserId: au.id, roleId } });
      }
    };

    await ensureAdminUser(SUPER_ADMIN_ID, 'Executive', roleSuper.id);
    await ensureAdminUser(ADMIN_ID,       'Operations', roleAdmin.id);
    await ensureAdminUser(OPS_ID,         'Operations', roleOps.id);
    await ensureAdminUser(FINANCE_ID,     'Finance', roleFinance.id);
    await ensureAdminUser(STAFF_ID,       'General');
    await ensureAdminUser(DEACT_STAFF_ID, 'General');

    tokens.SUPER_ADMIN       = signJwt({ userId: SUPER_ADMIN_ID, role: 'SUPER_ADMIN', isSuperAdmin: true }, secret);
    tokens.ADMIN             = signJwt({ userId: ADMIN_ID, role: 'ADMIN', isSuperAdmin: false }, secret);
    tokens.OPS               = signJwt({ userId: OPS_ID, role: 'OPS' }, secret);
    tokens.FINANCE           = signJwt({ userId: FINANCE_ID, role: 'FINANCE' }, secret);
    tokens.STAFF             = signJwt({ userId: STAFF_ID, role: 'STAFF' }, secret);
    tokens.DEACTIVATED_STAFF = signJwt({ userId: DEACT_STAFF_ID, role: 'STAFF' }, secret);
    tokens.CUSTOMER          = signJwt({ userId: CUST_ID, role: 'CUSTOMER' }, secret);
    tokens.WORKER            = signJwt({ userId: WRK_ID, role: 'WORKER' }, secret);

    // Seed entities needed for mutation endpoints
    await prisma.workerProfile.upsert({
      where: { id: WRK_PRF_ID },
      update: { verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', cashInHandPaise: 50000 },
      create: { id: WRK_PRF_ID, userId: WRK_ID, fullName: 'Matrix Worker', verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', cashInHandPaise: 50000 },
    });
    await prisma.workerKycDocument.upsert({
      where: { id: KYC_DOC_ID },
      update: { status: 'PENDING' },
      create: { id: KYC_DOC_ID, workerId: WRK_ID, documentType: 'AADHAAR', documentNumber: '123456789012', documentUrl: 'https://example.com/aadhaar.jpg', status: 'PENDING' },
    });
    await prisma.customerProfile.upsert({
      where: { id: CUST_PRF_ID },
      update: {},
      create: { id: CUST_PRF_ID, userId: CUST_ID, fullName: 'Matrix Customer', referralCode: 'MTXREF01' },
    });
    await prisma.address.upsert({
      where: { id: ADDR_ID },
      update: {},
      create: { id: ADDR_ID, customerId: CUST_PRF_ID, houseFlat: '101', streetArea: 'MG Road', city: 'Indore', pincode: '452001' },
    });
    await prisma.serviceCategory.upsert({
      where: { id: CAT_ID },
      update: {},
      create: { id: CAT_ID, name: 'Matrix Category', slug: 'matrix-category', isActive: true },
    });
    await prisma.service.upsert({
      where: { id: SRV_ID },
      update: { isActive: true, basePricePaise: 49900 },
      create: { id: SRV_ID, categoryId: CAT_ID, title: 'Matrix Base Service', basePricePaise: 49900, durationMinutes: 60, isActive: true },
    });
    await prisma.booking.upsert({
      where: { id: BOOKING_ID },
      update: { status: 'CONFIRMED', workerId: null },
      create: {
        id: BOOKING_ID,
        bookingReference: 'FXK-MTX-001',
        customerId: CUST_PRF_ID,
        addressId: ADDR_ID,
        status: 'CONFIRMED',
        subtotalPaise: 49900,
        totalPaise: 49900,
        scheduledStartTime: new Date(Date.now() + 86400000),
        scheduledEndTime: new Date(Date.now() + 90000000),
      },
    });
    await prisma.payment.upsert({
      where: { id: PAYMENT_ID },
      update: { status: 'CAPTURED', amountPaise: 49900 },
      create: {
        id: PAYMENT_ID,
        bookingId: BOOKING_ID,
        gateway: 'RAZORPAY',
        gatewayOrderId: 'order_mtx_001',
        gatewayPaymentId: 'pay_mtx_001',
        amountPaise: 49900,
        status: 'CAPTURED',
      },
    });
    await prisma.workerPayout.upsert({
      where: { id: PAYOUT_ID },
      update: { status: 'REQUESTED' },
      create: { id: PAYOUT_ID, workerId: WRK_PRF_ID, amountPaise: 10000, status: 'REQUESTED' },
    });
    await prisma.workerSupportTicket.upsert({
      where: { id: DISPUTE_ID },
      update: { status: 'OPEN' },
      create: { id: DISPUTE_ID, workerId: WRK_ID, category: 'PAYMENT', subject: 'Matrix dispute', description: 'Matrix desc', status: 'OPEN' },
    });
    await prisma.reviewModerationRecord.upsert({
      where: { id: REVIEW_MOD_ID },
      update: { moderationStatus: 'PENDING' },
      create: { id: REVIEW_MOD_ID, reviewId: '00000000-0000-0000-0000-000000000399', customerName: 'Matrix Cust', rating: 5, reviewContent: 'Great', reportReason: 'Spam', moderationStatus: 'PENDING' },
    });
    await prisma.cashSettlement.deleteMany({ where: { workerId: WRK_PRF_ID } }).catch(() => {});
    await prisma.cashCollection.upsert({
      where: { id: CASH_COL_ID },
      update: { status: 'CONFIRMED', amountPaise: 10000 },
      create: { id: CASH_COL_ID, bookingId: BOOKING_ID, workerId: WRK_PRF_ID, amountPaise: 10000, status: 'CONFIRMED' },
    });
  });

  afterAll(async () => {
    await prisma.cashSettlement.deleteMany({ where: { workerId: WRK_PRF_ID } }).catch(() => {});
    await prisma.cashCollection.deleteMany({ where: { id: CASH_COL_ID } }).catch(() => {});
    await prisma.reviewModerationRecord.deleteMany({ where: { id: REVIEW_MOD_ID } }).catch(() => {});
    await prisma.workerSupportTicket.deleteMany({ where: { id: DISPUTE_ID } }).catch(() => {});
    await prisma.workerPayout.deleteMany({ where: { id: PAYOUT_ID } }).catch(() => {});
    await prisma.paymentRefund.deleteMany({ where: { paymentId: PAYMENT_ID } }).catch(() => {});
    await prisma.payment.deleteMany({ where: { id: PAYMENT_ID } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: BOOKING_ID } }).catch(() => {});
    await prisma.service.deleteMany({ where: { categoryId: CAT_ID } }).catch(() => {});
    await prisma.serviceCategory.deleteMany({ where: { id: CAT_ID } }).catch(() => {});
    await prisma.address.deleteMany({ where: { id: ADDR_ID } }).catch(() => {});
    await prisma.customerProfile.deleteMany({ where: { id: CUST_PRF_ID } }).catch(() => {});
    await prisma.workerKycDocument.deleteMany({ where: { id: KYC_DOC_ID } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { id: WRK_PRF_ID } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  const ROLES: RoleKey[] = [
    'SUPER_ADMIN',
    'ADMIN',
    'OPS',
    'FINANCE',
    'STAFF',
    'DEACTIVATED_STAFF',
    'CUSTOMER',
    'WORKER',
    'NO_TOKEN',
  ];

  let seq = 1;

  it.each(ROUTE_MATRIX)('$name enforces permissions across all 9 roles', async (entry) => {
    const mismatches: string[] = [];

    for (const role of ROLES) {
      const headers: Record<string, string> = {};
      if (role !== 'NO_TOKEN') {
        headers.authorization = `Bearer ${tokens[role]}`;
      }

      const payload = entry.body ? entry.body(role, seq++) : undefined;
      const res = await app.inject({
        method: entry.method,
        url: entry.url,
        headers,
        ...(payload ? { payload } : {}),
      });

      let expected: number | number[];
      if (role === 'NO_TOKEN' || role === 'DEACTIVATED_STAFF') {
        expected = 401;
      } else if (role === 'CUSTOMER' || role === 'WORKER') {
        expected = 403;
      } else if (entry.allowed.includes(role)) {
        expected = entry.successStatus ? [entry.successStatus, 200, 201] : [200, 201];
      } else {
        expected = 403;
      }

      const ok = Array.isArray(expected)
        ? expected.includes(res.statusCode)
        : res.statusCode === expected;

      if (!ok) {
        mismatches.push(`${role}: expected ${JSON.stringify(expected)}, got ${res.statusCode} (${res.body.slice(0, 140)})`);
      }
    }

    expect(mismatches, `Role x Route mismatches for ${entry.name}:\n${mismatches.join('\n')}`).toEqual([]);
  });
});
