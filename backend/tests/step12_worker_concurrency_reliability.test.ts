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

class Step12MockPrismaClient {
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
        b.updatedAt = new Date();
      }
      return b;
    }
  };

  auditLog = {
    findMany: async ({ where }: any = {}) => {
      return this.auditLogs.filter(l => {
        if (where?.entityId?.in && !where.entityId.in.includes(l.entityId)) return false;
        if (where?.entityId && typeof where.entityId === 'string' && l.entityId !== where.entityId) return false;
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

describe('Phase 4 Batch 6: Worker Concurrency & Reliability Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step12MockPrismaClient;
  const env = getEnv();

  let worker1UserId: string;
  let worker1ProfileId: string;
  let worker1Token: string;

  let worker2UserId: string;
  let worker2Token: string;

  let targetBookingId: string;
  let secondBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step12MockPrismaClient();

    // 1. Worker 1
    worker1UserId = generateTestUuid('w1_usr');
    worker1ProfileId = generateTestUuid('w1_prof');
    mockPrisma.users.push({ id: worker1UserId, phone: '+919811188001', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: worker1ProfileId,
      userId: worker1UserId,
      fullName: 'Worker One',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['cleaning'],
      ratingAvg: 4.8,
      totalJobs: 10
    });
    worker1Token = signJwt({ userId: worker1UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 2. Worker 2
    worker2UserId = generateTestUuid('w2_usr');
    mockPrisma.users.push({ id: worker2UserId, phone: '+919811188002', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: generateTestUuid('w2_prof'),
      userId: worker2UserId,
      fullName: 'Worker Two',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['cleaning'],
      ratingAvg: 4.6,
      totalJobs: 4
    });
    worker2Token = signJwt({ userId: worker2UserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Category, Service & Address
    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Cleaning', slug: 'cleaning', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'Deep Home Cleaning', isActive: true });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: '102', streetArea: 'Sector 18', city: 'Noida', pincode: '201301' });

    // 4. Target Booking for Concurrent Claim
    targetBookingId = generateTestUuid('bk_target');
    mockPrisma.bookings.push({
      id: targetBookingId,
      bookingReference: 'FXK-CLN-501',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.CONFIRMED,
      scheduledStartTime: new Date(),
      scheduledEndTime: new Date(Date.now() + 3600000),
      subtotalPaise: BigInt(89900),
      totalPaise: BigInt(89900),
      createdAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_target'),
      bookingId: targetBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(89900),
      quantity: 1
    });

    // 5. Second Booking for Conflict Test
    secondBookingId = generateTestUuid('bk_second');
    mockPrisma.bookings.push({
      id: secondBookingId,
      bookingReference: 'FXK-CLN-502',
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
      id: generateTestUuid('bi_second'),
      bookingId: secondBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(59900),
      quantity: 1
    });

    app = buildApp(mockPrisma as any);
    await app.ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('Task 1: Concurrent claims on the same booking allow only one winner', async () => {
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${targetBookingId}/accept`,
        headers: { authorization: `Bearer ${worker1Token}` }
      }),
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${targetBookingId}/accept`,
        headers: { authorization: `Bearer ${worker2Token}` }
      })
    ]);

    const statuses = [res1.statusCode, res2.statusCode];
    expect(statuses).toContain(200);
    // The losing request must be rejected with 409 or 400
    expect(statuses.some(s => s === 409 || s === 400)).toBe(true);

    const bookingInDb = mockPrisma.bookings.find(b => b.id === targetBookingId);
    expect(bookingInDb?.status).toBe(BookingStatus.ASSIGNED);
  });

  it('Task 2: Worker with active job cannot accept another simultaneous active job', async () => {
    // Worker 1 now has targetBookingId as active assigned job
    const conflictRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${secondBookingId}/accept`,
      headers: { authorization: `Bearer ${worker1Token}` }
    });

    expect(conflictRes.statusCode).toBe(409);
    const body = JSON.parse(conflictRes.body);
    expect(body.error.code).toBe('WORKER_ALREADY_BUSY');

    // But Worker 2 (who is free) CAN accept secondBookingId
    const worker2Res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${secondBookingId}/accept`,
      headers: { authorization: `Bearer ${worker2Token}` }
    });

    expect(worker2Res.statusCode).toBe(200);
    const secondBookingInDb = mockPrisma.bookings.find(b => b.id === secondBookingId);
    expect(secondBookingInDb?.status).toBe(BookingStatus.ASSIGNED);
  });

  it('Task 3 & 4: Audit logs and transaction state remain consistent after assignments', async () => {
    const auditLogs = mockPrisma.auditLogs.filter(l => l.action === 'WORKER_ACCEPTED_JOB');
    expect(auditLogs.length).toBe(2); // One for targetBookingId, one for secondBookingId
  });
});
