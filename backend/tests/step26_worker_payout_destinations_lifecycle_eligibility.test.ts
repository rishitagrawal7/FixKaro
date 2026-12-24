import { mockTable } from './helpers/mock-table.js';
import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { VerificationStatus } from "@prisma/client";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step26MockPrisma {
  workerPayoutRows: any[] = [];
  workerPayout = mockTable(() => this.workerPayoutRows);
  workerPaymentMethodRows: any[] = [];
  workerPaymentMethod = mockTable(() => this.workerPaymentMethodRows);
  users: any[] = [];
  workerProfiles: any[] = [];
  workerSupportTickets: any[] = [];
  financialLedgers: any[] = [];

  user = { findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null };
  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.userId === where.userId) || null
  };
  workerSupportTicket = {
    findFirst: async ({ where }: any) => this.workerSupportTickets.find(t => {
      if (where.workerId && t.workerId !== where.workerId) return false;
      if (where.status?.in && !where.status.in.includes(t.status)) return false;
      if (where.priority && t.priority !== where.priority) return false;
      return true;
    }) || null
  };
  financialLedger = {
    findMany: async ({ where }: any) => this.financialLedgers.filter(l => {
      if (where.actorId && l.actorId !== where.actorId) return false;
      if (where.accountType?.in && !where.accountType.in.includes(l.accountType)) return false;
      if (where.entryType && l.entryType !== where.entryType) return false;
      return true;
    }),
    create: async ({ data }: any) => {
      const entry = { id: uuid("ledg"), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    }
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step26MockPrisma;
let verifiedWorkerToken: string;
let unverifiedWorkerToken: string;
let adminToken: string;

const verifiedWorkerUserId = uuid("s26-v-worker");
const unverifiedWorkerUserId = uuid("s26-unv-worker");
const adminUserId = uuid("s26-admin");

let createdDestinationId: string;
let createdPayoutId: string;

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step26MockPrisma();

  mockPrisma.users.push(
    { id: verifiedWorkerUserId, role: "WORKER" },
    { id: unverifiedWorkerUserId, role: "WORKER" },
    { id: adminUserId, role: "ADMIN" }
  );

  mockPrisma.workerProfiles.push(
    { id: uuid("wp1"), userId: verifiedWorkerUserId, fullName: "Rajesh Sharma", verificationStatus: VerificationStatus.VERIFIED },
    { id: uuid("wp2"), userId: unverifiedWorkerUserId, fullName: "Deepak Verma", verificationStatus: VerificationStatus.PENDING }
  );

  // Financial credits for verified worker (1,00,000 paise)
  mockPrisma.financialLedgers.push({
    id: uuid("led-1"),
    actorId: verifiedWorkerUserId,
    entryType: "CREDIT",
    accountType: "WORKER_EARNING",
    amountPaise: BigInt(100000),
    referenceType: "BOOKING_COMPLETION",
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);
  verifiedWorkerToken = signJwt({ userId: verifiedWorkerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  unverifiedWorkerToken = signJwt({ userId: unverifiedWorkerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  adminToken = signJwt({ userId: adminUserId, role: "ADMIN", isWorker: false }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 8 — Worker Payout Destination Management, Lifecycle & Eligibility", () => {
  // ── 1. PAYOUT DESTINATION MANAGEMENT ───────────────────────────────────────
  it("adds bank account payout destination with valid account number and IFSC (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/methods",
      headers: { authorization: `Bearer ${verifiedWorkerToken}` },
      payload: {
        type: "BANK_ACCOUNT",
        accountNumber: "123456789012",
        ifsc: "HDFC0001234",
        accountHolderName: "Rajesh Sharma",
        isDefault: true
      }
    });
    expect(res.statusCode).toBe(201);
    const data = res.json().data;
    expect(data.maskedDetails).toContain("9012");
    expect(data.ifsc).toBe("HDFC0001234");
    expect(data.verificationStatus).toBe("APPROVED");
    createdDestinationId = data.id;
  });

  it("rejects bank account destination with invalid IFSC format (400 INVALID_IFSC)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/methods",
      headers: { authorization: `Bearer ${verifiedWorkerToken}` },
      payload: {
        type: "BANK_ACCOUNT",
        accountNumber: "987654321098",
        ifsc: "INVALID_IFSC_123"
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_IFSC");
  });

  it("rejects duplicate payout destination (409 DUPLICATE_DESTINATION)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/methods",
      headers: { authorization: `Bearer ${verifiedWorkerToken}` },
      payload: {
        type: "BANK_ACCOUNT",
        accountNumber: "123456789012",
        ifsc: "HDFC0001234"
      }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe("DUPLICATE_DESTINATION");
  });

  // ── 2. PAYOUT ELIGIBILITY CHECKS ──────────────────────────────────────────
  it("unverified KYC worker is blocked from requesting payout (400 KYC_UNVERIFIED)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${unverifiedWorkerToken}` },
      payload: { amountPaise: 10000 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("KYC_UNVERIFIED");
  });

  it("verified worker queries payout eligibility check (200 OK - eligible)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/worker/payouts/eligibility",
      headers: { authorization: `Bearer ${verifiedWorkerToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.eligible).toBe(true);
  });

  // ── 3. PAYOUT CREATION & LIFECYCLE ────────────────────────────────────────
  it("eligible verified worker creates a payout request (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${verifiedWorkerToken}` },
      payload: {
        amountPaise: 25000,
        payoutMethodId: createdDestinationId
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe("REQUESTED");
    createdPayoutId = res.json().data.id;
  });

  it("cannot delete payout destination while an active payout request depends on it (400 DESTINATION_IN_USE)", async () => {
    const res = await app.inject({
      method: "DELETE",
      url: `/api/v1/worker/payments/methods/${createdDestinationId}`,
      headers: { authorization: `Bearer ${verifiedWorkerToken}` }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("DESTINATION_IN_USE");
  });

  it("transitions payout status to PROCESSING (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/worker/payouts/${createdPayoutId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: "PROCESSING",
        providerReference: "rzp_payout_ref_123"
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("PROCESSING");
    expect(res.json().data.providerReference).toBe("rzp_payout_ref_123");
  });

  it("transitions payout status to PAID (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/worker/payouts/${createdPayoutId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "PAID", providerReference: "UTR-STEP26-1" }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("PAID");
    expect(res.json().data.completedAt).toBeDefined();
  });

  it("rejects invalid status transition on completed PAID payout (400 INVALID_STATUS_TRANSITION)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/worker/payouts/${createdPayoutId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "FAILED" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_STATUS_TRANSITION");
  });
});