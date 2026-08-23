import { describe, it, expect, beforeAll } from "vitest";
import crypto from "node:crypto";
import { VerificationStatus, BookingStatus } from "@prisma/client";
import {
  calculateHaversineDistanceKm,
  checkWorkerLocationEligibility,
  checkLocationServiceability,
} from "../src/services/location-distance.service.js";
import { findEligibleWorkersForBooking } from "../src/services/worker-dispatch.service.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step19MockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  workerServiceAreaRecords: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  addresses: any[] = [];
  auditLogs: any[] = [];

  workerProfile = {
    findUnique: async ({ where }: any) => {
      return this.workerProfiles.find((w) => w.userId === where.userId) || null;
    },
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
    findUnique: async ({ where }: any) => {
      return this.serviceAreas.find((s) => s.pincode === where.pincode) || null;
    },
  };

  booking = {
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find((book) => book.id === where.id);
      if (!b) return null;
      const address = this.addresses.find((a) => a.id === b.addressId) || null;
      return { ...b, address, bookingItems: b.bookingItems || [] };
    },
    findMany: async () => [],
  };

  auditLog = {
    findMany: async () => [],
  };
}

let mockPrisma: Step19MockPrisma;

const worker1UserId = uuid("w1-user");
const worker2UserId = uuid("w2-user");
const workerUnverifiedUserId = uuid("w-unverified");

beforeAll(() => {
  mockPrisma = new Step19MockPrisma();

  // Verified Worker 1 (in Bengaluru, near Koramangala 12.9352, 77.6245)
  mockPrisma.workerProfiles.push({
    id: uuid("w1-prof"),
    userId: worker1UserId,
    fullName: "Ramesh Sharma",
    city: "Bengaluru",
    pincode: "560034",
    currentLat: 12.9352,
    currentLng: 77.6245,
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.85,
    totalJobs: 25,
    selectedServices: ["ac_repair", "ac"],
  });

  // Active Service Area for Worker 1: 560034 (Koramangala), 560103 (Bellandur)
  mockPrisma.workerServiceAreaRecords.push(
    {
      id: uuid("sa-1"),
      workerId: worker1UserId,
      city: "Bengaluru",
      pincode: "560034",
      isActive: true,
    },
    {
      id: uuid("sa-2"),
      workerId: worker1UserId,
      city: "Bengaluru",
      pincode: "560103",
      isActive: true,
    },
    {
      id: uuid("sa-inactive"),
      workerId: worker1UserId,
      city: "Bengaluru",
      pincode: "560001",
      isActive: false, // Inactive area
    }
  );

  // Verified Worker 2 (in Bengaluru, near Indiranagar 12.9716, 77.5946 - higher rating, farther)
  mockPrisma.workerProfiles.push({
    id: uuid("w2-prof"),
    userId: worker2UserId,
    fullName: "Sunil Kumar",
    city: "Bengaluru",
    pincode: "560038",
    currentLat: 12.9716,
    currentLng: 77.5946,
    isOnline: true,
    verificationStatus: VerificationStatus.VERIFIED,
    ratingAvg: 4.95,
    totalJobs: 40,
    selectedServices: ["ac_repair", "ac"],
  });

  // Active Service Area for Worker 2: 560103 (Bellandur)
  mockPrisma.workerServiceAreaRecords.push({
    id: uuid("sa-3"),
    workerId: worker2UserId,
    city: "Bengaluru",
    pincode: "560103",
    isActive: true,
  });

  // Unverified Worker
  mockPrisma.workerProfiles.push({
    id: uuid("w-unver-prof"),
    userId: workerUnverifiedUserId,
    fullName: "New Worker",
    city: "Bengaluru",
    pincode: "560103",
    currentLat: 12.9260,
    currentLng: 77.6762,
    isOnline: true,
    verificationStatus: VerificationStatus.PENDING,
    ratingAvg: 0.0,
    totalJobs: 0,
    selectedServices: ["ac_repair"],
  });
});

describe("Phase 7 — Customer Location ? Worker Eligibility & Distance", () => {
  // -- HAVERSINE DISTANCE UNIT TESTS ------------------------------------------
  it("calculates accurate known straight-line distance via Haversine", () => {
    // Delhi Connaught Place (28.6304, 77.2177) to Bengaluru MG Road (12.9716, 77.5946)
    const distKm = calculateHaversineDistanceKm(28.6304, 77.2177, 12.9716, 77.5946);
    expect(distKm).toBeGreaterThan(1730);
    expect(distKm).toBeLessThan(1750);

    // Local distance in Bengaluru: Koramangala (12.9352, 77.6245) to Bellandur (12.9260, 77.6762)
    const localDistKm = calculateHaversineDistanceKm(12.9352, 77.6245, 12.9260, 77.6762);
    expect(localDistKm).toBeGreaterThan(5.0);
    expect(localDistKm).toBeLessThan(7.0);
  });

  it("throws validation error on invalid coordinate bounds", () => {
    expect(() => calculateHaversineDistanceKm(95.0, 77.0, 12.0, 77.0)).toThrow();
    expect(() => calculateHaversineDistanceKm(12.0, 195.0, 12.0, 77.0)).toThrow();
  });

  // -- WORKER ELIGIBILITY & SERVICE AREA MATCHING ----------------------------
  it("qualifies Worker 1 for matching pincode 560103 with distance calculation", async () => {
    const res = await checkWorkerLocationEligibility(mockPrisma as any, worker1UserId, {
      pincode: "560103",
      city: "Bengaluru",
      latitude: 12.9260,
      longitude: 77.6762,
    });

    expect(res.eligible).toBe(true);
    expect(res.serviceAreaMatched).toBe(true);
    expect(res.distanceKm).not.toBeNull();
    expect(res.distanceKm!).toBeGreaterThan(5.0);
  });

  it("rejects Worker 1 for non-matching pincode 560095", async () => {
    const res = await checkWorkerLocationEligibility(mockPrisma as any, worker1UserId, {
      pincode: "560095",
      city: "Bengaluru",
      latitude: 12.9340,
      longitude: 77.6180,
    });

    expect(res.eligible).toBe(false);
    expect(res.serviceAreaMatched).toBe(false);
    expect(res.reason).toBe("OUT_OF_WORKER_SERVICE_AREA");
  });

  it("rejects Worker 1 for inactive service area (560001)", async () => {
    const res = await checkWorkerLocationEligibility(mockPrisma as any, worker1UserId, {
      pincode: "560001",
      city: "Bengaluru",
    });

    expect(res.eligible).toBe(false);
    expect(res.serviceAreaMatched).toBe(false);
    expect(res.reason).toBe("OUT_OF_WORKER_SERVICE_AREA");
  });

  it("rejects unverified worker even if location matches", async () => {
    const res = await checkWorkerLocationEligibility(mockPrisma as any, workerUnverifiedUserId, {
      pincode: "560103",
      city: "Bengaluru",
    });

    expect(res.eligible).toBe(false);
    expect(res.reason).toBe("WORKER_NOT_VERIFIED");
  });

  it("handles missing coordinates safely (eligible without distance)", async () => {
    const res = await checkWorkerLocationEligibility(mockPrisma as any, worker1UserId, {
      pincode: "560103",
      city: "Bengaluru",
      latitude: null,
      longitude: null,
    });

    expect(res.eligible).toBe(true);
    expect(res.serviceAreaMatched).toBe(true);
    expect(res.distanceKm).toBeNull();
  });

  // -- INTEGRATED DISPATCH MATCHING ------------------------------------------
  it("findEligibleWorkersForBooking ranks multiple eligible workers incorporating distance", async () => {
    const bookingAddressId = uuid("b-addr");
    mockPrisma.addresses.push({
      id: bookingAddressId,
      pincode: "560103",
      city: "Bengaluru",
      latitude: 12.9260,
      longitude: 77.6762,
    });

    const bookingId = uuid("b-test-disp");
    mockPrisma.bookings.push({
      id: bookingId,
      addressId: bookingAddressId,
      status: BookingStatus.CONFIRMED,
      bookingItems: [
        {
          serviceId: "ac_repair",
          service: { title: "AC Repair", category: { name: "AC", slug: "ac" } },
        },
      ],
    });

    const candidates = await findEligibleWorkersForBooking(mockPrisma as any, bookingId);

    // Both Worker 1 and Worker 2 cover 560103
    expect(candidates.length).toBe(2);
    // Worker 2 has higher rating (4.95 vs 4.85) -> ranked first
    expect(candidates[0].userId).toBe(worker2UserId);
    expect(candidates[0].distanceKm).not.toBeNull();
    // Worker 1 is ranked second with distance attached
    expect(candidates[1].userId).toBe(worker1UserId);
    expect(candidates[1].distanceKm).not.toBeNull();
  });
});
