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

class Step28MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerKycDocuments: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  financialLedgers: any[] = [];
  workerSupportTickets: any[] = [];
  services: any[] = [];
  serviceCategories: any[] = [];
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
  booking = {
    findMany: async () => this.bookings,
    findUnique: async ({ where }: any) => this.bookings.find(b => b.id === where.id) || null
  };
  payment = {
    findMany: async () => this.payments,
    findUnique: async ({ where }: any) => this.payments.find(p => p.id === where.id) || null
  };
  financialLedger = {
    findMany: async () => this.financialLedgers
  };
  workerSupportTicket = {
    findMany: async () => this.workerSupportTickets
  };
  service = {
    findMany: async () => this.services,
    findUnique: async ({ where }: any) => this.services.find(s => s.id === where.id) || null,
    create: async ({ data }: any) => {
      const s = { id: uuid("srv"), ...data, createdAt: new Date(), updatedAt: new Date() };
      this.services.push(s);
      return s;
    },
    update: async ({ where, data }: any) => {
      const idx = this.services.findIndex(s => s.id === where.id);
      if (idx !== -1) {
        this.services[idx] = { ...this.services[idx], ...data, updatedAt: new Date() };
        return this.services[idx];
      }
      return null;
    }
  };
  serviceCategory = {
    findMany: async () => this.serviceCategories,
    findUnique: async ({ where }: any) => this.serviceCategories.find(c => c.id === where.id) || null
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
let mockPrisma: Step28MockPrisma;
let adminToken: string;
let customerToken: string;
let workerToken: string;

const adminUserId = uuid("s28-admin");
const customerUserId = uuid("s28-cust");
const workerUserId = uuid("s28-wrk");
const workerProfileId = uuid("s28-wprof");
const kycDocId = uuid("s28-kyc");
const categoryId = uuid("s28-cat");
let createdServiceId: string;

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step28MockPrisma();

  mockPrisma.users.push(
    { id: adminUserId, role: "ADMIN", phone: "+919876500000" },
    { id: customerUserId, role: "CUSTOMER", phone: "+919876511111" },
    { id: workerUserId, role: "WORKER", phone: "+919876522222" }
  );

  mockPrisma.workerProfiles.push({
    id: workerProfileId,
    userId: workerUserId,
    fullName: "Ramesh Sharma",
    verificationStatus: "PENDING",
    isOnline: true,
    ratingAvg: "4.90",
    totalJobs: 15
  });

  mockPrisma.workerKycDocuments.push({
    id: kycDocId,
    workerId: workerUserId,
    documentType: "AADHAAR",
    verificationStatus: "PENDING",
    createdAt: new Date()
  });

  mockPrisma.serviceCategories.push({
    id: categoryId,
    name: "AC Repair & Cleaning",
    slug: "ac-repair",
    isActive: true
  });

  mockPrisma.bookings.push({
    id: uuid("bk-1"),
    status: "COMPLETED",
    totalPaise: BigInt(60000),
    createdAt: new Date()
  });

  mockPrisma.payments.push({
    id: uuid("pay-1"),
    status: "CAPTURED",
    amountPaise: BigInt(60000),
    refunds: [],
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);
  adminToken = signJwt({ userId: adminUserId, role: "ADMIN" }, env.JWT_SECRET, 3600);
  customerToken = signJwt({ userId: customerUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  workerToken = signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 10 — Admin Mutations, Analytics Dashboard & Catalog Management", () => {
  // -- 1. ADMIN WORKER VERIFICATION & ACCOUNT CONTROLS -------------------------
  it("admin approves KYC document (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/kyc/${kycDocId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "VERIFIED" }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verificationStatus).toBe("VERIFIED");
  });

  it("admin suspends worker account with required reason (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        action: "SUSPEND",
        reason: "Multiple late arrival complaints under investigation"
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verificationStatus).toBe("SUSPENDED");
    expect(res.json().data.isOnline).toBe(false);
  });

  it("admin suspends worker without reason is rejected (400 REASON_REQUIRED)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: "SUSPEND" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("REASON_REQUIRED");
  });

  it("admin reactivates worker account (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/workers/${workerProfileId}/account-status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { action: "REACTIVATE" }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.verificationStatus).toBe("VERIFIED");
  });

  // -- 2. ADMIN OPERATIONAL ANALYTICS DASHBOARD ------------------------------
  it("admin retrieves aggregated dashboard metrics (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/dashboard",
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.bookings.completed).toBe(1);
    expect(data.financials.grossCapturedPaise).toBe(60000);
    expect(data.financials.netCapturedPaise).toBe(60000);
    expect(data.workers.verified).toBe(1);
  });

  // -- 3. ADMIN CATALOG & SERVICE MANAGEMENT ---------------------------------
  it("admin creates a new service in catalog (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/services",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        categoryId,
        title: "Deep AC Jet Cleaning",
        description: "High pressure jet cleaning for indoor and outdoor units",
        basePricePaise: 99900,
        durationMinutes: 90,
        isActive: true
      }
    });
    expect(res.statusCode).toBe(201);
    const srv = res.json().data;
    expect(srv.title).toBe("Deep AC Jet Cleaning");
    expect(srv.basePricePaise).toBe(99900);
    createdServiceId = srv.id;
  });

  it("admin updates service price and metadata (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/services/${createdServiceId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        basePricePaise: 89900,
        isActive: false
      }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.basePricePaise).toBe(89900);
    expect(res.json().data.isActive).toBe(false);
  });

  it("customer is forbidden from mutating catalog (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/services",
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { categoryId, title: "Unauthorized Service", basePricePaise: 50000 }
    });
    expect(res.statusCode).toBe(403);
  });
});
