import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class Step14MockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  addresses: any[] = [];
  serviceCategories: any[] = [];
  services: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id || u.phone === where.phone) || null
  };

  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null,
    findMany: async () => this.workerProfiles
  };

  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (!b) return null;
      const address = this.addresses.find(a => a.id === b.addressId) || null;
      const bItems = this.bookingItems
        .filter(bi => bi.bookingId === b.id)
        .map(bi => ({ ...bi, service: this.services.find(s => s.id === bi.serviceId) }));
      return { ...b, address, bookingItems: bItems };
    },
    findMany: async ({ where }: any = {}) => {
      return this.bookings.filter(b => {
        if (where?.status?.in && !where.status.in.includes(b.status)) return false;
        if (where?.status && typeof where.status === 'string' && b.status !== where.status) return false;
        return true;
      }).map(b => {
        const address = this.addresses.find(a => a.id === b.addressId) || null;
        const bItems = this.bookingItems
          .filter(bi => bi.bookingId === b.id)
          .map(bi => ({ ...bi, service: this.services.find(s => s.id === bi.serviceId) }));
        return { ...b, address, bookingItems: bItems };
      });
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (b) {
        if (data.status) b.status = data.status;
        if (data.cancellationReason !== undefined) b.cancellationReason = data.cancellationReason;
        b.updatedAt = new Date();
      }
      return b;
    }
  };

  auditLog = {
    findMany: async ({ where }: any = {}) => {
      return this.auditLogs.filter(l => {
        if (where?.entityId && l.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(l.action)) return false;
        return true;
      });
    },
    findFirst: async ({ where }: any = {}) => {
      const matches = this.auditLogs.filter(l => {
        if (where?.entityId && l.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(l.action)) return false;
        if (where?.action && typeof where.action === 'string' && l.action !== where.action) return false;
        return true;
      });
      return matches[matches.length - 1] || null;
    },
    create: async ({ data }: any) => {
      const al = { id: generateTestUuid('audit'), ...data, createdAt: new Date() };
      this.auditLogs.push(al);
      return al;
    }
  };

  async $transaction(fn: any) {
    return await fn(this);
  }
}

describe('Phase 4 Batches 9 & 10: Idempotency & Job Detail Execution Data Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step14MockPrismaClient;
  const env = getEnv();

  let workerUserId: string;
  let workerProfileId: string;
  let workerToken: string;

  let acceptBookingId: string;
  let cancelBookingId: string;
  let completedBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step14MockPrismaClient();

    workerUserId = generateTestUuid('w14_usr');
    workerProfileId = generateTestUuid('w14_prof');
    mockPrisma.users.push({ id: workerUserId, phone: '+919811155001', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Idempotent Worker',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['appliance'],
      ratingAvg: 4.9,
      totalJobs: 15
    });
    workerToken = signJwt({ userId: workerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Appliance', slug: 'appliance', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'AC Filter Cleaning', isActive: true });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: 'B-404', streetArea: 'Sector 30', city: 'Noida', pincode: '201301' });

    // 1. Accept Booking
    acceptBookingId = generateTestUuid('bk_acc');
    mockPrisma.bookings.push({
      id: acceptBookingId,
      bookingReference: 'FXK-AC-901',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.CONFIRMED,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: BigInt(59900),
      totalPaise: BigInt(59900),
      createdAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_acc'),
      bookingId: acceptBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(59900),
      quantity: 1
    });

    // 2. Cancel Booking
    cancelBookingId = generateTestUuid('bk_cnl');
    mockPrisma.bookings.push({
      id: cancelBookingId,
      bookingReference: 'FXK-AC-902',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.ASSIGNED,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: BigInt(59900),
      totalPaise: BigInt(59900),
      createdAt: new Date()
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_cnl'),
      actorId: workerUserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: cancelBookingId,
      newState: { workerProfileId, workerUserId, status: BookingStatus.ASSIGNED },
      createdAt: new Date()
    });

    // 3. Completed Booking
    completedBookingId = generateTestUuid('bk_cmp');
    mockPrisma.bookings.push({
      id: completedBookingId,
      bookingReference: 'FXK-AC-903',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.COMPLETED,
      scheduledStartTime: new Date(Date.now() - 86400000),
      scheduledEndTime: new Date(Date.now() - 82800000),
      subtotalPaise: BigInt(59900),
      totalPaise: BigInt(59900),
      createdAt: new Date(Date.now() - 86400000)
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_cmp'),
      actorId: workerUserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: completedBookingId,
      newState: { workerProfileId, workerUserId, status: BookingStatus.COMPLETED },
      createdAt: new Date()
    });

    app = buildApp(mockPrisma as any);
    await app.ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('1. Repeated accept request by same worker is idempotent (200 OK)', async () => {
    // First accept
    const res1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${acceptBookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res1.statusCode).toBe(200);

    // Repeated accept
    const res2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${acceptBookingId}/accept`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res2.statusCode).toBe(200);
    const body = JSON.parse(res2.body);
    expect(body.success).toBe(true);
    expect(body.data.booking.status).toBe(BookingStatus.ASSIGNED);
  });

  it('2. Repeated cancel request on cancelled job is idempotent (200 OK)', async () => {
    // First cancel
    const res1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${cancelBookingId}/cancel`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Customer requested reschedule' }
    });
    expect(res1.statusCode).toBe(200);

    // Repeated cancel
    const res2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${cancelBookingId}/cancel`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Customer requested reschedule' }
    });
    expect(res2.statusCode).toBe(200);
    const body = JSON.parse(res2.body);
    expect(body.data.status).toBe(BookingStatus.CANCELLED);
  });

  it('3. Status update on terminal completed job is rejected (400 INVALID_TRANSITION)', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${completedBookingId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: BookingStatus.WORK_IN_PROGRESS }
    });
    expect(res.statusCode).toBe(400);
  });

  it('4. Job Details returns rich execution data correctly', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${acceptBookingId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.bookingReference).toBe('FXK-AC-901');
    expect(body.data.address.city).toBe('Noida');
    expect(body.data.items.length).toBe(1);
    expect(body.data.items[0].title).toBe('AC Filter Cleaning');
  });
});
