import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { VerificationStatus, BookingStatus } from "@prisma/client";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";
import { reassignBookingToNextCandidate } from "../src/services/worker-dispatch.service.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step21MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerServiceAreaRecords: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  addresses: any[] = [];
  auditLogs: any[] = [];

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
    update: async ({ where, data }: any) => {
      const w = this.workerProfiles.find((wp) => wp.userId === where.userId);
      if (w) Object.assign(w, data);
      return w;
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

  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step21MockPrisma;
let worker1Token: string;
let worker2Token: string;
let custToken: string;
let otherCustToken: string;

const worker1UserId = uuid("s21-w1-usr");
const worker2UserId = uuid("s21-w2-usr");
const custUserId = uuid("s21-cust-usr");
const otherCustUserId = uuid("s21-other-cust-usr");
const custProfileId = uuid("s21-cust-prof");

const activeBookingId = uuid("s21-active-bk");
const completedBookingId = uuid("s21-comp-bk");
const inProgressBookingId = uuid("s21-prog-bk");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step21MockPrisma();

  mockPrisma.users.push(
    { id: worker1UserId, role: "WORKER" },
    { id: worker2UserId, role: "WORKER" },
    { id: custUserId, role: "CUSTOMER" },
    { id: otherCustUserId, role: "CUSTOMER" }
  );

  mockPrisma.customerProfiles.push({
    id: custProfileId,
    userId: custUserId,
    fullName: "Priya Patel",
  });

  // Worker 1: Online & Verified
  mockPrisma.workerProfiles.push({
    id: uuid("s21-w1-prof"),
    userId: worker1UserId,
    fullName: "Rohan Varma",
    city: "Bengaluru",
    pincode: "560034",
    currentLat: 12.9352,
    currentLng: 77.6245,
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.9,
    totalJobs: 50,
    selectedServices: ["ac_repair", "ac"],
  });

  // Worker 2: Online & Verified (Second Candidate)
  mockPrisma.workerProfiles.push({
    id: uuid("s21-w2-prof"),
    userId: worker2UserId,
    fullName: "Amit Kumar",
    city: "Bengaluru",
    pincode: "560034",
    currentLat: 12.9360,
    currentLng: 77.6250,
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.8,
    totalJobs: 20,
    selectedServices: ["ac_repair", "ac"],
  });

  // Active Service Area
  mockPrisma.workerServiceAreaRecords.push(
    { id: uuid("sa1"), workerId: worker1UserId, city: "Bengaluru", pincode: "560034", isActive: true },
    { id: uuid("sa2"), workerId: worker2UserId, city: "Bengaluru", pincode: "560034", isActive: true }
  );

  const addressId = uuid("s21-addr");
  mockPrisma.addresses.push({
    id: addressId,
    customerId: custProfileId,
    pincode: "560034",
    city: "Bengaluru",
    latitude: 12.9352,
    longitude: 77.6245,
  });

  // 1. Active Assigned Booking
  mockPrisma.bookings.push({
    id: activeBookingId,
    customerId: custProfileId,
    addressId: addressId,
    status: BookingStatus.ASSIGNED,
    bookingReference: "FXK-BK-2101",
    scheduledDate: new Date("2026-09-01T10:00:00.000Z"),
    scheduledSlot: "10:00 AM - 12:00 PM",
    bookingItems: [{ serviceId: "ac_repair", service: { title: "AC Repair", category: { name: "AC", slug: "ac" } } }],
  });

  mockPrisma.auditLogs.push({
    entityId: activeBookingId,
    action: "WORKER_DISPATCH_ASSIGNED",
    actorId: worker1UserId,
    newState: { workerUserId: worker1UserId },
    createdAt: new Date(),
  });

  // 2. Completed Booking
  mockPrisma.bookings.push({
    id: completedBookingId,
    customerId: custProfileId,
    addressId: addressId,
    status: BookingStatus.COMPLETED,
    bookingReference: "FXK-BK-2102",
  });

  // 3. Work In Progress Booking
  mockPrisma.bookings.push({
    id: inProgressBookingId,
    customerId: custProfileId,
    addressId: addressId,
    status: BookingStatus.WORK_IN_PROGRESS,
    bookingReference: "FXK-BK-2103",
  });

  app = await buildApp(mockPrisma as any);
  worker1Token = signJwt({ userId: worker1UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  worker2Token = signJwt({ userId: worker2UserId, role: "WORKER" }, env.JWT_SECRET, 3600);
  custToken = signJwt({ userId: custUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  otherCustToken = signJwt({ userId: otherCustUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
});

describe("Phase 7 � Worker Live Location, Smart Reassignment & Booking Reschedule", () => {
  // -- 1. WORKER LIVE LOCATION UPDATES ----------------------------------------
  it("assigned worker updates location successfully for active booking", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/location`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: {
        latitude: 12.9355,
        longitude: 77.6248,
        accuracy: 5.0,
      },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.latitude).toBe(12.9355);
    expect(data.longitude).toBe(77.6248);

    // Profile coordinates updated
    const prof = mockPrisma.workerProfiles.find((w) => w.userId === worker1UserId);
    expect(prof.currentLat).toBe(12.9355);
    expect(prof.currentLng).toBe(77.6248);
  });

  it("blocks location update on completed terminal booking (400 TERMINAL_JOB_STATE)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${completedBookingId}/location`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { latitude: 12.9355, longitude: 77.6248 },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("TERMINAL_JOB_STATE");
  });

  it("rejects invalid coordinate bounds (400 INVALID_INPUT)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/location`,
      headers: { authorization: `Bearer ${worker1Token}` },
      payload: { latitude: 99.0, longitude: 77.6248 },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_INPUT");
  });

  it("blocks unassigned worker from updating location for the job (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/worker/jobs/${activeBookingId}/location`,
      headers: { authorization: `Bearer ${worker2Token}` },
      payload: { latitude: 12.9360, longitude: 77.6250 },
    });

    expect(res.statusCode).toBe(403);
  });

  // -- 2. SMART AUTOMATIC WORKER REASSIGNMENT ---------------------------------
  it("smart reassignment excludes previous worker and assigns next eligible candidate", async () => {
    // Worker 1 declines
    mockPrisma.auditLogs.push({
      entityId: activeBookingId,
      action: "WORKER_DECLINED_JOB",
      actorId: worker1UserId,
      createdAt: new Date(),
    });

    const result = await reassignBookingToNextCandidate(mockPrisma as any, activeBookingId, "WORKER_DECLINED");

    expect(result.success).toBe(true);
    expect(result.matched).toBe(true);
    // Worker 2 should be assigned now since Worker 1 was already tried/declined
    expect(result.assignedWorker?.userId).toBe(worker2UserId);
    expect(result.booking?.status).toBe(BookingStatus.ASSIGNED);

    // Verify AuditLog recorded WORKER_REASSIGNED
    const reassignLog = mockPrisma.auditLogs.find((l) => l.action === "WORKER_REASSIGNED");
    expect(reassignLog).toBeDefined();
    expect(reassignLog.actorId).toBe(worker2UserId);
  });

  // -- 3. CUSTOMER BOOKING RESCHEDULE -----------------------------------------
  it("customer reschedules eligible booking successfully with audit log history", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${activeBookingId}/reschedule`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: {
        newScheduledDate: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString().split("T")[0],
        newScheduledSlot: "02:00 PM - 04:00 PM",
        reason: "Customer requested afternoon slot",
      },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.scheduledSlot).toBe("02:00 PM - 04:00 PM");

    // Check AuditLog recorded CUSTOMER_BOOKING_RESCHEDULED
    const log = mockPrisma.auditLogs.find((l) => l.action === "CUSTOMER_BOOKING_RESCHEDULED");
    expect(log).toBeDefined();
    expect(log.oldState.scheduledSlot).toBe("10:00 AM - 12:00 PM");
    expect(log.newState.scheduledSlot).toBe("02:00 PM - 04:00 PM");
  });

  it("blocks rescheduling to past date (400 PAST_DATE_NOT_ALLOWED)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${activeBookingId}/reschedule`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: {
        newScheduledDate: "2020-01-01",
        newScheduledSlot: "10:00 AM - 12:00 PM",
      },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("PAST_DATE_NOT_ALLOWED");
  });

  it("blocks rescheduling on WORK_IN_PROGRESS booking (400 RESCHEDULE_NOT_ALLOWED)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${inProgressBookingId}/reschedule`,
      headers: { authorization: `Bearer ${custToken}` },
      payload: {
        newScheduledDate: "2026-09-10",
        newScheduledSlot: "10:00 AM - 12:00 PM",
      },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("RESCHEDULE_NOT_ALLOWED");
  });

  it("Customer isolation � unrelated customer cannot reschedule booking (403 FORBIDDEN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/bookings/${activeBookingId}/reschedule`,
      headers: { authorization: `Bearer ${otherCustToken}` },
      payload: {
        newScheduledDate: "2026-09-10",
        newScheduledSlot: "10:00 AM - 12:00 PM",
      },
    });

    expect(res.statusCode).toBe(403);
  });
});
