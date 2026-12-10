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

class Step23MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerServiceAreaRecords: any[] = [];
  bookings: any[] = [];
  addresses: any[] = [];
  auditLogs: any[] = [];

  user = { findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null };
  customerProfile = { findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId) || null };
  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find(w => w.userId === where.userId) || null,
    findMany: async ({ where }: any) => this.workerProfiles.filter(w => {
      if (where.isOnline !== undefined && w.isOnline !== where.isOnline) return false;
      if (where.verificationStatus !== undefined && w.verificationStatus !== where.verificationStatus) return false;
      return true;
    }),
  };
  workerServiceAreaRecord = {
    findMany: async ({ where }: any) => this.workerServiceAreaRecords.filter(a => {
      if (where.workerId && a.workerId !== where.workerId) return false;
      if (where.isActive !== undefined && a.isActive !== where.isActive) return false;
      return true;
    }),
  };
  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId) || null;
      return { ...b, customer, address: null, bookingItems: [] };
    },
    findFirst: async ({ where }: any) => {
      const b = this.bookings.find(book => {
        if (where.id && book.id === where.id) return true;
        if (where.bookingReference && book.bookingReference === where.bookingReference) return true;
        if (where.OR) {
          return where.OR.some((cond: any) => (cond.id && book.id === cond.id) || (cond.bookingReference && book.bookingReference === cond.bookingReference));
        }
        return false;
      });
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId) || null;
      return { ...b, customer, address: null, bookingItems: [] };
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(book => book.id === where.id);
      if (b) Object.assign(b, data);
      return b;
    },
    findMany: async () => [],
  };
  payment = { findFirst: async () => null };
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
    },
    findMany: async ({ where }: any) => this.auditLogs.filter(l => {
      if (where.entityId && l.entityId !== where.entityId) return false;
      if (where.action?.in && !where.action.in.includes(l.action)) return false;
      return true;
    }),
  };
  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step23MockPrisma;
let worker1Token: string;
let worker2Token: string;
let custToken: string;
let otherCustToken: string;

const w1UserId = uuid("s23-w1");
const w2UserId = uuid("s23-w2");
const custUserId = uuid("s23-cust");
const otherCustUserId = uuid("s23-other");
const custProfileId = uuid("s23-cust-prof");
const bkId = uuid("s23-bk");
const compBkId = uuid("s23-comp-bk");
const cancelledBkId = uuid("s23-cancel-bk");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step23MockPrisma();

  mockPrisma.users.push(
    { id: w1UserId, role: "WORKER" },
    { id: w2UserId, role: "WORKER" },
    { id: custUserId, role: "CUSTOMER" },
    { id: otherCustUserId, role: "CUSTOMER" }
  );

  mockPrisma.customerProfiles.push({ id: custProfileId, userId: custUserId, fullName: "Ananya Singh" });
  mockPrisma.workerProfiles.push(
    { id: uuid("w1p"), userId: w1UserId, fullName: "Rajan", city: "Mumbai", pincode: "400001", isOnline: true, verificationStatus: VerificationStatus.VERIFIED, ratingAvg: 4.8, totalJobs: 20, selectedServices: ["ac"] },
    { id: uuid("w2p"), userId: w2UserId, fullName: "Suresh", city: "Mumbai", pincode: "400001", isOnline: true, verificationStatus: VerificationStatus.VERIFIED, ratingAvg: 4.7, totalJobs: 10, selectedServices: ["ac"] }
  );

  // Active assigned booking
  mockPrisma.bookings.push({
    id: bkId, customerId: custProfileId, status: BookingStatus.ASSIGNED,
    bookingReference: "FXK-BK-2301", bookingItems: [],
  });
  mockPrisma.auditLogs.push({
    entityId: bkId, action: "WORKER_DISPATCH_ASSIGNED",
    actorId: w1UserId, newState: { workerUserId: w1UserId }, createdAt: new Date(),
  });

  // Already WORK_IN_PROGRESS booking with arrival
  mockPrisma.bookings.push({
    id: compBkId, customerId: custProfileId, status: BookingStatus.WORK_IN_PROGRESS,
    bookingReference: "FXK-BK-2302", bookingItems: [],
  });
  mockPrisma.auditLogs.push(
    { entityId: compBkId, action: "WORKER_DISPATCH_ASSIGNED", actorId: w1UserId, newState: { workerUserId: w1UserId }, createdAt: new Date() },
    { entityId: compBkId, action: "WORKER_ARRIVED", actorId: w1UserId, newState: { waitingPeriodMinutes: 15 }, createdAt: new Date() },
    { entityId: compBkId, action: "WORKER_READY_FOR_COMPLETION", actorId: w1UserId, newState: {}, createdAt: new Date() }
  );

  // Cancelled booking
  mockPrisma.bookings.push({
    id: cancelledBkId, customerId: custProfileId, status: BookingStatus.CANCELLED,
    bookingReference: "FXK-BK-2303", bookingItems: [],
  });

  app = await buildApp(mockPrisma as any);
  worker1Token = signJwt({ userId: w1UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  worker2Token = signJwt({ userId: w2UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  custToken = signJwt({ userId: custUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  otherCustToken = signJwt({ userId: otherCustUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 7 � Execution Progress, Waiting & Service Confirmation", () => {
  // -- 1. WORKER JOB EXECUTION PROGRESS --------------------------------------
  it("assigned worker updates progress to IN_PROGRESS (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bkId}/progress`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { progress: "IN_PROGRESS" },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.progress).toBe("IN_PROGRESS");

    const log = mockPrisma.auditLogs.find(l => l.entityId === bkId && l.action === "WORKER_STARTED_JOB");
    expect(log).toBeDefined();
  });

  it("assigned worker advances progress to READY_FOR_COMPLETION (200 OK)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bkId}/progress`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { progress: "READY_FOR_COMPLETION" },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.progress).toBe("READY_FOR_COMPLETION");
  });

  it("blocks backward progress from READY_FOR_COMPLETION to IN_PROGRESS (400)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bkId}/progress`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { progress: "IN_PROGRESS" },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_PROGRESS_TRANSITION");
  });

  it("unassigned worker blocked from updating progress (403)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${bkId}/progress`,
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { progress: "IN_PROGRESS" },
    });
    expect(res.statusCode).toBe(403);
  });

  it("blocks progress update on cancelled booking (400 TERMINAL_JOB_STATE)", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/bookings/${cancelledBkId}/progress`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { progress: "IN_PROGRESS" },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("TERMINAL_JOB_STATE");
  });

  // -- 2. CUSTOMER SERVICE CONFIRMATION --------------------------------------
  it("customer confirms service after worker READY_FOR_COMPLETION (200 OK)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${compBkId}/confirm`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(BookingStatus.COMPLETED);
    expect(res.json().data.customerConfirmedAt).toBeDefined();

    const log = mockPrisma.auditLogs.find(l => l.entityId === compBkId && l.action === "CUSTOMER_CONFIRMED_SERVICE");
    expect(log).toBeDefined();
  });

  it("duplicate confirmation is idempotent (200 OK with alreadyConfirmed)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${compBkId}/confirm`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.alreadyConfirmed).toBe(true);
  });

  it("unrelated customer cannot confirm service (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${compBkId}/confirm`,
      headers: { authorization: `Bearer ${otherCustToken}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it("customer cannot confirm cancelled booking (400 INVALID_STATUS_FOR_CONFIRMATION)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${cancelledBkId}/confirm`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_STATUS_FOR_CONFIRMATION");
  });

  it("customer cannot confirm when worker has not marked READY_FOR_COMPLETION (400 WORKER_NOT_READY)", async () => {
    // bkId was ASSIGNED, worker progressed to READY_FOR_COMPLETION via the test above
    // Use a fresh booking without ready log
    const freshBkId = uuid("s23-fresh-bk");
    mockPrisma.bookings.push({
      id: freshBkId, customerId: custProfileId, status: BookingStatus.WORK_IN_PROGRESS,
      bookingReference: "FXK-BK-2304", bookingItems: [],
    });
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${freshBkId}/confirm`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("WORKER_NOT_READY");
  });
});
