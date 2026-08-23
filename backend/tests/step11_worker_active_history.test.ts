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

class Step11MockPrismaClient {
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
    }
  };
}

describe('Phase 4 Batch 5: Worker Active Job Recovery & History Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step11MockPrismaClient;
  const env = getEnv();

  let worker1UserId: string;
  let worker1ProfileId: string;
  let worker1Token: string;

  let worker2UserId: string;
  let worker2Token: string;

  let activeBookingId: string;
  let completedBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step11MockPrismaClient();

    // 1. Worker 1 (Has 1 Active Job + 1 Completed Job)
    worker1UserId = generateTestUuid('w1_usr');
    worker1ProfileId = generateTestUuid('w1_prof');
    mockPrisma.users.push({ id: worker1UserId, phone: '+919811199001', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: worker1ProfileId,
      userId: worker1UserId,
      fullName: 'Sunil Plumber',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['plumbing'],
      ratingAvg: 4.9,
      totalJobs: 15
    });
    worker1Token = signJwt({ userId: worker1UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 2. Worker 2 (Has 0 Active Jobs)
    worker2UserId = generateTestUuid('w2_usr');
    mockPrisma.users.push({ id: worker2UserId, phone: '+919811199002', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: generateTestUuid('w2_prof'),
      userId: worker2UserId,
      fullName: 'Aakash Electrician',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['electrical'],
      ratingAvg: 4.7,
      totalJobs: 5
    });
    worker2Token = signJwt({ userId: worker2UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Category, Service & Address
    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Plumbing', slug: 'plumbing', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'Basin Repair', isActive: true });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: 'A-201', streetArea: 'Sector 50', city: 'Noida', pincode: '201301' });

    // 4. Setup Active Booking for Worker 1
    activeBookingId = generateTestUuid('bk_act');
    mockPrisma.bookings.push({
      id: activeBookingId,
      bookingReference: 'FXK-ACT-101',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.WORK_IN_PROGRESS,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: BigInt(35000),
      totalPaise: BigInt(35000),
      createdAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_act'),
      bookingId: activeBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(35000),
      quantity: 1
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_act'),
      actorId: worker1UserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: activeBookingId,
      newState: { workerProfileId: worker1ProfileId, workerUserId: worker1UserId, status: BookingStatus.WORK_IN_PROGRESS },
      createdAt: new Date()
    });

    // 5. Setup Completed Booking for Worker 1
    completedBookingId = generateTestUuid('bk_cmp');
    mockPrisma.bookings.push({
      id: completedBookingId,
      bookingReference: 'FXK-CMP-102',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.COMPLETED,
      scheduledStartTime: new Date(Date.now() - 86400000),
      scheduledEndTime: new Date(Date.now() - 82800000),
      subtotalPaise: BigInt(50000),
      totalPaise: BigInt(50000),
      createdAt: new Date(Date.now() - 86400000)
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_cmp'),
      bookingId: completedBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(50000),
      quantity: 1
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('aud_cmp'),
      actorId: worker1UserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: completedBookingId,
      newState: { workerProfileId: worker1ProfileId, workerUserId: worker1UserId, status: BookingStatus.COMPLETED },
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

  it('Task 1: Active Job Recovery returns currently active job for assigned Worker', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/active',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).not.toBeNull();
    expect(body.data.id).toBe(activeBookingId);
    expect(body.data.bookingReference).toBe('FXK-ACT-101');
    expect(body.data.status).toBe(BookingStatus.WORK_IN_PROGRESS);
  });

  it('Task 1: Active Job Recovery returns null when Worker has no active job', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/active',
      headers: { authorization: `Bearer ${worker2Token}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).toBeNull();
  });

  it('Task 2: Worker Job History returns only past jobs belonging to authenticated Worker', async () => {
    // Worker 1 has 1 completed job in history
    const res1 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/history',
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(res1.statusCode).toBe(200);
    const body1 = JSON.parse(res1.body);
    expect(body1.success).toBe(true);
    expect(body1.data.length).toBe(1);
    expect(body1.data[0].id).toBe(completedBookingId);
    expect(body1.data[0].status).toBe(BookingStatus.COMPLETED);

    // Worker 2 has 0 jobs in history
    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/history',
      headers: { authorization: `Bearer ${worker2Token}` }
    });

    expect(res2.statusCode).toBe(200);
    const body2 = JSON.parse(res2.body);
    expect(body2.success).toBe(true);
    expect(body2.data.length).toBe(0);
  });
});
