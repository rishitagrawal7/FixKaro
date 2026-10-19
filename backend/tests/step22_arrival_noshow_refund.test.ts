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

class Step22MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerServiceAreaRecords: any[] = [];
  bookings: any[] = [];
  addresses: any[] = [];
  auditLogs: any[] = [];
  payments: any[] = [];
  paymentRefunds: any[] = [];
  financialLedgers: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find((c) => c.userId === where.userId) || null,
  };

  workerProfile = {
    findUnique: async ({ where }: any) => this.workerProfiles.find((w) => w.userId === where.userId) || null,
    findMany: async ({ where }: any) => {
      return this.workerProfiles.filter((w) => {
        if (where.isOnline !== undefined && w.isOnline !== where.isOnline) return false;
        if (where.verificationStatus !== undefined && w.verificationStatus !== where.verificationStatus) return false;
        return true;
      });
    },
  };

  workerServiceAreaRecord = {
    findMany: async ({ where }: any) => {
      return this.workerServiceAreaRecords.filter((a) => {
        if (where.workerId && a.workerId !== where.workerId) return false;
        if (where.isActive !== undefined && a.isActive !== where.isActive) return false;
        return true;
      });
    },
  };

  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find((book) => book.id === where.id);
      if (!b) return null;
      const address = this.addresses.find((a) => a.id === b.addressId) || null;
      const customer = this.customerProfiles.find((c) => c.id === b.customerId) || null;
      return { ...b, address, customer, bookingItems: b.bookingItems || [] };
    },
    findFirst: async ({ where }: any) => {
      const b = this.bookings.find((book) => {
        if (where.id && book.id === where.id) return true;
        if (where.bookingReference && book.bookingReference === where.bookingReference) return true;
        if (where.OR) {
          return where.OR.some((cond: any) => (cond.id && book.id === cond.id) || (cond.bookingReference && book.bookingReference === cond.bookingReference));
        }
        return false;
      });
      if (!b) return null;
      const address = this.addresses.find((a) => a.id === b.addressId) || null;
      const customer = this.customerProfiles.find((c) => c.id === b.customerId) || null;
      return { ...b, address, customer, bookingItems: b.bookingItems || [] };
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find((book) => book.id === where.id);
      if (b) Object.assign(b, data);
      return b;
    },
    findMany: async () => [],
  };

  auditLog = {
    create: async ({ data }: any) => {
      const log = { id: uuid("log"), ...data, createdAt: new Date() };
      this.auditLogs.push(log);
      return log;
    },
    findFirst: async ({ where }: any) => {
      const matches = this.auditLogs.filter((l) => {
        if (where.entityId && l.entityId !== where.entityId) return false;
        if (where.action?.in && !where.action.in.includes(l.action)) return false;
        if (where.action && typeof where.action === "string" && l.action !== where.action) return false;
        return true;
      });
      return matches[matches.length - 1] || null;
    },
    findMany: async ({ where }: any) => {
      return this.auditLogs.filter((l) => {
        if (where.entityId && l.entityId !== where.entityId) return false;
        if (where.action?.in && !where.action.in.includes(l.action)) return false;
        return true;
      });
    },
  };

  payment = {
    findFirst: async ({ where }: any) => {
      return this.payments.find((p) => p.bookingId === where.bookingId && p.status === where.status) || null;
    },
    update: async ({ where, data }: any) => {
      const p = this.payments.find((pay) => pay.id === where.id);
      if (p) Object.assign(p, data);
      return p;
    },
  };

  paymentRefund = {
    create: async ({ data }: any) => {
      const r = { id: uuid("ref"), ...data, createdAt: new Date() };
      this.paymentRefunds.push(r);
      return r;
    },
    findMany: async ({ where }: any) => {
      return this.paymentRefunds.filter((r) => r.paymentId === where.paymentId && r.status === where.status);
    },
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const l = { id: uuid("ledg"), ...data, createdAt: new Date() };
      this.financialLedgers.push(l);
      return l;
    },
  };

  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step22MockPrisma;
let worker1Token: string;
let worker2Token: string;
let custToken: string;

const worker1UserId = uuid("s22-w1-usr");
const worker2UserId = uuid("s22-w2-usr");
const custUserId = uuid("s22-cust-usr");
const custProfileId = uuid("s22-cust-prof");

const activeBookingId = uuid("s22-active-bk");
const paidBookingId = uuid("s22-paid-bk");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step22MockPrisma();

  mockPrisma.users.push(
    { id: worker1UserId, role: "WORKER" },
    { id: worker2UserId, role: "WORKER" },
    { id: custUserId, role: "CUSTOMER" }
  );

  mockPrisma.customerProfiles.push({
    id: custProfileId,
    userId: custUserId,
    fullName: "Sunita Rao",
  });

  // Worker 1
  mockPrisma.workerProfiles.push({
    id: uuid("s22-w1-prof"),
    userId: worker1UserId,
    fullName: "Vijay Kumar",
    city: "Bengaluru",
    pincode: "560034",
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.9,
    totalJobs: 30,
    selectedServices: ["ac_repair", "ac"],
  });

  // Worker 2 (Standby)
  mockPrisma.workerProfiles.push({
    id: uuid("s22-w2-prof"),
    userId: worker2UserId,
    fullName: "Arun Verma",
    city: "Bengaluru",
    pincode: "560034",
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.8,
    totalJobs: 15,
    selectedServices: ["ac_repair", "ac"],
  });

  mockPrisma.workerServiceAreaRecords.push(
    { id: uuid("sa1"), workerId: worker1UserId, city: "Bengaluru", pincode: "560034", isActive: true },
    { id: uuid("sa2"), workerId: worker2UserId, city: "Bengaluru", pincode: "560034", isActive: true }
  );

  const addressId = uuid("s22-addr");
  mockPrisma.addresses.push({
    id: addressId,
    customerId: custProfileId,
    pincode: "560034",
    city: "Bengaluru",
  });

  // Active Booking
  mockPrisma.bookings.push({
    id: activeBookingId,
    customerId: custProfileId,
    addressId: addressId,
    status: BookingStatus.ASSIGNED,
    bookingReference: "FXK-BK-2201",
    bookingItems: [{ serviceId: "ac_repair", service: { title: "AC Repair", category: { name: "AC", slug: "ac" } } }],
  });

  mockPrisma.auditLogs.push({
    entityId: activeBookingId,
    action: "WORKER_DISPATCH_ASSIGNED",
    actorId: worker1UserId,
    newState: { workerUserId: worker1UserId },
    createdAt: new Date(),
  });

  // Paid Booking (Ready for Cancellation Refund)
  mockPrisma.bookings.push({
    id: paidBookingId,
    customerId: custProfileId,
    addressId: addressId,
    status: BookingStatus.CONFIRMED,
    bookingReference: "FXK-BK-2202",
  });

  mockPrisma.payments.push({
    id: uuid("pay-1"),
    bookingId: paidBookingId,
    customerId: custProfileId,
    amountPaise: 149900n, // ?1499
    status: "CAPTURED",
    gatewayPaymentId: "pay_test_s22_1499",
  });

  app = await buildApp(mockPrisma as any);
  worker1Token = signJwt({ userId: worker1UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  worker2Token = signJwt({ userId: worker2UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  custToken = signJwt({ userId: custUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
});

describe("Phase 7 � Worker Arrival, No-Show Flows & Cancellation Refund Integration", () => {
  // -- 1. WORKER ARRIVAL ------------------------------------------------------
  it("assigned worker marks arrival successfully with 15-min waiting timer", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.waitingPeriodMinutes).toBe(15);
    expect(data.arrivedAt).toBeDefined();

    const arrivalLog = mockPrisma.auditLogs.find((l) => l.action === "WORKER_ARRIVED");
    expect(arrivalLog).toBeDefined();
  });

  it("handles duplicate arrival idempotently", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().message).toContain("already marked");
  });

  it("blocks unassigned worker from marking arrival (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/arrive`,
      headers: { authorization: `Bearer ${worker2Token}` },
    });

    expect(res.statusCode).toBe(403);
  });

  // -- 2. CUSTOMER NO-SHOW REPORTING BY WORKER -------------------------------
  it("assigned worker reports customer no-show after arrival", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/no-show`,
      headers: { authorization: `Bearer ${worker1Token}` },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe(BookingStatus.CANCELLED);

    const noShowLog = mockPrisma.auditLogs.find((l) => l.action === "WORKER_REPORTED_CUSTOMER_NO_SHOW");
    expect(noShowLog).toBeDefined();
  });

  // -- 3. WORKER NO-SHOW REPORTING BY CUSTOMER -------------------------------
  it("customer reports worker no-show and triggers automatic reassignment", async () => {
    // Reset booking back to ASSIGNED with worker 1
    const testBkId = uuid("s22-noshow-bk");
    mockPrisma.bookings.push({
      id: testBkId,
      customerId: custProfileId,
      addressId: mockPrisma.addresses[0].id,
      status: BookingStatus.ASSIGNED,
      bookingReference: "FXK-BK-2203",
      bookingItems: [{ serviceId: "ac_repair", service: { title: "AC Repair", category: { name: "AC", slug: "ac" } } }],
    });

    mockPrisma.auditLogs.push({
      entityId: testBkId,
      action: "WORKER_DISPATCH_ASSIGNED",
      actorId: worker1UserId,
      newState: { workerUserId: worker1UserId },
      createdAt: new Date(),
    });

    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${testBkId}/worker-no-show`,
      headers: { authorization: `Bearer ${custToken}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.reassigned).toBe(true);
    // Reassigned to Worker 2
    expect(data.assignedWorker.userId).toBe(worker2UserId);
  });

  // -- 4. CANCELLATION ? AUTOMATIC REFUND & FINANCIAL LEDGER INTEGRATION ------
  it("cancelling a paid booking generates automated refund and creates financial ledger debit", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${paidBookingId}/cancel`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: { reason: "Change of schedule" },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.status).toBe(BookingStatus.CANCELLED);
    expect(data.refund).toBeDefined();
    expect(data.refund.amountPaise).toBe(149900);
    expect(data.refund.status).toBe("PROCESSED");

    // Payment marked as REFUNDED
    const pay = mockPrisma.payments.find((p) => p.bookingId === paidBookingId);
    expect(pay.status).toBe("REFUNDED");

    // Financial Ledger entry created
    const ledger = mockPrisma.financialLedgers.find((l) => l.bookingId === paidBookingId);
    expect(ledger).toBeDefined();
    expect(ledger.accountType).toBe("CUSTOMER_PAYMENT");
    expect(ledger.entryType).toBe("DEBIT");
  });
});
