import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { VerificationStatus, BookingStatus } from "@prisma/client";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";
import { calculateWorkerEta } from "../src/services/location-distance.service.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step20MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  workerServiceAreaRecords: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  addresses: any[] = [];
  auditLogs: any[] = [];
  services: any[] = [];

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

  serviceArea = {
    findUnique: async ({ where }: any) => this.serviceAreas.find((s) => s.pincode === where.pincode) || null,
  };

  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find((book) => book.id === where.id);
      if (!b) return null;
      const address = this.addresses.find((a) => a.id === b.addressId) || null;
      const customer = this.customerProfiles.find((c) => c.id === b.customerId) || null;
      return { ...b, address, customer };
    },
    findMany: async () => [],
  };

  auditLog = {
    findFirst: async ({ where, orderBy }: any) => {
      return this.auditLogs.find((l) => l.entityId === where.entityId) || null;
    },
    findMany: async () => [],
  };

  service = {
    findMany: async () => [],
    findUnique: async ({ where }: any) => this.services.find((s) => s.id === where.id) || null,
  };
}

let app: FastifyInstance;
let mockPrisma: Step20MockPrisma;
let cust1Token: string;
let cust2Token: string;

const cust1UserId = uuid("s20-cust1-usr");
const cust2UserId = uuid("s20-cust2-usr");
const cust1ProfileId = uuid("s20-cust1-prof");
const cust2ProfileId = uuid("s20-cust2-prof");
const workerUserId = uuid("s20-worker-usr");

const assignedBookingId = uuid("s20-assigned-bk");
const unassignedBookingId = uuid("s20-unassigned-bk");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step20MockPrisma();

  mockPrisma.users.push(
    { id: cust1UserId, role: "CUSTOMER" },
    { id: cust2UserId, role: "CUSTOMER" },
    { id: workerUserId, role: "WORKER" }
  );

  mockPrisma.customerProfiles.push(
    { id: cust1ProfileId, userId: cust1UserId, fullName: "Cust One" },
    { id: cust2ProfileId, userId: cust2UserId, fullName: "Cust Two" }
  );

  // Online Verified Worker near Koramangala
  mockPrisma.workerProfiles.push({
    id: uuid("s20-wprof"),
    userId: workerUserId,
    fullName: "Ramesh Sharma",
    city: "Bengaluru",
    pincode: "560034",
    currentLat: 12.9352,
    currentLng: 77.6245,
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.88,
    totalJobs: 30,
    selectedServices: ["ac_repair", "ac"],
  });

  // Active Service Area in Bellandur 560103
  mockPrisma.workerServiceAreaRecords.push({
    id: uuid("s20-wsa"),
    workerId: workerUserId,
    city: "Bengaluru",
    pincode: "560103",
    isActive: true,
  });

  // Service Area records
  mockPrisma.serviceAreas.push(
    { pincode: "560103", cityName: "Bengaluru", isServiceable: true },
    { pincode: "999999", cityName: "Unserviceable Zone", isServiceable: false }
  );

  // Address for Booking (Bellandur: ~6 km from Worker)
  const addrId = uuid("s20-addr");
  mockPrisma.addresses.push({
    id: addrId,
    customerId: cust1ProfileId,
    pincode: "560103",
    city: "Bengaluru",
    latitude: 12.9260,
    longitude: 77.6762,
  });

  // Assigned Booking
  mockPrisma.bookings.push({
    id: assignedBookingId,
    customerId: cust1ProfileId,
    addressId: addrId,
    status: BookingStatus.ASSIGNED,
    bookingReference: "FXK-BK-1101",
  });

  // Unassigned Booking
  mockPrisma.bookings.push({
    id: unassignedBookingId,
    customerId: cust1ProfileId,
    addressId: addrId,
    status: BookingStatus.CONFIRMED,
    bookingReference: "FXK-BK-1102",
  });

  // Assignment Audit Log
  mockPrisma.auditLogs.push({
    entityId: assignedBookingId,
    action: "WORKER_DISPATCH_ASSIGNED",
    actorId: workerUserId,
    newState: { workerUserId },
    createdAt: new Date(),
  });

  app = await buildApp(mockPrisma as any);
  cust1Token = signJwt({ userId: cust1UserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  cust2Token = signJwt({ userId: cust2UserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
});

describe("Phase 7 — Worker ETA, Booking Location Status & Pre-Booking Serviceability", () => {
  // -- 1. ETA CALCULATION UNIT LOGIC ------------------------------------------
  it("calculates realistic urban ETA based on distance", () => {
    // 0 distance
    const zeroEta = calculateWorkerEta(0);
    expect(zeroEta.estimatedMinutes).toBe(2);
    expect(zeroEta.source).toBe("HAVERSINE_URBAN_SPEED");

    // 6.0 km distance (at 25 km/h + 5m buffer -> ~19 mins)
    const normalEta = calculateWorkerEta(6.0);
    expect(normalEta.estimatedMinutes).toBeGreaterThanOrEqual(15);
    expect(normalEta.estimatedMinutes).toBeLessThanOrEqual(25);
    expect(normalEta.confidence).toBe("HIGH");

    // null / unavailable distance
    const nullEta = calculateWorkerEta(null);
    expect(nullEta.estimatedMinutes).toBeNull();
    expect(nullEta.source).toBe("LOCATION_UNAVAILABLE");
  });

  // -- 2. PRE-BOOKING SERVICEABILITY ENDPOINT --------------------------------
  it("returns available status and estimated arrival for covered location", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/service-areas/check-eligibility",
      payload: {
        pincode: "560103",
        city: "Bengaluru",
        categorySlug: "ac",
        latitude: 12.9260,
        longitude: 77.6762,
      },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.serviceAvailable).toBe(true);
    expect(data.eligibleWorkerCount).toBeGreaterThanOrEqual(1);
    expect(data.nearestWorkerDistanceKm).not.toBeNull();
    expect(data.estimatedArrivalMinutes).not.toBeNull();
  });

  it("returns unavailable when unserviceable pincode is queried", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/service-areas/check-eligibility",
      payload: {
        pincode: "999999",
      },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.serviceAvailable).toBe(false);
    expect(data.eligibleWorkerCount).toBe(0);
  });

  // -- 3. BOOKING TRACKING & ETA ENDPOINT ------------------------------------
  it("returns assigned worker details, location status and ETA to booking owner", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/bookings/${assignedBookingId}/tracking`,
      headers: { authorization: `Bearer ${cust1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.isAssigned).toBe(true);
    expect(data.worker.fullName).toBe("Ramesh Sharma");
    expect(data.worker.phone).toBeUndefined(); // Zero sensitive private leakage
    expect(data.eta).toBeDefined();
    expect(data.eta.estimatedMinutes).toBeGreaterThan(0);
    expect(data.lastKnownLocation.latitude).toBeCloseTo(12.9352);
  });

  it("returns safe unassigned payload for unassigned booking", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/bookings/${unassignedBookingId}/tracking`,
      headers: { authorization: `Bearer ${cust1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.isAssigned).toBe(false);
    expect(data.worker).toBeNull();
    expect(data.eta).toBeNull();
  });

  it("Customer isolation — Customer 2 cannot access Customer 1's tracking (403 Forbidden)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/bookings/${assignedBookingId}/tracking`,
      headers: { authorization: `Bearer ${cust2Token}` },
    });

    expect(res.statusCode).toBe(403);
  });
});
