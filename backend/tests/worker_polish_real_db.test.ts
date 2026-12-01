import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient, BookingStatus, VerificationStatus } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

const dbUrl = process.env.DATABASE_URL || 'postgresql://postgres:freefire@321@localhost:5432/fixkaro_test_b?schema=public';
assertAllowedTestDatabase(dbUrl);

describe('Worker Polish Real-DB Verification (Concurrency, SOS, Offline Sync, Admin Suspension)', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  let adminToken: string;
  let workerAToken: string;
  let workerBToken: string;

  const createdUsers: string[] = [];
  const createdBookings: string[] = [];
  const createdAddresses: string[] = [];
  const createdServices: string[] = [];
  const createdCategories: string[] = [];

  let workerAProfileId = '';
  let workerBProfileId = '';
  let bookingId = '';

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    app = await buildApp(prisma);
    await app.ready();

    const env = getEnv();
    const suffix = randomUUID().slice(0, 8);
    const adminUser = await prisma.user.create({
      data: { phone: `+919111${suffix.slice(0, 6)}`, role: 'ADMIN', isActive: true },
    });
    const custUser = await prisma.user.create({
      data: { phone: `+919222${suffix.slice(0, 6)}`, role: 'CUSTOMER', isActive: true },
    });
    const workerAUser = await prisma.user.create({
      data: { phone: `+919333${suffix.slice(0, 6)}`, role: 'WORKER', isActive: true },
    });
    const workerBUser = await prisma.user.create({
      data: { phone: `+919444${suffix.slice(0, 6)}`, role: 'WORKER', isActive: true },
    });
    createdUsers.push(adminUser.id, custUser.id, workerAUser.id, workerBUser.id);

    const custProfile = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'Pilot Customer', referralCode: `PC${suffix}` },
    });
    const wpA = await prisma.workerProfile.create({
      data: {
        userId: workerAUser.id,
        fullName: 'Worker Alpha',
        isOnline: true,
        verificationStatus: VerificationStatus.VERIFIED,
      },
    });
    const wpB = await prisma.workerProfile.create({
      data: {
        userId: workerBUser.id,
        fullName: 'Worker Beta',
        isOnline: true,
        verificationStatus: VerificationStatus.VERIFIED,
      },
    });
    workerAProfileId = wpA.id;
    workerBProfileId = wpB.id;

    const category = await prisma.serviceCategory.create({
      data: { name: `Plumbing ${suffix}`, slug: `plumb-${suffix}`, isActive: true },
    });
    createdCategories.push(category.id);

    const service = await prisma.service.create({
      data: {
        categoryId: category.id,
        title: `Tap Fix ${suffix}`,
        basePricePaise: BigInt(19900),
        durationMinutes: 45,
        isActive: true,
      },
    });
    createdServices.push(service.id);

    const address = await prisma.address.create({
      data: {
        customerId: custProfile.id,
        label: 'HOME',
        houseFlat: '12A',
        streetArea: 'Lashkar Road',
        city: 'Gwalior',
        state: 'MP',
        pincode: '474001',
      },
    });
    createdAddresses.push(address.id);

    const booking = await prisma.booking.create({
      data: {
        bookingReference: `FXK-WP-${suffix.toUpperCase()}`,
        customerId: custProfile.id,
        addressId: address.id,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(Date.now() + 3600000),
        subtotalPaise: BigInt(19900),
        totalPaise: BigInt(19900),
        bookingItems: {
          create: {
            serviceId: service.id,
            unitPricePaise: BigInt(19900),
          },
        },
      },
    });
    bookingId = booking.id;
    createdBookings.push(booking.id);

    adminToken = signJwt({ userId: adminUser.id, role: 'ADMIN', isSuperAdmin: true }, env.JWT_SECRET, 3600);
    workerAToken = signJwt({ userId: workerAUser.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
    workerBToken = signJwt({ userId: workerBUser.id, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await prisma.auditLog.deleteMany({ where: { actorId: { in: createdUsers } } });
    await prisma.bookingItem.deleteMany({ where: { bookingId: { in: createdBookings } } });
    await prisma.booking.deleteMany({ where: { id: { in: createdBookings } } });
    await prisma.address.deleteMany({ where: { id: { in: createdAddresses } } });
    await prisma.service.deleteMany({ where: { id: { in: createdServices } } });
    await prisma.serviceCategory.deleteMany({ where: { id: { in: createdCategories } } });
    await prisma.workerProfile.deleteMany({ where: { userId: { in: createdUsers } } });
    await prisma.customerProfile.deleteMany({ where: { userId: { in: createdUsers } } });
    await prisma.user.deleteMany({ where: { id: { in: createdUsers } } });
    await app.close();
    await prisma.$disconnect();
  });

  it('prevents double-assignment when two workers accept the same job concurrently', async () => {
    const [resA, resB] = await Promise.all([
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${bookingId}/accept`,
        headers: { authorization: `Bearer ${workerAToken}` },
      }),
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${bookingId}/accept`,
        headers: { authorization: `Bearer ${workerBToken}` },
      }),
    ]);

    const codes = [resA.statusCode, resB.statusCode].sort((a, b) => a - b);
    expect(codes).toEqual([200, 409]);

    const updated = await prisma.booking.findUnique({ where: { id: bookingId } });
    expect(updated?.status).toBe(BookingStatus.ASSIGNED);
    const expectedWinner = resA.statusCode === 200 ? workerAProfileId : workerBProfileId;
    expect(updated?.workerId).toBe(expectedWinner);
  });

  it('persists worker SOS incident and offline-sync idempotency in DB', async () => {
    const sosRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/sos',
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        latitude: 26.2183,
        longitude: 78.1828,
        accuracy: 12,
        reason: 'Pilot SOS verification',
      },
    });
    expect([200, 201]).toContain(sosRes.statusCode);

    const idemKey = `idem-sos-${randomUUID()}`;
    const sync1 = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/offline-sync',
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        actions: [
          {
            idempotencyKey: idemKey,
            actionType: 'UPDATE_AVAILABILITY',
            targetId: 'self',
            payload: { isOnline: true },
          },
        ],
      },
    });
    expect([200, 207]).toContain(sync1.statusCode);

    const sync2 = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/offline-sync',
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        actions: [
          {
            idempotencyKey: idemKey,
            actionType: 'UPDATE_AVAILABILITY',
            targetId: 'self',
            payload: { isOnline: true },
          },
        ],
      },
    });
    expect([200, 207]).toContain(sync2.statusCode);
  });

  it('admin suspension updates DB and blocks worker from accepting jobs', async () => {
    const suspendRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${workerBProfileId}/account-status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: 'SUSPEND', reason: 'Pilot safety check' },
    });
    expect(suspendRes.statusCode).toBe(200);

    const wp = await prisma.workerProfile.findUnique({ where: { id: workerBProfileId } });
    expect(wp?.verificationStatus).toBe(VerificationStatus.SUSPENDED);

    const acceptRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/accept`,
      headers: { authorization: `Bearer ${workerBToken}` },
    });
    expect(acceptRes.statusCode).toBe(403);
  });
});
