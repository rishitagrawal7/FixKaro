import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { PrismaClient, UserRole, BookingStatus, PaymentStatus } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

describe('Item 7: Database-Enforced Parallel Refund Protection Across Separate Connections', () => {
  let appA: FastifyInstance;
  let appB: FastifyInstance;
  let prismaA: PrismaClient;
  let prismaB: PrismaClient;
  const env = getEnv();

  const customerPhone = '+919988771199';
  let customerId: string;
  let customerToken: string;
  let testBookingId: string;
  let testPaymentId: string;

  beforeAll(async () => {
    prismaA = new PrismaClient();
    prismaB = new PrismaClient();

    appA = await buildApp(prismaA);
    appB = await buildApp(prismaB);
    await appA.ready();
    await appB.ready();

    // Clean up previous records if any
    const existingUser = await prismaA.user.findUnique({
      where: { phone: customerPhone },
      include: { customerProfile: true }
    });
    if (existingUser) {
      const pId = existingUser.customerProfile?.id;
      if (pId) {
        await prismaA.paymentRefund.deleteMany({ where: { customerId: pId } });
        await prismaA.payment.deleteMany({ where: { booking: { customerId: pId } } });
        await prismaA.booking.deleteMany({ where: { customerId: pId } });
        await prismaA.address.deleteMany({ where: { customerId: pId } });
      }
      await prismaA.user.delete({ where: { id: existingUser.id } });
    }

    // Create customer
    const user = await prismaA.user.create({
      data: {
        phone: customerPhone,
        role: UserRole.CUSTOMER,
        customerProfile: {
          create: { fullName: 'Refund Race Customer', referralCode: 'RACE123' }
        }
      },
      include: { customerProfile: true }
    });
    customerId = user.id;
    customerToken = signJwt({ userId: customerId, role: 'CUSTOMER' }, env.JWT_SECRET, 900);

    const address = await prismaA.address.create({
      data: {
        customerId: user.customerProfile!.id,
        label: 'HOME',
        houseFlat: '101',
        streetArea: '123 Market Rd',
        city: 'Patna',
        pincode: '800001'
      }
    });

    // Create booking
    const booking = await prismaA.booking.create({
      data: {
        bookingReference: `REF-${Date.now()}`,
        customerId: user.customerProfile!.id,
        addressId: address.id,
        scheduledStartTime: new Date(Date.now() + 86400000),
        scheduledEndTime: new Date(Date.now() + 90000000),
        status: BookingStatus.CONFIRMED,
        subtotalPaise: 10000n,
        totalPaise: 10000n,
        cancellationFeePaise: 9900n
      }
    });
    testBookingId = booking.id;

    // Create captured payment
    const payment = await prismaA.payment.create({
      data: {
        bookingId: testBookingId,
        gatewayOrderId: `order_${Date.now()}`,
        gatewayPaymentId: `pay_test_${Date.now()}`,
        amountPaise: 10000n,
        status: PaymentStatus.CAPTURED,
        gateway: 'RAZORPAY'
      }
    });
    testPaymentId = payment.id;
  });

  afterAll(async () => {
    if (testBookingId) {
      await prismaA.paymentRefund.deleteMany({ where: { bookingId: testBookingId } });
      await prismaA.financialLedger.deleteMany({ where: { bookingId: testBookingId } }).catch(() => {});
      await prismaA.payment.deleteMany({ where: { bookingId: testBookingId } });
      await prismaA.booking.deleteMany({ where: { id: testBookingId } });
    }
    if (customerId) {
      await prismaA.address.deleteMany({ where: { customer: { userId: customerId } } }).catch(() => {});
      await prismaA.user.deleteMany({ where: { id: customerId } });
    }
    await appA.close();
    await appB.close();
    await prismaA.$disconnect();
    await prismaB.$disconnect();
  });

  it('two parallel refunds across separate Fastify apps and DB connections produce exactly one refund', async () => {
    // Both apps run in separate memory contexts with independent Prisma connections
    const [resA, resB] = await Promise.all([
      appA.inject({
        method: 'POST',
        url: '/api/v1/payments/refund',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: {
          bookingId: testBookingId,
          amountPaise: 10000,
          reason: 'Duplicate parallel refund test from connection A'
        }
      }),
      appB.inject({
        method: 'POST',
        url: '/api/v1/payments/refund',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: {
          bookingId: testBookingId,
          amountPaise: 10000,
          reason: 'Duplicate parallel refund test from connection B'
        }
      })
    ]);

    const statuses = [resA.statusCode, resB.statusCode];

    // Exactly one must succeed (200), and the second must be rejected (400 or 409)
    expect(statuses).toContain(200);
    const rejectedStatus = resA.statusCode === 200 ? resB.statusCode : resA.statusCode;
    expect([400, 409]).toContain(rejectedStatus);

    const rejectedRes = resA.statusCode === 200 ? resB : resA;
    const rejectedBody = rejectedRes.json();
    expect(rejectedBody.success).toBe(false);
    expect(['INVALID_REFUND_AMOUNT', 'CONCURRENT_REFUND_IN_PROGRESS', 'NO_CAPTURED_PAYMENT']).toContain(rejectedBody.error.code);

    // DB Verification: Query via clean prisma connection to ensure exactly 1 refund record was persisted
    const refundsInDb = await prismaA.paymentRefund.findMany({
      where: {
        bookingId: testBookingId,
        status: { in: ['PROCESSED', 'PENDING'] }
      }
    });

    expect(refundsInDb.length).toBe(1);
    expect(refundsInDb[0].amountPaise).toBe(10000n);
  });
});
