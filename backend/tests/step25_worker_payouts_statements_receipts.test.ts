import { mockTable } from './helpers/mock-table.js';
import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { VerificationStatus, BookingStatus, PaymentStatus } from "@prisma/client";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step25MockPrisma {
  workerPayoutRows: any[] = [];
  workerPayout = mockTable(() => this.workerPayoutRows);
  workerPaymentMethodRows: any[] = [];
  workerPaymentMethod = mockTable(() => this.workerPaymentMethodRows);
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  paymentReceipts: any[] = [];
  financialLedgers: any[] = [];
  workerJobExpenses: any[] = [];

  user = { findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null };
  customerProfile = { findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId) || null };
  workerProfile = { findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.userId === where.userId) || null };
  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId || c.userId === b.customerId) || null;
      return { ...b, customer };
    }
  };
  payment = {
    findUnique: async ({ where }: any) => {
      const p = this.payments.find(pay => pay.id === where.id);
      if (!p) return null;
      const booking = this.bookings.find(b => b.id === p.bookingId);
      const customer = this.customerProfiles.find(c => c.id === booking?.customerId || c.userId === booking?.customerId);
      const refunds = p.refunds || [];
      const receipt = this.paymentReceipts.find(r => r.paymentId === p.id) || null;
      return { ...p, booking: { ...booking, customer }, refunds, receipt };
    }
  };
  paymentReceipt = {
    findUnique: async ({ where }: any) => this.paymentReceipts.find(r => r.paymentId === where.paymentId || r.id === where.id) || null,
    create: async ({ data }: any) => {
      const r = { id: uuid("rcpt"), ...data, createdAt: new Date() };
      this.paymentReceipts.push(r);
      return r;
    }
  };
  financialLedger = {
    findMany: async ({ where }: any) => this.financialLedgers.filter(l => {
      const matchAssignedWorker = (cond: any) => {
        const uid = cond?.booking?.assignedWorker?.userId;
        if (!uid) return false;
        const bk = this.bookings.find(b => b.id === l.bookingId);
        if (!bk) return false;
        const wp = this.workerProfiles.find(w => w.id === bk.assignedWorkerId);
        return wp?.userId === uid;
      };
      if (where.OR) {
        const matchesOr = where.OR.some((cond: any) => {
          if (cond.actorId && l.actorId === cond.actorId) return true;
          if (cond.booking?.assignedWorker?.userId && matchAssignedWorker(cond)) return true;
          if (cond.bookingId && cond.bookingId.in && cond.bookingId.in.includes(l.bookingId)) return true;
          return false;
        });
        if (!matchesOr) return false;
      } else {
        if (where.actorId && l.actorId !== where.actorId) return false;
        if (where.booking?.assignedWorker?.userId && !matchAssignedWorker(where)) return false;
        if (where.bookingId && where.bookingId.in && !where.bookingId.in.includes(l.bookingId)) return false;
      }
      if (where.accountType) {
        if (typeof where.accountType === 'string' && l.accountType !== where.accountType) return false;
        if (where.accountType.in && !where.accountType.in.includes(l.accountType)) return false;
      }
      if (where.entryType && l.entryType !== where.entryType) return false;
      return true;
    }),
    create: async ({ data }: any) => {
      const entry = { id: uuid("ledg"), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    }
  };
  workerJobExpense = {
    findMany: async ({ where }: any) => this.workerJobExpenses.filter(e => {
      if (where.workerId && e.workerId !== where.workerId) return false;
      return true;
    })
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step25MockPrisma;
let workerToken: string;
let customerToken: string;
let otherCustomerToken: string;

const workerUserId = uuid("s25-worker");
const customerUserId = uuid("s25-cust");
const otherCustUserId = uuid("s25-other-cust");
const custProfileId = uuid("s25-cust-prof");
const bookingId = uuid("s25-bk");
const paymentId = uuid("s25-pay");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step25MockPrisma();

  mockPrisma.users.push(
    { id: workerUserId, role: "WORKER" },
    { id: customerUserId, role: "CUSTOMER" },
    { id: otherCustUserId, role: "CUSTOMER" }
  );

  mockPrisma.customerProfiles.push({ id: custProfileId, userId: customerUserId, fullName: "Rohan Varma" });
  mockPrisma.workerProfiles.push({ id: uuid("wp"), userId: workerUserId, fullName: "Karan Johar", isOnline: true, verificationStatus: VerificationStatus.VERIFIED });

  mockPrisma.bookings.push({
    id: bookingId,
    customerId: custProfileId,
    assignedWorkerId: uuid("wp"),
    status: BookingStatus.COMPLETED,
    bookingReference: "FXK-BK-2501",
    subtotalPaise: BigInt(80000),
    discountPaise: BigInt(5000),
    taxPaise: BigInt(5000),
    totalPaise: BigInt(80000)
  });

  mockPrisma.payments.push({
    id: paymentId,
    bookingId,
    status: PaymentStatus.CAPTURED,
    amountPaise: BigInt(80000),
    method: "UPI",
    updatedAt: new Date(),
    refunds: []
  });

  // Worker completed job earning credits in FinancialLedger: 64,000 paise (80% of 80,000)
  mockPrisma.financialLedgers.push({
    id: uuid("led-1"),
    bookingId,
    actorId: workerUserId,
    entryType: "CREDIT",
    accountType: "WORKER_EARNING",
    amountPaise: BigInt(64000),
    referenceType: "BOOKING_COMPLETION",
    description: "Worker earnings for booking FXK-BK-2501",
    createdAt: new Date()
  });

  mockPrisma.workerJobExpenses.push({
    id: uuid("exp-1"),
    workerId: workerUserId,
    bookingId,
    amountPaise: BigInt(4000),
    description: "Cleaning liquid & tape",
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);
  await app.inject({
    method: "POST",
    url: "/api/v1/worker/payments/methods",
    headers: { authorization: `Bearer ${signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600)}` },
    payload: { type: "UPI", details: "karan@upi", isDefault: true }
  });
  workerToken = signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  customerToken = signJwt({ userId: customerUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  otherCustomerToken = signJwt({ userId: otherCustUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 8 — Worker Financials, Statement & Customer Receipt", () => {
  // -- 1. WORKER PAYOUT / WITHDRAWAL SYSTEM -----------------------------------
  it("worker requests valid payout within available balance (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 30000 }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe("REQUESTED");
    expect(res.json().data.amountPaise).toBe(30000);
  });

  it("worker requesting payout exceeding available balance is rejected (400 INSUFFICIENT_BALANCE)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 50000 } // only 34000 left
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INSUFFICIENT_BALANCE");
  });

  it("worker requesting zero or negative amount is rejected (400 INVALID_AMOUNT)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 0 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_AMOUNT");
  });

  it("duplicate payout request within 5 seconds is idempotent (200 OK)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/payments/payouts",
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { amountPaise: 30000 }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().message).toContain("Duplicate payout request safely ignored");
  });

  // -- 2. WORKER EARNINGS HISTORY & STATEMENT --------------------------------
  it("worker retrieves earnings history statement with authoritative totals (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/worker/earnings/history",
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(200);
    const summary = res.json().data.summary;
    expect(summary.totalGrossEarnedPaise).toBe(64000);
    expect(summary.totalExpensesPaise).toBe(4000);
    expect(summary.pendingPayoutPaise).toBe(30000);
    expect(summary.availableBalancePaise).toBe(34000);
    expect(summary.netEarningsPaise).toBe(60000);
    expect(Array.isArray(res.json().data.transactions)).toBe(true);
  });

  // -- 3. CUSTOMER COMPLETED SERVICE INVOICE / RECEIPT VIEW ------------------
  it("customer retrieves authoritative completed payment receipt (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/payments/${paymentId}/receipt`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect([200, 201]).toContain(res.statusCode);
    const data = res.json().data;
    expect(data.bookingReference).toBe("FXK-BK-2501");
    expect(data.capturedAmountPaise).toBe(80000);
    expect(data.finalPaidAmountPaise).toBe(80000);
    expect(data.paymentStatus).toBe(PaymentStatus.CAPTURED);
  });

  it("unauthorized customer cannot access another customer's receipt (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/payments/${paymentId}/receipt`,
      headers: { authorization: `Bearer ${otherCustomerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });
});
