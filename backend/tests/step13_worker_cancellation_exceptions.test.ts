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

class Step13MockPrismaClient {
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

describe('Phase 4 Batch 7: Worker Job Cancellation & Exception Handling Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step13MockPrismaClient;
  const env = getEnv();

  let assignedWorkerUserId: string;
  let assignedWorkerProfileId: string;
  let assignedWorkerToken: string;

  let unassignedWorkerUserId: string;
  let unassignedWorkerToken: string;

  let activeBookingId: string;
  let completedBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step13MockPrismaClient();

    // 1. Assigned Worker
    assignedWorkerUserId = generateTestUuid('w_asgn_usr');
    assignedWorkerProfileId = generateTestUuid('w_asgn_prof');
    mockPrisma.users.push({ id: assignedWorkerUserId, phone: '+919811166001', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: assignedWorkerProfileId,
      userId: assignedWorkerUserId,
      fullName: 'Vikram Singh',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['carpentry'],
      ratingAvg: 4.85,
      totalJobs: 20
    });
    assignedWorkerToken = signJwt({ userId: assignedWorkerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 2. Unassigned Worker
    unassignedWorkerUserId = generateTestUuid('w_unasgn_usr');
    mockPrisma.users.push({ id: unassignedWorkerUserId, phone: '+919811166002', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: generateTestUuid('w_unasgn_prof'),
      userId: unassignedWorkerUserId,
      fullName: 'Other Worker',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['carpentry'],
      ratingAvg: 4.5,
      totalJobs: 2
    });
    unassignedWorkerToken = signJwt({ userId: unassignedWorkerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Category, Service & Address
    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Carpentry', slug: 'carpentry', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'Door Lock Repair', isActive: true });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: '101', streetArea: 'Sector 21', city: 'Noida', pincode: '201301' });

    // 4. Setup Active Booking in WORK_IN_PROGRESS
    activeBookingId = generateTestUuid('bk_act');
    mockPrisma.bookings.push({
      id: activeBookingId,
      bookingReference: 'FXK-CRP-701',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.WORK_IN_PROGRESS,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: BigInt(49900),
      totalPaise: BigInt(49900),
      createdAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_act'),
      bookingId: activeBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(49900),
      quantity: 1
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_act'),
      actorId: assignedWorkerUserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: activeBookingId,
      newState: { workerProfileId: assignedWorkerProfileId, workerUserId: assignedWorkerUserId, status: BookingStatus.WORK_IN_PROGRESS },
      createdAt: new Date()
    });

    // 5. Setup Completed Booking
    completedBookingId = generateTestUuid('bk_cmp');
    mockPrisma.bookings.push({
      id: completedBookingId,
      bookingReference: 'FXK-CRP-702',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.COMPLETED,
      scheduledStartTime: new Date(Date.now() - 86400000),
      scheduledEndTime: new Date(Date.now() - 82800000),
      subtotalPaise: BigInt(49900),
      totalPaise: BigInt(49900),
      createdAt: new Date()
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_cmp'),
      actorId: assignedWorkerUserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: completedBookingId,
      newState: { workerProfileId: assignedWorkerProfileId, workerUserId: assignedWorkerUserId, status: BookingStatus.COMPLETED },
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

  it('1. Unauthorized worker cannot cancel another worker\'s assigned job', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/cancel`,
      headers: { authorization: `Bearer ${unassignedWorkerToken}` },
      payload: { reason: 'Parts unavailable' }
    });

    expect(res.statusCode).toBe(403);
  });

  it('2. Authorized assigned worker can safely report exception / cancel active job', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/cancel`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { reason: 'Customer door locked / not reachable on phone' }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe(BookingStatus.CANCELLED);
    expect(body.data.cancellationReason).toBe('Customer door locked / not reachable on phone');

    const dbBooking = mockPrisma.bookings.find(b => b.id === activeBookingId);
    expect(dbBooking?.status).toBe(BookingStatus.CANCELLED);
    expect(dbBooking?.cancellationReason).toBe('Customer door locked / not reachable on phone');
  });

  it('3. Worker cannot cancel an already completed booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${completedBookingId}/cancel`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { reason: 'Too late to cancel' }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_BOOKING_STATE');
  });
});
