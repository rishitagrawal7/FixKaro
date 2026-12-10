import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { VerificationStatus, BookingStatus } from "@prisma/client";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step24MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerRatings: any[] = [];
  workerSupportTickets: any[] = [];
  workerSupportMessages: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];

  user = { findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null };
  customerProfile = { findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId) || null };
  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.userId === where.userId) || null,
    update: async ({ where, data }: any) => {
      const profile = this.workerProfiles.find(w => w.id === where.id);
      if (profile && data.totalJobs?.increment) profile.totalJobs += data.totalJobs.increment;
      return profile || null;
    },
    updateMany: async ({ where, data }: any) => {
      const w = this.workerProfiles.find(wp => wp.userId === where.userId);
      if (w) Object.assign(w, data);
      return { count: w ? 1 : 0 };
    }
  };
  workerRating = {
    findUnique: async ({ where }: any) => this.workerRatings.find(r => r.bookingId === where.bookingId) || null,
    create: async ({ data }: any) => {
      const r = { id: uuid("rat"), ...data, createdAt: new Date() };
      this.workerRatings.push(r);
      return r;
    },
    aggregate: async ({ where }: any) => {
      const matches = this.workerRatings.filter(r => r.workerId === where.workerId && r.status === where.status);
      const sum = matches.reduce((acc, curr) => acc + curr.score, 0);
      return {
        _avg: { score: matches.length ? sum / matches.length : null },
        _count: { score: matches.length }
      };
    }
  };
  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId || c.userId === b.customerId) || null;
      return { ...b, customer };
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (b) Object.assign(b, data);
      return b;
    }
  };
  payment = {
    findFirst: async ({ where }: any) => this.payments.find(p => p.bookingId === where.bookingId && (!where.status || p.status === where.status)) || null,
    create: async ({ data }: any) => {
      const p = { id: uuid("pay"), ...data };
      this.payments.push(p);
      return p;
    }
  };
  financialLedger = {
    findFirst: async ({ where }: any) => this.financialLedgers.find(l => {
      if (where.bookingId && l.bookingId !== where.bookingId) return false;
      if (where.referenceType && l.referenceType !== where.referenceType) return false;
      if (where.accountType && l.accountType !== where.accountType) return false;
      if (where.entryType && l.entryType !== where.entryType) return false;
      return true;
    }) || null,
    create: async ({ data }: any) => {
      const entry = { id: uuid("led"), ...data, createdAt: new Date() };
      this.financialLedgers.push(entry);
      return entry;
    }
  };
  workerSupportTicket = {
    findFirst: async ({ where }: any) => this.workerSupportTickets.find(t => {
      if (where.bookingId) {
        if (Array.isArray(where.bookingId.in) && !where.bookingId.in.includes(t.bookingId)) return false;
        if (typeof where.bookingId === 'string' && t.bookingId !== where.bookingId) return false;
      }
      if (where.status?.in && !where.status.in.includes(t.status)) return false;
      return true;
    }) || null,
    findMany: async ({ where }: any) => this.workerSupportTickets.filter(t => {
      if (where.bookingId) {
        if (Array.isArray(where.bookingId.in) && !where.bookingId.in.includes(t.bookingId)) return false;
        if (typeof where.bookingId === 'string' && t.bookingId !== where.bookingId) return false;
      }
      return true;
    }),
    create: async ({ data }: any) => {
      const ticket = { id: uuid("tkt"), ...data, createdAt: new Date() };
      this.workerSupportTickets.push(ticket);
      return ticket;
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
    create: async ({ data }: any) => {
      const log = { id: uuid("log"), ...data, createdAt: new Date() };
      this.auditLogs.push(log);
      return log;
    },
    findFirst: async ({ where }: any) => {
      const matches = this.auditLogs.filter(l => {
        if (where.entityId && l.entityId !== where.entityId) return false;
        if (where.action?.in && !where.action.in.includes(l.action)) return false;
        if (where.action && typeof where.action === 'string' && l.action !== where.action) return false;
        return true;
      });
      return matches[matches.length - 1] || null;
    }
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step24MockPrisma;
let customerToken: string;
let otherCustomerToken: string;
let workerToken: string;

const custUserId = uuid("s24-cust");
const otherCustUserId = uuid("s24-other-cust");
const workerUserId = uuid("s24-worker");
const custProfileId = uuid("s24-cust-prof");
const completedBkId = uuid("s24-bk-comp");
const inProgBkId = uuid("s24-bk-prog");
const unpaidBkId = uuid("s24-bk-unpaid");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step24MockPrisma();

  mockPrisma.users.push(
    { id: custUserId, role: "CUSTOMER" },
    { id: otherCustUserId, role: "CUSTOMER" },
    { id: workerUserId, role: "WORKER" }
  );

  mockPrisma.customerProfiles.push({ id: custProfileId, userId: custUserId, fullName: "Pooja Sharma" });
  const workerProfileId = uuid("wp");
  mockPrisma.workerProfiles.push({ id: workerProfileId, userId: workerUserId, fullName: "Amit Kumar", ratingAvg: 4.5, totalJobs: 15 });

  // 1. Completed booking with captured payment & assigned worker
  mockPrisma.bookings.push({
    id: completedBkId,
    customerId: custProfileId,
    workerId: workerProfileId,
    status: BookingStatus.COMPLETED,
    bookingReference: "FXK-BK-2401",
    subtotalPaise: BigInt(100000),
    totalPaise: BigInt(100000)
  });
  mockPrisma.payments.push({
    id: uuid("pay1"),
    bookingId: completedBkId,
    status: "CAPTURED",
    amountPaise: BigInt(100000)
  });
  mockPrisma.auditLogs.push({
    entityId: completedBkId,
    action: "WORKER_DISPATCH_ASSIGNED",
    actorId: workerUserId,
    newState: { workerUserId },
    createdAt: new Date()
  });

  // 2. In progress booking
  mockPrisma.bookings.push({
    id: inProgBkId,
    customerId: custProfileId,
    workerId: workerProfileId,
    status: BookingStatus.WORK_IN_PROGRESS,
    bookingReference: "FXK-BK-2402",
    subtotalPaise: BigInt(50000),
    totalPaise: BigInt(50000)
  });
  mockPrisma.auditLogs.push(
    { entityId: inProgBkId, action: "WORKER_DISPATCH_ASSIGNED", actorId: workerUserId, newState: { workerUserId }, createdAt: new Date() },
    { entityId: inProgBkId, action: "WORKER_READY_FOR_COMPLETION", actorId: workerUserId, newState: {}, createdAt: new Date() }
  );
  mockPrisma.payments.push({
    id: uuid("pay2"),
    bookingId: inProgBkId,
    status: "CAPTURED",
    amountPaise: BigInt(50000)
  });

  // 3. Unpaid booking
  mockPrisma.bookings.push({
    id: unpaidBkId,
    customerId: custProfileId,
    workerId: workerProfileId,
    status: BookingStatus.WORK_IN_PROGRESS,
    bookingReference: "FXK-BK-2403",
    subtotalPaise: BigInt(30000),
    totalPaise: BigInt(30000)
  });
  mockPrisma.auditLogs.push(
    { entityId: unpaidBkId, action: "WORKER_DISPATCH_ASSIGNED", actorId: workerUserId, newState: { workerUserId }, createdAt: new Date() },
    { entityId: unpaidBkId, action: "WORKER_READY_FOR_COMPLETION", actorId: workerUserId, newState: {}, createdAt: new Date() }
  );

  app = await buildApp(mockPrisma as any);
  customerToken = signJwt({ userId: custUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  otherCustomerToken = signJwt({ userId: otherCustUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  workerToken = signJwt({ userId: workerUserId, role: "WORKER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 7 � Rating, Financial Sync & Customer Disputes", () => {
  // -- 1. CUSTOMER POST-SERVICE RATING FLOW ----------------------------------
  it("customer rates completed booking with 5 stars and review text (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/ratings",
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        bookingId: completedBkId,
        score: 5,
        reviewText: "Excellent AC repair service, very professional!"
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.score).toBe(5);

    const ratingInDb = mockPrisma.workerRatings.find(r => r.bookingId === completedBkId);
    expect(ratingInDb).toBeDefined();
    expect(ratingInDb.score).toBe(5);
  });

  it("duplicate review for the same booking is blocked (409 ALREADY_RATED)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/ratings",
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: completedBkId, score: 4 }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe("ALREADY_RATED");
  });

  it("unauthorized customer cannot rate another customer's booking (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/ratings",
      headers: { authorization: `Bearer ${otherCustomerToken}` },
      payload: { bookingId: completedBkId, score: 5 }
    });
    expect(res.statusCode).toBe(403);
  });

  it("invalid rating score (< 1 or > 5) is rejected (400 INVALID_SCORE)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/worker/ratings",
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: inProgBkId, score: 6 }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_SCORE");
  });

  // -- 2. POST-COMPLETION FINANCIAL SYNCHRONIZATION --------------------------
  it("service confirmation on paid booking synchronizes worker earnings to ledger (200 OK)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${inProgBkId}/confirm`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.financialSync.synced).toBe(true);
    expect(res.json().data.financialSync.status).toBe("SETTLED_TO_LEDGER");

    const ledger = mockPrisma.financialLedgers.find(l => l.bookingId === inProgBkId && (l.accountType === "WORKER_EARNING" || l.accountType === "WORKER_PAYOUT"));
    expect(ledger).toBeDefined();
    expect(ledger.entryType).toBe("CREDIT");
    expect(Number(ledger.amountPaise)).toBe(44960); // 80% of subtotal plus configured travel allowance
  });

  it("duplicate service confirmation does NOT create duplicate ledger entry (idempotency)", async () => {
    const initialLedgerCount = mockPrisma.financialLedgers.length;
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${inProgBkId}/confirm`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.alreadyConfirmed).toBe(true);
    expect(mockPrisma.financialLedgers.length).toBe(initialLedgerCount);
  });

  it("service confirmation on unpaid booking does NOT fabricate ledger payout", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${unpaidBkId}/confirm`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.financialSync).toBeNull();

    const ledger = mockPrisma.financialLedgers.find(l => l.bookingId === unpaidBkId);
    expect(ledger).toBeUndefined();
  });

  // -- 3. CUSTOMER BOOKING DISPUTE / COMPLAINT FLOW --------------------------
  it("customer creates dispute against booking (201 Created)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${completedBkId}/dispute`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        category: "SERVICE_QUALITY",
        subject: "AC cooling not adequate",
        description: "The AC is still not cooling properly after servicing.",
        evidenceUrls: ["https://cdn.fixkaro.in/evidence1.jpg"]
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe("OPEN");
    expect(res.json().data.category).toBe("SERVICE_QUALITY");

    const audit = mockPrisma.auditLogs.find(a => a.entityId === completedBkId && a.action === "CUSTOMER_OPENED_DISPUTE");
    expect(audit).toBeDefined();
  });

  it("duplicate open dispute for same booking is rejected (409 DUPLICATE_DISPUTE)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${completedBkId}/dispute`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        category: "DAMAGE",
        subject: "Another complaint",
        description: "Second complaint about the same booking."
      }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe("DUPLICATE_DISPUTE");
  });

  it("unauthorized customer cannot create dispute for another customer's booking (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${completedBkId}/dispute`,
      headers: { authorization: `Bearer ${otherCustomerToken}` },
      payload: {
        category: "BILLING",
        subject: "Unauthorized dispute",
        description: "Should fail"
      }
    });
    expect(res.statusCode).toBe(403);
  });

  it("customer adds a message to the dispute thread (201 Created)", async () => {
    const tickets = mockPrisma.workerSupportTickets.filter(t => t.bookingId === completedBkId);
    const ticketId = tickets[0].id;

    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${completedBkId}/disputes/${ticketId}/messages`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { messageText: "Adding additional photos of the condenser coil." }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().data.messageText).toBe("Adding additional photos of the condenser coil.");
  });

  it("customer fetches disputes for their booking (200 OK)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/bookings/${completedBkId}/disputes`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(200);
    expect(Array.isArray(res.json().data)).toBe(true);
    expect(res.json().data.length).toBeGreaterThan(0);
  });
});
