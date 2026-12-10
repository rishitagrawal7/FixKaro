import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { buildApp } from '../src/app.js';

const prisma = new PrismaClient();
const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_change_me_in_production_min_32_chars';

let app: any;
let customerAccessToken: string;
let customerUserId: string;
let profileId: string;
let activeBookingCustomerToken: string;
let activeBookingCustomerUserId: string;

function makeJwt(userId: string, role: string = 'CUSTOMER') {
  return signJwt({ userId, role }, JWT_SECRET, 3600);
}

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  const phone = `+91999${Date.now().toString().slice(-7)}`;
  const user = await prisma.user.create({
    data: {
      phone,
      role: 'CUSTOMER',
      isActive: true,
      customerProfile: {
        create: {
          fullName: 'Batch2 Delete Test',
          referralCode: `B2DEL${Date.now().toString(36).toUpperCase().slice(-5)}`,
        },
      },
    },
    include: { customerProfile: true },
  });
  customerUserId = user.id;
  profileId = user.customerProfile!.id;
  customerAccessToken = makeJwt(customerUserId);

  const phone2 = `+91888${Date.now().toString().slice(-7)}`;
  const user2 = await prisma.user.create({
    data: {
      phone: phone2,
      role: 'CUSTOMER',
      isActive: true,
      customerProfile: {
        create: {
          fullName: 'Batch2 Active Booking User',
          referralCode: `B2ACT${Date.now().toString(36).toUpperCase().slice(-5)}`,
        },
      },
    },
    include: { customerProfile: true },
  });
  activeBookingCustomerUserId = user2.id;
  activeBookingCustomerToken = makeJwt(activeBookingCustomerUserId);

  const serviceArea = await prisma.serviceArea.findFirst({ where: { isServiceable: true } });
  const service = await prisma.service.findFirst({ where: { isActive: true } });

  if (serviceArea && service && user2.customerProfile) {
    const address = await prisma.address.create({
      data: {
        customerId: user2.customerProfile.id,
        label: 'HOME',
        houseFlat: '101',
        streetArea: 'Test St',
        city: 'Mumbai',
        pincode: serviceArea.pincode,
      },
    });

    await prisma.booking.create({
      data: {
        bookingReference: `BK-${Date.now()}`,
        customerId: user2.customerProfile.id,
        addressId: address.id,
        status: 'ASSIGNED',
        scheduledStartTime: new Date(Date.now() + 86400000),
        scheduledEndTime: new Date(Date.now() + 86400000 + 7200000),
        subtotalPaise: BigInt(50000),
        totalPaise: BigInt(50000),
        cancellationFeePaise: BigInt(9900),
      },
    });
  }
});

afterAll(async () => {
  await prisma.booking.deleteMany({ where: { customer: { userId: { in: [customerUserId, activeBookingCustomerUserId].filter(Boolean) } } } }).catch(() => {});
  await prisma.address.deleteMany({ where: { customer: { userId: { in: [customerUserId, activeBookingCustomerUserId].filter(Boolean) } } } }).catch(() => {});
  await prisma.user.deleteMany({ where: { id: { in: [customerUserId, activeBookingCustomerUserId].filter(Boolean) } } }).catch(() => {});
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 2 — Account Deletion (1.4)', () => {
  it('DELETE /api/v1/profile returns 401 without token', async () => {
    const res = await app.inject({ method: 'DELETE', url: '/api/v1/profile' });
    expect(res.statusCode).toBe(401);
  });

  it('DELETE /api/v1/profile blocks deletion when active bookings exist', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${activeBookingCustomerToken}` },
    });
    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('ACTIVE_BOOKINGS_EXIST');
  });

  it('DELETE /api/v1/profile succeeds and revokes all refresh tokens for eligible customer', async () => {
    await prisma.refreshToken.create({
      data: {
        userId: customerUserId,
        tokenHash: 'hash-test-refresh-token-batch2',
        expiresAt: new Date(Date.now() + 86400000),
        isRevoked: false,
      },
    });

    const res = await app.inject({
      method: 'DELETE',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${customerAccessToken}` },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);

    const tokens = await prisma.refreshToken.findMany({ where: { userId: customerUserId } });
    expect(tokens.every((t: any) => t.isRevoked)).toBe(true);

    const user = await prisma.user.findUnique({ where: { id: customerUserId } });
    expect(user?.isActive).toBe(false);
  });

  it('POST /api/v1/profile/account/delete is also a valid alias', async () => {
    const phone = `+91777${Date.now().toString().slice(-7)}`;
    const user = await prisma.user.create({
      data: {
        phone,
        role: 'CUSTOMER',
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Batch2 Post Delete Test',
            referralCode: `B2PDL${Date.now().toString(36).toUpperCase().slice(-5)}`,
          },
        },
      },
    });
    const token = makeJwt(user.id);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/profile/account/delete',
      headers: { authorization: `Bearer ${token}` },
    });
    expect([200, 400]).toContain(res.statusCode);
    await prisma.user.deleteMany({ where: { id: user.id } }).catch(() => {});
  });
});

describe('Batch 2 — Profile Phone Read-Only (1.3)', () => {
  it('PATCH /api/v1/profile does not update phone on User table', async () => {
    const originalPhone = `+91666${Date.now().toString().slice(-7)}`;
    const user = await prisma.user.create({
      data: {
        phone: originalPhone,
        role: 'CUSTOMER',
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Phone Test User',
            referralCode: `B2PHN${Date.now().toString(36).toUpperCase().slice(-5)}`,
          },
        },
      },
    });
    const token = makeJwt(user.id);

    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      payload: JSON.stringify({ name: 'Updated Name', phone: '+91 11111 11111' }),
    });

    expect([200, 201]).toContain(res.statusCode);

    const updatedUser = await prisma.user.findUnique({ where: { id: user.id } });
    expect(updatedUser?.phone).toBe(originalPhone);

    await prisma.user.deleteMany({ where: { id: user.id } }).catch(() => {});
  });
});
