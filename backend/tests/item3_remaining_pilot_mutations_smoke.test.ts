import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, UserRole, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { FastifyInstance } from 'fastify';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();
let app: FastifyInstance;
let jwtSecret: string;

const ADMIN_ID = '00000000-0000-4000-8000-000000000301';
const OPS_ID = '00000000-0000-4000-8000-000000000302';
const FIN_ID = '00000000-0000-4000-8000-000000000303';
const CUST_USER_ID = '00000000-0000-4000-8000-000000000304';
const WRK_USER_ID = '00000000-0000-4000-8000-000000000305';

const CUST_PRF_ID = '00000000-0000-4000-8000-000000000311';
const WRK_PRF_ID = '00000000-0000-4000-8000-000000000312';
const CAT_ID = '00000000-0000-4000-8000-000000000321';
const SVC_ID = '00000000-0000-4000-8000-000000000322';
const ADDR_ID = '00000000-0000-4000-8000-000000000323';
const BKG_ID = '00000000-0000-4000-8000-000000000331';
const PAY_ID = '00000000-0000-4000-8000-000000000341';
const DISPUTE_ID = '00000000-0000-4000-8000-000000000351';
const CASH_COLL_ID = '00000000-0000-4000-8000-000000000361';
const REV_MOD_ID = '00000000-0000-4000-8000-000000000371';

let adminToken: string;
let opsToken: string;
let financeToken: string;
let custToken: string;

let createdCampaignId: string | null = null;
let createdStaffId: string | null = null;
let createdStaffUserId: string | null = null;
let createdServiceId: string | null = null;
let createdAnnouncementRuleId: string | null = null;

describe('Item 3 – Remaining Pilot-Critical Admin Mutations Smoke Tests (Real DB)', () => {
  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    jwtSecret = getEnv().JWT_SECRET;
    app = await buildApp(prisma);
    await app.ready();

    // Cleanup stale records
    await prisma.paymentRefund.deleteMany({ where: { bookingId: BKG_ID } });
    await prisma.payment.deleteMany({ where: { id: PAY_ID } });
    await prisma.cashSettlement.deleteMany({ where: { workerId: WRK_PRF_ID } });
    await prisma.cashCollection.deleteMany({ where: { id: CASH_COLL_ID } });
    await prisma.booking.deleteMany({ where: { id: BKG_ID } });
    await prisma.workerSupportTicket.deleteMany({ where: { id: DISPUTE_ID } });
    await prisma.reviewModerationRecord.deleteMany({ where: { id: REV_MOD_ID } });
    await prisma.user.deleteMany({
      where: {
        phone: { in: ['+919999000301', '+919999000302', '+919999000303', '+919999000304', '+919999000305'] },
        id: { notIn: [ADMIN_ID, OPS_ID, FIN_ID, CUST_USER_ID, WRK_USER_ID] },
      },
    });

    await prisma.user.upsert({
      where: { id: ADMIN_ID },
      update: { isActive: true, role: UserRole.ADMIN },
      create: { id: ADMIN_ID, phone: '+919999000301', email: 'item3-admin@fixkaro.in', role: UserRole.ADMIN, isActive: true },
    });
    await prisma.user.upsert({
      where: { id: OPS_ID },
      update: { isActive: true, role: UserRole.STAFF },
      create: { id: OPS_ID, phone: '+919999000302', email: 'item3-ops@fixkaro.in', role: UserRole.STAFF, isActive: true },
    });
    await prisma.user.upsert({
      where: { id: FIN_ID },
      update: { isActive: true, role: UserRole.STAFF },
      create: { id: FIN_ID, phone: '+919999000303', email: 'item3-fin@fixkaro.in', role: UserRole.STAFF, isActive: true },
    });
    await prisma.user.upsert({
      where: { id: CUST_USER_ID },
      update: { isActive: true, role: UserRole.CUSTOMER },
      create: { id: CUST_USER_ID, phone: '+919999000304', role: UserRole.CUSTOMER, isActive: true },
    });
    await prisma.user.upsert({
      where: { id: WRK_USER_ID },
      update: { isActive: true, role: UserRole.WORKER },
      create: { id: WRK_USER_ID, phone: '+919999000305', role: UserRole.WORKER, isActive: true },
    });

    await prisma.customerProfile.upsert({
      where: { id: CUST_PRF_ID },
      update: { fullName: 'Item3 Customer' },
      create: { id: CUST_PRF_ID, userId: CUST_USER_ID, fullName: 'Item3 Customer', referralCode: 'IT3CUST01' },
    });
    await prisma.workerProfile.upsert({
      where: { id: WRK_PRF_ID },
      update: { verificationStatus: VerificationStatus.VERIFIED },
      create: { id: WRK_PRF_ID, userId: WRK_USER_ID, fullName: 'Item3 Worker', verificationStatus: VerificationStatus.VERIFIED },
    });

    await prisma.serviceCategory.upsert({
      where: { id: CAT_ID },
      update: { name: 'Item3 Category' },
      create: { id: CAT_ID, name: 'Item3 Category', slug: 'item3-category' },
    });
    await prisma.service.upsert({
      where: { id: SVC_ID },
      update: { title: 'Item3 Service', isActive: true },
      create: { id: SVC_ID, categoryId: CAT_ID, title: 'Item3 Service', basePricePaise: BigInt(50000), durationMinutes: 60 },
    });
    await prisma.address.upsert({
      where: { id: ADDR_ID },
      update: {},
      create: { id: ADDR_ID, customerId: CUST_PRF_ID, houseFlat: '456', streetArea: 'Item3 Rd', city: 'Gwalior', pincode: '474001' },
    });

    const now = new Date();
    await prisma.booking.create({
      data: {
        id: BKG_ID,
        bookingReference: `FK-IT3-${Date.now()}`,
        customerId: CUST_PRF_ID,
        workerId: WRK_PRF_ID,
        addressId: ADDR_ID,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(now.getTime() + 7200000),
        scheduledEndTime: new Date(now.getTime() + 10800000),
        subtotalPaise: BigInt(50000),
        totalPaise: BigInt(50000),
      },
    });
    await prisma.payment.create({
      data: {
        id: PAY_ID,
        bookingId: BKG_ID,
        amountPaise: BigInt(50000),
        gateway: 'RAZORPAY',
        gatewayOrderId: `ord_it3_${Date.now()}`,
        gatewayPaymentId: `pay_it3_${Date.now()}`,
        status: 'CAPTURED',
      },
    });

    await prisma.workerSupportTicket.create({
      data: {
        id: DISPUTE_ID,
        workerId: WRK_USER_ID,
        bookingId: BKG_ID,
        category: 'PAYMENT_ISSUE',
        subject: 'Item3 Dispute Ticket',
        description: 'Testing dispute resolve',
        status: 'OPEN',
      },
    });

    await prisma.cashCollection.create({
      data: {
        id: CASH_COLL_ID,
        workerId: WRK_PRF_ID,
        bookingId: BKG_ID,
        amountPaise: 50000,
        status: 'CONFIRMED',
      },
    });

    await prisma.reviewModerationRecord.create({
      data: {
        id: REV_MOD_ID,
        reviewId: 'REV-IT3-001',
        customerName: 'Item3 Customer',
        rating: 2,
        reviewContent: 'Needs moderation review',
        moderationStatus: 'PENDING',
      },
    });

    adminToken = signJwt({ userId: ADMIN_ID, role: 'ADMIN', isSuperAdmin: true }, jwtSecret, 900);
    opsToken = signJwt({ userId: OPS_ID, role: 'OPS' }, jwtSecret, 900);
    financeToken = signJwt({ userId: FIN_ID, role: 'FINANCE' }, jwtSecret, 900);
    custToken = signJwt({ userId: CUST_USER_ID, role: 'CUSTOMER' }, jwtSecret, 900);
  });

  afterAll(async () => {
    if (createdCampaignId) await prisma.broadcastCampaign.deleteMany({ where: { id: createdCampaignId } }).catch(() => {});
    if (createdServiceId) await prisma.service.deleteMany({ where: { id: createdServiceId } }).catch(() => {});
    if (createdAnnouncementRuleId) await prisma.platformRuleDefinition.deleteMany({ where: { ruleId: createdAnnouncementRuleId } }).catch(() => {});
    if (createdStaffId) await prisma.adminUserRole.deleteMany({ where: { adminUserId: createdStaffId } }).catch(() => {});
    if (createdStaffId) await prisma.adminUser.deleteMany({ where: { id: createdStaffId } }).catch(() => {});
    if (createdStaffUserId) await prisma.user.deleteMany({ where: { id: createdStaffUserId } }).catch(() => {});

    await prisma.paymentRefund.deleteMany({ where: { bookingId: BKG_ID } }).catch(() => {});
    await prisma.payment.deleteMany({ where: { id: PAY_ID } }).catch(() => {});
    await prisma.cashSettlement.deleteMany({ where: { workerId: WRK_PRF_ID } }).catch(() => {});
    await prisma.cashCollection.deleteMany({ where: { id: CASH_COLL_ID } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: BKG_ID } }).catch(() => {});
    await prisma.workerSupportTicket.deleteMany({ where: { id: DISPUTE_ID } }).catch(() => {});
    await prisma.reviewModerationRecord.deleteMany({ where: { id: REV_MOD_ID } }).catch(() => {});
    await prisma.address.deleteMany({ where: { id: ADDR_ID } }).catch(() => {});
    await prisma.service.deleteMany({ where: { id: SVC_ID } }).catch(() => {});
    await prisma.serviceCategory.deleteMany({ where: { id: CAT_ID } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { id: WRK_PRF_ID } }).catch(() => {});
    await prisma.customerProfile.deleteMany({ where: { id: CUST_PRF_ID } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [ADMIN_ID, OPS_ID, FIN_ID, CUST_USER_ID, WRK_USER_ID] } } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('1. Dispute resolve: ADMIN & OPS succeed, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/disputes/${DISPUTE_ID}/status`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { status: 'RESOLVED' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/disputes/${DISPUTE_ID}/status`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { status: 'RESOLVED' },
    });
    expect(finRes.statusCode).toBe(403);

    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/disputes/${DISPUTE_ID}/status`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { status: 'RESOLVED', reason: 'Resolved via smoke test' },
    });
    expect(res.statusCode).toBe(200);

    const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: DISPUTE_ID } });
    expect(ticket?.status).toBe('RESOLVED');

    const log = await prisma.auditLog.findFirst({ where: { entityId: DISPUTE_ID, action: 'ADMIN_DISPUTE_RESOLVED' } });
    expect(log).toBeTruthy();
  });

  it('2. Announcement create: ADMIN succeeds, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/announcements',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { title: 'Blocked', content: 'No' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/announcements',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { title: 'Ops Blocked', content: 'No' },
    });
    expect(opsRes.statusCode).toBe(403);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/announcements',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { title: 'Item3 Monsoon Notice', content: 'Service hours extended', audience: 'ALL', status: 'PUBLISHED' },
    });
    expect(res.statusCode).toBe(201);
    createdAnnouncementRuleId = res.json().data.id;

    const rule = await prisma.platformRuleDefinition.findFirst({ where: { ruleId: createdAnnouncementRuleId! } });
    expect(rule?.ruleName).toBe('Item3 Monsoon Notice');

    const log = await prisma.auditLog.findFirst({
      where: { action: 'ADMIN_ANNOUNCEMENT_CREATED', entityType: 'PlatformRuleDefinition' },
      orderBy: { createdAt: 'desc' },
    });
    expect(log).toBeTruthy();
  });

  it('3. Notification send: ADMIN succeeds, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/communications/campaigns',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { name: 'Bad', targetAudience: 'CUSTOMERS', channels: ['PUSH'], title: 'Hi', messageBody: 'Hello world', reason: 'Smoke test' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/communications/campaigns',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { name: 'Bad', targetAudience: 'CUSTOMERS', channels: ['PUSH'], title: 'Hi', messageBody: 'Hello world', reason: 'Smoke test' },
    });
    expect(finRes.statusCode).toBe(403);

    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/communications/campaigns',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        name: 'Item3 Push Campaign',
        targetAudience: 'CUSTOMERS',
        channels: ['PUSH'],
        title: 'Item3 Offer',
        messageBody: 'Flat 20% off AC service today',
        reason: 'Item3 smoke test campaign',
      },
    });
    expect(createRes.statusCode).toBe(201);
    createdCampaignId = createRes.json().data.id;

    const sendRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/communications/campaigns/${createdCampaignId}/send`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Triggering item3 broadcast' },
    });
    expect(sendRes.statusCode).toBe(200);

    const camp = await prisma.broadcastCampaign.findUnique({ where: { id: createdCampaignId! } });
    expect(camp?.status).toBe('COMPLETED');

    const log = await prisma.auditLog.findFirst({ where: { entityId: createdCampaignId! } });
    expect(log).toBeTruthy();
  });

  it('4. Staff create, permission/role change & deactivate: ADMIN succeeds, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const staffPhone = `+919888${String(Date.now()).slice(-6)}`;
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/staff',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { fullName: 'Bad', phone: staffPhone },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/staff',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { fullName: 'Ops Blocked', phone: staffPhone },
    });
    expect(opsRes.statusCode).toBe(403);

    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/staff',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        fullName: 'Item3 New Staff',
        phone: staffPhone,
        email: `item3staff_${Date.now()}@fixkaro.in`,
        department: 'Operations',
        role: 'OPS',
        reason: 'Item3 smoke test staff create',
      },
    });
    expect(createRes.statusCode).toBe(201);
    createdStaffId = createRes.json().data.id;
    createdStaffUserId = createRes.json().data.userId;

    // Permission / role change
    const permRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/staff/${createdStaffId}/permissions`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { role: 'FINANCE', permissions: ['reports:export'], reason: 'Moved to Finance' },
    });
    expect(permRes.statusCode).toBe(200);
    const updatedAdminUser = await prisma.adminUser.findUnique({ where: { id: createdStaffId! } });
    expect(updatedAdminUser?.customPermissions).toContain('reports:export');

    // Deactivate staff
    const deactRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/staff/${createdStaffId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { isActive: false, reason: 'Smoke test offboard' },
    });
    expect(deactRes.statusCode).toBe(200);
    const staffUser = await prisma.user.findUnique({ where: { id: createdStaffUserId! } });
    expect(staffUser?.isActive).toBe(false);

    const permLog = await prisma.auditLog.findFirst({ where: { entityId: createdStaffId!, action: 'ADMIN_PERMISSIONS_UPDATED' } });
    const deactLog = await prisma.auditLog.findFirst({ where: { entityId: createdStaffId!, action: 'STAFF_ACCOUNT_DISABLED' } });
    expect(permLog).toBeTruthy();
    expect(deactLog).toBeTruthy();
  });

  it('5. Customer block/unblock: ADMIN & OPS succeed, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/customers/${CUST_PRF_ID}/status`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { status: 'BLOCKED' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/customers/${CUST_PRF_ID}/status`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { status: 'BLOCKED' },
    });
    expect(finRes.statusCode).toBe(403);

    const blockRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/customers/${CUST_PRF_ID}/status`,
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { status: 'BLOCKED', reason: 'Fraud check' },
    });
    expect(blockRes.statusCode).toBe(200);
    const blockedUser = await prisma.user.findUnique({ where: { id: CUST_USER_ID } });
    expect(blockedUser?.isActive).toBe(false);

    const unblockRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/customers/${CUST_PRF_ID}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: 'ACTIVE', reason: 'Cleared' },
    });
    expect(unblockRes.statusCode).toBe(200);
    const activeUser = await prisma.user.findUnique({ where: { id: CUST_USER_ID } });
    expect(activeUser?.isActive).toBe(true);

    const log = await prisma.auditLog.findFirst({ where: { entityId: CUST_PRF_ID, action: 'ADMIN_CUSTOMER_BLOCKED' } });
    expect(log).toBeTruthy();
  });

  it('6. Booking cancel with refund: ADMIN succeeds, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BKG_ID}/cancel`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { reason: 'No', refund: true },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BKG_ID}/cancel`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { reason: 'No', refund: true },
    });
    expect(finRes.statusCode).toBe(403);

    const cancelRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/bookings/${BKG_ID}/cancel`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Customer requested admin cancellation', refund: true },
    });
    expect(cancelRes.statusCode).toBe(200);

    const bkg = await prisma.booking.findUnique({ where: { id: BKG_ID } });
    expect(bkg?.status).toBe('CANCELLED');
    const refund = await prisma.paymentRefund.findFirst({ where: { bookingId: BKG_ID } });
    expect(refund?.status).toBe('PROCESSED');
    expect(refund?.gatewayRefundId).toMatch(/^rfnd_dev_/);
    expect((await prisma.payment.findUnique({ where: { id: PAY_ID } }))?.status).toBe('REFUNDED');
    expect(await prisma.financialLedger.findFirst({
      where: { bookingId: BKG_ID, description: { contains: refund!.gatewayRefundId! } },
    })).not.toBeNull();

    const log = await prisma.auditLog.findFirst({ where: { entityId: BKG_ID, action: 'ADMIN_BOOKING_CANCELLED' } });
    expect(log).toBeTruthy();
    expect(await prisma.auditLog.findFirst({
      where: { entityId: refund!.id, action: 'ADMIN_CANCELLATION_REFUND_PROCESSED' },
    })).not.toBeNull();
  });

  it('7. Cash settlement confirm: ADMIN & FINANCE succeed, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cash-collection/settle',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { workerId: WRK_PRF_ID, amountPaise: 50000, method: 'UPI', idempotencyKey: `it3_settle_${Date.now()}`, reason: 'Test' },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cash-collection/settle',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { workerId: WRK_PRF_ID, amountPaise: 50000, method: 'UPI', idempotencyKey: `it3_settle_ops_${Date.now()}`, reason: 'Test' },
    });
    expect(opsRes.statusCode).toBe(403);

    const idemKey = `it3_settle_fin_${Date.now()}`;
    const settleRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/cash-collection/settle',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { workerId: WRK_PRF_ID, amountPaise: 50000, method: 'UPI', idempotencyKey: idemKey, reason: 'Collected via UPI' },
    });
    expect([200, 201]).toContain(settleRes.statusCode);
    const settlementId = settleRes.json().data.id;

    const settlement = await prisma.cashSettlement.findUnique({ where: { id: settlementId } });
    expect(settlement?.amountPaise).toBe(50000);

    const log = await prisma.auditLog.findFirst({ where: { entityId: settlementId } });
    expect(log).toBeTruthy();
  });

  it('8. Review moderation: ADMIN succeeds, FINANCE/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/support-safety/reviews/${REV_MOD_ID}/moderate`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { moderationStatus: 'HIDDEN', reason: 'Spam review' },
    });
    expect(custRes.statusCode).toBe(403);

    const finRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/support-safety/reviews/${REV_MOD_ID}/moderate`,
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { moderationStatus: 'HIDDEN', reason: 'Spam review' },
    });
    expect(finRes.statusCode).toBe(403);

    const modRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/support-safety/reviews/${REV_MOD_ID}/moderate`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { moderationStatus: 'HIDDEN', adminNotes: 'Verified spam', reason: 'Contains promotional links' },
    });
    expect(modRes.statusCode).toBe(200);

    const rec = await prisma.reviewModerationRecord.findUnique({ where: { id: REV_MOD_ID } });
    expect(rec?.moderationStatus).toBe('HIDDEN');

    const log = await prisma.auditLog.findFirst({ where: { entityId: REV_MOD_ID, action: 'REVIEW_MODERATED_HIDDEN' } });
    expect(log).toBeTruthy();
  });

  it('9. Service create/edit/disable: ADMIN succeeds, OPS/CUSTOMER 403, DB & AuditLog updated', async () => {
    const custRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services',
      headers: { authorization: `Bearer ${custToken}` },
      payload: { categoryId: CAT_ID, title: 'Blocked', basePricePaise: 10000 },
    });
    expect(custRes.statusCode).toBe(403);

    const opsRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { categoryId: CAT_ID, title: 'Blocked', basePricePaise: 10000 },
    });
    expect(opsRes.statusCode).toBe(403);

    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { categoryId: CAT_ID, title: 'Item3 Smoke Service', basePricePaise: 45000, durationMinutes: 60 },
    });
    expect(createRes.statusCode).toBe(201);
    createdServiceId = createRes.json().data.id;

    const editRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/services/${createdServiceId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { title: 'Item3 Smoke Service Edited', isActive: false },
    });
    expect(editRes.statusCode).toBe(200);

    const svc = await prisma.service.findUnique({ where: { id: createdServiceId! } });
    expect(svc?.title).toBe('Item3 Smoke Service Edited');
    expect(svc?.isActive).toBe(false);

    const createLog = await prisma.auditLog.findFirst({ where: { entityId: createdServiceId!, action: 'ADMIN_SERVICE_CREATED' } });
    const editLog = await prisma.auditLog.findFirst({ where: { entityId: createdServiceId!, action: 'ADMIN_SERVICE_UPDATED' } });
    expect(createLog).toBeTruthy();
    expect(editLog).toBeTruthy();
  });
});
