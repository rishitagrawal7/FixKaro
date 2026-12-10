import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { VerificationStatus, BookingStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setServiceAreaPrismaClient } from '../src/controllers/service-area.controller.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class GwaliorPilotMockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  auditLogs: any[] = [];
  serviceAreas: any[] = [];
  serviceCities: any[] = [];
  paymentRefunds: any[] = [];
  financialLedgers: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
    findMany: async () => this.users,
  };

  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.id === where.id || w.userId === where.userId) || null,
    findMany: async () => this.workerProfiles,
    update: async ({ where, data }: any) => {
      const idx = this.workerProfiles.findIndex((w) => w.id === where.id);
      if (idx !== -1) {
        this.workerProfiles[idx] = { ...this.workerProfiles[idx], ...data };
        return this.workerProfiles[idx];
      }
      return null;
    },
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find((item) => item.id === where.id);
      if (!b) return null;
      if (include?.payments) {
        return {
          ...b,
          payments: this.payments.filter((p) => p.bookingId === b.id).map((p) => ({
            ...p,
            refunds: this.paymentRefunds.filter((r) => r.paymentId === p.id)
          }))
        };
      }
      return b;
    },
    findMany: async () => this.bookings,
    update: async ({ where, data }: any) => {
      const idx = this.bookings.findIndex((b) => b.id === where.id);
      if (idx !== -1) {
        this.bookings[idx] = { ...this.bookings[idx], ...data };
        return this.bookings[idx];
      }
      return null;
    },
  };

  payment = {
    findUnique: async ({ where }: any) => this.payments.find((p) => p.id === where.id) || null,
    findMany: async () => this.payments.map((p) => ({
      ...p,
      refunds: this.paymentRefunds.filter((r) => r.paymentId === p.id),
      booking: this.bookings.find((b) => b.id === p.bookingId)
    })),
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex((p) => p.id === where.id);
      if (idx !== -1) {
        this.payments[idx] = { ...this.payments[idx], ...data };
        return this.payments[idx];
      }
      return null;
    },
  };

  serviceCity = {
    findUnique: async ({ where }: any) => this.serviceCities.find((c) => c.name === where.name || c.id === where.id) || null,
    findMany: async () => this.serviceCities.map((c) => ({
      ...c,
      areas: this.serviceAreas.filter((a) => a.cityId === c.id)
    })),
    create: async ({ data }: any) => {
      const rec = { id: uuid(`city-${data.name}`), ...data, createdAt: new Date() };
      this.serviceCities.push(rec);
      return rec;
    }
  };

  serviceArea = {
    findUnique: async ({ where, include }: any) => {
      const area = this.serviceAreas.find((a) => a.pincode === where.pincode || a.id === where.id);
      if (!area) return null;
      if (include?.city) {
        return { ...area, city: this.serviceCities.find((c) => c.id === area.cityId) };
      }
      return area;
    },
    findMany: async ({ where }: any = {}) => {
      let filtered = this.serviceAreas;
      if (where?.cityId) filtered = filtered.filter((a) => a.cityId === where.cityId);
      return filtered.map((a) => ({
        ...a,
        city: this.serviceCities.find((c) => c.id === a.cityId)
      }));
    },
    create: async ({ data }: any) => {
      const rec = { id: uuid(`area-${data.pincode}`), ...data, isServiceable: true, createdAt: new Date() };
      this.serviceAreas.push(rec);
      return rec;
    }
  };

  auditLog = {
    create: async ({ data }: any) => {
      const rec = { id: uuid(`audit-${Date.now()}`), ...data, createdAt: new Date() };
      this.auditLogs.push(rec);
      return rec;
    },
  };

  paymentRefund = {
    create: async ({ data }: any) => {
      const rec = { id: uuid(`refund-${Date.now()}`), ...data, createdAt: new Date() };
      this.paymentRefunds.push(rec);
      return rec;
    },
    findMany: async ({ where }: any) => {
      return this.paymentRefunds.filter((r) => {
        if (where.paymentId && r.paymentId !== where.paymentId) return false;
        if (where.status && typeof where.status === 'string' && r.status !== where.status) return false;
        if (where.status?.in && !where.status.in.includes(r.status)) return false;
        return true;
      });
    },
    update: async ({ where, data }: any) => {
      const refund = this.paymentRefunds.find((r) => r.id === where.id);
      if (!refund) return null;
      Object.assign(refund, data);
      return refund;
    },
  };

  couponRedemption = {
    findFirst: async () => null,
    updateMany: async () => ({ count: 0 }),
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const rec = { id: uuid(`ledger-${Date.now()}`), ...data, createdAt: new Date() };
      this.financialLedgers.push(rec);
      return rec;
    }
  };

  $transaction = async (fn: any) => {
    return fn(this);
  };
}

describe('Gwalior Pilot Operational Controls & Readiness Verification', () => {
  let app: FastifyInstance;
  let mockPrisma: GwaliorPilotMockPrisma;
  let adminToken: string;
  let staffToken: string;
  let customerToken: string;

  const adminUserId = uuid('admin-gwalior-ops');
  const staffUserId = uuid('staff-gwalior-ops');
  const customerUserId = uuid('cust-gwalior-ops');
  const workerUserId = uuid('wrk-gwalior-ops');
  const workerProfileId = uuid('wrk-profile-gwalior');
  const bookingId = uuid('bk-gwalior-pilot');
  const paymentId = uuid('pay-gwalior-pilot');

  beforeAll(async () => {
    mockPrisma = new GwaliorPilotMockPrisma();

    // 1. Seed admin, staff, customer
    mockPrisma.users.push(
      { id: adminUserId, phone: '+919999000001', role: 'ADMIN', isActive: true },
      { id: staffUserId, phone: '+919999000002', role: 'STAFF', isActive: true },
      { id: customerUserId, phone: '+919999000003', role: 'CUSTOMER', isActive: true },
      { id: workerUserId, phone: '+919999000004', role: 'WORKER', isActive: true }
    );

    // 2. Seed worker profile in PENDING status
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Ramesh Sharma',
      city: 'Gwalior',
      pincode: '474001',
      verificationStatus: VerificationStatus.PENDING,
      isOnline: true,
      ratingAvg: 4.8,
      totalJobs: 12
    });

    // 3. Seed Gwalior city and service areas
    const gwaliorCityId = uuid('city-gwalior');
    mockPrisma.serviceCities.push({
      id: gwaliorCityId,
      name: 'Gwalior',
      state: 'Madhya Pradesh',
      isEnabled: true
    });

    mockPrisma.serviceAreas.push(
      { id: uuid('sa-474001'), cityId: gwaliorCityId, pincode: '474001', areaName: 'Lashkar', isEnabled: true, isServiceable: true },
      { id: uuid('sa-474002'), cityId: gwaliorCityId, pincode: '474002', areaName: 'Morar', isEnabled: true, isServiceable: true },
      { id: uuid('sa-474004'), cityId: gwaliorCityId, pincode: '474004', areaName: 'Thatipur', isEnabled: true, isServiceable: true },
      { id: uuid('sa-474005'), cityId: gwaliorCityId, pincode: '474005', areaName: 'Maharaj Bada', isEnabled: true, isServiceable: true }
    );

    // 4. Seed booking with captured payment
    mockPrisma.bookings.push({
      id: bookingId,
      customerId: customerUserId,
      status: BookingStatus.CONFIRMED,
      totalPaise: 99900n, // ₹999
      scheduledStartTime: new Date(),
      createdAt: new Date()
    });

    mockPrisma.payments.push({
      id: paymentId,
      bookingId,
      amountPaise: 99900n,
      status: 'CAPTURED',
      gatewayPaymentId: 'pay_gw_live_12345',
      createdAt: new Date()
    });

    setAdminPrismaClient(mockPrisma as any);
    setServiceAreaPrismaClient(mockPrisma as any);

    const env = getEnv();
    adminToken = signJwt({ userId: adminUserId, phone: '+919999000001', role: 'ADMIN' }, env.JWT_SECRET);
    staffToken = signJwt({ userId: staffUserId, phone: '+919999000002', role: 'STAFF' }, env.JWT_SECRET);
    customerToken = signJwt({ userId: customerUserId, phone: '+919999000003', role: 'CUSTOMER' }, env.JWT_SECRET);

    app = await buildApp(mockPrisma as any);
  });

  afterAll(async () => {
    await app.close();
  });

  // 1. Worker KYC Approval Lifecycle: PENDING -> VERIFIED -> SUSPENDED -> REJECTED -> PENDING
  describe('1. Worker KYC Approval Lifecycle States', () => {
    it('allows Admin to verify worker KYC (VERIFIED)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'VERIFIED' }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.verificationStatus).toBe('VERIFIED');
      expect(mockPrisma.workerProfiles[0].verificationStatus).toBe('VERIFIED');
    });

    it('allows Admin to suspend worker KYC (SUSPENDED)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'SUSPENDED' }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.data.verificationStatus).toBe('SUSPENDED');
      expect(mockPrisma.workerProfiles[0].verificationStatus).toBe('SUSPENDED');
    });

    it('allows Admin to reject worker KYC (REJECTED)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'REJECTED' }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.data.verificationStatus).toBe('REJECTED');
      expect(mockPrisma.workerProfiles[0].verificationStatus).toBe('REJECTED');
    });

    it('allows Admin to reset worker KYC back to review queue (PENDING)', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'PENDING' }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.data.verificationStatus).toBe('PENDING');
      expect(mockPrisma.workerProfiles[0].verificationStatus).toBe('PENDING');
    });

    it('rejects invalid verification status with 400', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { verificationStatus: 'INVALID_STATUS' }
      });

      expect(res.statusCode).toBe(400);
    });

    it('blocks non-admin from modifying worker KYC with 403', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: `/api/v1/admin/workers/${workerProfileId}/verification`,
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { verificationStatus: 'VERIFIED' }
      });

      expect(res.statusCode).toBe(403);
    });
  });

  // 2. Service Area Restrictions (Gwalior Pincodes & Zones)
  describe('2. Service Area Restrictions & Coverage', () => {
    it('confirms service coverage for Gwalior pilot pincode 474001', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/service-areas/check?pincode=474001'
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.isServed).toBe(true);
      expect(body.data.pincode).toBe('474001');
      expect(body.data.cityName).toBe('Gwalior');
      expect(body.data.areaName).toBe('Lashkar');
    });

    it('returns isServed: false for unserved non-pilot pincode', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/service-areas/check?pincode=470001' // Sagar (non-pilot)
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.isServed).toBe(false);
    });

    it('allows Admin to list active service areas for Gwalior', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/service-areas',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.length).toBeGreaterThanOrEqual(4);
      expect(body.data.some((a: any) => a.pincode === '474001')).toBe(true);
    });
  });

  // 3. Admin Booking Cancellation & Refund with RBAC
  describe('3. Admin Booking Cancellation & Refund with RBAC', () => {
    it('blocks Customer token from invoking admin cancellation with 403', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/cancel`,
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { reason: 'Customer trying admin endpoint' }
      });

      expect(res.statusCode).toBe(403);
    });

    it('requires a non-empty cancellation reason', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/cancel`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: '   ' }
      });

      expect(res.statusCode).toBe(400);
    });

    it('allows Admin to cancel booking with full refund and audit log', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/cancel`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          reason: 'Pilot operational reschedule requested by customer operations',
          refund: true
        }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.status).toBe('CANCELLED');
      expect(body.data.refund).not.toBeNull();
      expect(body.data.refund.status).toBe('PROCESSED');
      expect(body.data.refund.amountPaise).toBe(99900);

      // Verify audit log was recorded
      expect(mockPrisma.auditLogs.some((l) => l.action === 'ADMIN_BOOKING_CANCELLED')).toBe(true);
      // Verify financial ledger was debited
      expect(mockPrisma.financialLedgers.some((fl) => fl.entryType === 'DEBIT')).toBe(true);
    });

    it('prevents re-cancelling already terminal cancelled booking with 400', async () => {
      const res = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/bookings/${bookingId}/cancel`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: 'Attempt re-cancellation' }
      });

      expect(res.statusCode).toBe(400);
      const body = JSON.parse(res.body);
      expect(body.error.code).toBe('CANNOT_CANCEL');
    });
  });

  // 4. Dispute Tracking & Audit Trail
  describe('4. Dispute Tracking & Audit Trail', () => {
    it('allows Admin to assign and update dispute ticket with audit trail', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/disputes/disp_001/action',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          action: 'INVESTIGATING',
          status: 'UNDER_REVIEW',
          assignedStaffId: staffUserId,
          internalNote: 'Contacted Gwalior customer regarding service quality complaint'
        }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.status).toBe('UNDER_REVIEW');
      expect(body.data.assignedAdmin).toBe(staffUserId);

      // Verify audit log was recorded
      expect(mockPrisma.auditLogs.some((l) => l.action.includes('ADMIN_DISPUTE'))).toBe(true);
    });
  });

  // 5. Daily Booking & Payment Reconciliation
  describe('5. Daily Booking & Payment Reconciliation Summary', () => {
    it('allows Admin/Staff to generate daily financial reconciliation summary', async () => {
      const today = new Date().toISOString().slice(0, 10);
      const res = await app.inject({
        method: 'GET',
        url: `/api/v1/admin/reconciliation/daily?date=${today}`,
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.date).toBe(today);
      expect(body.data.bookings).toBeDefined();
      expect(body.data.bookings.totalCount).toBeGreaterThanOrEqual(1);
      expect(body.data.payments).toBeDefined();
      expect(body.data.payments.totalCount).toBeGreaterThanOrEqual(1);
      expect(body.data.reconciliationStatus).toBeDefined();
      expect(body.data.discrepancies).toBeDefined();
    });

    it('blocks Customer token from accessing daily reconciliation with 403', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/reconciliation/daily',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect(res.statusCode).toBe(403);
    });
  });
});
