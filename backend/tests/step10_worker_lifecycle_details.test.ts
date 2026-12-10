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

class Step10MockPrismaClient {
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
  financialLedgers: any[] = [];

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
    },
    update: async ({ where, data }: any) => {
      const w = this.workerProfiles.find(x => x.id === where.id || x.userId === where.userId);
      if (w) {
        if (data.totalJobs !== undefined) {
          if (typeof data.totalJobs === 'number') {
            w.totalJobs = data.totalJobs;
          } else if (data.totalJobs?.increment) {
            w.totalJobs = (w.totalJobs || 0) + data.totalJobs.increment;
          }
        }
      }
      return w;
    }
  };

  booking = {
    findUnique: async ({ where }: any) => {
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

  financialLedger = {
    findFirst: async ({ where }: any) => this.financialLedgers.find((entry) =>
      entry.bookingId === where.bookingId && entry.accountType === where.accountType
    ) || null,
    create: async ({ data }: any) => {
      const entry = { id: generateTestUuid('ledger'), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    }
  };

  async $transaction(fn: any) {
    return await fn(this);
  }
}

describe('Phase 4 Batch 3: Worker Job Lifecycle, Details, Decline & Completion Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step10MockPrismaClient;
  const env = getEnv();

  let assignedWorkerUserId: string;
  let assignedWorkerProfileId: string;
  let assignedWorkerToken: string;

  let unassignedWorkerUserId: string;
  let unassignedWorkerToken: string;

  let testBookingId: string;
  let declineBookingId: string;

  beforeAll(async () => {
    mockPrisma = new Step10MockPrismaClient();

    // 1. Setup Assigned Worker
    assignedWorkerUserId = generateTestUuid('w_assigned_usr');
    assignedWorkerProfileId = generateTestUuid('w_assigned_prof');
    mockPrisma.users.push({ id: assignedWorkerUserId, phone: '+919811100010', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: assignedWorkerProfileId,
      userId: assignedWorkerUserId,
      fullName: 'Assigned Worker',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['electrical'],
      ratingAvg: 4.8,
      totalJobs: 12
    });
    assignedWorkerToken = signJwt({ userId: assignedWorkerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 2. Setup Unassigned Worker
    unassignedWorkerUserId = generateTestUuid('w_unassigned_usr');
    mockPrisma.users.push({ id: unassignedWorkerUserId, phone: '+919811100020', role: UserRole.WORKER });
    mockPrisma.workerProfiles.push({
      id: generateTestUuid('w_unassigned_prof'),
      userId: unassignedWorkerUserId,
      fullName: 'Unassigned Worker',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      selectedServices: ['electrical'],
      ratingAvg: 4.5,
      totalJobs: 3
    });
    unassignedWorkerToken = signJwt({ userId: unassignedWorkerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Setup Categories, Services & Address
    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Electrical', slug: 'electrical', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'Switchboard Repair', isActive: true });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: generateTestUuid('cust'), houseFlat: 'Flat 402', streetArea: 'Sector 62', city: 'Noida', pincode: '201301' });

    // 4. Setup Test Booking Assigned to assignedWorker
    testBookingId = generateTestUuid('bk_test');
    mockPrisma.bookings.push({
      id: testBookingId,
      bookingReference: 'FXK-ELEC-901',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.ASSIGNED,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
      subtotalPaise: BigInt(29900),
      totalPaise: BigInt(29900),
      createdAt: new Date(),
      updatedAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bi_test'),
      bookingId: testBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(29900),
      quantity: 1
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('audit_assign'),
      actorId: assignedWorkerUserId,
      action: 'WORKER_ACCEPTED_JOB',
      entityType: 'Booking',
      entityId: testBookingId,
      newState: { workerProfileId: assignedWorkerProfileId, workerUserId: assignedWorkerUserId, status: BookingStatus.ASSIGNED },
      createdAt: new Date()
    });

    // 5. Setup Booking for Decline Test
    declineBookingId = generateTestUuid('bk_decline');
    mockPrisma.bookings.push({
      id: declineBookingId,
      bookingReference: 'FXK-ELEC-902',
      customerId: generateTestUuid('cust'),
      addressId: addrId,
      status: BookingStatus.ASSIGNED,
      scheduledStartTime: new Date(Date.now() + 3600000),
      scheduledEndTime: new Date(Date.now() + 7200000),
      subtotalPaise: BigInt(39900),
      totalPaise: BigInt(39900),
      createdAt: new Date(),
      updatedAt: new Date()
    });
    mockPrisma.auditLogs.push({
      id: generateTestUuid('audit_decline_init'),
      actorId: assignedWorkerUserId,
      action: 'WORKER_DISPATCH_ASSIGNED',
      entityType: 'Booking',
      entityId: declineBookingId,
      newState: { workerProfileId: assignedWorkerProfileId, workerUserId: assignedWorkerUserId, status: BookingStatus.ASSIGNED },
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

  it('Task 1: Worker Job Details allows assigned Worker to view job and rejects unauthorized Worker', async () => {
    // 1. Unauthorized worker receives 403 Forbidden
    const unauthRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${testBookingId}`,
      headers: { authorization: `Bearer ${unassignedWorkerToken}` }
    });
    expect(unauthRes.statusCode).toBe(403);

    // 2. Assigned worker receives 200 OK with sanitized booking details
    const authRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${testBookingId}`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` }
    });
    expect(authRes.statusCode).toBe(200);
    const body = JSON.parse(authRes.body);
    expect(body.data.id).toBe(testBookingId);
    expect(body.data.bookingReference).toBe('FXK-ELEC-901');
    expect(body.data.status).toBe(BookingStatus.ASSIGNED);
    expect(body.data.address.city).toBe('Noida');
    expect(body.data.items.length).toBe(1);
    expect(body.data.items[0].title).toBe('Switchboard Repair');
  });

  it('Task 2 & 4: Safe Lifecycle progression rejects illegal state jumps and unassigned workers', async () => {
    // 1. Illegal transition: ASSIGNED -> COMPLETED (skipping WORKER_EN_ROUTE and WORK_IN_PROGRESS)
    const illegalRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: BookingStatus.COMPLETED }
    });
    expect(illegalRes.statusCode).toBe(400);
    const errBody = JSON.parse(illegalRes.body);
    expect(errBody.error.code).toBe('INVALID_TRANSITION');

    // 2. Valid transition 1: ASSIGNED -> WORKER_EN_ROUTE
    const r1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: BookingStatus.WORKER_EN_ROUTE }
    });
    expect(r1.statusCode).toBe(200);

    // 3. Valid transition 2: WORKER_EN_ROUTE -> WORK_IN_PROGRESS
    const r2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: BookingStatus.WORK_IN_PROGRESS }
    });
    expect(r2.statusCode).toBe(200);

    // 4. Valid transition 3: WORK_IN_PROGRESS -> COMPLETED & increments totalJobs
    const r3 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: BookingStatus.COMPLETED }
    });
    expect(r3.statusCode).toBe(200);

    const dbBooking = mockPrisma.bookings.find(b => b.id === testBookingId);
    expect(dbBooking?.status).toBe(BookingStatus.COMPLETED);

    const workerInDb = mockPrisma.workerProfiles.find(w => w.id === assignedWorkerProfileId);
    expect(workerInDb?.totalJobs).toBe(13); // Incremented from 12 to 13
    const earning = mockPrisma.financialLedgers.find(entry =>
      entry.bookingId === testBookingId && entry.accountType === 'WORKER_EARNING'
    );
    expect(earning).toBeTruthy();
    expect(mockPrisma.auditLogs.some(entry =>
      entry.action === 'WORKER_EARNING_CREDITED' && entry.entityId === earning.id
    )).toBe(true);
  });

  it('Task 3: Worker Job Decline moves ASSIGNED booking safely back to ASSIGNING_WORKER for redispatch', async () => {
    // 1. Unassigned worker cannot decline another worker's job
    const unauthDecline = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${declineBookingId}/decline`,
      headers: { authorization: `Bearer ${unassignedWorkerToken}` }
    });
    expect(unauthDecline.statusCode).toBe(403);

    // 2. Assigned worker declines job
    const authDecline = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${declineBookingId}/decline`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` }
    });
    expect(authDecline.statusCode).toBe(200);
    const body = JSON.parse(authDecline.body);
    expect(body.data.status).toBe(BookingStatus.ASSIGNING_WORKER);

    // Verify DB state
    const dbBooking = mockPrisma.bookings.find(b => b.id === declineBookingId);
    expect(dbBooking?.status).toBe(BookingStatus.ASSIGNING_WORKER);
  });
});
