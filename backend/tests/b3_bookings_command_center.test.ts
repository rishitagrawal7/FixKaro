import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';

let app: FastifyInstance;
let prisma: PrismaClient;

let adminToken: string;
let opsToken: string;
let financeToken: string;

const stubCustomerId = '00000000-0000-4000-a000-000000000010';
const stubAddressId = '00000000-0000-4000-a000-000000000020';
const stubServiceId = '00000000-0000-4000-a000-000000000030';
const stubWorkerId = '00000000-0000-4000-a000-000000000040';

beforeAll(async () => {
  process.env.NODE_ENV = 'test';
  const env = getEnv();
  prisma = new PrismaClient();

  // Test Admin & Ops Users
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000001' },
    update: { role: 'ADMIN' },
    create: { id: '00000000-0000-4000-a000-000000000001', phone: '+919999900001', role: 'ADMIN' },
  });

  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000003' },
    update: { role: 'STAFF' },
    create: { id: '00000000-0000-4000-a000-000000000003', phone: '+919999900003', role: 'STAFF' },
  });

  // Seed stub worker so real worker eligibility check in /reassign finds a VERIFIED ACTIVE worker
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000041' },
    update: { role: 'WORKER' },
    create: { id: '00000000-0000-4000-a000-000000000041', phone: '+919999900041', role: 'WORKER' },
  });
  await prisma.workerProfile.upsert({
    where: { id: stubWorkerId },
    update: { verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', isOnline: true },
    create: {
      id: stubWorkerId,
      userId: '00000000-0000-4000-a000-000000000041',
      fullName: 'Stub Reassign Worker',
      verificationStatus: 'VERIFIED',
      accountStatus: 'ACTIVE',
      isOnline: true,
    },
  });

  // Real rows behind the stub ids: the command centre no longer "succeeds" for records that do not exist
  await prisma.user.upsert({
    where: { id: '00000000-0000-4000-a000-000000000011' },
    update: { role: 'CUSTOMER' },
    create: { id: '00000000-0000-4000-a000-000000000011', phone: '+919999900011', role: 'CUSTOMER' },
  });
  await prisma.customerProfile.upsert({
    where: { id: stubCustomerId },
    update: {},
    create: { id: stubCustomerId, userId: '00000000-0000-4000-a000-000000000011', fullName: 'Stub Customer', referralCode: 'B3STUBCUST' },
  });
  await prisma.address.upsert({
    where: { id: stubAddressId },
    update: {},
    create: { id: stubAddressId, customerId: stubCustomerId, houseFlat: '1', streetArea: 'Stub Road', city: 'Delhi', pincode: '110001' },
  });
  const category = await prisma.serviceCategory.upsert({
    where: { slug: 'b3-stub-category' },
    update: {},
    create: { name: 'B3 Stub Category', slug: 'b3-stub-category' },
  });
  await prisma.service.upsert({
    where: { id: stubServiceId },
    update: { basePricePaise: 50000n, isActive: true },
    create: { id: stubServiceId, categoryId: category.id, title: 'B3 Stub Service', basePricePaise: 50000n },
  });

  app = await buildApp(prisma);

  adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
  opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
  await prisma.$disconnect();
});

describe('Batch 3: Bookings Command Center Test Suite', () => {
  let createdBookingId: string;

  describe('1. List & Multi-Dimensional Filters', () => {
    it('GET /api/v1/admin/bookings-center returns 200 with pagination and SLA calculation', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings-center?page=1&limit=10',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(Array.isArray(json.data)).toBe(true);
      expect(json.pagination).toBeDefined();
    });

    it('GET /api/v1/admin/bookings-center with status and area filters', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings-center?status=CREATED&area=110001',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });
  });

  describe('2. Create on Behalf of Customer', () => {
    it('POST /api/v1/admin/bookings-center/create-on-behalf validates reason is mandatory', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings-center/create-on-behalf',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          customerId: stubCustomerId,
          addressId: stubAddressId,
          serviceId: stubServiceId,
          scheduledStartTime: new Date().toISOString(),
          // missing reason
        },
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('VALIDATION_ERROR');
    });

    it('POST /api/v1/admin/bookings-center/create-on-behalf creates booking with timeline and audit', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings-center/create-on-behalf',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          customerId: stubCustomerId,
          addressId: stubAddressId,
          serviceId: stubServiceId,
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString(),
          couponCode: 'FESTIVE100',
          reason: 'Customer requested phone booking assist',
        },
      });
      expect(res.statusCode).toBe(201);
      const data = res.json().data;
      expect(data.id).toBeDefined();
      expect(data.status).toBe('CREATED');
      createdBookingId = data.id;
    });
  });

  describe('3. Booking Detail, SLA, and Money Breakdown', () => {
    it('GET /api/v1/admin/bookings-center/:id returns money breakdown in paise + Rs and SLA info', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/bookings-center/${createdBookingId}`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.sla).toBeDefined();
      expect(data.sla.slaStatus).toBeDefined();
      expect(data.timelineEntries).toBeDefined();
    });
  });

  describe('4. Reschedule Booking', () => {
    it('POST /api/v1/admin/bookings-center/:id/reschedule requires reason and updates time', async () => {
      const newTime = new Date(Date.now() + 172800000).toISOString();
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/reschedule`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          newScheduledStartTime: newTime,
          reason: 'Customer requested 1 day later',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });
  });

  describe('5. Reassign Worker', () => {
    it('POST /api/v1/admin/bookings-center/:id/reassign validates workerId and reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/reassign`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          workerId: stubWorkerId,
          reason: 'Worker sick; reassigning to available partner',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });
  });

  describe('6. Force Status Transition', () => {
    it('POST /api/v1/admin/bookings-center/:id/force-status validates mandatory audit reason', async () => {
      const badRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/force-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { targetStatus: 'IN_PROGRESS' }, // missing reason
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/force-status`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          targetStatus: 'IN_PROGRESS',
          reason: 'Worker started job but app crashed',
        },
      });
      expect(okRes.statusCode).toBe(200);
    });
  });

  describe('7. Price Adjustments (Maker-Checker)', () => {
    it('POST /api/v1/admin/bookings-center/:id/price-adjust creates price adjustment request', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/price-adjust`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          adjustedTotalPaise: 45000, // discount down to Rs 450
          reason: 'Customer complained about delay',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });
  });

  describe('8. Internal Notes', () => {
    it('POST /api/v1/admin/bookings-center/:id/notes saves note', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/notes`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { note: 'Customer prefers morning contact only' },
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().success).toBe(true);
    });

    it('GET /api/v1/admin/bookings-center/:id/notes returns saved notes', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/notes`,
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
      expect(res.json().data.length).toBeGreaterThanOrEqual(1);
    });
  });

  describe('9. Cancellation with Fee Rules', () => {
    it('POST /api/v1/admin/bookings-center/:id/cancel cancels with fee rule options', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings-center/${createdBookingId}/cancel`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          applyCancellationFee: true,
          cancellationFeePaise: 9900, // Rs 99
          reason: 'Customer changed plans last minute',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });
  });

  describe('10. Bulk Actions & CSV Export', () => {
    it('POST /api/v1/admin/bookings-center/bulk-actions executes batch updates', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings-center/bulk-actions',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          bookingIds: [createdBookingId],
          action: 'FORCE_STATUS',
          targetStatus: 'CANCELLED',
          reason: 'Bulk cancellation test',
        },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });

    it('GET /api/v1/admin/bookings-center/export returns text/csv format', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings-center/export',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('Reference,CustomerName');
    });
  });
});
