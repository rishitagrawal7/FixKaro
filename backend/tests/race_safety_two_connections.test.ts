import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient, BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { claimedJobIds } from '../src/controllers/worker.controller.js';
import crypto from 'crypto';

describe('Race safety: Job accept via two separate DB connections with FOR UPDATE lock', () => {
  let prisma1: PrismaClient;
  let prisma2: PrismaClient;

  let customerUser: any;
  let customerProfile: any;
  let worker1User: any;
  let worker2User: any;
  let testAddress: any;
  let raceBooking: any;

  beforeAll(async () => {
    prisma1 = new PrismaClient();
    prisma2 = new PrismaClient();
    await prisma1.$connect();
    await prisma2.$connect();

    const timestamp = Date.now().toString().slice(-6);
    const custPhone = `+9199991${timestamp}`;
    const work1Phone = `+9199992${timestamp}`;
    const work2Phone = `+9199993${timestamp}`;

    customerUser = await prisma1.user.create({
      data: {
        phone: custPhone,
        role: UserRole.CUSTOMER,
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Race Safety Customer',
            referralCode: `RCST${timestamp}`
          }
        }
      },
      include: { customerProfile: true }
    });
    customerProfile = customerUser.customerProfile;

    testAddress = await prisma1.address.create({
      data: {
        customerId: customerProfile.id,
        houseFlat: '101',
        streetArea: 'Race Avenue',
        city: 'Bengaluru',
        state: 'Karnataka',
        pincode: '560001',
        label: 'HOME',
        isDefault: true
      }
    });

    worker1User = await prisma1.user.create({
      data: {
        phone: work1Phone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Worker Concurrency A',
            verificationStatus: VerificationStatus.VERIFIED,
            isOnline: true,
            accountStatus: 'ACTIVE'
          }
        }
      },
      include: { workerProfile: true }
    });

    worker2User = await prisma1.user.create({
      data: {
        phone: work2Phone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Worker Concurrency B',
            verificationStatus: VerificationStatus.VERIFIED,
            isOnline: true,
            accountStatus: 'ACTIVE'
          }
        }
      },
      include: { workerProfile: true }
    });

    raceBooking = await prisma1.booking.create({
      data: {
        bookingReference: `BK-RACE-${timestamp}`,
        customerId: customerProfile.id,
        addressId: testAddress.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(50000),
        totalPaise: BigInt(50000)
      }
    });
  });

  afterAll(async () => {
    if (raceBooking?.id) {
      await prisma1.auditLog.deleteMany({ where: { entityId: raceBooking.id } }).catch(() => {});
      await prisma1.booking.deleteMany({ where: { id: raceBooking.id } }).catch(() => {});
    }
    if (testAddress?.id) {
      await prisma1.address.deleteMany({ where: { id: testAddress.id } }).catch(() => {});
    }
    const uIds = [customerUser?.id, worker1User?.id, worker2User?.id].filter(Boolean);
    if (uIds.length > 0) {
      await prisma1.workerProfile.deleteMany({ where: { userId: { in: uIds } } }).catch(() => {});
      await prisma1.customerProfile.deleteMany({ where: { userId: { in: uIds } } }).catch(() => {});
      await prisma1.user.deleteMany({ where: { id: { in: uIds } } }).catch(() => {});
    }
    await prisma1.$disconnect();
    await prisma2.$disconnect();
  });

  it('guarantees race safety across two distinct DB connections via DB FOR UPDATE lock and status check', async () => {
    claimedJobIds.clear();

    const acceptViaConnection = async (client: PrismaClient, workerUserId: string) => {
      return client.$transaction(async (tx) => {
        await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${raceBooking.id}::uuid FOR UPDATE`;

        const current = await tx.booking.findUnique({
          where: { id: raceBooking.id }
        });

        if (!current) throw new Error('BOOKING_NOT_FOUND');
        if (current.status === BookingStatus.ASSIGNED) {
          throw new Error('JOB_ALREADY_CLAIMED');
        }
        if (current.status !== BookingStatus.CONFIRMED && current.status !== BookingStatus.ASSIGNING_WORKER) {
          throw new Error(`INVALID_BOOKING_STATE:${current.status}`);
        }

        const updated = await tx.booking.update({
          where: { id: raceBooking.id },
          data: { status: BookingStatus.ASSIGNED }
        });

        await tx.auditLog.create({
          data: {
            actorId: workerUserId,
            action: 'WORKER_ACCEPTED_JOB',
            entityType: 'Booking',
            entityId: raceBooking.id,
            oldState: { status: current.status },
            newState: { status: BookingStatus.ASSIGNED, workerUserId }
          }
        });

        return updated;
      });
    };

    const results = await Promise.allSettled([
      acceptViaConnection(prisma1, worker1User.id),
      acceptViaConnection(prisma2, worker2User.id)
    ]);

    const fulfilled = results.filter((r) => r.status === 'fulfilled');
    const rejected = results.filter((r) => r.status === 'rejected');

    expect(fulfilled.length).toBe(1);
    expect(rejected.length).toBe(1);

    const winningBooking = (fulfilled[0] as PromiseFulfilledResult<any>).value;
    expect(winningBooking.status).toBe(BookingStatus.ASSIGNED);

    const losingError = (rejected[0] as PromiseRejectedResult).reason;
    expect(losingError.message).toBe('JOB_ALREADY_CLAIMED');

    const finalDbState = await prisma1.booking.findUnique({ where: { id: raceBooking.id } });
    expect(finalDbState?.status).toBe(BookingStatus.ASSIGNED);

    const assignmentAuditLogs = await prisma1.auditLog.findMany({
      where: {
        entityId: raceBooking.id,
        action: 'WORKER_ACCEPTED_JOB'
      }
    });
    expect(assignmentAuditLogs.length).toBe(1);
  });
});
