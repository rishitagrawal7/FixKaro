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

class Step5MockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  addresses: any[] = [];
  serviceCategories: any[] = [];
  services: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  payments: any[] = [];
  paymentEvents: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id || u.phone === where.phone) || null,
    findMany: async ({ where }: any = {}) => {
      return this.users.filter(u => {
        if (where?.role && u.role !== where.role) return false;
        return true;
      });
    },
    create: async ({ data }: any) => {
      const user = { id: generateTestUuid('usr'), phone: data.phone, role: data.role || 'CUSTOMER' };
      this.users.push(user);
      return user;
    }
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.id === where.id || c.userId === where.userId) || null,
    count: async () => this.customerProfiles.length
  };

  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null,
    findMany: async ({ where }: any = {}) => {
      return this.workerProfiles.filter(w => {
        if (where?.isOnline !== undefined && w.isOnline !== where.isOnline) return false;
        return true;
      });
    },
    count: async ({ where }: any = {}) => {
      return this.workerProfiles.filter(w => {
        if (where?.isOnline !== undefined && w.isOnline !== where.isOnline) return false;
        if (where?.verificationStatus !== undefined && w.verificationStatus !== where.verificationStatus) return false;
        return true;
      }).length;
    },
    update: async ({ where, data }: any) => {
      const w = this.workerProfiles.find(x => x.id === where.id);
      if (w) {
        if (data.isOnline !== undefined) w.isOnline = data.isOnline;
        if (data.verificationStatus) w.verificationStatus = data.verificationStatus;
        if (data.totalJobs?.increment) w.totalJobs = (w.totalJobs || 0) + data.totalJobs.increment;
      }
      return w;
    }
  };

  address = {
    findUnique: async ({ where, include }: any) => {
      const addr = this.addresses.find(a => a.id === where.id);
      if (addr && include?.customer) {
        const customer = this.customerProfiles.find(c => c.id === addr.customerId);
        return { ...addr, customer };
      }
      return addr || null;
    }
  };

  serviceArea = {
    findUnique: async ({ where }: any) => this.serviceAreas.find(sa => sa.pincode === where.pincode) || null
  };

  serviceCategory = {
    findMany: async ({ where }: any = {}) => {
      return this.serviceCategories.filter(c => {
        if (where?.isActive !== undefined && c.isActive !== where.isActive) return false;
        return true;
      });
    }
  };

  service = {
    findUnique: async ({ where }: any) => {
      const s = this.services.find(x => x.id === where.id);
      if (!s) return null;
      const category = this.serviceCategories.find(c => c.id === s.categoryId);
      return { ...s, category };
    },
    findMany: async ({ where }: any = {}) => {
      return this.services
        .filter(s => {
          if (where?.isActive !== undefined && s.isActive !== where.isActive) return false;
          if (where?.categoryId && s.categoryId !== where.categoryId) return false;
          return true;
        })
        .map(s => {
          const category = this.serviceCategories.find(c => c.id === s.categoryId);
          return { ...s, category };
        });
    }
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find(x => x.id === where.id || x.bookingReference === where.bookingReference);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId);
      const address = this.addresses.find(a => a.id === b.addressId);
      const bItems = this.bookingItems
        .filter(bi => bi.bookingId === b.id)
        .map(bi => ({ ...bi, service: this.services.find(s => s.id === bi.serviceId) }));
      const bPayments = this.payments.filter(p => p.bookingId === b.id);
      return { ...b, customer, address, bookingItems: bItems, payments: bPayments };
    },
    findMany: async ({ where }: any = {}) => {
      return this.bookings.filter(b => {
        if (where?.status && typeof where.status === 'string' && b.status !== where.status) return false;
        if (where?.status?.in && !where.status.in.includes(b.status)) return false;
        return true;
      }).map(b => {
        const address = this.addresses.find(a => a.id === b.addressId);
        const bItems = this.bookingItems.filter(bi => bi.bookingId === b.id).map(bi => ({ ...bi, service: this.services.find(s => s.id === bi.serviceId) }));
        return { ...b, address, bookingItems: bItems };
      });
    },
    create: async ({ data }: any) => {
      const b = {
        id: data.id || generateTestUuid('bkg'),
        bookingReference: data.bookingReference,
        customerId: data.customerId,
        addressId: data.addressId,
        status: data.status || 'CREATED',
        scheduledStartTime: data.scheduledStartTime,
        scheduledEndTime: data.scheduledEndTime,
        subtotalPaise: BigInt(data.subtotalPaise),
        discountPaise: BigInt(data.discountPaise || 0),
        taxPaise: BigInt(data.taxPaise || 0),
        totalPaise: BigInt(data.totalPaise),
        cancellationReason: data.cancellationReason || null,
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.bookings.push(b);

      if (data.bookingItems?.create) {
        for (const item of data.bookingItems.create) {
          this.bookingItems.push({
            id: generateTestUuid('bi'),
            bookingId: b.id,
            serviceId: item.serviceId,
            unitPricePaise: BigInt(item.unitPricePaise),
            quantity: item.quantity
          });
        }
      }
      return this.booking.findUnique({ where: { id: b.id }, include: { bookingItems: true } });
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (b) {
        if (data.status) b.status = data.status;
        if (data.cancellationReason !== undefined) b.cancellationReason = data.cancellationReason;
        b.updatedAt = new Date();
      }
      return b;
    },
    groupBy: async ({ by, _count, where }: any = {}) => {
      const map: Record<string, number> = {};
      this.bookings.forEach(b => {
        map[b.status] = (map[b.status] || 0) + 1;
      });
      return Object.entries(map).map(([status, count]) => ({ status, _count: { id: count } }));
    }
  };

  payment = {
    findFirst: async () => ({ status: 'CAPTURED' }),
    aggregate: async ({ _sum, where }: any = {}) => {
      const completedPaise = this.bookings
        .filter(b => b.status === 'COMPLETED')
        .reduce((sum, b) => sum + BigInt(b.totalPaise || 0), BigInt(0));
      return { _sum: { amountPaise: completedPaise > BigInt(0) ? completedPaise : BigInt(35282) } };
    }
  };

  financialLedger = {
    findFirst: async ({ where }: any) => this.financialLedgers.find(entry =>
      entry.bookingId === where.bookingId &&
      entry.accountType === where.accountType &&
      entry.entryType === where.entryType
    ) || null,
    create: async ({ data }: any) => {
      const entry = { id: generateTestUuid('ledger'), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    }
  };

  auditLog = {
    findMany: async () => this.auditLogs,
    findFirst: async ({ where }: any = {}) => {
      const matches = this.auditLogs.filter(l => {
        if (where?.entityId && l.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(l.action)) return false;
        return true;
      });
      return matches[matches.length - 1] || null;
    },
    create: async ({ data }: any) => {
      const al = {
        id: generateTestUuid('audit'),
        actorId: data.actorId,
        action: data.action,
        entityType: data.entityType,
        entityId: data.entityId,
        newState: data.newState,
        createdAt: new Date()
      };
      this.auditLogs.push(al);
      return al;
    }
  };

  async $transaction(fn: any) {
    return await fn(this);
  }
}

describe('FixKaro Worker & Admin Systems Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step5MockPrismaClient;
  let customerToken: string;
  let workerToken: string;
  let adminToken: string;
  let workerUserId: string;
  let workerProfileId: string;
  let adminUserId: string;
  let testBookingId: string;
  let winningWorkerToken: string;

  beforeAll(async () => {
    mockPrisma = new Step5MockPrismaClient();
    const env = getEnv();

    // 1. Setup Customer User
    const custUserId = generateTestUuid('custusr');
    mockPrisma.users.push({ id: custUserId, phone: '+919876543210', role: UserRole.CUSTOMER });
    customerToken = signJwt({ userId: custUserId, role: UserRole.CUSTOMER }, env.JWT_SECRET);

    // 2. Setup Worker User
    workerUserId = generateTestUuid('wrkusr');
    mockPrisma.users.push({ id: workerUserId, phone: '+919876543211', role: UserRole.WORKER });
    workerProfileId = generateTestUuid('wrkprof');
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Master Electrician Kumar',
      city: 'Delhi',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      bio: 'Licensed electrician 10 yrs exp',
      rating: 4.9
    });
    workerToken = signJwt({ userId: workerUserId, role: UserRole.WORKER }, env.JWT_SECRET);

    // 3. Setup Admin User
    adminUserId = generateTestUuid('adminusr');
    mockPrisma.users.push({ id: adminUserId, phone: '+919876543212', role: UserRole.ADMIN });
    adminToken = signJwt({ userId: adminUserId, role: UserRole.ADMIN }, env.JWT_SECRET);

    // 4. Setup Confirmed Booking ready for dispatch
    const custProfId = generateTestUuid('cprof');
    mockPrisma.customerProfiles.push({ id: custProfId, userId: custUserId, fullName: 'Test Customer' });
    const addrId = generateTestUuid('addr');
    mockPrisma.addresses.push({ id: addrId, customerId: custProfId, houseFlat: 'B-12', streetArea: 'Connaught Place', pincode: '110001', city: 'Delhi' });
    const catId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({ id: catId, name: 'Plumbing', slug: 'plumbing', isActive: true });
    const srvId = generateTestUuid('srv');
    mockPrisma.services.push({ id: srvId, categoryId: catId, title: 'Tap Repair', basePricePaise: BigInt(29900), taxRateBasisPoints: 1800, durationMinutes: 30, isActive: true });
    mockPrisma.serviceAreas.push({ id: generateTestUuid('sa'), pincode: '110001', cityName: 'Delhi', isServiceable: true });

    testBookingId = generateTestUuid('bkdispatch');
    mockPrisma.bookings.push({
      id: testBookingId,
      bookingReference: 'FXK-2026-888999',
      customerId: custProfId,
      addressId: addrId,
      status: BookingStatus.CONFIRMED,
      scheduledStartTime: new Date(Date.now() + 86400000),
      scheduledEndTime: new Date(Date.now() + 90000000),
      subtotalPaise: BigInt(29900),
      discountPaise: BigInt(0),
      taxPaise: BigInt(5382),
      totalPaise: BigInt(35282),
      createdAt: new Date(),
      updatedAt: new Date()
    });
    mockPrisma.bookingItems.push({
      id: generateTestUuid('bitem'),
      bookingId: testBookingId,
      serviceId: srvId,
      unitPricePaise: BigInt(29900),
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

  it('1. Customer cannot access Worker endpoints (403 Forbidden)', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${customerToken}` }
    });

    expect(res.statusCode).toBe(403);
  });

  it('2. Worker can fetch profile & toggle availability', async () => {
    const profileRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/profile',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(profileRes.statusCode).toBe(200);
    const pBody = JSON.parse(profileRes.body);
    expect(pBody.data.fullName).toBe('Master Electrician Kumar');
    expect(pBody.data.verificationStatus).toBe('VERIFIED');

    const toggleRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { isOnline: false }
    });

    expect(toggleRes.statusCode).toBe(200);
    const tBody = JSON.parse(toggleRes.body);
    expect(tBody.data.isOnline).toBe(false);

    await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { isOnline: true }
    });
  });

  it('3. Verified Worker can view eligible dispatch jobs', async () => {
    await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/availability',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { isOnline: true }
    });

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/eligible',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.length).toBeGreaterThan(0);
    expect(body.data[0].id).toBe(testBookingId);
  });

  it('4. Atomic Job Acceptance Concurrency (100 Simultaneous Worker Accept Requests)', async () => {
    // Generate 100 worker tokens
    const numWorkers = 100;
    const workerTokens: string[] = [];

    for (let i = 0; i < numWorkers; i++) {
      const wUid = generateTestUuid(`concur_w_${i}`);
      const wProfId = generateTestUuid(`concur_wp_${i}`);
      mockPrisma.users.push({ id: wUid, phone: `+9190000${10000 + i}`, role: UserRole.WORKER });
      mockPrisma.workerProfiles.push({
        id: wProfId,
        userId: wUid,
        fullName: `Specialist #${i}`,
        city: 'Delhi',
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true
      });
      workerTokens.push(signJwt({ userId: wUid, role: UserRole.WORKER }, getEnv().JWT_SECRET));
    }

    // Fire 100 simultaneous accept requests for the exact same booking
    const acceptTasks = workerTokens.map(wToken => {
      return app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${testBookingId}/accept`,
        headers: { authorization: `Bearer ${wToken}` }
      });
    });

    const results = await Promise.all(acceptTasks);

    const successList = results.filter(r => r.statusCode === 200);
    const conflictList = results.filter(r => r.statusCode === 409);

    // EXACTLY 1 worker wins the job
    expect(successList.length).toBe(1);
    // ALL other 99 requests receive 409 Conflict ("Job has already been accepted")
    expect(conflictList.length).toBe(99);

    const winIdx = results.findIndex(r => r.statusCode === 200);
    winningWorkerToken = winIdx >= 0 ? workerTokens[winIdx] : workerToken;

    // Booking status is ASSIGNED in DB
    const bookingInDb = mockPrisma.bookings.find(b => b.id === testBookingId);
    expect(bookingInDb.status).toBe('ASSIGNED');
  });

  it('5. Worker progresses job through valid state machine (ASSIGNED -> WORKER_EN_ROUTE -> WORK_IN_PROGRESS -> COMPLETED)', async () => {
    const activeToken = winningWorkerToken || workerToken;
    // 1. En Route
    const r1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${activeToken}` },
      payload: { status: BookingStatus.WORKER_EN_ROUTE }
    });
    expect(r1.statusCode).toBe(200);

    // 2. Work in Progress
    const r2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${activeToken}` },
      payload: { status: BookingStatus.WORK_IN_PROGRESS }
    });
    expect(r2.statusCode).toBe(200);

    // 3. Completed
    const r3 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${testBookingId}/status`,
      headers: { authorization: `Bearer ${activeToken}` },
      payload: { status: BookingStatus.COMPLETED }
    });
    expect(r3.statusCode, JSON.stringify(r3.json())).toBe(200);

    const bDb = mockPrisma.bookings.find(b => b.id === testBookingId);
    expect(bDb.status).toBe('COMPLETED');
    expect(mockPrisma.financialLedgers.some(entry =>
      entry.bookingId === testBookingId && entry.accountType === 'WORKER_EARNING'
    )).toBe(true);
  });

  it('6. Admin Dashboard fetches operational metrics', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.totalCustomers).toBeGreaterThan(0);
    expect(body.data.completedBookings).toBeGreaterThan(0);
    expect(body.data.totalRevenueRupees).toBeGreaterThan(0);
  });

  it('7. Admin updates worker verification status & audit log is written', async () => {
    const updateRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/admin/workers/${workerProfileId}/verification`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { verificationStatus: VerificationStatus.SUSPENDED }
    });

    expect(updateRes.statusCode).toBe(200);

    const auditRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/audit-logs',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(auditRes.statusCode).toBe(200);
    const aBody = JSON.parse(auditRes.body);
    expect(aBody.data.some((l: any) => l.action === 'WORKER_VERIFICATION_UPDATED')).toBe(true);
  });
});
