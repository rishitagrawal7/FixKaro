import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { checkOperationalGate } from '../src/services/feature-flag.service.js';
import {
  extraWorkQuotesStore,
  materialRequestsStore,
  activeFinancialLocks,
} from '../src/controllers/worker.controller.js';
import { sendFcmNotificationToCustomer } from '../src/controllers/customer-profile.controller.js';
import { sendFcmNotificationToWorker } from '../src/controllers/worker.controller.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class PilotMockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  financialLedgers: any[] = [];
  jobExpenses: any[] = [];
  workerExtraWorkQuotes: any[] = [];
  workerMaterialRequests: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
    update: async ({ where, data }: any) => {
      const u = this.users.find((x) => x.id === where.id);
      if (u) Object.assign(u, data);
      return u;
    },
  };

  workerProfile = {
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find((w) => w.userId === where.userId || w.id === where.id) || null,
    count: async (args?: any) => {
      if (args?.where?.pincode) {
        return this.workerProfiles.filter((w) => w.pincode === args.where.pincode).length;
      }
      return this.workerProfiles.length;
    },
    update: async ({ where, data }: any) => {
      const p = this.workerProfiles.find((x) => x.id === where.id);
      if (p) Object.assign(p, data);
      return p;
    },
    create: async ({ data }: any) => {
      const p = { id: uuid('wp'), ...data };
      this.workerProfiles.push(p);
      return p;
    },
  };

  booking = {
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
    findFirst: async ({ where }: any) =>
      this.bookings.find((b) => b.bookingReference === where.bookingReference || b.id === where.id) || null,
    count: async () => 10,
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const id = data.id || uuid('fl');
      if (this.financialLedgers.some((f) => f.id === id)) {
        const err: any = new Error(`Unique constraint failed on the fields: (id=${id})`);
        err.code = 'P2002';
        throw err;
      }
      const entry = { ...data, id };
      this.financialLedgers.push(entry);
      return entry;
    },
    findUnique: async ({ where }: any) => this.financialLedgers.find((f) => f.id === where.id) || null,
  };

  workerJobExpense = {
    create: async ({ data }: any) => {
      const id = data.id || uuid('je');
      if (this.jobExpenses.some((j) => j.id === id)) {
        const err: any = new Error(`Unique constraint failed on the fields: (id=${id})`);
        err.code = 'P2002';
        throw err;
      }
      const expense = { ...data, id };
      this.jobExpenses.push(expense);
      return expense;
    },
    findUnique: async ({ where }: any) => this.jobExpenses.find((j) => j.id === where.id) || null,
  };

  workerExtraWorkQuote = {
    create: async ({ data }: any) => {
      const entry = { ...data, createdAt: new Date(), updatedAt: new Date() };
      this.workerExtraWorkQuotes.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) => {
      const bookingIds = where?.bookingId?.in || [where?.bookingId];
      return this.workerExtraWorkQuotes.filter((q) => bookingIds.includes(q.bookingId));
    },
    findFirst: async ({ where }: any) => {
      const bookingIds = where?.bookingId?.in || [where?.bookingId];
      return this.workerExtraWorkQuotes.find((q) => q.id === where.id && (!bookingIds || bookingIds.includes(q.bookingId))) || null;
    },
    update: async ({ where, data }: any) => {
      const q = this.workerExtraWorkQuotes.find((x) => x.id === where.id);
      if (q) Object.assign(q, data, { updatedAt: new Date() });
      return q;
    },
  };

  workerMaterialRequest = {
    create: async ({ data }: any) => {
      const entry = { ...data, createdAt: new Date(), updatedAt: new Date() };
      this.workerMaterialRequests.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) => {
      const bookingIds = where?.bookingId?.in || [where?.bookingId];
      return this.workerMaterialRequests.filter((r) => bookingIds.includes(r.bookingId));
    },
    findFirst: async ({ where }: any) => {
      const bookingIds = where?.bookingId?.in || [where?.bookingId];
      return this.workerMaterialRequests.find((r) => r.id === where.id && (!bookingIds || bookingIds.includes(r.bookingId))) || null;
    },
    update: async ({ where, data }: any) => {
      const r = this.workerMaterialRequests.find((x) => x.id === where.id);
      if (r) Object.assign(r, data, { updatedAt: new Date() });
      return r;
    },
  };

  featureFlag = {
    findUnique: async () => null,
  };
}

describe('FixKaro Pilot Readiness: Persistent Drafts, Pilot Controls & Privacy Verification', () => {
  let app: FastifyInstance;
  let mockPrisma: PilotMockPrisma;
  let workerToken: string;

  const workerUserId = uuid('worker-usr-pilot');
  const workerProfileId = uuid('worker-prof-pilot');
  const bookingId = uuid('bk-pilot-001');

  beforeAll(async () => {
    mockPrisma = new PilotMockPrisma();

    mockPrisma.users.push({
      id: workerUserId,
      role: 'WORKER',
      phone: '+919999900001',
      isActive: true,
    });

    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Pilot Test Technician',
      pincode: '122001',
      verificationStatus: 'VERIFIED',
      isOnline: true,
    });

    mockPrisma.bookings.push({
      id: bookingId,
      bookingReference: 'BK-PILOT-001',
      status: 'WORK_IN_PROGRESS',
      assignedWorkerId: workerUserId,
      workerId: workerProfileId,
      customerId: uuid('cust-pilot-1'),
    });

    app = buildApp(mockPrisma as any);
    await app.ready();

    workerToken = signJwt(
      {
        userId: workerUserId,
        role: 'WORKER',
        tokenVersion: 1,
      },
      getEnv().JWT_SECRET
    );
  });

  afterAll(async () => {
    delete process.env.KILL_SWITCH_ACTIVE;
    delete process.env.BOOKING_KILL_SWITCH;
    delete process.env.MAX_PILOT_WORKERS;
    delete process.env.MAX_WORKERS_PER_ZONE;
    delete process.env.PILOT_ZONE_ALLOWED_PINCODES;
    await app.close();
  });

  beforeEach(() => {
    extraWorkQuotesStore.clear();
    materialRequestsStore.clear();
    activeFinancialLocks.clear();
  });

  // ----------------------------------------------------
  // 1. PERSISTENT DRAFTS: EXTRA WORK QUOTES
  // ----------------------------------------------------
  it('1. Extra work quote persists in PostgreSQL and is recoverable after memory wipe (restart simulation)', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        title: 'Compressor Valve Replacement',
        description: 'Heavy corrosion on valve stem requiring complete copper weld replacement.',
        partsCostPaise: 85000,
        laborCostPaise: 40000,
      },
    });

    expect(postRes.statusCode).toBe(201);
    const quote = JSON.parse(postRes.body).quote;
    expect(quote.id).toMatch(/^EQ-/);

    // Verify it was stored in mockPrisma.workerExtraWorkQuotes
    expect(mockPrisma.workerExtraWorkQuotes.length).toBe(1);
    expect(mockPrisma.workerExtraWorkQuotes[0].id).toBe(quote.id);

    // Simulate process crash / server restart by clearing in-memory store
    extraWorkQuotesStore.clear();
    expect(extraWorkQuotesStore.size).toBe(0);

    // GET quotes after restart: Must fetch from PostgreSQL database
    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(getRes.statusCode).toBe(200);
    const fetchedQuotes = JSON.parse(getRes.body).quotes;
    expect(fetchedQuotes.length).toBe(1);
    expect(fetchedQuotes[0].id).toBe(quote.id);
    expect(fetchedQuotes[0].title).toBe('Compressor Valve Replacement');
    expect(fetchedQuotes[0].partsCostPaise).toBe(85000);
  });

  it('2. Extra work quote status transition (APPROVED -> EXECUTED) updates database and enforces idempotency', async () => {
    const quote = mockPrisma.workerExtraWorkQuotes[0];
    expect(quote).toBeDefined();

    // 1. Approve quote
    const approveRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'APPROVED' },
    });
    expect(approveRes.statusCode).toBe(200);
    expect(mockPrisma.workerExtraWorkQuotes[0].status).toBe('APPROVED');

    // 2. Execute quote -> writes financial ledger and updates database status to EXECUTED
    const execRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes.statusCode).toBe(200);
    expect(mockPrisma.workerExtraWorkQuotes[0].status).toBe('EXECUTED');
    expect(mockPrisma.financialLedgers.length).toBe(1);

    // 3. Retry execution -> Returns 409 conflict and does not duplicate ledger
    const retryRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(retryRes.statusCode).toBe(409);
    expect(mockPrisma.financialLedgers.length).toBe(1);
  });

  // ----------------------------------------------------
  // 2. PERSISTENT DRAFTS: MATERIAL REQUESTS
  // ----------------------------------------------------
  it('3. Material request persists in PostgreSQL and is recoverable after memory wipe', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        itemName: 'R32 Refrigerant Gas Canister',
        quantity: 1,
        unit: 'canister',
        estimatedCostPaise: 120000,
        justification: 'Low suction pressure detected; requires full system recharge.',
      },
    });

    expect(postRes.statusCode).toBe(201);
    const matReq = JSON.parse(postRes.body).materialRequest;
    expect(matReq.id).toMatch(/^MAT-/);

    // Verify it was stored in mockPrisma.workerMaterialRequests
    expect(mockPrisma.workerMaterialRequests.length).toBe(1);
    expect(mockPrisma.workerMaterialRequests[0].id).toBe(matReq.id);

    // Simulate process crash / server restart
    materialRequestsStore.clear();

    // GET material requests after restart: Reconstructed from DB
    const getRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${workerToken}` },
    });

    expect(getRes.statusCode).toBe(200);
    const requests = JSON.parse(getRes.body).requests;
    expect(requests.length).toBe(1);
    expect(requests[0].id).toBe(matReq.id);
    expect(requests[0].itemName).toBe('R32 Refrigerant Gas Canister');
  });

  it('4. Material request PURCHASED status writes JobExpense and updates database', async () => {
    const matReq = mockPrisma.workerMaterialRequests[0];
    expect(matReq).toBeDefined();

    const purchaseRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${matReq.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        status: 'PURCHASED',
        actualCostPaise: 115000,
        receiptUrl: 'https://storage.fixkaro.in/receipts/mat-receipt-1.jpg',
      },
    });

    expect(purchaseRes.statusCode).toBe(200);
    expect(mockPrisma.workerMaterialRequests[0].status).toBe('PURCHASED');
    expect(mockPrisma.jobExpenses.length).toBe(1);
    expect(mockPrisma.jobExpenses[0].amountPaise).toBe(BigInt(115000));

    // Duplicate purchase attempt returns 409
    const dupRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${matReq.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'PURCHASED' },
    });
    expect(dupRes.statusCode).toBe(409);
    expect(mockPrisma.jobExpenses.length).toBe(1);
  });

  // ----------------------------------------------------
  // 3. PILOT CONTROLS: KILL SWITCH & ONBOARDING CAPS
  // ----------------------------------------------------
  it('5. Operational gate respects KILL_SWITCH_ACTIVE environment variable immediately', async () => {
    // Normal state
    delete process.env.KILL_SWITCH_ACTIVE;
    const gateBefore = await checkOperationalGate(mockPrisma as any, 'BOOKINGS');
    expect(gateBefore.allowed).toBe(true);

    // Trigger Kill Switch via environment
    process.env.KILL_SWITCH_ACTIVE = 'true';
    const gateAfter = await checkOperationalGate(mockPrisma as any, 'BOOKINGS');
    expect(gateAfter.allowed).toBe(false);
    expect(gateAfter.code).toBe('BOOKINGS_SUSPENDED');

    delete process.env.KILL_SWITCH_ACTIVE;
  });

  it('6. Worker onboarding rejects when pilot technician cap is exceeded', async () => {
    process.env.MAX_PILOT_WORKERS = '1'; // Cap at 1 (which mockPrisma already has)

    const newWorkerUserId = uuid('worker-capped-user');
    mockPrisma.users.push({
      id: newWorkerUserId,
      role: 'WORKER',
      phone: '+919999900099',
      isActive: true,
    });

    const token = signJwt(
      {
        userId: newWorkerUserId,
        role: 'WORKER',
        tokenVersion: 1,
      },
      getEnv().JWT_SECRET
    );

    const onboardRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/onboarding',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        fullName: 'Exceeded Worker',
        city: 'Gurugram',
        pincode: '122001',
        selectedServices: ['AC_REPAIR'],
      },
    });

    expect(onboardRes.statusCode).toBe(422);
    const body = JSON.parse(onboardRes.body);
    expect(body.error.code).toBe('PILOT_CAP_EXCEEDED');

    delete process.env.MAX_PILOT_WORKERS;
  });

  it('7. Worker onboarding rejects when pincode is outside allowed pilot zones', async () => {
    process.env.PILOT_ZONE_ALLOWED_PINCODES = '122001,122002'; // Gurugram pilot pin codes

    const zoneWorkerUserId = uuid('worker-zone-user');
    mockPrisma.users.push({
      id: zoneWorkerUserId,
      role: 'WORKER',
      phone: '+919999900088',
      isActive: true,
    });

    const token = signJwt(
      {
        userId: zoneWorkerUserId,
        role: 'WORKER',
        tokenVersion: 1,
      },
      getEnv().JWT_SECRET
    );

    // Try onboarding in Bengaluru (560001)
    const onboardRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/onboarding',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        fullName: 'Out Of Zone Worker',
        city: 'Bengaluru',
        pincode: '560001',
        selectedServices: ['PLUMBING'],
      },
    });

    expect(onboardRes.statusCode).toBe(422);
    const body = JSON.parse(onboardRes.body);
    expect(body.error.code).toBe('ZONE_NOT_SUPPORTED');

    delete process.env.PILOT_ZONE_ALLOWED_PINCODES;
  });

  // ----------------------------------------------------
  // 4. PRIVACY LIFECYCLE: ACCESS CODE MASKING
  // ----------------------------------------------------
  it('8. Access codes and gate codes are revealed during active jobs but masked once completed or cancelled', async () => {
    // Active job: WORK_IN_PROGRESS
    const activeRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/customer-preferences`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(activeRes.statusCode).toBe(200);
    const activeData = JSON.parse(activeRes.body).data;
    expect(activeData.gateCodeRequired).toBe(true);
    expect(activeData.gateCode).toBe('4821');

    // Job completed: COMPLETED
    const booking = mockPrisma.bookings.find((b) => b.id === bookingId);
    booking.status = 'COMPLETED';

    const completedRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/customer-preferences`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(completedRes.statusCode).toBe(200);
    const completedData = JSON.parse(completedRes.body).data;
    expect(completedData.gateCodeRequired).toBe(false);
    expect(completedData.gateCode).toBe('••••'); // Sensitive access code masked!
  });

  // ----------------------------------------------------
  // 5. NOTIFICATION RELIABILITY & FAULT ISOLATION
  // ----------------------------------------------------
  it('9. Notification dispatch failures are decoupled and do not throw or reject', async () => {
    // Trigger notification to non-existent or un-tokenized customer
    const resCust = await sendFcmNotificationToCustomer('random-non-existent-user-id', {
      title: 'Payment Successful',
      body: 'Your payment was received.',
    });
    expect(resCust).toBe(false); // Does not throw

    // Trigger worker notification without token
    const resWorker = await sendFcmNotificationToWorker('random-non-existent-worker-id', {
      title: 'Job Assigned',
      body: 'New job is available.',
    });
    expect(resWorker).toBe(false); // Does not throw
  });

  it('10. Simultaneous concurrent extra-work execution: Exactly one succeeds, other gets 409, no duplicate credit', async () => {
    // Create new approved quote
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        title: 'Concurrent Valve Fix',
        description: 'Testing simultaneous execution.',
        partsCostPaise: 50000,
        laborCostPaise: 30000,
      },
    });
    const quote = JSON.parse(postRes.body).quote;

    await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'APPROVED' },
    });

    const initialLedgerCount = mockPrisma.financialLedgers.length;

    // Fire 2 simultaneous executions
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { status: 'EXECUTED' },
      }),
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quote.id}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { status: 'EXECUTED' },
      }),
    ]);

    const statuses = [res1.statusCode, res2.statusCode].sort();
    expect(statuses).toEqual([200, 409]);
    expect(mockPrisma.financialLedgers.length).toBe(initialLedgerCount + 1);
  });

  it('11. Simultaneous concurrent material purchases: Exactly one succeeds, other gets 409, no duplicate expense', async () => {
    // Create new material request
    const postRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        itemName: 'Copper Pipe Fitting',
        quantity: 2,
        unit: 'pieces',
        estimatedCostPaise: 40000,
        justification: 'Replacement for broken pipe.',
      },
    });
    const matReq = JSON.parse(postRes.body).materialRequest;

    const initialExpenseCount = mockPrisma.jobExpenses.length;

    // Fire 2 simultaneous purchase requests
    const [res1, res2] = await Promise.all([
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/material-requests/${matReq.id}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { status: 'PURCHASED', actualCostPaise: 38000 },
      }),
      app.inject({
        method: 'PATCH',
        url: `/api/v1/worker/jobs/${bookingId}/material-requests/${matReq.id}/status`,
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { status: 'PURCHASED', actualCostPaise: 38000 },
      }),
    ]);

    const statuses = [res1.statusCode, res2.statusCode].sort();
    expect(statuses).toEqual([200, 409]);
    expect(mockPrisma.jobExpenses.length).toBe(initialExpenseCount + 1);
  });

  it('12. Simultaneous concurrent worker onboarding requests cannot race past MAX_PILOT_WORKERS', async () => {
    const currentWorkerCount = mockPrisma.workerProfiles.length;
    // Set cap to currentWorkerCount + 1 (only 1 slot remaining!)
    process.env.MAX_PILOT_WORKERS = String(currentWorkerCount + 1);

    const workerAId = uuid('worker-race-a');
    const workerBId = uuid('worker-race-b');
    mockPrisma.users.push(
      { id: workerAId, role: 'WORKER', phone: '+919999900071', isActive: true },
      { id: workerBId, role: 'WORKER', phone: '+919999900072', isActive: true }
    );

    const tokenA = signJwt({ userId: workerAId, role: 'WORKER', tokenVersion: 1 }, getEnv().JWT_SECRET);
    const tokenB = signJwt({ userId: workerBId, role: 'WORKER', tokenVersion: 1 }, getEnv().JWT_SECRET);

    // Launch both simultaneously
    const [resA, resB] = await Promise.all([
      app.inject({
        method: 'POST',
        url: '/api/v1/worker/onboarding',
        headers: { authorization: `Bearer ${tokenA}` },
        payload: { fullName: 'Worker Race A', city: 'Gurugram', pincode: '122001', selectedServices: ['PLUMBING'] },
      }),
      app.inject({
        method: 'POST',
        url: '/api/v1/worker/onboarding',
        headers: { authorization: `Bearer ${tokenB}` },
        payload: { fullName: 'Worker Race B', city: 'Gurugram', pincode: '122001', selectedServices: ['PLUMBING'] },
      }),
    ]);

    const statuses = [resA.statusCode, resB.statusCode].sort();
    expect(statuses).toEqual([201, 422]);
    expect(mockPrisma.workerProfiles.length).toBe(currentWorkerCount + 1);

    delete process.env.MAX_PILOT_WORKERS;
  });

  it('13. POST /api/v1/bookings rejects with 503 BOOKINGS_SUSPENDED when KILL_SWITCH_ACTIVE=true', async () => {
    process.env.KILL_SWITCH_ACTIVE = 'true';

    const custUserId = uuid('cust-killswitch');
    const custToken = signJwt({ userId: custUserId, role: 'CUSTOMER', tokenVersion: 1 }, getEnv().JWT_SECRET);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${custToken}` },
      payload: {
        items: [{ serviceId: uuid('srv'), quantity: 1 }],
        addressId: uuid('addr'),
        scheduledStartTime: '2026-10-25T10:00:00.000Z',
      },
    });

    expect(res.statusCode).toBe(503);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('BOOKINGS_SUSPENDED');

    delete process.env.KILL_SWITCH_ACTIVE;
  });
});

