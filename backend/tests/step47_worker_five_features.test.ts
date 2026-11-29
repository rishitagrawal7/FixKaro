import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step47MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  financialLedgers: any[] = [
    {
      id: 'fl_s47_1',
      bookingId: 'job-comp-123',
      accountType: 'WORKER_EARNING',
      entryType: 'CREDIT',
      amountPaise: BigInt(100000),
      createdAt: new Date(2025, 3, 15),
    },
  ];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };
  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.userId === where.userId || w.id === where.id) || null,
  };
  booking = {
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
  };
  financialLedger = {
    findMany: async () => this.financialLedgers,
  };
}

describe('Worker 5 New Features Fastify Endpoints Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: Step47MockPrisma;
  let workerToken: string;
  const workerUserId = uuid('s47-worker');
  const workerProfileId = uuid('s47-wp');

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step47MockPrisma();

    mockPrisma.users.push({ id: workerUserId, role: 'WORKER' });
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Ramesh Sharma',
      panNumber: 'ABCDE1234F',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
    });

    mockPrisma.bookings.push({
      id: 'job-comp-123',
      assignedWorkerId: workerUserId,
      status: 'COMPLETED',
      subtotalPaise: BigInt(65000),
      discountPaise: BigInt(0),
      taxPaise: BigInt(5000),
      totalPaise: BigInt(70000),
      customer: {
        fullName: 'Rahul Sharma',
        phone: '+91 9876543210',
      },
      address: {
        line1: 'A-12, Sector 62',
        city: 'Noida',
        state: 'UP',
        pincode: '201309',
      },
      bookingItems: [
        {
          service: { title: 'AC Repair & Service' },
          quantity: 1,
        },
      ],
      completedAt: new Date(),
    });

    app = await buildApp(mockPrisma as any);
    workerToken = signJwt(
      { userId: workerUserId, role: 'WORKER' },
      env.JWT_SECRET,
      3600
    );
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Returns authoritative Tax & Financial Documents with TDS Sec 194C calculation', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/tax-documents',
      headers: {
        authorization: `Bearer ${workerToken}`,
      },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();

    const data = body.data;
    expect(data.availableStatements).toBeInstanceOf(Array);
    expect(data.availableStatements.length).toBeGreaterThan(0);

    const fy = data.availableStatements[0];
    expect(fy.financialYear).toBe('2025-2026');
    expect(fy.tdsDeductedRupees).toBeGreaterThan(0);
    expect(fy.grossEarningsRupees).toBeGreaterThan(0);
    expect(fy.netPaidRupees).toBeLessThan(fy.grossEarningsRupees);
    expect(data.complianceNote).toContain('Section 194C');
  });

  it('2. Returns detailed monthly tax and earning breakdown for specific financial year', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/tax-documents/2025-26',
      headers: {
        authorization: `Bearer ${workerToken}`,
      },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();

    const data = body.data;
    expect(data.financialYear).toBe('2025-26');
    expect(data.monthlyBreakdown).toBeInstanceOf(Array);
    expect(data.monthlyBreakdown.length).toBeGreaterThan(0);

    const apr = data.monthlyBreakdown[0];
    expect(apr.month).toBe('April');
    expect(apr.grossRupees).toBeGreaterThan(0);
    expect(apr.tdsRupees).toBeGreaterThan(0);
  });

  it('3. Generates privacy-safe completed job receipt with itemized breakdown and masked details', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/job-comp-123/receipt',
      headers: {
        authorization: `Bearer ${workerToken}`,
      },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();

    const receipt = body.data;
    expect(receipt.receiptNumber).toMatch(/^RCP-/);
    expect(receipt.bookingId).toBe('job-comp-123');
    expect(receipt.customerMaskedPhone).toContain('•');
    expect(receipt.pricing).toBeDefined();
    expect(receipt.pricing.serviceTotalRupees).toBeGreaterThan(0);
    expect(receipt.pricing.netWorkerEarningRupees).toBeGreaterThan(0);
    expect(receipt.warranty).toBeDefined();
    expect(receipt.warranty.warrantyValidUntil).toBeDefined();
    expect(receipt.officialDisclaimer).toContain('FixKaro');
  });

  it('4. Returns authoritative app status, version compatibility, and maintenance state', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/app-status',
      headers: {
        authorization: `Bearer ${workerToken}`,
      },
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();

    const status = body.data;
    expect(status.minimumSupportedVersion).toBeDefined();
    expect(status.latestVersion).toBeDefined();
    expect(typeof status.forceUpdate).toBe('boolean');
    expect(typeof status.maintenanceMode).toBe('boolean');
    expect(status.serviceStatus).toBe('OPERATIONAL');
  });
});
