import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { FastifyInstance } from 'fastify';
import { BookingStatus, UserRole } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class GpsTestMockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  addresses: any[] = [];
  categories: any[] = [];
  services: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id || u.phone === where.phone) || null
  };

  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null,
    findFirst: async ({ where }: any = {}) => {
      return this.workerProfiles.find(w => {
        if (where?.verificationStatus && w.verificationStatus !== where.verificationStatus) return false;
        return true;
      }) || this.workerProfiles[0] || null;
    },
    update: async ({ where, data }: any) => {
      const w = this.workerProfiles.find(x => x.id === where.id || x.userId === where.userId);
      if (w) {
        if (data.currentLat !== undefined) w.currentLat = data.currentLat;
        if (data.currentLng !== undefined) w.currentLng = data.currentLng;
        if (data.updatedAt !== undefined) w.updatedAt = data.updatedAt;
      }
      return w;
    }
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.id === where.id || c.userId === where.userId) || null,
    findFirst: async () => this.customerProfiles[0] || null
  };

  address = {
    create: async ({ data }: any) => {
      const item = { id: generateTestUuid('addr'), ...data };
      this.addresses.push(item);
      return item;
    },
    findUnique: async ({ where }: any) => this.addresses.find(a => a.id === where.id) || null
  };

  category = {
    findFirst: async () => this.categories[0] || null,
    create: async ({ data }: any) => {
      const c = { id: generateTestUuid('cat'), ...data };
      this.categories.push(c);
      return c;
    }
  };

  service = {
    findFirst: async ({ where }: any = {}) => {
      return this.services.find(s => where?.isActive === undefined || s.isActive === where.isActive) || null;
    },
    create: async ({ data }: any) => {
      const s = { id: generateTestUuid('srv'), ...data };
      this.services.push(s);
      return s;
    }
  };

  booking = {
    create: async ({ data, include }: any) => {
      const bId = generateTestUuid('bk');
      const b = {
        id: bId,
        bookingReference: data.bookingReference,
        customerId: data.customerId,
        addressId: data.addressId,
        status: data.status,
        totalPaise: data.totalPaise,
        scheduledStartTime: data.scheduledStartTime,
        scheduledEndTime: data.scheduledEndTime,
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.bookings.push(b);
      if (data.bookingItems?.create) {
        for (const bi of data.bookingItems.create) {
          this.bookingItems.push({ id: generateTestUuid('bi'), bookingId: bId, ...bi });
        }
      }
      const address = this.addresses.find(a => a.id === b.addressId) || null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId) || null;
      return { ...b, address, customer };
    },
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (!b) return null;
      const address = this.addresses.find(a => a.id === b.addressId) || null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId) || null;
      const bItems = this.bookingItems.filter(bi => bi.bookingId === b.id);
      return { ...b, address, customer, bookingItems: bItems };
    },
    findMany: async ({ where, include }: any = {}) => {
      return this.bookings.filter(b => {
        if (where?.status?.in && !where.status.in.includes(b.status)) return false;
        return true;
      }).map(b => {
        const address = this.addresses.find(a => a.id === b.addressId) || null;
        const customer = this.customerProfiles.find(c => c.id === b.customerId) || null;
        return { ...b, address, customer };
      });
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (b) {
        if (data.status) b.status = data.status;
        if (data.cancellationReason) b.cancellationReason = data.cancellationReason;
        b.updatedAt = new Date();
      }
      return b;
    }
  };

  auditLog = {
    create: async ({ data }: any) => {
      const entry = { id: generateTestUuid('audit'), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
    findFirst: async ({ where, orderBy }: any = {}) => {
      const matches = this.auditLogs.filter(a => {
        if (where?.entityId && a.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(a.action)) return false;
        if (where?.action && typeof where.action === 'string' && a.action !== where.action) return false;
        return true;
      });
      return matches.length > 0 ? matches[matches.length - 1] : null;
    },
    findMany: async ({ where }: any = {}) => {
      return this.auditLogs.filter(a => {
        if (where?.entityId && a.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(a.action)) return false;
        return true;
      });
    }
  };

  $transaction = async (fn: any) => {
    return await fn(this);
  };
}

describe('End-to-End GPS Test Flow & Dev Booking Verification', () => {
  let app: FastifyInstance;
  let mockPrisma: GpsTestMockPrismaClient;

  let workerUserId: string;
  let workerProfileId: string;
  let workerToken: string;

  let customerUserId: string;
  let customerProfileId: string;
  let customerToken: string;

  beforeAll(async () => {
    mockPrisma = new GpsTestMockPrismaClient();

    // 1. Worker Setup
    workerUserId = generateTestUuid('usr-wrk');
    workerProfileId = generateTestUuid('prof-wrk');
    const workerUser = { id: workerUserId, phone: '+919876543210', role: UserRole.WORKER };
    const workerProfile = {
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Vikram Sharma',
      verificationStatus: 'VERIFIED',
      isOnline: true,
      currentLat: 28.6139,
      currentLng: 77.2090,
      updatedAt: new Date()
    };
    mockPrisma.users.push(workerUser);
    mockPrisma.workerProfiles.push(workerProfile);
    workerToken = signJwt({ userId: workerUserId, role: UserRole.WORKER, phone: workerUser.phone }, getEnv().JWT_SECRET);

    // 2. Customer Setup
    customerUserId = generateTestUuid('usr-cst');
    customerProfileId = generateTestUuid('prof-cst');
    const customerUser = { id: customerUserId, phone: '+919123456789', role: UserRole.CUSTOMER };
    const customerProfile = {
      id: customerProfileId,
      userId: customerUserId,
      fullName: 'Rahul Verma'
    };
    mockPrisma.users.push(customerUser);
    mockPrisma.customerProfiles.push(customerProfile);
    customerToken = signJwt({ userId: customerUserId, role: UserRole.CUSTOMER, phone: customerUser.phone }, getEnv().JWT_SECRET);

    // 3. Catalog setup
    const cat = { id: generateTestUuid('cat'), name: 'Field Services', slug: 'field-services', isActive: true };
    mockPrisma.categories.push(cat);
    const srv = {
      id: generateTestUuid('srv'),
      categoryId: cat.id,
      name: '[TEST] GPS Navigation Field Test',
      slug: 'test-gps-nav',
      basePricePaise: BigInt(49900),
      isActive: true
    };
    mockPrisma.services.push(srv);

    app = await buildApp(mockPrisma as any);
  });

  afterAll(async () => {
    await app.close();
  });

  let testBookingId: string;

  describe('1. Dev Test Booking Creation & Security Gates', () => {
    it('rejects unauthenticated request to /dev/test-booking with 401', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/dev/test-booking',
        payload: {}
      });
      expect(res.statusCode).toBe(401);
    });

    it('creates clearly labelled test booking assigned to worker with 201', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/dev/test-booking',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          address: {
            latitude: 28.6289,
            longitude: 77.2180,
            line1: 'Test Destination Site',
            city: 'New Delhi'
          }
        }
      });

      expect(res.statusCode).toBe(201);
      const body = res.json();
      expect(body.success).toBe(true);
      expect(body.data.bookingReference).toMatch(/^TEST-GPS-/);
      expect(body.data.status).toBe('ASSIGNED');
      expect(body.data.workerUserId).toBe(workerUserId);

      testBookingId = body.data.bookingId;
      expect(testBookingId).toBeTruthy();

      // Verify audit log has assignment
      const audit = mockPrisma.auditLogs.find(a => a.entityId === testBookingId && a.action === 'ADMIN_WORKER_ASSIGNED');
      expect(audit).toBeTruthy();
      expect(audit.newState.workerUserId).toBe(workerUserId);
    });
  });

  describe('2. Worker Active Job Fetch & State Machine Transition', () => {
    it('worker fetches active assigned job', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/jobs/active',
        headers: { authorization: `Bearer ${workerToken}` }
      });

      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data).toBeTruthy();
      expect(data.id).toBe(testBookingId);
      expect(data.status).toBe('ASSIGNED');
    });

    it('worker transitions job to WORKER_EN_ROUTE', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${testBookingId}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          status: 'WORKER_EN_ROUTE'
        }
      });

      expect(res.statusCode).toBe(200);
      const booking = mockPrisma.bookings.find(b => b.id === testBookingId);
      expect(booking.status).toBe(BookingStatus.WORKER_EN_ROUTE);
    });
  });

  describe('3. Real GPS Telemetry Updates & Stale Rejection', () => {
    it('worker sends live valid coordinates successfully', async () => {
      const liveLat = 28.6200;
      const liveLng = 77.2120;
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/location`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          latitude: liveLat,
          longitude: liveLng,
          accuracy: 8.5,
          heading: 90.0,
          speed: 12.5,
          timestamp: new Date().toISOString()
        }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);

      const workerProfile = mockPrisma.workerProfiles.find(w => w.userId === workerUserId);
      expect(workerProfile.currentLat).toBe(liveLat);
      expect(workerProfile.currentLng).toBe(liveLng);
    });

    it('rejects stale GPS coordinates (>10 minutes old) with 400 STALE_LOCATION', async () => {
      const staleTimestamp = new Date(Date.now() - 15 * 60 * 1000).toISOString();
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/location`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          latitude: 28.6250,
          longitude: 77.2150,
          timestamp: staleTimestamp
        }
      });

      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('STALE_LOCATION');
    });
  });

  describe('4. Customer Live Tracking & Timestamp/Stale Verification', () => {
    it('customer reads fresh worker location and ETA', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${testBookingId}/tracking`,
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect(res.statusCode).toBe(200);
      const tracking = res.json().data;
      expect(tracking.bookingId).toBe(testBookingId);
      expect(tracking.bookingStatus).toBe(BookingStatus.WORKER_EN_ROUTE);
      expect(tracking.isAssigned).toBe(true);

      expect(tracking.workerLocation).toBeTruthy();
      expect(tracking.workerLocation.latitude).toBe(28.6200);
      expect(tracking.workerLocation.longitude).toBe(77.2120);
      expect(tracking.workerLocation.isStale).toBe(false);
      expect(tracking.workerArrival.hasArrived).toBe(false);
    });

    it('unauthorized user cannot view tracking', async () => {
      const strangerId = generateTestUuid('usr-stranger');
      const strangerToken = signJwt({ userId: strangerId, role: UserRole.CUSTOMER, phone: '+919000000000' }, getEnv().JWT_SECRET);
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${testBookingId}/tracking`,
        headers: { authorization: `Bearer ${strangerToken}` }
      });

      expect(res.statusCode).toBe(403);
    });
  });

  describe('5. Worker Arrival & Tracking Teardown', () => {
    it('refuses arrival without a GPS fix unless overridden', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/arrive`,
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(res.statusCode).toBe(422);
      expect(res.json().error.code).toBe('LOCATION_REQUIRED');
      expect(mockPrisma.auditLogs.some(a => a.entityId === testBookingId && a.action === 'WORKER_ARRIVED')).toBe(false);
    });

    it('worker marks arrival at location (WORKER_ARRIVED)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/arrive`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { latitude: 28.6289, longitude: 77.2180, accuracyMeters: 10 }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);

      // Verify arrival audit log
      const arrivalAudit = mockPrisma.auditLogs.find(a => a.entityId === testBookingId && a.action === 'WORKER_ARRIVED');
      expect(arrivalAudit).toBeTruthy();
    });

    it('customer tracking reflects worker arrival status', async () => {
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/bookings/${testBookingId}/tracking`,
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect(res.statusCode).toBe(200);
      const tracking = res.json().data;
      expect(tracking.workerArrival.hasArrived).toBe(true);
      expect(tracking.workerArrival.arrivedAt).toBeTruthy();
    });

    it('location update is rejected once booking is CANCELLED (terminal teardown)', async () => {
      // Cancel booking
      const bk = mockPrisma.bookings.find(b => b.id === testBookingId);
      bk.status = BookingStatus.CANCELLED;

      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/location`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          latitude: 28.6300,
          longitude: 77.2200
        }
      });

      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('TERMINAL_JOB_STATE');
    });
  });
});
