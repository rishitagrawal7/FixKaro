import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import {
  findEligibleWorkersForBooking,
  dispatchBookingToCandidate
} from '../src/services/worker-dispatch.service.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class Step9MockPrismaClient {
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
    findMany: async ({ where }: any = {}) => {
      return this.workerProfiles.filter(w => {
        if (where?.isOnline !== undefined && w.isOnline !== where.isOnline) return false;
        if (where?.verificationStatus && w.verificationStatus !== where.verificationStatus) return false;
        return true;
      });
    }
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (!b) return null;
      const address = this.addresses.find(a => a.id === b.addressId) || null;
      const bItems = this.bookingItems
        .filter(bi => bi.bookingId === b.id)
        .map(bi => {
          const srv = this.services.find(s => s.id === bi.serviceId);
          const cat = srv ? this.serviceCategories.find(c => c.id === srv.categoryId) : null;
          return { ...bi, service: srv ? { ...srv, category: cat } : null };
        });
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
          .map(bi => {
            const srv = this.services.find(s => s.id === bi.serviceId);
            const cat = srv ? this.serviceCategories.find(c => c.id === srv.categoryId) : null;
            return { ...bi, service: srv ? { ...srv, category: cat } : null };
          });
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

describe('Phase 4 Batch 2: Worker Job Dispatch, Matching & Assignment Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step9MockPrismaClient;
  const env = getEnv();

  let plumberUserId: string;
  let plumberProfileId: string;
  let plumberToken: string;

  let electricianUserId: string;
  let electricianProfileId: string;
  let electricianToken: string;

  let otherWorkerUserId: string;
  let otherWorkerToken: string;

  let plumbingBookingId: string;
  let noMatchBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step9MockPrismaClient();

    // 1. Setup Verified Online Plumber Worker (Rating: 4.9)
    plumberUserId = generateTestUuid('plumb_usr');
    plumberProfileId = generateTestUuid('plumb_prof');
    mockPrisma.users.push({ id: plumberUserId, phone: '+919811100001', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: plumberProfileId,
      userId: plumberUserId,
      fullName: 'Vikram Plumber',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      city: 'Delhi',
      pincode: '110001',
      selectedServices: ['plumbing'],
      ratingAvg: 4.9,
      totalJobs: 25
    });
    plumberToken = signJwt({ userId: plumberUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 2. Setup Verified Online Electrician Worker (Rating: 4.8)
    electricianUserId = generateTestUuid('elec_usr');
    electricianProfileId = generateTestUuid('elec_prof');
    mockPrisma.users.push({ id: electricianUserId, phone: '+919811100002', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: electricianProfileId,
      userId: electricianUserId,
      fullName: 'Arjun Electrician',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      city: 'Delhi',
      pincode: '110001',
      selectedServices: ['electrical'],
      ratingAvg: 4.8,
      totalJobs: 10
    });
    electricianToken = signJwt({ userId: electricianUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Setup Unassigned Other Worker
    otherWorkerUserId = generateTestUuid('other_usr');
    mockPrisma.users.push({ id: otherWorkerUserId, phone: '+919811100003', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: generateTestUuid('other_prof'),
      userId: otherWorkerUserId,
      fullName: 'Other Worker',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      city: 'Delhi',
      selectedServices: ['carpentry'],
      ratingAvg: 4.5,
      totalJobs: 5
    });
    otherWorkerToken = signJwt({ userId: otherWorkerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 4. Setup Services & Categories
    const plumbCatId = generateTestUuid('cat_plumb');
    mockPrisma.serviceCategories.push({ id: plumbCatId, name: 'Plumbing', slug: 'plumbing', isActive: true });
    const srvPlumbId = generateTestUuid('srv_plumb');
    mockPrisma.services.push({ id: srvPlumbId, categoryId: plumbCatId, title: 'Pipe Leakage Repair', isActive: true });

    const gardenCatId = generateTestUuid('cat_garden');
    mockPrisma.serviceCategories.push({ id: gardenCatId, name: 'Gardening', slug: 'gardening', isActive: true });
    const srvGardenId = generateTestUuid('srv_garden');
    mockPrisma.services.push({ id: srvGardenId, categoryId: gardenCatId, title: 'Lawn Mowing', isActive: true });

    // 5. Setup Addresses
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: '101', streetArea: 'Connaught Place', city: 'Delhi', pincode: '110001' });

    // 6. Setup Dispatchable Plumbing Booking
    plumbingBookingId = generateTestUuid('bk_plumb');
    mockPrisma.bookings.push({
      id: plumbingBookingId,
      bookingReference: 'FXK-PLUMB-001',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.CONFIRMED,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
      subtotalPaise: BigInt(39900),
      totalPaise: BigInt(39900),
      createdAt: new Date(),
      updatedAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_plumb'),
      bookingId: plumbingBookingId,
      serviceId: srvPlumbId,
      unitPricePaise: BigInt(39900),
      quantity: 1
    });

    // 7. Setup Booking for which No Worker is available (Gardening)
    noMatchBookingId = generateTestUuid('bk_garden');
    mockPrisma.bookings.push({
      id: noMatchBookingId,
      bookingReference: 'FXK-GARDEN-001',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.CONFIRMED,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
      subtotalPaise: BigInt(49900),
      totalPaise: BigInt(49900),
      createdAt: new Date(),
      updatedAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_garden'),
      bookingId: noMatchBookingId,
      serviceId: srvGardenId,
      unitPricePaise: BigInt(49900),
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

  it('Task 1: Server-Side Worker Matching filters candidates by service, availability & location', async () => {
    const matchedWorkers = await findEligibleWorkersForBooking(mockPrisma as any, plumbingBookingId);

    // Only Vikram Plumber should match (Electrician and Carpenter should be excluded)
    expect(matchedWorkers.length).toBe(1);
    expect(matchedWorkers[0].userId).toBe(plumberUserId);
    expect(matchedWorkers[0].fullName).toBe('Vikram Plumber');
  });

  it('Task 2 & 3: Job Dispatch & Assignment Persistence assigns candidate and updates state', async () => {
    const dispatchResult = await dispatchBookingToCandidate(mockPrisma as any, plumbingBookingId);

    expect(dispatchResult.success).toBe(true);
    expect(dispatchResult.matched).toBe(true);
    expect(dispatchResult.assignedWorker?.userId).toBe(plumberUserId);
    expect(dispatchResult.booking.status).toBe(BookingStatus.ASSIGNED);

    // Verify Booking in DB is now ASSIGNED
    const dbBooking = mockPrisma.bookings.find(b => b.id === plumbingBookingId);
    expect(dbBooking?.status).toBe(BookingStatus.ASSIGNED);

    // Verify AuditLog record was persisted
    const auditRecord = mockPrisma.auditLogs.find(a => a.entityId === plumbingBookingId && a.action === 'WORKER_DISPATCH_ASSIGNED');
    expect(auditRecord).toBeDefined();
    expect(auditRecord.actorId).toBe(plumberUserId);
  });

  it('Task 3: Assigned Worker can progress lifecycle, while Unassigned Worker receives 403 Forbidden', async () => {
    // 1. Unassigned worker attempts status update -> 403 Forbidden
    const unauthRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${plumbingBookingId}/status`,
      headers: { authorization: `Bearer ${otherWorkerToken}` },
      payload: { status: BookingStatus.WORKER_EN_ROUTE }
    });
    expect(unauthRes.statusCode).toBe(403);

    // 2. Assigned worker progresses status -> 200 OK
    const authRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${plumbingBookingId}/status`,
      headers: { authorization: `Bearer ${plumberToken}` },
      payload: { status: BookingStatus.WORKER_EN_ROUTE }
    });
    expect(authRes.statusCode).toBe(200);
    const body = JSON.parse(authRes.body);
    expect(body.data.booking.status).toBe(BookingStatus.WORKER_EN_ROUTE);
  });

  it('Task 4: Dispatch Failure / No Match preserves booking safely in ASSIGNING_WORKER state without fabricating an assignment', async () => {
    const noMatchResult = await dispatchBookingToCandidate(mockPrisma as any, noMatchBookingId);

    expect(noMatchResult.success).toBe(true);
    expect(noMatchResult.matched).toBe(false);
    expect(noMatchResult.reason).toBe('NO_ELIGIBLE_WORKERS_AVAILABLE');

    // Verify booking state was safely moved to ASSIGNING_WORKER (not assigned)
    const dbBooking = mockPrisma.bookings.find(b => b.id === noMatchBookingId);
    expect(dbBooking?.status).toBe(BookingStatus.ASSIGNING_WORKER);
  });
});
