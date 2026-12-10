import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step29MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  paymentRefunds: any[] = [];
  financialLedgers: any[] = [];
  workerSupportTickets: any[] = [];
  workerKycDocuments: any[] = [];
  auditLogs: any[] = [];

  user = {
    findMany: async () => this.users,
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null
  };
  customerProfile = {
    findMany: async () => this.customerProfiles,
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId || c.id === where.id) || null
  };
  workerProfile = {
    findMany: async () => this.workerProfiles,
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null,
    update: async ({ where, data }: any) => {
      const idx = this.workerProfiles.findIndex(w => w.id === where.id || w.userId === where.id);
      if (idx !== -1) {
        this.workerProfiles[idx] = { ...this.workerProfiles[idx], ...data };
        return this.workerProfiles[idx];
      }
      return null;
    }
  };
  booking = {
    findMany: async () => this.bookings,
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId || c.userId === b.customerId);
      const bookingPayments = this.payments.filter(p => p.bookingId === b.id);
      return { ...b, customer, bookingItems: [], payments: bookingPayments };
    }
  };
  payment = {
    findMany: async () => this.payments,
    findUnique: async ({ where }: any) => {
      const p = this.payments.find(pay => pay.id === where.id);
      if (!p) return null;
      const refunds = this.paymentRefunds.filter(r => r.paymentId === p.id);
      const b = this.bookings.find(book => book.id === p.bookingId);
      return { ...p, refunds, booking: b };
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex(p => p.id === where.id);
      if (idx !== -1) {
        this.payments[idx] = { ...this.payments[idx], ...data };
        return this.payments[idx];
      }
      return null;
    }
  };
  paymentRefund = {
    create: async ({ data }: any) => {
      const r = { id: uuid("rfnd"), ...data, createdAt: new Date() };
      this.paymentRefunds.push(r);
      return r;
    },
    findMany: async ({ where }: any) => this.paymentRefunds.filter(r => {
      if (where?.paymentId && r.paymentId !== where.paymentId) return false;
      if (where?.status && typeof where.status === "string" && r.status !== where.status) return false;
      if (where?.status?.in && !where.status.in.includes(r.status)) return false;
      return true;
    }),
    update: async ({ where, data }: any) => {
      const refund = this.paymentRefunds.find(r => r.id === where.id);
      if (!refund) return null;
      Object.assign(refund, data);
      return refund;
    }
  };
  financialLedger = {
    findFirst: async ({ where }: any) => this.financialLedgers.find(l => {
      if (where.id && l.id !== where.id) return false;
      if (where.accountType && l.accountType !== where.accountType) return false;
      return true;
    }) || null,
    findMany: async () => this.financialLedgers,
    create: async ({ data }: any) => {
      const l = { id: uuid("led"), ...data, createdAt: new Date() };
      this.financialLedgers.push(l);
      return l;
    }
  };
  workerSupportTicket = {
    findMany: async () => this.workerSupportTickets
  };
  workerKycDocument = {
    findMany: async () => this.workerKycDocuments,
    findUnique: async ({ where }: any) => this.workerKycDocuments.find(k => k.id === where.id) || null,
    update: async ({ where, data }: any) => {
      const idx = this.workerKycDocuments.findIndex(k => k.id === where.id);
      if (idx !== -1) {
        this.workerKycDocuments[idx] = { ...this.workerKycDocuments[idx], ...data };
        return this.workerKycDocuments[idx];
      }
      return null;
    }
  };
  auditLog = {
    findMany: async () => this.auditLogs,
    create: async ({ data }: any) => {
      const a = { id: uuid("aud"), ...data, createdAt: new Date() };
      this.auditLogs.push(a);
      return a;
    }
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step29MockPrisma;
let adminToken: string;
let customerToken: string;
let workerToken: string;

const adminUserId = uuid("s29-admin");
const customerUserId = uuid("s29-cust");
const workerUserId = uuid("s29-wrk");
const bookingId = uuid("s29-bk");
const paymentId = uuid("s29-pay");
const payoutLedgerId = uuid("s29-payout");
const kycDocId = uuid("s29-kyc");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step29MockPrisma();

  mockPrisma.users.push(
    { id: adminUserId, role: "ADMIN", phone: "+919876500000" },
    { id: customerUserId, role: "CUSTOMER", phone: "+919876511111" },
    { id: workerUserId, role: "WORKER", phone: "+919876522222" }
  );

  mockPrisma.customerProfiles.push({
    id: uuid("cprof"),
    userId: customerUserId,
    fullName: "Vikas Malhotra"
  });

  mockPrisma.bookings.push({
    id: bookingId,
    customerId: customerUserId,
    status: "COMPLETED",
    bookingReference: "FXK-BK-2901",
    totalPaise: BigInt(75000),
    createdAt: new Date()
  });

  mockPrisma.payments.push({
    id: paymentId,
    bookingId,
    status: "CAPTURED",
    gatewayPaymentId: "pay_dev_step29",
    amountPaise: BigInt(75000),
    createdAt: new Date()
  });

  mockPrisma.financialLedgers.push({
    id: payoutLedgerId,
    actorId: workerUserId,
    accountType: "WORKER_PAYOUT",
    entryType: "DEBIT",
    amountPaise: BigInt(30000),
    createdAt: new Date()
  });

  mockPrisma.workerKycDocuments.push({
    id: kycDocId,
    workerId: workerUserId,
    documentType: "DRIVING_LICENSE",
    documentNumber: "DL1420110012345",
    verificationStatus: "PENDING",
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);
  adminToken = signJwt({ userId: adminUserId, role: "ADMIN" }, env.JWT_SECRET, 3600);
  customerToken = signJwt({ userId: customerUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  workerToken = signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 10 — Admin Financial Operations, Booking Operations & KYC Review Center", () => {
  // -- 1. ADMIN REFUND CONTROLS -----------------------------------------------
  it("admin issues valid partial refund on captured payment (200 OK)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/payments/${paymentId}/refund`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        amountPaise: 25000,
        reason: "Customer unsatisfied with cleaning duration"
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.amountPaise).toBe(25000);
    expect(res.json().data.status).toBe("PROCESSED");
  });

  it("admin over-refund request is rejected (400 OVER_REFUND_ERROR)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/payments/${paymentId}/refund`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        amountPaise: 60000, // already refunded 25000, only 50000 left
        reason: "Over-refund test"
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("OVER_REFUND_ERROR");
  });

  // -- 2. ADMIN PAYOUT STATUS CONTROL ----------------------------------------
  it("admin updates payout status to CANCELLED with required reason (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/payouts/${payoutLedgerId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: "CANCELLED",
        reason: "Worker requested payout cancellation"
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("CANCELLED");
  });

  // -- 3. ADMIN BOOKING DETAIL -----------------------------------------------
  it("admin fetches full operational booking detail (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/bookings/${bookingId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.bookingReference).toBe("FXK-BK-2901");
    expect(data.status).toBe("COMPLETED");
    expect(Array.isArray(data.payments)).toBe(true);
  });

  // -- 4. ADMIN KYC REVIEW CENTER --------------------------------------------
  it("admin retrieves KYC review queue with masked document numbers (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/kyc/review-queue",
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const docs = res.json().data;
    expect(Array.isArray(docs)).toBe(true);
    expect(docs[0].documentType).toBe("DRIVING_LICENSE");
    expect(docs[0].documentNumber).toContain("2345");
  });

  // -- 5. AUTHORIZATION BARRIERS ---------------------------------------------
  it("customer is forbidden from issuing admin refunds (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/payments/${paymentId}/refund`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { amountPaise: 10000, reason: "Unauthorized" }
    });
    expect(res.statusCode).toBe(403);
  });

  it("worker is forbidden from accessing admin booking detail (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/bookings/${bookingId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });
});
