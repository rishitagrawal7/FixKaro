import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';
import { setBookingPrismaClient } from '../src/controllers/booking.controller.js';

describe('Worker Batch 1 Gap-Fill: KYC Acceptance Gate, Cash Hold Limit, Customer Extra Work Approval', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  let customerUser: any;
  let customerProfile: any;
  let customerToken: string;

  let workerUser: any;
  let workerProfile: any;
  let workerToken: string;

  let testAddress: any;
  let booking1: any;
  let booking2: any;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();

    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setBookingPrismaClient(prisma);

    const testCustPhone = '+919888811111';
    const testWorkPhone = '+919888822222';

    await prisma.booking.deleteMany({
      where: {
        customer: { user: { phone: testCustPhone } }
      }
    });
    await prisma.user.deleteMany({
      where: { phone: { in: [testCustPhone, testWorkPhone] } }
    });

    customerUser = await prisma.user.create({
      data: {
        phone: testCustPhone,
        role: UserRole.CUSTOMER,
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Batch 1 Customer',
            referralCode: `REF${Date.now().toString().slice(-6)}`
          }
        }
      },
      include: { customerProfile: true }
    });
    customerProfile = customerUser.customerProfile;

    customerToken = signJwt({
      userId: customerUser.id,
      role: 'CUSTOMER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    workerUser = await prisma.user.create({
      data: {
        phone: testWorkPhone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 1 Worker',
            city: 'Bengaluru',
            isOnline: true,
            verificationStatus: VerificationStatus.PENDING
          }
        }
      },
      include: { workerProfile: true }
    });
    workerProfile = workerUser.workerProfile;

    workerToken = signJwt({
      userId: workerUser.id,
      role: 'WORKER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    testAddress = await prisma.address.create({
      data: {
        customerId: customerProfile.id,
        houseFlat: 'Flat 101',
        streetArea: '123 Test Street',
        city: 'Bengaluru',
        state: 'Karnataka',
        pincode: '560001',
        latitude: 12.9716,
        longitude: 77.5946
      }
    });

    booking1 = await prisma.booking.create({
      data: {
        bookingReference: `BK-B1-${Date.now().toString().slice(-4)}1`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(50000),
        totalPaise: BigInt(50000)
      }
    });

    booking2 = await prisma.booking.create({
      data: {
        bookingReference: `BK-B1-${Date.now().toString().slice(-4)}2`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 7200000),
        scheduledEndTime: new Date(Date.now() + 10800000),
        subtotalPaise: BigInt(60000),
        totalPaise: BigInt(60000)
      }
    });
  });

  afterAll(async () => {
    if (prisma) {
      if (booking1?.id || booking2?.id) {
        await (prisma as any).workerExtraWorkQuote.deleteMany({
          where: { bookingId: { in: [booking1.id, booking2.id] } }
        });
        await prisma.cashCollection.deleteMany({
          where: { bookingId: { in: [booking1.id, booking2.id] } }
        });
        await prisma.booking.deleteMany({
          where: { id: { in: [booking1.id, booking2.id] } }
        });
      }
      if (testAddress?.id) {
        await prisma.address.deleteMany({ where: { id: testAddress.id } });
      }
      const userIds = [customerUser?.id, workerUser?.id].filter(Boolean) as string[];
      if (userIds.length > 0) {
        await prisma.user.deleteMany({
          where: { id: { in: userIds } }
        });
      }
      await prisma.$disconnect();
    }
    if (app) {
      await app.close();
    }
  });

  it('rejects job acceptance when worker verification status is PENDING', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${booking1.id}/accept`,
      headers: {
        authorization: `Bearer ${workerToken}`
      }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('WORKER_NOT_APPROVED');
  });

  it('allows job acceptance once worker KYC is APPROVED', async () => {
    await prisma.workerProfile.update({
      where: { id: workerProfile.id },
      data: { verificationStatus: VerificationStatus.VERIFIED }
    });

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${booking1.id}/accept`,
      headers: {
        authorization: `Bearer ${workerToken}`
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
  });

  it('blocks new job acceptance when unremitted cash collection exceeds limit', async () => {
    await prisma.cashCollection.create({
      data: {
        bookingId: booking1.id,
        workerId: workerProfile.id,
        amountPaise: 500000,
        status: 'CONFIRMED'
      }
    });

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${booking2.id}/accept`,
      headers: {
        authorization: `Bearer ${workerToken}`
      }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('CASH_HOLD_LIMIT_EXCEEDED');
  });

  it('uses the admin-set cash-in-hand limit, not a fixed Rs 5,000', async () => {
    const { invalidateControlConfigCache, getPlatformControls } = await import('../src/services/platform-control.service.js');
    await getPlatformControls(prisma as any);
    const row = await prisma.platformControlConfig.findFirst({ orderBy: { version: 'desc' } });
    const original = row!.cashInHandRiskLimitPaise;
    await prisma.cashCollection.deleteMany({ where: { bookingId: booking1.id } });
    await prisma.cashCollection.create({
      data: { bookingId: booking1.id, workerId: workerProfile.id, amountPaise: 200000, status: 'CONFIRMED' }
    });
    const accept = () => app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${booking2.id}/accept`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    try {
      // Rs 2,000 held, limit lowered to Rs 1,000: blocked, and the message names the real limit
      await prisma.platformControlConfig.update({ where: { id: row!.id }, data: { cashInHandRiskLimitPaise: BigInt(100000) } });
      invalidateControlConfigCache();
      const blocked = await accept();
      expect(blocked.statusCode).toBe(403);
      expect(blocked.json().error.code).toBe('CASH_HOLD_LIMIT_EXCEEDED');
      expect(blocked.json().error.message).toContain('1000.00');

      // Same Rs 2,000 with the limit back at Rs 5,000: not blocked for cash
      await prisma.platformControlConfig.update({ where: { id: row!.id }, data: { cashInHandRiskLimitPaise: BigInt(500000) } });
      invalidateControlConfigCache();
      const allowed = await accept();
      // This worker already has an active job (409 WORKER_ALREADY_BUSY); what matters is no cash 403
      expect(allowed.statusCode, allowed.body).not.toBe(403);
      expect(allowed.json()?.error?.code).not.toBe('CASH_HOLD_LIMIT_EXCEEDED');
    } finally {
      await prisma.platformControlConfig.update({ where: { id: row!.id }, data: { cashInHandRiskLimitPaise: original } });
      invalidateControlConfigCache();
    }
  });

  it('allows customer to retrieve and approve worker extra work quotes with bill increment', async () => {
    // The bill closes once cash is confirmed, so clear the previous test's collection
    await prisma.cashCollection.deleteMany({ where: { bookingId: booking1.id } });
    const quoteId = `EQ-TEST-${Date.now().toString().slice(-4)}`;
    await (prisma as any).workerExtraWorkQuote.create({
      data: {
        id: quoteId,
        bookingId: booking1.id,
        workerUserId: workerUser.id,
        title: 'Additional Pipe Replacement',
        description: 'Corroded pipe needed full replacement',
        partsCostPaise: BigInt(15000),
        laborCostPaise: BigInt(5000),
        totalAmountPaise: BigInt(20000),
        status: 'PENDING_CUSTOMER_APPROVAL'
      }
    });

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${booking1.id}/extra-work-quotes`,
      headers: {
        authorization: `Bearer ${customerToken}`
      }
    });

    expect(getRes.statusCode).toBe(200);
    const getBody = JSON.parse(getRes.body);
    expect(getBody.success).toBe(true);
    expect(Array.isArray(getBody.data)).toBe(true);
    expect(getBody.data.length).toBeGreaterThanOrEqual(1);

    const approveRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${booking1.id}/extra-work-quotes/${quoteId}/respond`,
      headers: {
        authorization: `Bearer ${customerToken}`
      },
      payload: {
        action: 'APPROVE'
      }
    });

    expect(approveRes.statusCode).toBe(200);
    const approveBody = JSON.parse(approveRes.body);
    expect(approveBody.success).toBe(true);
    expect(approveBody.data.status).toBe('APPROVED');

    const updatedBooking = await prisma.booking.findUnique({
      where: { id: booking1.id }
    });
    expect(Number(updatedBooking?.totalPaise)).toBe(70000);
  });
});
