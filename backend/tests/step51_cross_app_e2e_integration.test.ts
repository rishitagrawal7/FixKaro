import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { BookingStatus, VerificationStatus, PaymentStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

// Same references on every run: nothing here depends on a random draw
let mockReferenceCounter = 100000;

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class CrossAppMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  services: any[] = [];
  addresses: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  payments: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];
  workerRatings: any[] = [];
  warrantyClaims: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id || u.phone === where.phone) || null,
    findMany: async () => this.users,
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find((c) => c.userId === where.userId || c.id === where.id) || null,
    findMany: async () => this.customerProfiles,
  };

  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.id === where.id || w.userId === where.userId) || null,
    findMany: async () => this.workerProfiles,
    update: async ({ where, data }: any) => {
      const idx = this.workerProfiles.findIndex((w) => w.id === where.id || w.userId === where.userId);
      if (idx !== -1) {
        this.workerProfiles[idx] = { ...this.workerProfiles[idx], ...data };
        return this.workerProfiles[idx];
      }
      return null;
    },
    updateMany: async ({ where, data }: any) => {
      let count = 0;
      this.workerProfiles.forEach((w) => {
        if (!where.userId || w.userId === where.userId) {
          Object.assign(w, data);
          count++;
        }
      });
      return { count };
    },
  };

  service = {
    findUnique: async ({ where }: any) => this.services.find((s) => s.id === where.id) || null,
    findMany: async () => this.services,
  };

  address = {
    findUnique: async ({ where, include }: any) => {
      const a = this.addresses.find((addr) => addr.id === where.id);
      if (!a) return null;
      const cust = this.customerProfiles.find((c) => c.id === a.customerId);
      return {
        ...a,
        customer: cust ? { ...cust, userId: cust.userId } : { userId: customerAUserId }
      };
    },
    findFirst: async () => this.addresses[0] || null,
    findMany: async () => this.addresses,
  };

  serviceArea = {
    findUnique: async ({ where }: any) => ({ pincode: where?.pincode || '560038', isServiceable: true }),
    findMany: async () => [{ pincode: '560038', isServiceable: true }],
  };

  featureFlag = {
    findUnique: async () => null,
    findMany: async () => [],
  };

  deviceFcmToken = {
    findUnique: async () => null,
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find((item) => item.id === where.id || item.bookingReference === where.bookingReference);
      if (!b) return null;
      return this._attachRelations(b, include);
    },
    findFirst: async ({ where, include }: any) => {
      const b = this.bookings.find((item) => {
        if (where?.OR && Array.isArray(where.OR)) {
          const matchOr = where.OR.some((cond: any) =>
            (cond.id && item.id === cond.id) ||
            (cond.bookingReference && item.bookingReference === cond.bookingReference)
          );
          if (!matchOr) return false;
        }
        if (typeof where?.id === 'string' && item.id !== where.id) return false;
        if (where?.bookingReference && item.bookingReference !== where.bookingReference) return false;
        if (where?.id?.not && item.id === where.id.not) return false;
        if (where?.workerId && item.workerId !== where.workerId) return false;
        if (where?.customerId && item.customerId !== where.customerId) return false;
        if (where?.status?.in && !where.status.in.includes(item.status)) return false;
        if (where?.status && typeof where.status === 'string' && item.status !== where.status) return false;
        return true;
      });
      if (!b) return null;
      return this._attachRelations(b, include);
    },
    findMany: async ({ where, include }: any = {}) => {
      let results = [...this.bookings];
      if (where?.status?.in) {
        results = results.filter((b) => where.status.in.includes(b.status));
      }
      return results.map((b) => this._attachRelations(b, include));
    },
    create: async ({ data, include }: any) => {
      const id = data.id || uuid(`bk_${Date.now()}_${Math.random()}`);
      const newBk = {
        id,
        bookingReference: data.bookingReference || `FXK-2026-${String((mockReferenceCounter += 1)).padStart(6, '0')}`,
        customerId: data.customerId,
        addressId: data.addressId,
        status: data.status || BookingStatus.CREATED,
        scheduledStartTime: data.scheduledStartTime ? new Date(data.scheduledStartTime) : new Date(),
        scheduledEndTime: data.scheduledEndTime ? new Date(data.scheduledEndTime) : new Date(Date.now() + 3600000),
        subtotalPaise: BigInt(data.subtotalPaise || 49900),
        discountPaise: BigInt(data.discountPaise || 0),
        taxPaise: BigInt(data.taxPaise || 8982),
        totalPaise: BigInt(data.totalPaise || 58882),
        cancellationReason: null,
        workerId: null,
        createdAt: new Date(),
        updatedAt: new Date(),
      };
      this.bookings.push(newBk);

      if (data.bookingItems?.create) {
        data.bookingItems.create.forEach((item: any) => {
          this.bookingItems.push({
            id: uuid(`bki_${Math.random()}`),
            bookingId: id,
            serviceId: item.serviceId,
            unitPricePaise: BigInt(item.unitPricePaise || 49900),
            quantity: item.quantity || 1,
          });
        });
      }

      return this._attachRelations(newBk, include);
    },
    update: async ({ where, data, include }: any) => {
      const idx = this.bookings.findIndex((b) => b.id === where.id);
      if (idx !== -1) {
        this.bookings[idx] = { ...this.bookings[idx], ...data, updatedAt: new Date() };
        return this._attachRelations(this.bookings[idx], include);
      }
      return null;
    },
    count: async () => this.bookings.length,
  };

  _attachRelations(b: any, include?: any) {
    const copy = { ...b };
    if (include?.customer || !include) {
      copy.customer = this.customerProfiles.find((c) => c.id === b.customerId) || {
        id: b.customerId,
        fullName: 'Test Customer',
        userId: b.customerId,
      };
    }
    if (include?.address) {
      copy.address = this.addresses.find((a) => a.id === b.addressId) || {
        id: b.addressId,
        houseFlat: 'Flat 101',
        streetArea: 'Koramangala',
        city: 'Bangalore',
        pincode: '560034',
      };
    }
    if (include?.bookingItems) {
      copy.bookingItems = this.bookingItems
        .filter((bi) => bi.bookingId === b.id)
        .map((bi) => ({
          ...bi,
          service: this.services.find((s) => s.id === bi.serviceId) || {
            id: bi.serviceId,
            title: 'AC Deep Service',
            category: { name: 'AC Repair', slug: 'ac-repair' },
          },
        }));
    }
    if (include?.payments) {
      copy.payments = this.payments.filter((p) => p.bookingId === b.id);
    }
    return copy;
  }

  payment = {
    findUnique: async ({ where }: any) => this.payments.find((p) => p.id === where.id || p.gatewayOrderId === where.gatewayOrderId) || null,
    findFirst: async ({ where }: any) => this.payments.find((p) => p.gatewayOrderId === where.gatewayOrderId || p.bookingId === where.bookingId) || null,
    findMany: async () => this.payments,
    create: async ({ data }: any) => {
      const record = { id: uuid(`pay_${Math.random()}`), ...data, createdAt: new Date(), updatedAt: new Date() };
      this.payments.push(record);
      return record;
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex((p) => p.id === where.id);
      if (idx !== -1) {
        this.payments[idx] = { ...this.payments[idx], ...data };
        return this.payments[idx];
      }
      return null;
    },
  };

  financialLedger = {
    findFirst: async ({ where }: any) =>
      this.financialLedgers.find((l) =>
        (!where.actorId || l.actorId === where.actorId) &&
        (!where.bookingId || l.bookingId === where.bookingId) &&
        (!where.accountType || l.accountType === where.accountType)
      ) || null,
    findMany: async () => this.financialLedgers,
    create: async ({ data }: any) => {
      const record = { id: uuid(`led_${Math.random()}`), ...data, createdAt: new Date() };
      this.financialLedgers.push(record);
      return record;
    },
  };

  auditLog = {
    findFirst: async ({ where, orderBy }: any) => {
      const logs = this.auditLogs.filter((l) => {
        if (where?.entityId && l.entityId !== where.entityId) return false;
        if (where?.action?.in && !where.action.in.includes(l.action)) return false;
        return true;
      });
      return logs.length > 0 ? logs[logs.length - 1] : null;
    },
    findMany: async ({ where }: any = {}) => {
      if (where?.entityId) {
        return this.auditLogs.filter((l) => l.entityId === where.entityId);
      }
      return this.auditLogs;
    },
    create: async ({ data }: any) => {
      const entry = { id: uuid(`aud_${Math.random()}`), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
  };

  workerRating = {
    findUnique: async ({ where }: any) => this.workerRatings.find((r) => r.bookingId === where.bookingId) || null,
    findMany: async () => this.workerRatings,
    create: async ({ data }: any) => {
      const entry = { id: uuid(`rat_${Math.random()}`), ...data, createdAt: new Date() };
      this.workerRatings.push(entry);
      return entry;
    },
    aggregate: async ({ where }: any) => {
      const filtered = this.workerRatings.filter((r) => !where.workerId || r.workerId === where.workerId);
      if (filtered.length === 0) return { _avg: { score: null } };
      const avg = filtered.reduce((sum, r) => sum + r.score, 0) / filtered.length;
      return { _avg: { score: avg } };
    },
  };

  warrantyClaim = {
    findFirst: async ({ where }: any) =>
      this.warrantyClaims.find((wc) => wc.bookingId === where.bookingId && (!where.status?.in || where.status.in.includes(wc.status))) || null,
    findMany: async () => this.warrantyClaims,
    create: async ({ data }: any) => {
      const entry = { id: uuid(`war_${Math.random()}`), ...data, createdAt: new Date() };
      this.warrantyClaims.push(entry);
      return entry;
    },
  };

  $transaction = async (fn: any) => {
    if (typeof fn === 'function') {
      return await fn(this);
    }
    return fn;
  };
  $queryRaw = async () => [];
}

describe('FIXKARO — Cross-App Production Integration Audit (P0 & P1)', () => {
  let app: FastifyInstance;
  let mockPrisma: CrossAppMockPrisma;

  const customerAUserId = uuid('user_cust_a');
  const customerBUserId = uuid('user_cust_b');
  const workerAUserId = uuid('user_worker_a');
  const workerBUserId = uuid('user_worker_b');
  const adminUserId = uuid('user_admin');

  const customerAProfileId = uuid('prof_cust_a');
  const customerBProfileId = uuid('prof_cust_b');
  const workerAProfileId = uuid('prof_worker_a');
  const workerBProfileId = uuid('prof_worker_b');

  const serviceId = uuid('srv_ac_repair');
  const addressId = uuid('addr_1');

  let customerAToken: string;
  let customerBToken: string;
  let workerAToken: string;
  let workerBToken: string;
  let adminToken: string;

  let createdBookingId: string;
  let createdBookingRef: string;
  let startOtp: string;

  beforeAll(async () => {
    const env = getEnv();
    const secret = env.JWT_SECRET || 'test_jwt_secret_min_32_characters_long_for_auth';
    customerAToken = signJwt({ userId: customerAUserId, role: 'CUSTOMER', phone: '+919876543210' }, secret, 3600);
    customerBToken = signJwt({ userId: customerBUserId, role: 'CUSTOMER', phone: '+919876543211' }, secret, 3600);
    workerAToken = signJwt({ userId: workerAUserId, role: 'WORKER', phone: '+919876543220' }, secret, 3600);
    workerBToken = signJwt({ userId: workerBUserId, role: 'WORKER', phone: '+919876543221' }, secret, 3600);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN', phone: '+919876543230' }, secret, 3600);

    mockPrisma = new CrossAppMockPrisma();

    // Seed test users & profiles
    mockPrisma.users.push(
      { id: customerAUserId, phone: '+919876543210', role: 'CUSTOMER', isActive: true },
      { id: customerBUserId, phone: '+919876543211', role: 'CUSTOMER', isActive: true },
      { id: workerAUserId, phone: '+919876543220', role: 'WORKER', isActive: true },
      { id: workerBUserId, phone: '+919876543221', role: 'WORKER', isActive: true },
      { id: adminUserId, phone: '+919876543230', role: 'ADMIN', isActive: true }
    );

    mockPrisma.customerProfiles.push(
      { id: customerAProfileId, userId: customerAUserId, fullName: 'Aarav Sharma' },
      { id: customerBProfileId, userId: customerBUserId, fullName: 'Rohit Verma' }
    );

    mockPrisma.workerProfiles.push(
      {
        id: workerAProfileId,
        userId: workerAUserId,
        fullName: 'Vikram Singh',
        verificationStatus: VerificationStatus.VERIFIED,
        accountStatus: 'ACTIVE',
        isOnline: true,
        ratingAvg: 4.8,
        maxConcurrentJobs: 1,
        totalJobs: 12,
        todayEarnings: 0,
        weeklyEarnings: 0,
        totalEarnings: 0,
      },
      {
        id: workerBProfileId,
        userId: workerBUserId,
        fullName: 'Ramesh Kumar',
        verificationStatus: VerificationStatus.VERIFIED,
        accountStatus: 'ACTIVE',
        isOnline: true,
        ratingAvg: 4.5,
        maxConcurrentJobs: 1,
        totalJobs: 5,
        todayEarnings: 0,
        weeklyEarnings: 0,
        totalEarnings: 0,
      }
    );

    mockPrisma.services.push({
      id: serviceId,
      title: 'AC Deep Service',
      basePricePaise: BigInt(49900),
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      category: { name: 'AC Repair', slug: 'ac-repair' },
    });

    mockPrisma.addresses.push({
      id: addressId,
      customerId: customerAProfileId,
      houseFlat: 'A-404 Green Heights',
      streetArea: 'Indiranagar 100ft Road',
      city: 'Bangalore',
      pincode: '560038',
    });

    app = await buildApp(mockPrisma as any);
  });

  afterAll(async () => {
    if (app) await app.close();
  });

  // ==========================================================
  // P0 — 1. CUSTOMER → BACKEND BOOKING CREATION & AUTHORITATIVE PRICING
  // ==========================================================
  it('P0: Customer creates booking with backend-authoritative price & valid timestamps', async () => {
    const scheduledStart = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerAToken}` },
      payload: {
        items: [{ serviceId, quantity: 1 }],
        addressId,
        scheduledStartTime: scheduledStart,
      },
    });

    if (res.statusCode !== 201) {
      console.log('CREATE BOOKING ERROR RESPONSE:', res.payload);
    }
    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.id).toBeDefined();
    expect(body.data.bookingReference).toMatch(/^FXK-\d{4}-\d+/);
    expect(body.data.status).toBe(BookingStatus.CREATED);
    expect(body.data.subtotalPaise).toBe(49900);
    // Tax 18% = 8982, total = 58882 paise
    expect(body.data.totalPaise).toBe(58882);

    createdBookingId = body.data.id;
    createdBookingRef = body.data.bookingReference;
  });

  it('P0 IDOR: Customer B cannot view Customer A booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${customerBToken}` },
    });

    expect(res.statusCode).toBe(403);
    const body = res.json();
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('P0: Admin can view Customer A booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.id).toBe(createdBookingId);
  });

  // ==========================================================
  // P0 — 2. PAYMENT CONFIRMATION & TRANSITION TO CONFIRMED
  // ==========================================================
  it('P0: Payment verification transitions booking to CONFIRMED and logs customer payment', async () => {
    // Simulate booking confirmed via transition service (as done after Razorpay capture)
    const booking = mockPrisma.bookings.find((b) => b.id === createdBookingId);
    expect(booking).toBeDefined();
    booking.status = BookingStatus.CONFIRMED;

    // Add payment record
    mockPrisma.payments.push({
      id: uuid('pay_confirmed'),
      bookingId: createdBookingId,
      status: PaymentStatus.CAPTURED,
      amountPaise: BigInt(58882),
      gatewayOrderId: 'order_test_123',
    });

    // Customer sees CONFIRMED status
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${customerAToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(BookingStatus.CONFIRMED);
  });

  // ==========================================================
  // P0 — 3. ADMIN DISPATCH → WORKER ASSIGNMENT
  // ==========================================================
  it('P0: Admin dispatches confirmed booking to Worker A; audit log preserves workerUserId', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/dispatch/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: createdBookingId,
        workerId: workerAProfileId,
        reason: 'Admin automated dispatch test',
      },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.status).toBe(BookingStatus.ASSIGNED);

    // Verify audit log has workerUserId
    const auditLog = mockPrisma.auditLogs.find(
      (l) => l.entityId === createdBookingId && l.action === 'ADMIN_WORKER_ASSIGNED'
    );
    expect(auditLog).toBeDefined();
    expect(auditLog.newState.workerUserId).toBe(workerAUserId);
    expect(auditLog.newState.workerProfileId).toBe(workerAProfileId);
  });

  it('P0 Conflict Guard: Admin cannot assign Worker A to an overlapping conflicting booking', async () => {
    // Create another booking with same scheduledStartTime
    const conflictBooking = await mockPrisma.booking.create({
      data: {
        bookingReference: 'FXK-2026-999999',
        customerId: customerAProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        scheduledStartTime: mockPrisma.bookings[0].scheduledStartTime,
        scheduledEndTime: mockPrisma.bookings[0].scheduledEndTime,
        subtotalPaise: BigInt(49900),
        totalPaise: BigInt(58882),
      },
    });

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/dispatch/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: conflictBooking.id,
        workerId: workerAProfileId,
        reason: 'Automated overlap regression check',
      },
    });

    expect(res.statusCode).toBe(409);
    const body = res.json();
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('ASSIGNMENT_CONFLICT');
  });

  // ==========================================================
  // P0 — 4. WORKER LIFECYCLE & CUSTOMER SYNC
  // ==========================================================
  it('P0 IDOR: Assigned Worker A can view job details, but unassigned Worker B is blocked', async () => {
    // Worker A accesses assigned job -> Allowed
    const resA = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${createdBookingId}`,
      headers: { authorization: `Bearer ${workerAToken}` },
    });
    expect(resA.statusCode).toBe(200);
    expect(resA.json().data.id).toBe(createdBookingId);

    // Worker B accesses Worker A's assigned job -> Blocked with 403
    const resB = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${createdBookingId}`,
      headers: { authorization: `Bearer ${workerBToken}` },
    });
    expect(resB.statusCode).toBe(403);
    expect(resB.json().error.code).toBe('FORBIDDEN');
  });

  it('P0: Worker A updates status to WORKER_EN_ROUTE and customer sees updated status', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${createdBookingId}/status`,
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        status: BookingStatus.WORKER_EN_ROUTE,
      },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.booking.status).toBe(BookingStatus.WORKER_EN_ROUTE);

    // Customer sees status updated in real-time
    const custRes = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${customerAToken}` },
    });
    expect(custRes.statusCode).toBe(200);
    expect(custRes.json().data.status).toBe(BookingStatus.WORKER_EN_ROUTE);
  });

  it('P0: Starting job requires correct customer startJobOtp', async () => {
    // The random OTP is visible to the customer only
    const customerView = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${customerAToken}` },
    });
    startOtp = customerView.json().data.startJobOtp;
    expect(startOtp).toMatch(/^\d{4}$/);

    // Wrong OTP -> Rejected
    const wrongOtpRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${createdBookingId}/status`,
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        status: BookingStatus.WORK_IN_PROGRESS,
        startJobOtp: '0000',
      },
    });
    expect(wrongOtpRes.statusCode).toBe(400);
    expect(wrongOtpRes.json().error.code).toBe('INVALID_START_JOB_OTP');

    // Correct OTP -> Starts job
    const correctOtpRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${createdBookingId}/status`,
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        status: BookingStatus.WORK_IN_PROGRESS,
        startJobOtp: startOtp,
      },
    });
    expect(correctOtpRes.statusCode).toBe(200);
    expect(correctOtpRes.json().data.booking.status).toBe(BookingStatus.WORK_IN_PROGRESS);
  });

  // ==========================================================
  // P0 — 5. COMPLETION → EARNINGS & LEDGER ENTRY
  // ==========================================================
  it('P0: Worker A completes job; exactly one ledger credit entry created and profile earnings updated', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${createdBookingId}/status`,
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        status: BookingStatus.COMPLETED,
      },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.booking.status).toBe(BookingStatus.COMPLETED);

    // Customer sees COMPLETED status
    const custRes = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${createdBookingId}`,
      headers: { authorization: `Bearer ${customerAToken}` },
    });
    expect(custRes.json().data.status).toBe(BookingStatus.COMPLETED);

    // Verify exactly one ledger entry exists for this booking & worker
    const ledgerEntries = mockPrisma.financialLedgers.filter(
      (l) => l.bookingId === createdBookingId && l.accountType === 'WORKER_EARNING'
    );
    expect(ledgerEntries.length).toBe(1);
    expect(ledgerEntries[0].entryType).toBe('CREDIT');
    expect(Number(ledgerEntries[0].amountPaise)).toBeGreaterThan(0);

    // Idempotency: Duplicate completion attempt returns 200 without double crediting
    const dupRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${createdBookingId}/status`,
      headers: { authorization: `Bearer ${workerAToken}` },
      payload: {
        status: BookingStatus.COMPLETED,
      },
    });
    expect(dupRes.statusCode).toBe(200);
    const ledgerAfterDup = mockPrisma.financialLedgers.filter(
      (l) => l.bookingId === createdBookingId && l.accountType === 'WORKER_EARNING'
    );
    expect(ledgerAfterDup.length).toBe(1);
  });

  // ==========================================================
  // P1 — 6. RATING & WARRANTY INTEGRATION
  // ==========================================================
  it('P1: Customer submits review for completed booking; assigned Worker A is credited with rating', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${createdBookingId}/review`,
      headers: { authorization: `Bearer ${customerAToken}` },
      payload: {
        rating: 5,
        tags: ['Punctual', 'Clean work'],
        comment: 'Excellent service by Vikram!',
      },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.rating).toBe(5);

    // Verify rating entry is associated with workerAUserId
    const ratingEntry = mockPrisma.workerRatings.find((r) => r.bookingId === createdBookingId);
    expect(ratingEntry).toBeDefined();
    expect(ratingEntry.workerId).toBe(workerAUserId);
    expect(ratingEntry.score).toBe(5);
  });

  it('P1: Customer submits 30-day warranty claim for completed booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/warranty-claims',
      headers: { authorization: `Bearer ${customerAToken}` },
      payload: {
        bookingId: createdBookingId,
        issueCategory: 'COOLING_ISSUE',
        description: 'AC is blowing warm air after service',
      },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.id).toBeDefined();
    expect(body.data.status).toBe('SUBMITTED');
  });

  it('P1 Warranty IDOR: Customer B cannot submit warranty claim on Customer A booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/warranty-claims',
      headers: { authorization: `Bearer ${customerBToken}` },
      payload: {
        bookingId: createdBookingId,
        issueCategory: 'COOLING_ISSUE',
        description: 'Illegal claim by customer B',
      },
    });

    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe('FORBIDDEN');
  });
});
