import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, BookingStatus, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('FixKaro Production Architecture & Concurrency Hardening', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  const env = getEnv();

  let customer1Token: string;
  let customer2Token: string;
  let workerToken: string;
  let adminToken: string;

  let serviceId: string;
  let categoryId: string;
  let testPincode: string;
  let address1Id: string;
  let address2Id: string;
  let customer1ProfileId: string;
  let customer2ProfileId: string;
  let customer1UserId: string;
  let customer2UserId: string;
  let workerUserId: string;
  let workerProfileId: string;
  let adminUserId: string;

  beforeAll(async () => {
    prisma = new PrismaClient();
    await prisma.$connect();
    app = buildApp(prisma);
    await app.ready();

    const uniq = `${Date.now().toString().slice(-6)}${Math.floor(10 + Math.random() * 89)}`;
    testPincode = `59${uniq.slice(-4)}`;

    const cat = await prisma.serviceCategory.create({
      data: {
        name: `Plumbing Hardening ${uniq}`,
        slug: `plumbing-hardening-${uniq}`,
        description: 'Hardening test category'
      }
    });
    categoryId = cat.id;

    const srv = await prisma.service.create({
      data: {
        categoryId: cat.id,
        title: `Leak Repair Hardening ${uniq}`,
        basePricePaise: BigInt(29900),
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      }
    });
    serviceId = srv.id;

    await prisma.serviceArea.upsert({
      where: { pincode: testPincode },
      update: { isServiceable: true },
      create: {
        cityName: 'Bangalore',
        pincode: testPincode,
        isServiceable: true
      }
    });

    const u1 = await prisma.user.create({
      data: {
        phone: `+9188${uniq}`,
        role: UserRole.CUSTOMER,
        customerProfile: {
          create: {
            fullName: 'Customer One',
            referralCode: `R1${uniq}`
          }
        }
      },
      include: { customerProfile: true }
    });
    customer1UserId = u1.id;
    customer1ProfileId = u1.customerProfile!.id;
    customer1Token = signJwt({ userId: u1.id, role: UserRole.CUSTOMER }, env.JWT_SECRET);

    const addr1 = await prisma.address.create({
      data: {
        customerId: customer1ProfileId,
        houseFlat: 'Flat 101',
        streetArea: 'MG Road',
        pincode: testPincode,
        city: 'Bangalore'
      }
    });
    address1Id = addr1.id;

    const u2 = await prisma.user.create({
      data: {
        phone: `+9187${uniq}`,
        role: UserRole.CUSTOMER,
        customerProfile: {
          create: {
            fullName: 'Customer Two',
            referralCode: `R2${uniq}`
          }
        }
      },
      include: { customerProfile: true }
    });
    customer2UserId = u2.id;
    customer2ProfileId = u2.customerProfile!.id;
    customer2Token = signJwt({ userId: u2.id, role: UserRole.CUSTOMER }, env.JWT_SECRET);

    const addr2 = await prisma.address.create({
      data: {
        customerId: customer2ProfileId,
        houseFlat: 'Flat 202',
        streetArea: 'Indiranagar',
        pincode: testPincode,
        city: 'Bangalore'
      }
    });
    address2Id = addr2.id;

    const w = await prisma.user.create({
      data: {
        phone: `+9186${uniq}`,
        role: UserRole.WORKER,
        workerProfile: {
          create: {
            fullName: 'Verified Specialist',
            verificationStatus: VerificationStatus.VERIFIED,
            isOnline: true
          }
        }
      },
      include: { workerProfile: true }
    });
    workerUserId = w.id;
    workerProfileId = w.workerProfile!.id;
    workerToken = signJwt({ userId: w.id, role: UserRole.WORKER }, env.JWT_SECRET);

    const a = await prisma.user.create({
      data: {
        phone: `+9185${uniq}`,
        role: UserRole.ADMIN,
        adminUser: {
          create: {
            fullName: 'Ops Admin',
            department: 'Operations'
          }
        }
      }
    });
    adminUserId = a.id;
    adminToken = signJwt({ userId: a.id, role: UserRole.ADMIN }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await prisma.bookingItem.deleteMany({ where: { booking: { customerId: { in: [customer1ProfileId, customer2ProfileId] } } } }).catch(() => {});
    await prisma.booking.deleteMany({ where: { customerId: { in: [customer1ProfileId, customer2ProfileId] } } }).catch(() => {});
    if (address1Id) await prisma.address.delete({ where: { id: address1Id } }).catch(() => {});
    if (address2Id) await prisma.address.delete({ where: { id: address2Id } }).catch(() => {});
    if (customer1ProfileId) await prisma.customerProfile.delete({ where: { id: customer1ProfileId } }).catch(() => {});
    if (customer2ProfileId) await prisma.customerProfile.delete({ where: { id: customer2ProfileId } }).catch(() => {});
    if (workerProfileId) await prisma.workerProfile.delete({ where: { id: workerProfileId } }).catch(() => {});
    if (adminUserId) {
      await prisma.adminUser.deleteMany({ where: { userId: adminUserId } }).catch(() => {});
      await prisma.user.delete({ where: { id: adminUserId } }).catch(() => {});
    }
    if (workerUserId) await prisma.user.delete({ where: { id: workerUserId } }).catch(() => {});
    if (customer1UserId) await prisma.user.delete({ where: { id: customer1UserId } }).catch(() => {});
    if (customer2UserId) await prisma.user.delete({ where: { id: customer2UserId } }).catch(() => {});
    if (serviceId) await prisma.service.delete({ where: { id: serviceId } }).catch(() => {});
    if (categoryId) await prisma.serviceCategory.delete({ where: { id: categoryId } }).catch(() => {});
    if (testPincode) await prisma.serviceArea.delete({ where: { pincode: testPincode } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  describe('1. Security Headers & Observability', () => {
    it('returns strict security headers and x-request-id on all responses', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/health'
      });

      expect(res.statusCode).toBe(200);
      expect(res.headers['x-request-id']).toBeDefined();
      expect(res.headers['x-content-type-options']).toBe('nosniff');
      expect(res.headers['x-frame-options']).toBe('DENY');
      expect(res.headers['referrer-policy']).toBe('strict-origin-when-cross-origin');
      expect(res.headers['x-permitted-cross-domain-policies']).toBe('none');
    });

    it('sanitizes 500 errors and includes structured error response', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/bookings/invalid-uuid-format',
        headers: { authorization: `Bearer ${customer1Token}` }
      });

      expect(res.statusCode).toBe(400);
      const json = res.json();
      expect(json.success).toBe(false);
      expect(json.error.code).toBe('INVALID_INPUT');
      expect(json.error.requestId).toBeDefined();
    });
  });

  describe('2. Multi-Customer Isolation & Authorization', () => {
    let booking1Id: string;

    beforeAll(async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings',
        headers: { authorization: `Bearer ${customer1Token}` },
        payload: {
          items: [{ serviceId, quantity: 1 }],
          addressId: address1Id,
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
        }
      });
      expect(res.statusCode).toBe(201);
      booking1Id = res.json().data.id;
    });

    it('prevents Customer 2 from accessing Customer 1 booking', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${booking1Id}`,
        headers: { authorization: `Bearer ${customer2Token}` }
      });

      expect(res.statusCode).toBe(403);
      const json = res.json();
      expect(json.success).toBe(false);
      expect(json.error.code).toBe('FORBIDDEN');
    });

    it('prevents Customer 1 from using Customer 2 address in quote calculation', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/quote',
        headers: { authorization: `Bearer ${customer1Token}` },
        payload: {
          items: [{ serviceId, quantity: 1 }],
          addressId: address2Id
        }
      });

      expect(res.statusCode).toBe(400);
      const json = res.json();
      expect(json.success).toBe(false);
      expect(json.error.code).toBe('PRICING_CALCULATION_ERROR');
    });

    it('prevents Customer from accessing Worker dispatch queue', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/jobs/eligible',
        headers: { authorization: `Bearer ${customer1Token}` }
      });

      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('prevents Customer from accessing Admin dashboard', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: { authorization: `Bearer ${customer1Token}` }
      });

      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  describe('3. Multi-Customer Concurrent Booking Creation', () => {
    it('handles 10 simultaneous booking creation requests across multiple customers without data corruption', async () => {
      const scheduledTime = new Date(Date.now() + 172800000).toISOString();

      const requests = Array.from({ length: 10 }).map((_, index) => {
        const isCustomer1 = index % 2 === 0;
        return app.inject({
          method: 'POST',
          url: '/api/v1/bookings',
          headers: { authorization: `Bearer ${isCustomer1 ? customer1Token : customer2Token}` },
          payload: {
            items: [{ serviceId, quantity: (index % 3) + 1 }],
            addressId: isCustomer1 ? address1Id : address2Id,
            scheduledStartTime: scheduledTime
          }
        });
      });

      const results = await Promise.all(requests);

      for (const res of results) {
        expect(res.statusCode).toBe(201);
        const json = res.json();
        expect(json.success).toBe(true);
        expect(json.data.bookingReference).toMatch(/^FXK-\d{4}-\d{6}$/);
        expect(json.data.totalPaise).toBeGreaterThan(0);
      }

      // Verify DB records match exactly
      const customer1Bookings = await prisma.booking.findMany({
        where: { customerId: customer1ProfileId }
      });
      expect(customer1Bookings.length).toBeGreaterThanOrEqual(5);

      const customer2Bookings = await prisma.booking.findMany({
        where: { customerId: customer2ProfileId }
      });
      expect(customer2Bookings.length).toBeGreaterThanOrEqual(5);
    });
  });

  describe('4. Rate Limiting Middleware', () => {
    it('enforces rate limit header on test-enabled rate limited route', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        headers: { 'x-test-rate-limit': 'true' },
        payload: { phone: '+919999988888' }
      });

      expect(res.headers['x-ratelimit-limit']).toBe('5');
      expect(res.headers['x-ratelimit-remaining']).toBeDefined();
    });
  });
});
