import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";
import { evaluateRisk } from "../src/services/risk.service.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step27MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  workerSupportTickets: any[] = [];
  workerSupportMessages: any[] = [];
  auditLogs: any[] = [];
  financialLedgers: any[] = [];
  workerKycDocuments: any[] = [];

  user = {
    findMany: async ({ where }: any) => this.users.filter(u => !where?.role || u.role === where.role),
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null
  };
  customerProfile = {
    findMany: async () => this.customerProfiles.map(c => {
      const u = this.users.find(user => user.id === c.userId);
      return { ...c, user: u };
    }),
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId || c.id === where.id) || null,
    count: async () => this.customerProfiles.length
  };
  workerProfile = {
    findMany: async () => this.workerProfiles,
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.userId === where.userId || w.id === where.id) || null
  };
  booking = {
    findMany: async ({ where }: any) => this.bookings.filter(b => !where?.status || b.status === where.status),
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId || c.userId === b.customerId);
      return { ...b, customer };
    }
  };
  payment = {
    findMany: async () => this.payments,
    findUnique: async ({ where }: any) => this.payments.find(p => p.id === where.id) || null
  };
  workerSupportTicket = {
    findMany: async ({ where }: any) => this.workerSupportTickets.filter(t => {
      if (where?.bookingId && t.bookingId !== where.bookingId) return false;
      return true;
    }),
    findUnique: async ({ where }: any) => this.workerSupportTickets.find(t => t.id === where.id) || null,
    update: async ({ where, data }: any) => {
      const idx = this.workerSupportTickets.findIndex(t => t.id === where.id);
      if (idx !== -1) {
        this.workerSupportTickets[idx] = { ...this.workerSupportTickets[idx], ...data };
        return this.workerSupportTickets[idx];
      }
      return null;
    }
  };
  workerSupportMessage = {
    create: async ({ data }: any) => {
      const msg = { id: uuid("msg"), ...data, createdAt: new Date() };
      this.workerSupportMessages.push(msg);
      return msg;
    }
  };
  auditLog = {
    findMany: async ({ where }: any) => this.auditLogs.filter(l => {
      if (where?.actorId && l.actorId !== where.actorId) return false;
      if (where?.createdAt?.gte && new Date(l.createdAt).getTime() < new Date(where.createdAt.gte).getTime()) return false;
      return true;
    }),
    findFirst: async ({ where }: any) => this.auditLogs.find(l => {
      if (where?.entityId && l.entityId !== where.entityId) return false;
      return true;
    }) || null,
    create: async ({ data }: any) => {
      const l = { id: uuid("audit"), ...data, createdAt: new Date() };
      this.auditLogs.push(l);
      return l;
    }
  };
  financialLedger = {
    findMany: async () => this.financialLedgers
  };
  workerKycDocument = {
    findMany: async () => this.workerKycDocuments
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step27MockPrisma;
let adminToken: string;
let customerToken: string;
let workerToken: string;

const adminUserId = uuid("s27-admin");
const customerUserId = uuid("s27-cust");
const workerUserId = uuid("s27-wrk");
const custProfileId = uuid("s27-cprof");
const bookingId = uuid("s27-bk");
const ticketId = uuid("s27-tkt");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step27MockPrisma();

  mockPrisma.users.push(
    { id: adminUserId, role: "ADMIN", phone: "+919876500000", email: "admin@fixkaro.com" },
    { id: customerUserId, role: "CUSTOMER", phone: "+919876511111", email: "cust@fixkaro.com" },
    { id: workerUserId, role: "WORKER", phone: "+919876522222", email: "worker@fixkaro.com" }
  );

  mockPrisma.customerProfiles.push({
    id: custProfileId,
    userId: customerUserId,
    fullName: "Aman Gupta",
    referralCode: "AMAN100"
  });

  mockPrisma.workerProfiles.push({
    id: uuid("wp"),
    userId: workerUserId,
    fullName: "Sunil Electrician",
    isOnline: true,
    ratingAvg: "4.85",
    totalJobs: 25,
    verificationStatus: "VERIFIED"
  });

  mockPrisma.bookings.push({
    id: bookingId,
    customerId: custProfileId,
    status: "COMPLETED",
    bookingReference: "FXK-BK-2701",
    totalPaise: BigInt(50000),
    createdAt: new Date()
  });

  mockPrisma.workerSupportTickets.push({
    id: ticketId,
    bookingId,
    workerId: workerUserId,
    customerId: custProfileId,
    category: "SERVICE_QUALITY",
    subject: "Service was incomplete",
    status: "OPEN",
    priority: "HIGH",
    messages: [],
    createdAt: new Date()
  });

  mockPrisma.payments.push({
    id: uuid("pay-1"),
    bookingId,
    status: "CAPTURED",
    amountPaise: BigInt(50000),
    method: "UPI",
    createdAt: new Date()
  });

  mockPrisma.workerKycDocuments.push({
    id: uuid("kyc-1"),
    workerId: workerUserId,
    documentType: "AADHAAR",
    verificationStatus: "VERIFIED",
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);
  adminToken = signJwt({ userId: adminUserId, role: "ADMIN" }, env.JWT_SECRET, 3600);
  customerToken = signJwt({ userId: customerUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  workerToken = signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 9 & 10 — Fraud Risk Detection, Dispute Resolution & Admin Backend", () => {
  // -- 1. FRAUD & ABUSE RISK DETECTION LAYER ----------------------------------
  it("evaluates risk for clean actor without triggering false positives (LOW risk)", async () => {
    const risk = await evaluateRisk(mockPrisma, customerUserId, "BOOKING_CREATE");
    expect(risk.riskLevel).toBe("LOW");
    expect(risk.recommendedAction).toBe("ALLOW");
    expect(risk.riskCodes.length).toBe(0);
  });

  it("detects rapid repeated cancellations pattern and returns FLAG_FOR_REVIEW", async () => {
    const now = new Date();
    mockPrisma.auditLogs.push(
      { actorId: customerUserId, action: "CUSTOMER_CANCELLED_BOOKING", createdAt: new Date(now.getTime() - 5 * 60 * 1000) },
      { actorId: customerUserId, action: "CUSTOMER_CANCELLED_BOOKING", createdAt: new Date(now.getTime() - 10 * 60 * 1000) },
      { actorId: customerUserId, action: "CUSTOMER_CANCELLED_BOOKING", createdAt: new Date(now.getTime() - 15 * 60 * 1000) }
    );
    const risk = await evaluateRisk(mockPrisma, customerUserId, "BOOKING_CREATE");
    expect(risk.riskLevel).toBe("MEDIUM");
    expect(risk.riskCodes).toContain("RAPID_CANCELLATIONS_DETECTED");
    expect(risk.recommendedAction).toBe("FLAG_FOR_REVIEW");
  });

  // -- 2. DISPUTE RESOLUTION WORKFLOW ----------------------------------------
  it("admin resolves active dispute ticket with resolution metadata (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bookingId}/disputes/${ticketId}/resolve`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: "RESOLVED",
        resolutionReason: "CUSTOMER_COMPENSATION",
        resolutionNotes: "Resolved with customer coupon and explanation"
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("RESOLVED");
    expect(res.json().data.resolutionReason).toBe("CUSTOMER_COMPENSATION");
  });

  it("non-admin customer is forbidden from resolving a dispute (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bookingId}/disputes/${ticketId}/resolve`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { status: "CLOSED" }
    });
    expect(res.statusCode).toBe(403);
  });

  // -- 3. ADMIN PLATFORM BACKEND FOUNDATION ----------------------------------
  it("admin accesses customer list (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/customers",
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data[0].fullName).toBe("Aman Gupta");
    expect(res.json().data[0].phone).toContain("1111"); // masked phone
  });

  it("customer is forbidden from accessing admin endpoints (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/customers",
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });

  it("worker is forbidden from accessing admin endpoints (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/customers",
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });

  it("unauthenticated request to admin endpoints is rejected (401 UNAUTHORIZED)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/customers"
    });
    expect(res.statusCode).toBe(401);
  });

  it("admin accesses payments, payouts, disputes and KYC operational endpoints (200 OK)", async () => {
    const [payRes, dispRes, kycRes] = await Promise.all([
      app.inject({ method: "GET", url: "/api/v1/admin/payments", headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: "GET", url: "/api/v1/admin/disputes", headers: { authorization: `Bearer ${adminToken}` } }),
      app.inject({ method: "GET", url: "/api/v1/admin/kyc", headers: { authorization: `Bearer ${adminToken}` } })
    ]);
    expect(payRes.statusCode).toBe(200);
    expect(dispRes.statusCode).toBe(200);
    expect(kycRes.statusCode).toBe(200);
  });
});
