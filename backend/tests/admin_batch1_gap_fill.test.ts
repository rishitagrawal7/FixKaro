import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';
import { setBookingPrismaClient } from '../src/controllers/booking.controller.js';
import crypto from 'crypto';

describe('Admin Batch 1 Gap-Fill: KYC Approve/Reject (A1), Suspension (A2), Force-Reassign (A3), Payout CSV (A4), Coupon RBAC (A5)', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let adminToken: string;
  let staffToken: string;
  let workerUserId: string;
  let workerProfileId: string;
  let customerUserId: string;
  let customerProfileId: string;
  let bookingId: string;

  const adminId = crypto.randomUUID();
  const workerPhone = `+9196660${Date.now().toString().slice(-5)}`;
  const customerPhone = `+9196661${Date.now().toString().slice(-5)}`;

  beforeAll(async () => {
    prisma = new PrismaClient();
    app = await buildApp(prisma);
    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setBookingPrismaClient(prisma);

    const env = getEnv();

    await prisma.user.deleteMany({ where: { phone: { in: [workerPhone, customerPhone] } } });

    const workerUser = await prisma.user.create({
      data: {
        phone: workerPhone,
        role: 'WORKER',
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Admin Test Worker',
            verificationStatus: 'PENDING',
            isOnline: false,
            accountStatus: 'ACTIVE',
          }
        }
      },
      include: { workerProfile: true }
    });
    workerUserId = workerUser.id;
    workerProfileId = workerUser.workerProfile!.id;

    const customerUser = await prisma.user.create({
      data: {
        phone: customerPhone,
        role: 'CUSTOMER',
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Admin Test Customer',
            referralCode: `REFA${Date.now().toString().slice(-5)}`,
          }
        }
      },
      include: { customerProfile: true }
    });
    customerUserId = customerUser.id;
    customerProfileId = customerUser.customerProfile!.id;

    const adminUser = await prisma.user.create({
      data: {
        id: adminId,
        phone: `+9196662${Date.now().toString().slice(-5)}`,
        role: 'ADMIN',
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Super Admin',
            department: 'OPERATIONS',
          }
        }
      }
    });

    adminToken = signJwt(
      { userId: adminId, role: 'ADMIN', sessionId: crypto.randomUUID() },
      env.JWT_SECRET,
      3600
    );
    staffToken = signJwt(
      { userId: adminId, role: 'STAFF', sessionId: crypto.randomUUID() },
      env.JWT_SECRET,
      3600
    );
  });

  afterAll(async () => {
    if (bookingId) {
      await prisma.booking.deleteMany({ where: { id: bookingId } }).catch(() => {});
    }
    await prisma.address.deleteMany({ where: { customerId: customerProfileId } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { userId: workerUserId } }).catch(() => {});
    await prisma.customerProfile.deleteMany({ where: { userId: customerUserId } }).catch(() => {});
    await prisma.adminUser.deleteMany({ where: { userId: adminId } }).catch(() => {});
    await prisma.auditLog.deleteMany({ where: { actorId: adminId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [workerUserId, customerUserId, adminId] } } }).catch(() => {});
    await prisma.$disconnect();
    await app.close();
  });

  describe('A1 - KYC Review: Admin approve and reject worker verification', () => {
    it('admin GET /admin/kyc/review-queue returns pending workers list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/kyc/review-queue',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect([200, 204]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });

    it('A1 - admin PATCH /admin/workers/:id/verification approves worker (VERIFIED)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'VERIFIED', note: 'Documents confirmed' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);

      const updated = await prisma.workerProfile.findUnique({ where: { userId: workerUserId } });
      expect(updated?.verificationStatus).toBe('VERIFIED');
    });

    it('A1 - admin PATCH /admin/workers/:id/verification rejects worker (REJECTED)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'REJECTED', note: 'ID unclear — please resubmit' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);

      await prisma.workerProfile.update({
        where: { userId: workerUserId },
        data: { verificationStatus: 'VERIFIED' }
      });
    });

    it('A1 - non-admin (STAFF) cannot change verification status', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${staffToken}` },
        payload: { verificationStatus: 'VERIFIED' }
      });

      expect(res.statusCode).toBe(403);
    });
  });

  describe('A2 - Worker Suspension by Admin', () => {
    it('A2 - admin suspends worker with reason', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { action: 'SUSPEND', reason: 'Policy violation during job #12345' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });

    it('A2 - suspension without reason is rejected', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { action: 'SUSPEND' }
      });

      expect(res.statusCode).toBe(400);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
    });

    it('A2 - admin reactivates suspended worker', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { action: 'REACTIVATE', reason: 'Reinstatement after review' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });
  });

  describe('A3 - Admin Force-Reassign Booking', () => {
    it('A3 - admin can force-assign an open booking to a verified worker', async () => {
      await prisma.workerProfile.update({
        where: { id: workerProfileId },
        data: { verificationStatus: 'VERIFIED', isOnline: true }
      });

      const address = await prisma.address.create({
        data: {
          customerId: customerProfileId,
          houseFlat: '10A',
          streetArea: 'Admin Test Road',
          city: 'Mumbai',
          state: 'Maharashtra',
          pincode: '400001',
          label: 'HOME',
          isDefault: true,
        }
      });

      const booking = await prisma.booking.create({
        data: {
          bookingReference: `BK${Date.now().toString().slice(-8)}`,
          customerId: customerProfileId,
          addressId: address.id,
          status: 'CONFIRMED',
          scheduledStartTime: new Date(Date.now() + 3_600_000),
          scheduledEndTime: new Date(Date.now() + 7_200_000),
          subtotalPaise: BigInt(49900),
          totalPaise: BigInt(49900),
        }
      });
      bookingId = booking.id;

      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/assign`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { workerId: workerProfileId, reason: 'Manual assignment by ops' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });
  });

  describe('A4 - Payout Reconciliation CSV Export', () => {
    it('A4 - GET /admin/exports/generate returns CSV or queues export (PAYOUTS dataset)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/exports/generate?dataset=PAYOUTS&startDate=2026-01-01&endDate=2026-12-31',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect([200, 202]).toContain(res.statusCode);
      const isJson = res.headers['content-type']?.includes('application/json');
      const isCsv = res.headers['content-type']?.includes('text/csv') ||
                    res.headers['content-disposition']?.includes('.csv');
      expect(isJson || isCsv).toBe(true);
    });

    it('A4 - non-admin cannot access export endpoint', async () => {
      const customerToken = signJwt(
        { userId: customerUserId, role: 'CUSTOMER', sessionId: crypto.randomUUID() },
        (await import('../src/config/env.js')).getEnv().JWT_SECRET,
        3600
      );

      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/exports/generate?dataset=PAYOUTS',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect([401, 403]).toContain(res.statusCode);
    });
  });

  describe('A5 - Coupon RBAC: Create, List and Toggle', () => {
    let createdCouponId: string;

    it('A5 - admin can create a coupon', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          code: `BATCHTEST${Date.now().toString().slice(-4)}`,
          title: 'Special Discount',
          description: 'Special seasonal promotional discount',
          type: 'PERCENTAGE',
          valuePaise: 1000,
          minOrderPaise: 10000,
          reason: 'Marketing promotion campaign launch',
        }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      if (body.data?.id) createdCouponId = body.data.id;
    });

    it('A5 - admin can list coupons', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(Array.isArray(body.data) || Array.isArray(body.data?.coupons)).toBe(true);
    });

    it('A5 - admin can toggle (deactivate) a coupon', async () => {
      if (!createdCouponId) return;

      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/coupons/${createdCouponId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { status: 'INACTIVE', reason: 'Deactivating promo early' }
      });

      expect([200, 201]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });

    it('A5 - customer cannot create a coupon (RBAC)', async () => {
      const env = getEnv();
      const custToken = signJwt(
        { userId: customerUserId, role: 'CUSTOMER', sessionId: crypto.randomUUID() },
        env.JWT_SECRET,
        3600
      );

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${custToken}` },
        payload: {
          code: 'HACK',
          title: 'Unauthorized Coupon',
          description: 'Should fail',
          type: 'PERCENTAGE',
          valuePaise: 100,
          reason: 'Test',
        }
      });

      expect([401, 403]).toContain(res.statusCode);
    });
  });
});
