import { mockTable } from './helpers/mock-table.js';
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

class DailyUseMockPrisma {
  workerExtraWorkQuotes: any[] = [];
  workerExtraWorkQuote = mockTable(() => this.workerExtraWorkQuotes);
  workerMaterialRequests: any[] = [];
  workerMaterialRequest = mockTable(() => this.workerMaterialRequests);
  $transaction = async (fn: any) => fn(this);
  workerJobExpense = { create: (args: any) => this.jobExpense.create(args), findUnique: async () => null };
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
    count: async () => 20,
  };
  financialLedger = {
    findUnique: async () => null,
    create: async ({ data }: any) => {
      const entry = { id: uuid('fl'), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    },
    findMany: async ({ where }: any) =>
      this.financialLedgers.filter((f) => f.actorId === where.actorId),
  };
  auditLog = {
    findMany: async ({ where }: any) => this.auditLogs.filter((a: any) => a.entityId === where.entityId && a.action === where.action),
    create: async ({ data }: any) => {
      const entry = { id: uuid('al'), ...data, createdAt: new Date() };
      this.auditLogs.push(entry);
      return entry;
    },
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
    create: async ({ data }: any) => {
      const entry = { id: uuid('exp'), ...data, createdAt: new Date() };
      this.jobExpenses.push(entry);
      return entry;
    },
  };
}

describe('Worker Daily-Use 8 Features API Integration', () => {
  let app: FastifyInstance;
  let mockPrisma: DailyUseMockPrisma;
  let workerToken: string;
  const workerUserId = uuid('worker_daily_user');
  const workerProfileId = uuid('worker_daily_prof');
  const bookingId = 'BK-DAILY-TEST-101';

  beforeAll(async () => {
    mockPrisma = new DailyUseMockPrisma();
    mockPrisma.users.push({
      id: workerUserId,
      phone: '+919876543299',
      role: 'WORKER',
    });
    mockPrisma.workerProfiles.push({
      id: workerProfileId,
      userId: workerUserId,
      workerCode: 'FKTEC101',
      fullName: 'Vikram Singh',
      verificationStatus: VerificationStatus.VERIFIED,
      isOnline: true,
      serviceRadiusKm: 25,
      completedJobsCount: 30,
      ratingAvg: 4.88,
      reliabilityScore: 94,
    });
    mockPrisma.bookings.push({
      id: bookingId,
      status: 'IN_PROGRESS',
      customerId: uuid('customer_1'),
      assignedWorkerId: workerUserId,
      workerId: workerProfileId,
      totalPaise: 99900,
    });

    app = await buildApp(mockPrisma as any);
    await app.ready();

    const env = getEnv();
    workerToken = signJwt({ userId: workerUserId, role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });


  it('2. Job Chat + Safe Photos — validates photo URL safety and redacts phone leaks', async () => {
    const chatRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/messages/photo`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        photoUrl: 'https://fixkaro.in/storage/proof/ac_unit_inspection.jpg',
        caption: 'Reached customer gate, unit inspection photo. Call me at 9876543210',
      },
    });
    expect(chatRes.statusCode).toBe(200);
    const body = JSON.parse(chatRes.payload);
    expect(body.success).toBe(true);
    expect(body.message.attachmentUrl).toBe('https://fixkaro.in/storage/proof/ac_unit_inspection.jpg');
    expect(body.message.messageText).toContain('[REDACTED_CONTACT]');
  });

  it('3. Extra Work Quotation — creates, approves, and executes quotation with ledger entry', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        title: 'Condenser Coil Descaling & Replacement',
        description: 'Heavy corrosion detected on outer coil fins requiring chemical descaling and copper joint braze',
        partsCostPaise: 45000,
        laborCostPaise: 25000,
      },
    });
    expect(createRes.statusCode).toBe(201);
    const createBody = JSON.parse(createRes.payload);
    expect(createBody.success).toBe(true);
    const quoteId = createBody.quote.id;
    expect(createBody.quote.totalAmountPaise).toBe(70000);
    mockPrisma.workerExtraWorkQuotes.find((q: any) => q.id === quoteId)!.status = 'APPROVED'; // customer approval

    const execRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/extra-work-quotes/${quoteId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: 'EXECUTED' },
    });
    expect(execRes.statusCode).toBe(200);
    const execBody = JSON.parse(execRes.payload);
    expect(execBody.quote.status).toBe('EXECUTED');
    expect(execBody.quote.ledgerTransactionId).toBeDefined();
  });

  it('4. Material Request — requests part and converts to job expense when purchased', async () => {
    const reqRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        itemName: '45uF Motor Run Capacitor',
        quantity: 1,
        unit: 'piece',
        estimatedCostPaise: 38000,
        justification: 'Failed capacitor on outdoor condenser unit',
      },
    });
    expect(reqRes.statusCode).toBe(201);
    const reqBody = JSON.parse(reqRes.payload);
    const requestId = reqBody.materialRequest.id;

    const purRes = await app.inject({
      method: 'PATCH',
      url: `/api/v1/worker/jobs/${bookingId}/material-requests/${requestId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        status: 'PURCHASED',
        receiptUrl: 'https://fixkaro.in/receipts/local_hardware_bill.jpg',
        actualCostPaise: 35000,
      },
    });
    expect(purRes.statusCode).toBe(200);
    const purBody = JSON.parse(purRes.payload);
    expect(purBody.materialRequest.status).toBe('PURCHASED');
    expect(purBody.materialRequest.linkedExpenseId).toBeDefined();
  });



  it('7. Customer No-Show — records contact attempts but pays nothing without an arrival', async () => {
    await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-attempt`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { channel: 'CALL', note: 'Called 3 times, phone switched off' },
    });

    await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-attempt`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { channel: 'CHAT', note: 'Sent arrival waiting alert' },
    });

    const statusRes = await app.inject({
      method: 'GET',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-status`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(statusRes.statusCode).toBe(200);
    const statusBody = JSON.parse(statusRes.payload);
    expect(statusBody.contactAttemptsCount).toBe(2);
    expect(statusBody.isEligibleForCompensation).toBe(false);

    const resolveRes = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/no-show-resolve`,
      headers: { authorization: `Bearer ${workerToken}` },
    });
    expect(resolveRes.statusCode).toBe(400);
    expect(mockPrisma.financialLedgers.filter((l) => l.amountPaise === 15000n)).toEqual([]);
  });

});
