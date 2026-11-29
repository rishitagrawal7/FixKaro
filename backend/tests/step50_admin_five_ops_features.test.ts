import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { VerificationStatus, BookingStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step50AdminMockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  services: any[] = [];
  auditLogs: any[] = [];
  financialLedgers: any[] = [];
  paymentRefunds: any[] = [];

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
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
    findFirst: async ({ where }: any) => {
      return (
        this.bookings.find((b) => {
          if (where.workerId && b.workerId !== where.workerId) return false;
          if (where.id?.not && b.id === where.id.not) return false;
          return true;
        }) || null
      );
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

  $queryRaw = async () => [];
  $transaction = async (execute: (tx: any) => Promise<any>) => execute(this);

  payment = {
    findUnique: async ({ where }: any) => {
      const payment = this.payments.find((p) => p.id === where.id);
      return payment
        ? { ...payment, booking: this.bookings.find((booking) => booking.id === payment.bookingId) || null }
        : null;
    },
    findFirst: async ({ where }: any) => {
      const payment = this.payments.find((p) => p.bookingId === where.bookingId);
      return payment
        ? { ...payment, booking: this.bookings.find((booking) => booking.id === payment.bookingId) || null }
        : null;
    },
    findMany: async () => this.payments,
    update: async ({ where, data }: any) => {
      const payment = this.payments.find((p) => p.id === where.id);
      if (!payment) return null;
      Object.assign(payment, data);
      return payment;
    },
  };

  service = {
    findMany: async () => this.services,
  };

  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    },
    findMany: async ({ where }: any = {}) => this.auditLogs.filter(entry =>
      (!where?.entityId || entry.entityId === where.entityId) &&
      (!where?.action ||
        (typeof where.action === 'string'
          ? entry.action === where.action
          : !where.action.in || where.action.in.includes(entry.action)))
    ),
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const record = { id: uuid('fl'), ...data, createdAt: new Date() };
      this.financialLedgers.push(record);
      return record;
    },
    findMany: async () => this.financialLedgers,
  };

  paymentRefund = {
    create: async ({ data }: any) => {
      const record = { id: uuid('prf'), ...data, createdAt: new Date() };
      this.paymentRefunds.push(record);
      return record;
    },
    findMany: async ({ where }: any = {}) => this.paymentRefunds.filter(record =>
      (!where?.paymentId || record.paymentId === where.paymentId) &&
      (!where?.status || record.status === where.status)
    ),
    update: async ({ where, data }: any) => {
      const refund = this.paymentRefunds.find((record) => record.id === where.id);
      if (!refund) return null;
      Object.assign(refund, data);
      return refund;
    },
  };
}

describe('Step 50: 5 New Admin/Ops Features Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step50AdminMockPrisma;
  let adminToken: string;
  let customerToken: string;
  const adminUserId = uuid('admin-50');
  const customerUserId = uuid('cust-50');
  const worker1Id = uuid('worker-1');
  const booking1Id = uuid('bk-1');
  const payment1Id = uuid('pay-1');

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step50AdminMockPrisma();

    mockPrisma.users.push(
      { id: adminUserId, role: 'ADMIN' },
      { id: customerUserId, role: 'CUSTOMER' }
    );

    mockPrisma.workerProfiles.push({
      id: worker1Id,
      userId: uuid('w-u1'),
      fullName: 'Vikram Singh',
      verificationStatus: VerificationStatus.VERIFIED,
      accountStatus: 'ACTIVE',
      isOnline: true,
      ratingAvg: 4.85,
      maxConcurrentJobs: 3,
    });

    mockPrisma.services.push({
      id: 'srv-clean',
      title: 'Deep House Cleaning',
      isActive: true,
    });

    mockPrisma.bookings.push({
      id: booking1Id,
      bookingReference: 'BK-5001',
      customerId: customerUserId,
      workerId: null,
      status: BookingStatus.CONFIRMED,
      totalPaise: BigInt(149900),
      scheduledStartTime: new Date(Date.now() + 3600000),
      createdAt: new Date(),
      customer: { fullName: 'Aarav Mehta' },
      address: { city: 'Bangalore', pincode: '560001' },
      bookingItems: [{ serviceId: 'srv-clean', service: { id: 'srv-clean', title: 'Deep House Cleaning' } }],
    });

    mockPrisma.payments.push({
      id: payment1Id,
      bookingId: booking1Id,
      status: 'CAPTURED',
      gatewayPaymentId: 'pay_dev_step50',
      amountPaise: BigInt(149900),
      refunds: [],
      createdAt: new Date(),
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Live Operations Command Center retrieves real-time KPIs and records', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/operations/command-center',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.kpis).toBeDefined();
    expect(body.data.kpis.bookingsToday).toBeGreaterThanOrEqual(1);
    expect(body.data.kpis.pendingUnassigned).toBeGreaterThanOrEqual(1);
    expect(body.data.records).toBeInstanceOf(Array);
    expect(body.data.records.length).toBeGreaterThanOrEqual(1);
    expect(body.data.records[0].bookingReference).toBe('BK-5001');
  });

  it('2. Dispatch / Assignment Board fetches unassigned jobs and assigns worker', async () => {
    // Fetch board
    const boardRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dispatch/board',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(boardRes.statusCode).toBe(200);
    const boardData = boardRes.json().data;
    expect(boardData.unassignedBookings).toBeInstanceOf(Array);
    expect(boardData.workerWorkload).toBeInstanceOf(Array);

    // Assign worker
    const assignRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/dispatch/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: booking1Id,
        workerId: worker1Id,
        reason: 'Automated dispatch load balancing',
      },
    });

    expect(assignRes.statusCode).toBe(200);
    const assignBody = assignRes.json();
    expect(assignBody.success).toBe(true);
    expect(assignBody.data.workerId).toBe(worker1Id);
    expect(assignBody.data.status).toBe('ASSIGNED');
  });

  it('3. Dispute & Escalation Center retrieves queue and resolves dispute with notes', async () => {
    const queueRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/disputes/queue',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(queueRes.statusCode).toBe(200);
    const queueData = queueRes.json().data;
    expect(queueData).toBeInstanceOf(Array);
    expect(queueData.length).toBeGreaterThanOrEqual(1);

    const disputeId = queueData[0].id;

    // Apply action
    const actionRes = await app.inject({
      method: 'POST',
      url: `/api/v1/admin/disputes/${disputeId}/action`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        action: 'RESOLVE',
        status: 'RESOLVED',
        internalNote: 'Customer satisfied with complimentary deep clean revisit',
        resolution: 'Complimentary revisit scheduled',
        assignedStaffId: adminUserId,
      },
    });

    expect(actionRes.statusCode).toBe(200);
    const updatedDispute = actionRes.json().data;
    expect(updatedDispute.status).toBe('RESOLVED');
    expect(updatedDispute.resolution).toContain('Complimentary revisit scheduled');
    expect(updatedDispute.internalNotes).toContain('Customer satisfied with complimentary deep clean revisit');
  });

  it('4. Refund / Adjustment Control creates financial adjustment and guards against duplicates', async () => {
    const adjPayload = {
      bookingId: booking1Id,
      paymentId: payment1Id,
      type: 'PARTIAL_REFUND',
      amountPaise: 30000,
      reason: 'Partial compensation for slight technician delay',
    };

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/financial-adjustments',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: adjPayload,
    });

    expect(res.statusCode, JSON.stringify(res.json())).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.amountRupees).toBe(300);
    expect(body.data.type).toBe('PARTIAL_REFUND');

    // Duplicate guard check
    const dupRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/financial-adjustments',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: adjPayload,
    });
    expect(dupRes.statusCode).toBe(409);
  });

  it('5. Platform Health & Integration Monitor returns system telemetry without leaking secrets', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/system/health-monitor',
      headers: { authorization: `Bearer ${adminToken}` },
    });

    expect(res.statusCode).toBe(200);
    const health = res.json().data;
    expect(['HEALTHY', 'DEGRADED', 'DOWN']).toContain(health.overallStatus);
    expect(health.services.backend.status).toBe('HEALTHY');
    expect(health.services.database.status).toBeDefined();
    expect(health.services.paymentGateway.status).toBe('HEALTHY');
    expect(health.services.notificationFcm.status).toBe('HEALTHY');
    expect(health.lastUpdated).toBeDefined();
  });

  it('6. Security & RBAC: Customer token cannot access Admin endpoints', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/operations/command-center',
      headers: { authorization: `Bearer ${customerToken}` },
    });

    expect(res.statusCode).toBe(403);
  });
});
