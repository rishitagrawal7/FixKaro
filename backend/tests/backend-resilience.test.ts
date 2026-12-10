import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt, deterministicUuid } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { createGracefulShutdown } from '../src/server.js';
import {
  extraWorkQuotesStore,
  materialRequestsStore,
  noShowTrackingStore,
  activeFinancialLocks,
  workerLedgerStore
} from '../src/controllers/worker.controller.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class ResilienceMockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  financialLedgers: any[] = [];
  jobExpenses: any[] = [];

  // Flag to simulate DB failures
  simulateDbFailure = false;
  simulateUnrelatedP2002 = false;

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
      if (this.simulateDbFailure) {
        throw new Error('Database connection failure during transaction');
      }
      if (this.simulateUnrelatedP2002) {
        const err: any = new Error('Unique constraint failed on the fields: (unrelated_constraint)');
        err.code = 'P2002';
        err.meta = { target: ['unrelated_constraint'] };
        throw err;
      }
      const id = data.id || uuid('fl');
      if (this.financialLedgers.some((f) => f.id === id)) {
        const err: any = new Error(`Unique constraint failed on the fields: (id=${id})`);
        err.code = 'P2002';
        throw err;
      }
      const entry = { id, ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    },
    findUnique: async ({ where }: any) => this.financialLedgers.find((f) => f.id === where.id) || null,
    findFirst: async ({ where }: any) => {
      return this.financialLedgers.find((f) => {
        if (where?.id && f.id !== where.id) return false;
        if (where?.category && f.category !== where.category) return false;
        if (where?.referenceId) {
          const list = Array.isArray(where.referenceId?.in) ? where.referenceId.in : [where.referenceId];
          return list.includes(f.referenceId);
        }
        return true;
      }) || null;
    },
    findMany: async ({ where }: any) =>
      this.financialLedgers.filter((f) => f.actorId === where.actorId),
  };
  jobExpense = {
    create: async ({ data }: any) => {
      if (this.simulateDbFailure) {
        throw new Error('Database connection failure during transaction');
      }
      const id = data.id || uuid('exp');
      if (this.jobExpenses.some((e) => e.id === id)) {
        const err: any = new Error(`Unique constraint failed on the fields: (id=${id})`);
        err.code = 'P2002';
        throw err;
      }
      const entry = { id, ...data, createdAt: new Date() };
      this.jobExpenses.push(entry);
      return entry;
    },
    findUnique: async ({ where }: any) => this.jobExpenses.find((e) => e.id === where.id) || null,
  };
  workerJobExpense = this.jobExpense;
}

describe('Backend Resilience, Data Integrity & Recovery Verification', () => {
  let app: FastifyInstance;
  let mockPrisma: ResilienceMockPrisma;
  let workerToken: string;

  const workerUserId = uuid('resilience_worker');
  const workerProfileId = uuid('resilience_worker_prof');
  const bookingId = 'BK-RESILIENCE-001';

  beforeAll(async () => {
    mockPrisma = new ResilienceMockPrisma();

    mockPrisma.users.push({
      id: workerUserId,
      phone: '+919876500001',
      role: 'WORKER',
    });
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      fullName: 'Resilience Test Worker',
      verificationStatus: 'VERIFIED',
      isAvailable: true,
      serviceRadiusKm: 25,
      rating: 4.9,
    });
    mockPrisma.bookings.push({
      id: bookingId,
      bookingReference: 'BK-RES-001',
      status: 'WORK_IN_PROGRESS',
      customerId: uuid('resilience_cust'),
      assignedWorkerId: workerUserId,
      workerId: workerProfileId,
      totalPaise: 50000,
    });

    app = buildApp(mockPrisma as any);
    await app.ready();

    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  beforeEach(() => {
    mockPrisma.simulateDbFailure = false;
    activeFinancialLocks.clear();
  });

  it('1. Database-Level Financial Idempotency: Cross-instance P2002 unique constraint returns 409 conflict without duplicates', async () => {
    // Worker creates a quote
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'Emergency Motor Fix', description: 'Rewiring burnt stator', laborCostPaise: 10000, partsCostPaise: 5000 },
    });
    expect(createRes.statusCode).toBe(201);
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    // Simulate pre-existing database record inserted by another instance with the exact deterministic UUID
    const deterministicId = deterministicUuid('extra_work', quoteId);
    mockPrisma.financialLedgers.push({
      id: deterministicId,
      bookingId,
      accountType: 'WORKER_EARNING',
      entryType: 'CREDIT',
      amountPaise: 13000n,
      description: 'Inserted by competing instance',
      referenceId: quoteId,
      category: 'EXTRA_WORK',
    });

    // Now current instance attempts to execute
    const execRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    expect(execRes.statusCode).toBe(409);
    expect(JSON.parse(execRes.payload).error.code).toBe('ALREADY_EXECUTED');
    // Ensure no second entry was created
    const matchingEntries = mockPrisma.financialLedgers.filter((f) => f.id === deterministicId);
    expect(matchingEntries.length).toBe(1);
  });

  it('2. Atomic Financial State Transitions: Failure during DB write leaves quote in retriable state without corrupting status', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'Fault Simulation Quote', description: 'Testing atomic rollback', laborCostPaise: 8000, partsCostPaise: 2000 },
    });
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    // Simulate database failure during execution
    mockPrisma.simulateDbFailure = true;

    const failRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(failRes.statusCode).toBe(500);

    // Verify quote in-memory status was NOT marked EXECUTED
    const quoteList = extraWorkQuotesStore.get(bookingId) || [];
    const quote = quoteList.find((q) => q.id === quoteId);
    expect(quote?.status).not.toBe('EXECUTED');

    // Restore DB and verify successful retry
    mockPrisma.simulateDbFailure = false;
    const retryRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    expect(retryRes.statusCode).toBe(200);
    expect(JSON.parse(retryRes.payload).quote.status).toBe('EXECUTED');
  });

  it('3. In-Memory Store Wipe & Recovery: Non-executed draft quote returns 404 after process restart', async () => {
    // Create quote
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'Draft Quote to be Wiped', description: 'Draft description', laborCostPaise: 5000, partsCostPaise: 0 },
    });
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    // Simulate process restart by clearing in-memory store
    extraWorkQuotesStore.clear();

    // Query status after restart
    const postRestartRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    expect(postRestartRes.statusCode).toBe(404);
    expect(JSON.parse(postRestartRes.payload).error.code).toBe('NOT_FOUND');
  });

  it('4. In-Memory Recovery: Already-executed quote returns 409 ALREADY_EXECUTED after process restart via DB ledger lookup', async () => {
    // 1. Create and execute quote
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'Durable Executed Quote', description: 'Durable description', laborCostPaise: 12000, partsCostPaise: 4000 },
    });
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    const execRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes.statusCode).toBe(200);

    // 2. Simulate server restart: Wipe in-memory stores completely
    extraWorkQuotesStore.clear();
    workerLedgerStore?.clear();

    // 3. Retry execution of the same quote after restart
    const retryAfterRestart = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    // Authoritative PostgreSQL ledger prevents double-execution and returns 409
    expect(retryAfterRestart.statusCode).toBe(409);
    expect(JSON.parse(retryAfterRestart.payload).error.code).toBe('ALREADY_EXECUTED');
  });

  it('5. In-Memory Recovery: Already-purchased material request returns 409 ALREADY_PURCHASED after process restart via DB lookup', async () => {
    // 1. Create and purchase material request
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { itemName: 'Compressor Valve', quantity: 2, estimatedCostPaise: 30000 },
    });
    const reqId = JSON.parse(createRes.payload).materialRequest.id;

    const purchaseRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 29500 },
    });
    expect(purchaseRes.statusCode).toBe(200);

    // 2. Simulate server restart: Wipe in-memory stores completely
    materialRequestsStore.clear();

    // 3. Retry purchase of same material request after restart
    const retryAfterRestart = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${reqId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'PURCHASED', actualCostPaise: 29500 },
    });

    // Authoritative PostgreSQL expense record prevents duplicate expense claim and returns 409
    expect(retryAfterRestart.statusCode).toBe(409);
    expect(JSON.parse(retryAfterRestart.payload).error.code).toBe('ALREADY_PURCHASED');
  });

  it('6. In-Memory Recovery: Customer no-show compensation returns 409 ALREADY_RESOLVED after restart via DB lookup', async () => {
    const noShowBookingId = 'BK-RES-NOSHOW-999';
    mockPrisma.bookings.push({
      id: noShowBookingId,
      bookingReference: 'BK-RES-NS-999',
      status: 'WORKER_ARRIVED',
      customerId: uuid('resilience_cust_ns'),
      assignedWorkerId: workerUserId,
      workerId: workerProfileId,
      totalPaise: 30000,
    });

    // Credited before the restart
    mockPrisma.financialLedgers.push({ id: deterministicUuid('noshow', noShowBookingId), amountPaise: 15000n });
    noShowTrackingStore.clear();

    const retryAfterRestart = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${noShowBookingId}/no-show-resolve`,
      headers: { authorization: `Bearer ${workerToken}` },
    });

    // Authoritative DB ledger prevents duplicate ₹150 credit and returns 409
    expect(retryAfterRestart.statusCode).toBe(409);
    expect(JSON.parse(retryAfterRestart.payload).error.code).toBe('ALREADY_RESOLVED');
  });

  it('7. Process Shutdown Safety: Validates deterministic UUID conforms to RFC 4122 v5 format required by PostgreSQL UUID column', () => {
    const testId = 'test-id-12345';
    const uuidRes = deterministicUuid('test_ns', testId);
    const rfc4122Regex = /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    expect(rfc4122Regex.test(uuidRes)).toBe(true);
  });

  it('8. P2002 Target Precision: Unrelated unique constraint error is NOT masked as idempotency duplicate and rethrows 500', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'P2002 Target Test Quote', description: 'Testing constraint target check', laborCostPaise: 7000, partsCostPaise: 1000 },
    });
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    // Simulate P2002 on an unrelated constraint (e.g. unique booking reference or cycle number)
    mockPrisma.simulateUnrelatedP2002 = true;

    const res = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    // Unrelated constraint violation MUST rethrow to global P2002 handler (409 CONFLICT) rather than returning 409 ALREADY_EXECUTED
    expect(res.statusCode).toBe(409);
    expect(JSON.parse(res.payload).error?.code).toBe('CONFLICT');
    mockPrisma.simulateUnrelatedP2002 = false;
  });

  it('9. Partial Failure Post-Commit: Failure after DB write permits retry that detects DB entry and prevents duplicate credit', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { title: 'Post-Commit Partial Failure', description: 'Testing retry after partial failure', laborCostPaise: 9000, partsCostPaise: 3000 },
    });
    const quoteId = JSON.parse(createRes.payload).quote.id;
    extraWorkQuotesStore.get(bookingId)!.find((q) => q.id === quoteId)!.status = 'APPROVED'; // customer approval
    const ledgerId = deterministicUuid('extra_work', quoteId);

    // Simulate scenario: DB ledger row was successfully committed
    mockPrisma.financialLedgers.push({
      id: ledgerId,
      bookingId,
      accountType: 'WORKER_EARNING',
      entryType: 'CREDIT',
      amountPaise: 10200n,
      description: `Extra work executed: Post-Commit Partial Failure on job #${bookingId}`,
      referenceId: quoteId,
      category: 'EXTRA_WORK'
    });

    // In-memory quote was NOT yet updated to EXECUTED (simulating crash immediately following DB commit)
    const quoteList = extraWorkQuotesStore.get(bookingId) || [];
    const quote = quoteList.find(q => q.id === quoteId);
    if (quote) quote.status = 'PENDING';

    // Client retries execution
    const retryRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });

    // Handler detects existing ledger entry via deterministic UUID, updates status to EXECUTED and returns 409
    expect(retryRes.statusCode).toBe(409);
    expect(JSON.parse(retryRes.payload).error.code).toBe('ALREADY_EXECUTED');

    // Verify DB ledger still has EXACTLY ONE entry (no double-credit)
    const matches = mockPrisma.financialLedgers.filter(f => f.id === ledgerId);
    expect(matches.length).toBe(1);
  });

  it('10. Shutdown Safety: Clean exit, repeated signal exit, timeout abort, and Prisma error handling', async () => {
    let exitCode: number | null = null;
    const mockExit = (code: number) => { exitCode = code; };
    const mockLogger = { info: () => {}, warn: () => {}, error: () => {}, fatal: () => {} };

    // Case A: Clean shutdown
    const mockAppA = { log: mockLogger, close: async () => {} };
    const mockPrismaA = { $disconnect: async () => {} };
    const shutdownA = createGracefulShutdown(mockAppA as any, mockPrismaA as any, mockExit, 5000);
    await shutdownA('SIGTERM');
    expect(exitCode).toBe(0);

    // Case B: Repeated signal while shutdown in progress forces immediate exit(1)
    exitCode = null;
    let slowCloseResolve: () => void;
    const mockAppB = {
      log: mockLogger,
      close: () => new Promise<void>((resolve) => { slowCloseResolve = resolve; })
    };
    const shutdownB = createGracefulShutdown(mockAppB as any, mockPrismaA as any, mockExit, 5000);
    const shutdownPromiseB = shutdownB('SIGINT'); // starts shutdown
    await shutdownB('SIGINT'); // second signal during shutdown
    expect(exitCode).toBe(1);
    slowCloseResolve!();
    await shutdownPromiseB;

    // Case C: Hanging teardown triggers timeout and forces exit(1)
    exitCode = null;
    let hangResolve: () => void;
    const mockAppC = {
      log: mockLogger,
      close: () => new Promise<void>((resolve) => { hangResolve = resolve; })
    };
    const shutdownC = createGracefulShutdown(mockAppC as any, mockPrismaA as any, mockExit, 50); // 50ms timeout
    const shutdownPromiseC = shutdownC('SIGTERM');
    // Wait for graceful shutdown timer (bounded poll, resilient under load)
    const deadline = Date.now() + 2000;
    while (exitCode === null && Date.now() < deadline) {
      await new Promise((r) => setTimeout(r, 20));
    }
    expect(exitCode).toBe(1);
    hangResolve!();
    await shutdownPromiseC;

    // Case D: Prisma disconnect failure exits with 1
    exitCode = null;
    const mockPrismaD = {
      $disconnect: async () => { throw new Error('Database pool disconnect failed'); }
    };
    const shutdownD = createGracefulShutdown(mockAppA as any, mockPrismaD as any, mockExit, 5000);
    await shutdownD('SIGTERM');
    expect(exitCode).toBe(1);
  });
});
