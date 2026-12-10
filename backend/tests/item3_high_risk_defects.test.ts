/**
 * Item 3 – High-Risk Diff Review: Concrete Defect Tests
 *
 * Tests for concrete defects identified and fixed in:
 * 1. auth.middleware.ts:158-163 — ADMIN sub-role resolution & empty-role downgrade guard
 * 2. rbac.helper.ts:373 — ADMIN without assigned roles vs ADMIN with non-SUPER_ADMIN role
 * 3. payment.controller.ts:881-904 — razorpayWebhookHandler refund upsert customerId resolution
 */

import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest';
import { PrismaClient } from '@prisma/client';
import crypto from 'crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { checkIsSuperAdmin } from '../src/utils/rbac.helper.js';
import { razorpayWebhookHandler } from '../src/controllers/payment.controller.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);

const ADMIN_WITH_OPS_ID = '00000000-0000-0000-0000-000000000401';
const ADMIN_NO_ROLES_ID = '00000000-0000-0000-0000-000000000402';

describe('Item 3 – High-Risk Diff Review Defect Tests', () => {
  let opsRoleId: string;

  beforeAll(async () => {
    await app.ready();

    const opsRole = await prisma.role.upsert({
      where: { name: 'OPS' },
      update: {},
      create: { name: 'OPS', description: 'Operations role' },
    });
    opsRoleId = opsRole.id;

    await prisma.user.upsert({
      where: { id: ADMIN_WITH_OPS_ID },
      update: { role: 'ADMIN', isActive: true },
      create: {
        id: ADMIN_WITH_OPS_ID,
        phone: '+919999990401',
        role: 'ADMIN',
        isActive: true,
      },
    });
    const au1 = await prisma.adminUser.upsert({
      where: { userId: ADMIN_WITH_OPS_ID },
      update: { fullName: 'Admin With OPS', department: 'Operations' },
      create: { userId: ADMIN_WITH_OPS_ID, fullName: 'Admin With OPS', department: 'Operations' },
    });
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: au1.id } });
    await prisma.adminUserRole.create({
      data: { adminUserId: au1.id, roleId: opsRoleId },
    });

    await prisma.user.upsert({
      where: { id: ADMIN_NO_ROLES_ID },
      update: { role: 'ADMIN', isActive: true },
      create: {
        id: ADMIN_NO_ROLES_ID,
        phone: '+919999990402',
        role: 'ADMIN',
        isActive: true,
      },
    });
    const au2 = await prisma.adminUser.upsert({
      where: { userId: ADMIN_NO_ROLES_ID },
      update: { fullName: 'Admin Root No Roles', department: 'Operations' },
      create: { userId: ADMIN_NO_ROLES_ID, fullName: 'Admin Root No Roles', department: 'Operations' },
    });
    await prisma.adminUserRole.deleteMany({ where: { adminUserId: au2.id } });
  });

  afterAll(async () => {
    await prisma.adminUserRole.deleteMany({
      where: { adminUser: { userId: { in: [ADMIN_WITH_OPS_ID, ADMIN_NO_ROLES_ID] } } },
    });
    await prisma.adminUser.deleteMany({
      where: { userId: { in: [ADMIN_WITH_OPS_ID, ADMIN_NO_ROLES_ID] } },
    });
    await prisma.user.deleteMany({
      where: { id: { in: [ADMIN_WITH_OPS_ID, ADMIN_NO_ROLES_ID] } },
    });
    await app.close();
    await prisma.$disconnect();
  });

  it('Defect 1a (auth.middleware.ts:158): ADMIN user with OPS AdminUserRole resolves to OPS and is blocked from SUPER_ADMIN-only controls', async () => {
    const env = getEnv();
    // Token claims ADMIN without isSuperAdmin override; middleware must resolve live OPS role
    const token = signJwt({ userId: ADMIN_WITH_OPS_ID, role: 'ADMIN' }, env.JWT_SECRET, 900);

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/controls',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it('Defect 1b (auth.middleware.ts:163): ADMIN user with AdminUser row and zero assigned roles is NOT downgraded to STAFF', async () => {
    const env = getEnv();
    const token = signJwt({ userId: ADMIN_NO_ROLES_ID, role: 'ADMIN' }, env.JWT_SECRET, 900);

    // /api/v1/admin/staff allows ADMIN/SUPER_ADMIN but forbids STAFF
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/staff',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(200);
  });

  it('Defect 2 (rbac.helper.ts:373): checkIsSuperAdmin returns false for ADMIN with OPS role and true for root ADMIN with zero roles', async () => {
    const opsAdminIsSuper = await checkIsSuperAdmin({ userId: ADMIN_WITH_OPS_ID, role: 'ADMIN' }, prisma);
    expect(opsAdminIsSuper).toBe(false);

    const rootAdminIsSuper = await checkIsSuperAdmin({ userId: ADMIN_NO_ROLES_ID, role: 'ADMIN' }, prisma);
    expect(rootAdminIsSuper).toBe(true);
  });

  it('Defect 3 (payment.controller.ts:888): razorpayWebhookHandler resolves customerId from booking instead of using paymentRecord.id', async () => {
    const env = getEnv();
    const webhookSecret = env.RAZORPAY_WEBHOOK_SECRET || 'test_webhook_secret';
    const paymentId = '11111111-1111-1111-1111-111111111111';
    const bookingId = '22222222-2222-2222-2222-222222222222';
    const realCustomerId = '33333333-3333-3333-3333-333333333333';

    const payload = {
      event: 'refund.processed',
      payload: {
        payment: { entity: { id: 'pay_test_123', order_id: 'order_test_123', amount: 50000 } },
        refund: { entity: { id: 'rfnd_test_123', amount: 50000 } },
      },
    };
    const rawBody = JSON.stringify(payload);
    const sig = crypto.createHmac('sha256', webhookSecret).update(rawBody).digest('hex');

    const upsertMock = vi.fn().mockResolvedValue({ id: 'ref_1' });
    const mockTx = {
      paymentEvent: { create: vi.fn().mockResolvedValue({}) },
      payment: { update: vi.fn().mockResolvedValue({}) },
      booking: { findUnique: vi.fn().mockResolvedValue({ customerId: realCustomerId }) },
      paymentRefund: { upsert: upsertMock },
    };
    const mockPrisma = {
      webhookEventLog: { create: vi.fn().mockResolvedValue({}) },
      payment: {
        findFirst: vi.fn().mockResolvedValue({
          id: paymentId,
          bookingId,
          amountPaise: 50000n,
          status: 'CAPTURED',
          gateway: 'RAZORPAY',
          gatewayOrderId: 'order_test_123',
          gatewayPaymentId: 'pay_test_123',
          booking: undefined, // simulate missing booking relation
        }),
      },
      $transaction: vi.fn(async (cb: any) => cb(mockTx)),
    };

    const req: any = {
      id: 'req-test-1',
      headers: { 'x-razorpay-signature': sig, 'x-razorpay-event-id': 'evt_defect_3' },
      body: payload,
      rawBody,
      log: { error: vi.fn(), warn: vi.fn(), info: vi.fn() },
      server: { prisma: mockPrisma },
    };
    const reply: any = {
      statusCode: 200,
      status(code: number) { this.statusCode = code; return this; },
      send(body: any) { return body; },
    };

    await razorpayWebhookHandler(req, reply);

    expect(upsertMock).toHaveBeenCalledTimes(1);
    const callArg = upsertMock.mock.calls[0][0];
    expect(callArg.create.customerId).toBe(realCustomerId);
    expect(callArg.create.customerId).not.toBe(paymentId);
  });
});
