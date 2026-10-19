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

class NextFiveMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];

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
    create: async ({ data }: any) => {
      const entry = { id: uuid('fl'), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) =>
      this.financialLedgers.filter((f) => f.actorId === where.actorId),
  };
  auditLog = {
    create: async ({ data }: any) => {
      const entry = { id: uuid('al'), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
  };
}

describe('Worker Next 5 Features Integration Tests', () => {
  let app: FastifyInstance;
  let mockPrisma: NextFiveMockPrisma;
  let workerToken: string;
  let customerToken: string;

  const workerUserId = uuid('n5-worker');
  const customerUserId = uuid('n5-cust');
  const bookingId = 'BK-COMP-N5-99';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new NextFiveMockPrisma();

    mockPrisma.users.push(
      { id: workerUserId, role: 'WORKER' },
      { id: customerUserId, role: 'CUSTOMER' }
    );

    mockPrisma.workerProfiles.push({
      id: uuid('wp'),
      userId: workerUserId,
      fullName: 'Suresh Kumar',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
    });

    mockPrisma.bookings.push({
      id: bookingId,
      customerId: customerUserId,
      assignedWorkerId: workerUserId,
      status: 'COMPLETED',
      totalPaise: BigInt(50000),
    });

    app = await buildApp(mockPrisma as any);

    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerUserId, role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. Customer can submit a tip on eligible completed booking and worker sees it', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${bookingId}/tip`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { amountPaise: 20000 },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.amountRupees).toBe(200);

    // Duplicate tip blocked
    const dupRes = await app.inject({
      method: 'POST',
      url: `/api/v1/bookings/${bookingId}/tip`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { amountPaise: 10000 },
    });
    expect(dupRes.statusCode).toBe(409);

    // Worker can retrieve tips
    const workerTipsRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/tips',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(workerTipsRes.statusCode).toBe(200);
    expect(workerTipsRes.json().data.totalTipsPaise).toBeGreaterThan(0);
  });

  it('2. Worker can view performance bonus eligibility and claim bonus', async () => {
    const bonusRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/performance-bonus',
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(bonusRes.statusCode).toBe(200);
    const bonusBody = bonusRes.json();
    expect(bonusBody.data.currentPeriod).toBe('October 2026');
    expect(bonusBody.data.criteria.rewardAmountRupees).toBeGreaterThan(0);

    // Claim bonus
    const claimRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/performance-bonus/claim',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(claimRes.statusCode).toBe(201);
    expect(claimRes.json().data.status).toBe('CREDITED');

    // Duplicate claim blocked
    const dupClaimRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/performance-bonus/claim',
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(dupClaimRes.statusCode).toBe(409);
  });

  it('3. Assigned worker can submit an emergency job replacement request', async () => {
    // Add active assigned booking
    const activeBookingId = 'BK-ACTIVE-REPLACE-1';
    mockPrisma.bookings.push({
      id: activeBookingId,
      assignedWorkerId: workerUserId,
      status: 'CONFIRMED',
    });

    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${activeBookingId}/request-replacement`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        reason: 'MEDICAL_EMERGENCY',
        notes: 'Sudden fever and medical emergency',
      },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.data.status).toBe('PENDING_APPROVAL');
    expect(body.data.reason).toBe('MEDICAL_EMERGENCY');

    // Check status
    const statusRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${activeBookingId}/replacement-status`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(statusRes.statusCode).toBe(200);
    expect(statusRes.json().data.status).toBe('PENDING_APPROVAL');
  });

  it('4. Worker can log booking-specific quality reports', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/quality-report`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        category: 'SCOPE_MISMATCH',
        description: 'Customer asked to fix internal wiring not in quote.',
      },
    });

    expect(res.statusCode).toBe(201);
    const body = res.json();
    expect(body.data.status).toBe('SUBMITTED');
    expect(body.data.category).toBe('SCOPE_MISMATCH');

    const historyRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/quality-reports`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(historyRes.statusCode).toBe(200);
    expect(historyRes.json().data.length).toBeGreaterThan(0);
  });

  it('5. Worker can view earnings advance eligibility and request early access', async () => {
    const eligRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/earnings/advance-eligibility',
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(eligRes.statusCode).toBe(200);
    const elig = eligRes.json().data;
    expect(elig.isEligible).toBe(true);
    expect(elig.maxAdvanceAllowedRupees).toBeGreaterThan(0);

    const advRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/earnings/request-advance',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 400000 }, // ₹4,000
    });

    expect(advRes.statusCode).toBe(201);
    const adv = advRes.json().data;
    expect(adv.status).toBe('REQUESTED');
    expect(adv.requestedAmountRupees).toBe(4000);
    expect(adv.netDisbursedRupees).toBe(3980);
  });
});
