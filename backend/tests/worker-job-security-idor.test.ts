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

class SecurityMockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];
  bookingChatMessages: any[] = [];
  jobExpenses: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };
  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.userId === where.userId || w.id === where.id) || null,
  };
  booking = {
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
    findFirst: async ({ where }: any) =>
      this.bookings.find((b) => b.bookingReference === where.bookingReference || b.id === where.id) || null,
    count: async () => 20,
  };
  financialLedger = {
    create: async ({ data }: any) => {
      const id = data.id || uuid('fl');
      if (this.financialLedgers.some((f) => f.id === id)) {
        const err: any = new Error('Unique constraint failed on the fields: (`id`)');
        err.code = 'P2002';
        throw err;
      }
      const entry = { id, ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) =>
      this.financialLedgers.filter((f) => f.actorId === where.actorId),
    findFirst: async ({ where }: any) => {
      return this.financialLedgers.find((f) => {
        if (where?.category && f.category !== where.category) return false;
        if (where?.referenceId) {
          const list = Array.isArray(where.referenceId?.in) ? where.referenceId.in : [where.referenceId];
          return list.includes(f.referenceId);
        }
        return true;
      }) || null;
    },
    findUnique: async ({ where }: any) => this.financialLedgers.find((f) => f.id === where.id) || null,
  };
  auditLog = {
    create: async ({ data }: any) => {
      const entry = { id: uuid('al'), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
    findFirst: async ({ where }: any) =>
      this.auditLogs.find((a) => a.entityId === where.entityId) || null,
  };
  bookingChatMessage = {
    create: async ({ data }: any) => {
      const entry = { id: uuid('bcm'), ...data, createdAt: new Date() };
      this.bookingChatMessages.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) =>
      this.bookingChatMessages.filter((m) => m.bookingId === where.bookingId),
  };
  jobExpense = {
    findUnique: async ({ where }: any) => this.jobExpenses.find((e) => e.id === where.id) || null,
    create: async ({ data }: any) => {
      const id = data.id || uuid('exp');
      if (this.jobExpenses.some((e) => e.id === id)) {
        const err: any = new Error('Unique constraint failed on the fields: (`id`)');
        err.code = 'P2002';
        throw err;
      }
      const entry = { id, ...data, createdAt: new Date() };
      this.jobExpenses.push(entry);
      return entry;
    },
  };
  workerJobExpense = this.jobExpense;
}

describe('Worker Job Security & IDOR Enforcement', () => {
  let app: FastifyInstance;
  let mockPrisma: SecurityMockPrisma;
  let assignedWorkerToken: string;
  let intruderWorkerToken: string;
  let adminToken: string;

  const assignedWorkerUserId = uuid('assigned_worker');
  const assignedWorkerProfileId = uuid('assigned_prof');
  const intruderWorkerUserId = uuid('intruder_worker');
  const intruderWorkerProfileId = uuid('intruder_prof');
  const adminUserId = uuid('admin_user');
  const bookingId = 'BK-SEC-TEST-999';

  beforeAll(async () => {
    mockPrisma = new SecurityMockPrisma();

    // Assigned Worker
    mockPrisma.users.push({
      id: assignedWorkerUserId,
      phone: '+919876543201',
      role: 'WORKER',
    });
    mockPrisma.workerProfiles.push({
      id: assignedWorkerProfileId,
      userId: assignedWorkerUserId,
      workerCode: 'FKTEC001',
      fullName: 'Assigned Partner',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
    });

    // Intruder Worker (different technician)
    mockPrisma.users.push({
      id: intruderWorkerUserId,
      phone: '+919876543202',
      role: 'WORKER',
    });
    mockPrisma.workerProfiles.push({
      id: intruderWorkerProfileId,
      userId: intruderWorkerUserId,
      workerCode: 'FKTEC002',
      fullName: 'Intruder Partner',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
    });

    // Admin
    mockPrisma.users.push({
      id: adminUserId,
      phone: '+919876543200',
      role: 'ADMIN',
    });

    // Booking assigned exclusively to assignedWorkerUserId
    mockPrisma.bookings.push({
      id: bookingId,
      bookingReference: 'BK-SEC-REF-999',
      status: 'IN_PROGRESS',
      customerId: uuid('customer_target'),
      assignedWorkerId: assignedWorkerUserId,
      totalPaise: 89900,
    });

    app = await buildApp(mockPrisma as any);
    await app.ready();

    const env = getEnv();
    assignedWorkerToken = signJwt({ userId: assignedWorkerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    intruderWorkerToken = signJwt({ userId: intruderWorkerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
    adminToken = signJwt({ userId: adminUserId, role: 'ADMIN' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. IDOR Defense — intruder worker cannot inject chat photos into another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/messages/photo`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/proof.jpg', caption: 'Unauthorized chat injection' },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('2. IDOR Defense — intruder worker cannot create extra work quotes on another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: {
        title: 'Fraudulent Extra Work',
        description: 'Unauthorized charge injection',
        partsCostPaise: 50000,
        laborCostPaise: 20000,
      },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('3. IDOR Defense — intruder worker cannot view extra work quotes of another worker booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('4. IDOR Defense — intruder worker cannot create or view material requests for another worker booking', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { itemName: 'Spare Motor', quantity: 1, estimatedCostPaise: 40000 },
    });
    expect(createRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('5. IDOR Defense — intruder worker cannot submit or view before/after proof on another worker booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/before-after-proof`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: {
        beforePhotos: ['https://fixkaro.in/b.jpg'],
        afterPhotos: ['https://fixkaro.in/a.jpg'],
      },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/before-after-proof`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('6. IDOR Defense — intruder worker cannot tamper with time tracker on another worker booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker/action`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { action: 'START' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('7. Financial Fraud Defense — intruder worker cannot trigger no-show compensation on another worker booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-resolve`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('8. Non-Existent Booking — returns 404 NOT_FOUND instead of creating orphan records', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/BK-DOES-NOT-EXIST/messages/photo',
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/photo.jpg', caption: 'Testing non existent' },
    });
    expect(res.statusCode).toBe(404);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('NOT_FOUND');
  });

  it('9. Authorized Access — assigned worker can post chat photo and create quote', async () => {
    const photoRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/messages/photo`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { photoUrl: 'https://fixkaro.in/verified.jpg', caption: 'Verified technician arrival' },
    });
    expect(photoRes.statusCode).toBe(200);

    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Legitimate Copper Pipe Replacement',
        description: 'Authorized quote for copper pipe',
        partsCostPaise: 30000,
        laborCostPaise: 15000,
      },
    });
    expect(quoteRes.statusCode).toBe(201);
  });

  it('10. Admin Override — admin role can view quotes and time tracker for inspection', async () => {
    const quotesRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(quotesRes.statusCode).toBe(200);

    const trackerRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/time-tracker`,
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(trackerRes.statusCode).toBe(200);
  });

  it('11. IDOR Defense — intruder worker cannot view customer preferences (gate code) or inject notes', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/customer-preferences`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
    const getBody = JSON.parse(getRes.payload);
    expect(getBody.success).toBe(false);
    expect(getBody.error.code).toBe('FORBIDDEN');

    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/service-notes`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { note: 'Malicious note from intruder' },
    });
    expect(postRes.statusCode).toBe(403);
    const postBody = JSON.parse(postRes.payload);
    expect(postBody.success).toBe(false);
    expect(postBody.error.code).toBe('FORBIDDEN');
  });

  it('12. IDOR Defense — intruder worker cannot access smart earnings preview of another worker booking', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/earnings-preview`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('13. IDOR Defense — intruder worker cannot request or view emergency replacement for another booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/request-replacement`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { reason: 'Fake emergency replacement' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/replacement-status`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('14. IDOR Defense — intruder worker cannot submit or read job quality reports on another booking', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/quality-report`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
      payload: { category: 'UNSAFE_CONDITION', description: 'Intruder submitting unauthorized report' },
    });
    expect(postRes.statusCode).toBe(403);

    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/quality-reports`,
      headers: { authorization: `Bearer ${intruderWorkerToken}` },
    });
    expect(getRes.statusCode).toBe(403);
  });

  it('15. Cross-Job Defense — worker cannot mutate an extra work quote belonging to a different booking', async () => {
    // Assigned worker creates legitimate quote on bookingId
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Cross Job Quote',
        description: 'Test quote',
        partsCostPaise: 10000,
        laborCostPaise: 5000,
      },
    });
    expect(quoteRes.statusCode).toBe(201);
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    // Create another booking also assigned to worker
    const anotherBookingId = 'BK-SEC-TEST-888';
    mockPrisma.bookings.push({
      id: anotherBookingId,
      bookingReference: 'BK-SEC-REF-888',
      status: 'IN_PROGRESS',
      customerId: uuid('customer_target_2'),
      assignedWorkerId: assignedWorkerUserId,
      totalPaise: 49900,
    });

    // Attempt to update quoteId under anotherBookingId URL
    const tamperRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${anotherBookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'APPROVED' },
    });
    expect(tamperRes.statusCode).toBe(404);
  });

  it('16. Financial Double-Claim Defense — extra work quote cannot be executed and credited twice', async () => {
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Single Execution Job',
        description: 'Testing double execute prevention',
        partsCostPaise: 20000,
        laborCostPaise: 10000,
      },
    });
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    // First execution -> success
    const execRes1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes1.statusCode).toBe(200);

    // Second execution attempt -> 409 conflict
    const execRes2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes2.statusCode).toBe(409);
    const body2 = JSON.parse(execRes2.payload);
    expect(body2.error.code).toBe('ALREADY_EXECUTED');
  });

  it('17. Financial Double-Claim Defense — material request cannot be marked purchased twice', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { itemName: 'Switchboard', quantity: 2, estimatedCostPaise: 12000 },
    });
    expect(createRes.statusCode).toBe(201);
    const reqId = JSON.parse(createRes.payload).materialRequest.id;

    // First purchase -> success
    const purchaseRes1 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 11500 },
    });
    expect(purchaseRes1.statusCode).toBe(200);

    // Duplicate purchase attempt -> 409 conflict
    const purchaseRes2 = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 11500 },
    });
    expect(purchaseRes2.statusCode).toBe(409);
    const body2 = JSON.parse(purchaseRes2.payload);
    expect(body2.error.code).toBe('ALREADY_PURCHASED');
  });

  it('18. Financial Double-Claim Defense — customer no-show compensation cannot be claimed twice', async () => {
    const bookingForNoShow = 'BK-SEC-NOSHOW-001';
    mockPrisma.bookings.push({
      id: bookingForNoShow,
      bookingReference: 'BK-SEC-REF-NOSHOW',
      status: 'WORKER_ARRIVED',
      customerId: uuid('customer_noshow'),
      assignedWorkerId: assignedWorkerUserId,
      totalPaise: 35000,
    });

    // First resolve -> success
    const resolveRes1 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingForNoShow}/no-show-resolve`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
    });
    expect(resolveRes1.statusCode).toBe(200);
    const body1 = JSON.parse(resolveRes1.payload);
    expect(body1.success).toBe(true);

    // Second resolve attempt -> 409 conflict
    const resolveRes2 = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingForNoShow}/no-show-resolve`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
    });
    expect(resolveRes2.statusCode).toBe(409);
    const body2 = JSON.parse(resolveRes2.payload);
    expect(body2.error.code).toBe('ALREADY_RESOLVED');
  });

  it('19. Concurrent Financial Operations — Simultaneous extra-work quote executions result in exactly 1 credit and 409 for races', async () => {
    const quoteRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: {
        title: 'Concurrent Race Test Quote',
        description: 'Simultaneous requests test',
        partsCostPaise: 50000,
        laborCostPaise: 25000,
      },
    });
    const quoteId = JSON.parse(quoteRes.payload).quote.id;

    // Fire 5 concurrent execution requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
        payload: { status: 'EXECUTED' },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify DB ledger contains EXACTLY ONE entry for this quote
    const ledgerEntries = mockPrisma.financialLedgers.filter((f) => f.referenceId === quoteId);
    expect(ledgerEntries.length).toBe(1);
  });

  it('20. Concurrent Financial Operations — Simultaneous material request purchases result in exactly 1 expense and 409 for races', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${assignedWorkerToken}` },
      payload: { itemName: 'Copper Coil', quantity: 1, estimatedCostPaise: 45000 },
    });
    const reqId = JSON.parse(createRes.payload).materialRequest.id;

    // Fire 5 concurrent purchase requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
        payload: { status: 'PURCHASED', actualCostPaise: 44000 },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify DB jobExpense contains EXACTLY ONE record for this material request
    const expenseEntries = mockPrisma.jobExpenses.filter((e) => e.id === `exp_mat_${reqId}` || e.referenceId === reqId || e.description?.includes(reqId));
    expect(expenseEntries.length).toBe(1);
  });

  it('21. Concurrent Financial Operations — Simultaneous no-show resolutions result in exactly 1 visiting compensation credit and 409 for races', async () => {
    const bookingConcurrentNoShow = 'BK-SEC-NOSHOW-RACE';
    mockPrisma.bookings.push({
      id: bookingConcurrentNoShow,
      bookingReference: 'BK-SEC-REF-RACE',
      status: 'WORKER_ARRIVED',
      customerId: uuid('customer_race'),
      assignedWorkerId: assignedWorkerUserId,
      totalPaise: 25000,
    });

    // Fire 5 concurrent resolve requests simultaneously
    const concurrentRequests = Array.from({ length: 5 }, () =>
      app.inject({
        method: 'POST',
        url: `/api/v1/worker/jobs/${bookingConcurrentNoShow}/no-show-resolve`,
        headers: { authorization: `Bearer ${assignedWorkerToken}` },
      })
    );

    const results = await Promise.all(concurrentRequests);
    const successes = results.filter((r) => r.statusCode === 200);
    const conflicts = results.filter((r) => r.statusCode === 409);

    expect(successes.length).toBe(1);
    expect(conflicts.length).toBe(4);

    // Verify DB ledger contains EXACTLY ONE compensation record for this booking
    const ledgerEntries = mockPrisma.financialLedgers.filter(
      (f) => f.referenceId === bookingConcurrentNoShow && f.category === 'NO_SHOW_COMPENSATION'
    );
    expect(ledgerEntries.length).toBe(1);
  });
});
