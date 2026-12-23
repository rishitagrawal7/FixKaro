import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, BookingStatus, VerificationStatus, CouponType } from '@prisma/client';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { createGracefulShutdown } from '../src/server.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv, setEnvForTesting, resetEnvForTesting } from '../src/config/env.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('Load Race Conditions & Resilience (Real DB)', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  let serviceId: string;
  let customerUserId: string;
  let customerProfileId: string;
  let addressId: string;
  let customerToken: string;
  const workerUserIds: string[] = [];
  const workerProfileIds: string[] = [];
  const workerTokens: string[] = [];
  const createdBookingIds: string[] = [];
  const createdCouponIds: string[] = [];

  let createdServiceId: string | null = null;
  let createdCategoryId: string | null = null;
  let racePincode = '';

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    await prisma.$connect();

    const tag = `${Date.now().toString().slice(-4)}${Math.floor(Math.random() * 10)}`;
    // Its own service: one left by another test may not be bookable, which made these races flaky
    let svc: Awaited<ReturnType<typeof prisma.service.create>> | null = null;
    {
      const cat = await prisma.serviceCategory.create({
        data: { name: `Race Cat ${tag}`, slug: `race-cat-${tag}`, isActive: true },
      });
      createdCategoryId = cat.id;
      svc = await prisma.service.create({
        data: {
          categoryId: cat.id,
          title: `Race Service ${tag}`,
          basePricePaise: BigInt(59900),
          taxRateBasisPoints: 0,
        },
      });
      createdServiceId = svc.id;
    }
    serviceId = svc.id;
    // Its own serviceable pincode: another test may switch 474001 off
    racePincode = `7${tag.padStart(5, '0').slice(-5)}`;
    await prisma.serviceArea.upsert({
      where: { pincode: racePincode },
      update: { isEnabled: true, isServiceable: true, isPaused: false, capacityPerSlot: 100 },
      create: { pincode: racePincode, cityName: 'Gwalior', areaName: 'Race', capacityPerSlot: 100 },
    });

    const custUser = await prisma.user.create({
      data: { phone: `+9194400${String(tag).padStart(5, '0')}`, role: 'CUSTOMER', isActive: true },
    });
    customerUserId = custUser.id;
    const custProf = await prisma.customerProfile.create({
      data: { userId: customerUserId, fullName: 'Race Customer', referralCode: `RC${tag}` },
    });
    customerProfileId = custProf.id;
    const addr = await prisma.address.create({
      data: {
        customerId: customerProfileId,
        label: 'HOME',
        houseFlat: '10A',
        streetArea: 'Race Road',
        city: 'Gwalior',
        state: 'MP',
        pincode: racePincode,
        latitude: 26.2183,
        longitude: 78.1828,
      },
    });
    addressId = addr.id;

    const secret = getEnv().JWT_SECRET;
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, secret, 3600);

    // Create 20 verified online workers for job-accept race
    for (let i = 0; i < 20; i++) {
      const wu = await prisma.user.create({
        data: { phone: `+91955${String(i).padStart(2, '0')}${String(tag).padStart(5, '0')}`, role: 'WORKER', isActive: true },
      });
      const wp = await prisma.workerProfile.create({
        data: {
          userId: wu.id,
          fullName: `Race Worker ${i}`,
          city: 'Gwalior',
          pincode: racePincode,
          verificationStatus: VerificationStatus.VERIFIED,
          isOnline: true,
          accountStatus: 'ACTIVE',
          isTestAccount: true,
          maxConcurrentJobs: 5,
        },
      });
      workerUserIds.push(wu.id);
      workerProfileIds.push(wp.id);
      workerTokens.push(signJwt({ userId: wu.id, role: 'WORKER' }, secret, 3600));
    }

    app = buildApp(prisma as any);
    await app.ready();
  });

  afterAll(async () => {
    if (createdBookingIds.length > 0) {
      await prisma.couponRedemption.deleteMany({ where: { bookingId: { in: createdBookingIds } } }).catch(() => {});
      await prisma.payment.deleteMany({ where: { bookingId: { in: createdBookingIds } } }).catch(() => {});
      await prisma.bookingItem.deleteMany({ where: { bookingId: { in: createdBookingIds } } }).catch(() => {});
      await prisma.booking.deleteMany({ where: { id: { in: createdBookingIds } } }).catch(() => {});
    }
    if (createdCouponIds.length > 0) {
      await prisma.coupon.deleteMany({ where: { id: { in: createdCouponIds } } }).catch(() => {});
    }
    await prisma.address.deleteMany({ where: { id: addressId } }).catch(() => {});
    await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { id: { in: workerProfileIds } } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [customerUserId, ...workerUserIds] } } }).catch(() => {});
    if (racePincode) await prisma.serviceArea.deleteMany({ where: { pincode: racePincode } }).catch(() => {});
    if (createdServiceId) await prisma.service.deleteMany({ where: { id: createdServiceId } }).catch(() => {});
    if (createdCategoryId) await prisma.serviceCategory.deleteMany({ where: { id: createdCategoryId } }).catch(() => {});
    await app?.close();
    await prisma.$disconnect();
  });

  it('Race 1: 20 workers accept the same job concurrently — exactly 1 wins', async () => {
    const b = await prisma.booking.create({
      data: {
        bookingReference: `RC-${Date.now().toString().slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(59900),
        totalPaise: BigInt(59900),
        isTestBooking: true,
      },
    });
    createdBookingIds.push(b.id);

    const results = await Promise.all(
      workerTokens.map((tok) =>
        app.inject({
          method: 'POST',
          url: `/api/v1/worker/jobs/${b.id}/accept`,
          headers: { authorization: `Bearer ${tok}` },
        })
      )
    );

    const successes = results.filter((r) => r.statusCode >= 200 && r.statusCode < 300);
    const failures = results.filter((r) => r.statusCode >= 400);
    expect(successes.length).toBe(1);
    expect(failures.length).toBe(19);

    const dbBooking = await prisma.booking.findUnique({ where: { id: b.id } });
    expect(dbBooking?.status).toBe(BookingStatus.ASSIGNED);
    expect(dbBooking?.workerId).toBeTruthy();
  });

  it('Race 2: 2 concurrent payments for one booking — at most 1 captured payment', async () => {
    const b = await prisma.booking.create({
      data: {
        bookingReference: `RP-${Date.now().toString().slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CREATED,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(59900),
        totalPaise: BigInt(59900),
        isTestBooking: true,
      },
    });
    createdBookingIds.push(b.id);

    const ordRes = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/create-order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: b.id },
    });
    expect(ordRes.statusCode).toBe(200);
    const orderId = ordRes.json().data.gatewayOrderId;
    const paymentId = `pay_race_${Date.now()}`;
    const sig = crypto
      .createHmac('sha256', getEnv().RAZORPAY_KEY_SECRET)
      .update(`${orderId}|${paymentId}`)
      .digest('hex');

    const [v1, v2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { razorpayOrderId: orderId, razorpayPaymentId: paymentId, razorpaySignature: sig },
      }),
      app.inject({
        method: 'POST',
        url: '/api/v1/payments/verify',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { razorpayOrderId: orderId, razorpayPaymentId: `${paymentId}_2`, razorpaySignature: crypto.createHmac('sha256', getEnv().RAZORPAY_KEY_SECRET).update(`${orderId}|${paymentId}_2`).digest('hex') },
      }),
    ]);

    expect([v1.statusCode, v2.statusCode].some((c) => c === 200)).toBe(true);
    const capturedCount = await prisma.payment.count({ where: { bookingId: b.id, status: 'CAPTURED' } });
    expect(capturedCount).toBe(1);
  });

  it('Race 3: double cancel concurrently — exactly 1 succeeds', async () => {
    const b = await prisma.booking.create({
      data: {
        bookingReference: `RX-${Date.now().toString().slice(-6)}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(Date.now() + 7200000),
        scheduledEndTime: new Date(Date.now() + 10800000),
        subtotalPaise: BigInt(59900),
        totalPaise: BigInt(59900),
        isTestBooking: true,
      },
    });
    createdBookingIds.push(b.id);

    const [c1, c2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: `/api/v1/bookings/${b.id}/cancel`,
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { reason: 'Change of plans 1' },
      }),
      app.inject({
        method: 'POST',
        url: `/api/v1/bookings/${b.id}/cancel`,
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { reason: 'Change of plans 2' },
      }),
    ]);

    const okCount = [c1, c2].filter((r) => r.statusCode >= 200 && r.statusCode < 300).length;
    const errCount = [c1, c2].filter((r) => r.statusCode >= 400).length;
    expect(okCount).toBe(1);
    expect(errCount).toBe(1);
  });

  it('Race 4: coupon totalLimit=1 under 5 concurrent bookings — at most 1 redemption', async () => {
    const code = `RACE1_${Date.now().toString().slice(-5)}`;
    const coupon = await prisma.coupon.create({
      data: {
        code,
        title: 'Race Coupon',
        description: 'Single use race test',
        type: CouponType.FLAT,
        valuePaise: 5000,
        minOrderPaise: 10000,
        totalLimit: 1,
        perUserLimit: 5,
        status: 'ACTIVE',
      },
    });
    createdCouponIds.push(coupon.id);

    const start = new Date(Date.now() + 86400000).toISOString();
    const responses = await Promise.all(
      Array.from({ length: 5 }, (_, i) =>
        app.inject({
          method: 'POST',
          url: '/api/v1/bookings',
          headers: { authorization: `Bearer ${customerToken}`, 'idempotency-key': `race-cpn-${Date.now()}-${i}` },
          payload: {
            addressId,
            scheduledStartTime: start,
            couponCode: code,
            items: [{ serviceId, quantity: 1 }],
          },
        })
      )
    );

    for (const r of responses) {
      if (r.statusCode >= 200 && r.statusCode < 300) {
        const bid = r.json()?.data?.id;
        if (bid) createdBookingIds.push(bid);
      }
    }

    const redemptions = await prisma.couponRedemption.count({ where: { couponId: coupon.id, reversedAt: null } });
    expect(redemptions).toBeLessThanOrEqual(1);
  });

  it('Race 5: idempotency key replay concurrently — exactly 1 booking created', async () => {
    const idemKey = `race-idem-${Date.now()}`;
    const start = new Date(Date.now() + 86400000).toISOString();
    const responses = await Promise.all(
      Array.from({ length: 5 }, () =>
        app.inject({
          method: 'POST',
          url: '/api/v1/bookings',
          headers: { authorization: `Bearer ${customerToken}`, 'idempotency-key': idemKey },
          payload: {
            addressId,
            scheduledStartTime: start,
            items: [{ serviceId, quantity: 1 }],
          },
        })
      )
    );

    const ids = new Set<string>();
    for (const r of responses) {
      if (r.statusCode >= 200 && r.statusCode < 300) {
        const bid = r.json()?.data?.id;
        if (bid) {
          ids.add(bid);
          if (!createdBookingIds.includes(bid)) createdBookingIds.push(bid);
        }
      }
    }
    expect(ids.size, responses.map((r) => `${r.statusCode} ${r.statusCode >= 300 ? r.body.slice(0, 160) : ''}`).join(' | ')).toBe(1);
    const dbCount = await prisma.booking.count({ where: { idempotencyKey: { endsWith: idemKey } } });
    expect(dbCount).toBe(1);
  });

  it('Resilience: graceful shutdown closes app & Prisma; /ready handles DB outage and recovery', async () => {
    // 1. /ready returns 200 while DB is up
    const rOk = await app.inject({ method: 'GET', url: '/ready' });
    expect(rOk.statusCode).toBe(200);

    // 2. Simulate DB failure on $queryRaw -> /ready returns 503 without throwing/crashing
    const origQueryRaw = (prisma as any).$queryRaw;
    (prisma as any).$queryRaw = async () => { throw new Error('Simulated Postgres restart'); };
    const rDown = await app.inject({ method: 'GET', url: '/ready' });
    expect(rDown.statusCode).toBe(503);

    // 3. Restore DB -> /ready recovers to 200
    (prisma as any).$queryRaw = origQueryRaw;
    const rBack = await app.inject({ method: 'GET', url: '/ready' });
    expect(rBack.statusCode).toBe(200);

    // 4. Graceful shutdown handler calls close() and $disconnect() cleanly
    let closed = false;
    let disconnected = false;
    let exitCode: number | null = null;
    const shutdown = createGracefulShutdown(
      { log: app.log, close: async () => { closed = true; } },
      { $disconnect: async () => { disconnected = true; } },
      (c) => { exitCode = c; },
      1000
    );
    await shutdown('SIGTERM');
    expect(closed).toBe(true);
    expect(disconnected).toBe(true);
    expect(exitCode).toBe(0);
  });

  it('Resilience: Postgres restart mid-request (P1001) returns 503 without crash loop and recovers to 200', async () => {
    const origFindMany = prisma.service.findMany.bind(prisma.service);
    (prisma.service as any).findMany = async () => {
      const err: any = new Error("Can't reach database server");
      err.code = 'P1001';
      throw err;
    };
    const resDown = await app.inject({ method: 'GET', url: '/api/v1/services' });
    expect(resDown.statusCode).toBe(503);
    expect(resDown.json().error.code).toBe('DATABASE_UNAVAILABLE');

    (prisma.service as any).findMany = origFindMany;
    const resUp = await app.inject({ method: 'GET', url: '/api/v1/services' });
    expect(resUp.statusCode).toBe(200);
  });

  it('Race 6: 10 concurrent verify-otp logins for demo customer — 0 deadlocks (500s)', async () => {
    const demoUser = await prisma.user.findUnique({ where: { phone: '+919999000003' } });
    if (!demoUser) return;
    const prevMult = process.env.TEST_RATE_LIMIT_MULTIPLIER;
    process.env.TEST_RATE_LIMIT_MULTIPLIER = '100';
    setEnvForTesting({ DEV_SKIP_OTP: true });
    await prisma.rateLimitRecord.deleteMany({ where: { key: { contains: '+919999000003' } } });
    try {
      const results = await Promise.all(
        Array.from({ length: 10 }, () =>
          app.inject({
            method: 'POST',
            url: '/api/v1/auth/verify-otp',
            payload: { phone: '+919999000003', otp: '000000' },
          })
        )
      );
      const serverErrors = results.filter((r) => r.statusCode >= 500);
      expect(serverErrors.length).toBe(0);
      const successes = results.filter((r) => r.statusCode === 200);
      expect(successes.length).toBe(10);
    } finally {
      resetEnvForTesting();
      if (prevMult === undefined) delete process.env.TEST_RATE_LIMIT_MULTIPLIER;
      else process.env.TEST_RATE_LIMIT_MULTIPLIER = prevMult;
      await prisma.rateLimitRecord.deleteMany({ where: { key: { contains: '+919999000003' } } }).catch(() => {});
    }
  });
});
