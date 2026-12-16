import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { buildApp } from '../src/app.js';
import { uniquePhone, uniqueCode, cleanupCreatedPhones } from './helpers/unique-values.js';

const prisma = new PrismaClient();
const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_change_me_in_production_min_32_chars';

let app: any;
let customerAccessToken: string;
let customerUserId: string;
let customerProfileId: string;
let completedBookingId: string;

function makeJwt(userId: string, role: string = 'CUSTOMER') {
  return signJwt({ userId, role }, JWT_SECRET, 3600);
}

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  const phone = uniquePhone();
  const user = await prisma.user.create({
    data: {
      phone,
      role: 'CUSTOMER',
      isActive: true,
      customerProfile: {
        create: {
          fullName: 'Batch 3A Customer',
          referralCode: uniqueCode('B3A'),
        },
      },
    },
    include: { customerProfile: true },
  });
  customerUserId = user.id;
  customerProfileId = user.customerProfile!.id;
  customerAccessToken = makeJwt(customerUserId);

  const serviceArea = await prisma.serviceArea.findFirst({ where: { isServiceable: true } });
  const service = await prisma.service.findFirst({ where: { isActive: true } });

  if (serviceArea && service) {
    const address = await prisma.address.create({
      data: {
        customerId: customerProfileId,
        label: 'HOME',
        houseFlat: '303',
        streetArea: 'Park Lane',
        city: 'Mumbai',
        pincode: serviceArea.pincode,
      },
    });

    // Create 3 bookings: 1 completed, 2 confirmed
    const b1 = await prisma.booking.create({
      data: {
        bookingReference: `BK-3A1-${Date.now()}`,
        customerId: customerProfileId,
        addressId: address.id,
        status: 'COMPLETED',
        scheduledStartTime: new Date(Date.now() - 5 * 86400000),
        scheduledEndTime: new Date(Date.now() - 5 * 86400000 + 7200000),
        subtotalPaise: BigInt(45000),
        totalPaise: BigInt(45000),
        cancellationFeePaise: BigInt(9900),
      },
    });
    completedBookingId = b1.id;

    await prisma.booking.create({
      data: {
        bookingReference: `BK-3A2-${Date.now()}`,
        customerId: customerProfileId,
        addressId: address.id,
        status: 'CONFIRMED',
        scheduledStartTime: new Date(Date.now() + 86400000),
        scheduledEndTime: new Date(Date.now() + 86400000 + 7200000),
        subtotalPaise: BigInt(60000),
        totalPaise: BigInt(60000),
        cancellationFeePaise: BigInt(9900),
      },
    });

    await prisma.booking.create({
      data: {
        bookingReference: `BK-3A3-${Date.now()}`,
        customerId: customerProfileId,
        addressId: address.id,
        status: 'CONFIRMED',
        scheduledStartTime: new Date(Date.now() + 2 * 86400000),
        scheduledEndTime: new Date(Date.now() + 2 * 86400000 + 7200000),
        subtotalPaise: BigInt(75000),
        totalPaise: BigInt(75000),
        cancellationFeePaise: BigInt(9900),
      },
    });
  }
});

afterAll(async () => {
  await prisma.warrantyClaim.deleteMany({ where: { booking: { customerId: customerProfileId } } }).catch(() => {});
  await prisma.booking.deleteMany({ where: { customerId: customerProfileId } }).catch(() => {});
  await prisma.address.deleteMany({ where: { customerId: customerProfileId } }).catch(() => {});
  await prisma.user.deleteMany({ where: { id: customerUserId } }).catch(() => {});
  await app.close();
  await cleanupCreatedPhones(prisma);
  await prisma.$disconnect();
});

describe('Batch 3A — Bookings Pagination API (5.1)', () => {
  it('GET /api/v1/bookings supports pagination params and returns metadata', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/bookings?page=1&limit=2',
      headers: { authorization: `Bearer ${customerAccessToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    expect(body.data.length).toBeLessThanOrEqual(2);

    expect(body.pagination).toBeDefined();
    expect(body.pagination.page).toBe(1);
    expect(body.pagination.limit).toBe(2);
    expect(body.pagination.total).toBeGreaterThanOrEqual(3);
    expect(body.pagination.hasMore).toBe(true);
  });

  it('GET /api/v1/bookings?status=COMPLETED filters by completed status', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/bookings?status=COMPLETED',
      headers: { authorization: `Bearer ${customerAccessToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.every((b: any) => b.status === 'COMPLETED')).toBe(true);
  });
});

describe('Batch 3A — Warranty Eligibility & Claims (6.2)', () => {
  it('GET /api/v1/bookings/:id/warranty-eligibility verifies 30-day warranty for completed booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${completedBookingId}/warranty-eligibility`,
      headers: { authorization: `Bearer ${customerAccessToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.isEligible).toBe(true);
    expect(body.data.daysRemaining).toBeGreaterThan(0);
  });

  it('POST /api/v1/customer/warranty-claims successfully registers rework claim', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/warranty-claims',
      headers: { authorization: `Bearer ${customerAccessToken}`, 'content-type': 'application/json' },
      payload: JSON.stringify({
        bookingId: completedBookingId,
        issueCategory: 'WORK_QUALITY_DEFECT',
        description: 'Plumbing leak started dripping again from the repaired connector.',
      }),
    });

    expect([200, 201]).toContain(res.statusCode);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();
  });
});
