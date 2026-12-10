import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus, PaymentStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

const prisma = new PrismaClient();

let app: FastifyInstance;
let worker1Token: string;
let worker2Token: string;
let custToken: string;

const suffix = Date.now().toString().slice(-6);
let worker1UserId: string;
let worker1ProfileId: string;
let worker2UserId: string;
let custUserId: string;
let custProfileId: string;
let activeBookingId: string;
let paidBookingId: string;
let addressId: string;

beforeAll(async () => {
  const env = getEnv();
  app = buildApp(prisma);
  await app.ready();

  const w1User = await prisma.user.create({ data: { phone: `+91890${suffix}1`, role: UserRole.WORKER, isActive: true } });
  worker1UserId = w1User.id;
  const w1Prof = await prisma.workerProfile.create({
    data: {
      userId: worker1UserId, fullName: 'Vijay Kumar', verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true, accountStatus: 'ACTIVE', ratingAvg: 4.9, totalJobs: 30,
    },
  });
  worker1ProfileId = w1Prof.id;
  await prisma.workerServiceAreaRecord.create({
    data: { workerId: worker1UserId, city: 'Delhi', pincode: '110001', isActive: true },
  }).catch(() => {});

  const w2User = await prisma.user.create({ data: { phone: `+91890${suffix}2`, role: UserRole.WORKER, isActive: true } });
  worker2UserId = w2User.id;
  await prisma.workerProfile.create({
    data: {
      userId: worker2UserId, fullName: 'Arun Verma', verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true, accountStatus: 'ACTIVE', ratingAvg: 4.8, totalJobs: 15,
    },
  });
  await prisma.workerServiceAreaRecord.create({
    data: { workerId: worker2UserId, city: 'Delhi', pincode: '110001', isActive: true },
  }).catch(() => {});

  const custUser = await prisma.user.create({ data: { phone: `+91890${suffix}3`, role: UserRole.CUSTOMER, isActive: true } });
  custUserId = custUser.id;
  const custProfile = await prisma.customerProfile.create({
    data: { userId: custUserId, fullName: 'Sunita Rao', referralCode: `SR22${suffix}` },
  });
  custProfileId = custProfile.id;

  const addr = await prisma.address.create({
    data: {
      customerId: custProfileId, houseFlat: '10', streetArea: 'Main Rd',
      city: 'Delhi', state: 'Delhi', pincode: '110001', label: 'HOME', isDefault: true,
    },
  });
  addressId = addr.id;

  // Active Booking (ASSIGNED to worker 1)
  const activeBk = await prisma.booking.create({
    data: {
      bookingReference: `FXK-BK-S22A-${suffix}`,
      customerId: custProfileId,
      addressId,
      status: BookingStatus.ASSIGNED,
      workerId: worker1ProfileId,
      totalPaise: 50000n,
      subtotalPaise: 50000n,
      discountPaise: 0n,
      taxPaise: 0n,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
    },
  });
  activeBookingId = activeBk.id;

  // Seed audit log so the controller knows worker1 is assigned
  await prisma.auditLog.create({
    data: {
      actorId: worker1UserId,
      action: 'WORKER_DISPATCH_ASSIGNED',
      entityType: 'Booking',
      entityId: activeBookingId,
      newState: { workerUserId: worker1UserId },
    },
  });

  // Paid Booking (CONFIRMED, with payment)
  const paidBk = await prisma.booking.create({
    data: {
      bookingReference: `FXK-BK-S22B-${suffix}`,
      customerId: custProfileId,
      addressId,
      status: BookingStatus.CONFIRMED,
      totalPaise: 149900n,
      subtotalPaise: 149900n,
      discountPaise: 0n,
      taxPaise: 0n,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
    },
  });
  paidBookingId = paidBk.id;

  await prisma.payment.create({
    data: {
      bookingId: paidBookingId,
      amountPaise: 149900n,
      status: PaymentStatus.CAPTURED,
      gatewayOrderId: `order_s22_${suffix}`,
      gatewayPaymentId: `pay_s22_${suffix}`,
      gateway: 'RAZORPAY',
    },
  });

  worker1Token = signJwt({ userId: worker1UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  worker2Token = signJwt({ userId: worker2UserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  custToken = signJwt({ userId: custUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  try {
    await prisma.paymentRefund.deleteMany({ where: { payment: { bookingId: { in: [activeBookingId, paidBookingId] } } } }).catch(() => {});
    await prisma.financialLedger.deleteMany({ where: { bookingId: { in: [activeBookingId, paidBookingId] } } });
    await prisma.payment.deleteMany({ where: { bookingId: { in: [activeBookingId, paidBookingId] } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: [activeBookingId, paidBookingId] } } });
    await prisma.auditLog.deleteMany({ where: { entityId: { in: [activeBookingId, paidBookingId] } } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: { in: [activeBookingId, paidBookingId] } } });
    await prisma.address.deleteMany({ where: { id: addressId } });
    await prisma.customerProfile.deleteMany({ where: { id: custProfileId } });
    await prisma.user.deleteMany({ where: { id: custUserId } });
    await prisma.workerServiceAreaRecord.deleteMany({ where: { workerId: { in: [worker1UserId, worker2UserId] } } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { userId: { in: [worker1UserId, worker2UserId] } } });
    await prisma.user.deleteMany({ where: { id: { in: [worker1UserId, worker2UserId] } } });
  } catch (_) {}
  await prisma.$disconnect();
  await app.close();
});

describe('Phase 7 — Worker Arrival, No-Show Flows & Cancellation Refund Integration', () => {
  // -- 1. WORKER ARRIVAL ------------------------------------------------------
  it('assigned worker marks arrival successfully with 15-min waiting timer', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.waitingPeriodMinutes).toBe(15);
    expect(data.arrivedAt).toBeDefined();

    const arrivalLog = await prisma.auditLog.findFirst({
      where: { entityId: activeBookingId, action: 'WORKER_ARRIVED' },
    });
    expect(arrivalLog).not.toBeNull();
  });

  it('handles duplicate arrival idempotently', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().message).toContain('already marked');
  });

  it('blocks unassigned worker from marking arrival (403 FORBIDDEN)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker2Token}` },
    });

    expect(res.statusCode).toBe(403);
  });

  // -- 2. CUSTOMER NO-SHOW REPORTING BY WORKER --------------------------------
  it('rejects a no-show report when the arrival location is unverified', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/no-show`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('ARRIVAL_NOT_VERIFIED');
  });

  it('assigned worker reports customer no-show after arrival', async () => {
    await prisma.auditLog.updateMany({
      where: { entityId: activeBookingId, action: 'WORKER_ARRIVED' },
      data: { createdAt: new Date(Date.now() - 20 * 60_000), newState: { distanceMeters: 20 } },
    });
    await prisma.booking.update({
      where: { id: activeBookingId },
      data: { scheduledStartTime: new Date(Date.now() - 20 * 60_000) },
    });
    for (let i = 0; i < 2; i++) {
      await prisma.auditLog.create({
        data: { actorId: worker1UserId, action: 'NO_SHOW_CONTACT_ATTEMPT', entityType: 'Booking', entityId: activeBookingId },
      });
    }
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/no-show`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(BookingStatus.CANCELLED);

    const noShowLog = await prisma.auditLog.findFirst({
      where: { entityId: activeBookingId, action: 'WORKER_REPORTED_CUSTOMER_NO_SHOW' },
    });
    expect(noShowLog).not.toBeNull();
  });

  // -- 3. WORKER NO-SHOW REPORTING BY CUSTOMER --------------------------------
  it('customer reports worker no-show and triggers automatic reassignment', async () => {
    // Create a new ASSIGNED booking with worker1
    const noShowBk = await prisma.booking.create({
      data: {
        bookingReference: `FXK-BK-S22C-${suffix}`,
        customerId: custProfileId,
        addressId,
        status: BookingStatus.ASSIGNED,
        workerId: worker1ProfileId,
        totalPaise: 50000n,
        subtotalPaise: 50000n,
        discountPaise: 0n,
        taxPaise: 0n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });

    await prisma.auditLog.create({
      data: {
        actorId: worker1UserId,
        action: 'WORKER_DISPATCH_ASSIGNED',
        entityType: 'Booking',
        entityId: noShowBk.id,
        newState: { workerUserId: worker1UserId },
      },
    });

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${noShowBk.id}/worker-no-show`,
      headers: { authorization: `Bearer ${custToken}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.reassigned).toBe(true);
    // Reassigned to another available verified worker (not worker1)
    expect(data.assignedWorker.userId).toBeTruthy();
    expect(data.assignedWorker.userId).not.toBe(worker1UserId);

    // Cleanup
    await prisma.auditLog.deleteMany({ where: { entityId: noShowBk.id } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { id: noShowBk.id } });
  });

  // -- 4. CANCELLATION → AUTOMATIC REFUND & FINANCIAL LEDGER INTEGRATION -----
  it('cancelling a paid booking generates automated refund and creates financial ledger debit', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${paidBookingId}/cancel`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { reason: 'Change of schedule' },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.status).toBe(BookingStatus.CANCELLED);
    expect(data.refund).toBeDefined();
    expect(data.refund.amountPaise).toBe(149900);
    expect(data.refund.status).toBe('PROCESSED');

    // Real DB payment marked as REFUNDED
    const pay = await prisma.payment.findFirst({ where: { bookingId: paidBookingId } });
    expect(pay?.status).toBe(PaymentStatus.REFUNDED);

    // Real DB Financial Ledger entry
    const ledger = await prisma.financialLedger.findFirst({
      where: { bookingId: paidBookingId, entryType: 'DEBIT' },
    });
    expect(ledger).not.toBeNull();
  });
});
