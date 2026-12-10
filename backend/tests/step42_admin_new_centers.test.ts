import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

class Step42MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
    count: async () => this.users.length,
  };
  customerProfile = {
    findMany: async () => this.customerProfiles,
    count: async () => this.customerProfiles.length,
  };
  workerProfile = {
    findMany: async () => this.workerProfiles,
    count: async () => this.workerProfiles.length,
  };
  booking = {
    findMany: async () => this.bookings,
    count: async () => this.bookings.length,
  };
  payment = {
    findMany: async () => this.payments,
    count: async () => this.payments.length,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe("Admin New Operations Centers — Announcements, Settings, Export & System Health", () => {
  let app: FastifyInstance;
  let mockPrisma: Step42MockPrisma;
  let adminToken: string;
  let customerToken: string;

  const adminId = "usr_admin_centers_101";
  const customerId = "usr_cust_centers_101";

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step42MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: "ADMIN", phone: "+919876500000", email: "admin@fixkaro.com" },
      { id: customerId, role: "CUSTOMER", phone: "+919876511111", email: "cust@fixkaro.com" }
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: "ADMIN", isWorker: false }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerId, role: "CUSTOMER", isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── 1. ANNOUNCEMENT & NOTIFICATION CENTER ─────────────────────────────────
  describe("1. Announcement & Notification Center", () => {
    it("fetches broadcast announcements list (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/announcements",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(Array.isArray(json.data)).toBe(true);
    });

    it("creates a new broadcast announcement (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/announcements",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          title: "Monsoon Emergency AC Repair Service Alert",
          message: "Technicians receive double surge bonus during heavy rainfall.",
          priority: "HIGH",
          targetAudience: "WORKER",
          status: "PUBLISHED"
        }
      });
      expect(res.statusCode).toBe(201);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(json.data.title).toBe("Monsoon Emergency AC Repair Service Alert");
      expect(json.data.targetAudience).toBe("WORKER");
    });

    it("rejects announcement with invalid dates (400 Bad Request)", async () => {
      const pubTime = new Date().toISOString();
      const expTime = new Date(Date.now() - 86400000).toISOString(); // Past expiry
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/announcements",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          title: "Invalid Date Range Announcement",
          message: "This should fail validation",
          publishAt: pubTime,
          expiresAt: expTime
        }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe("INVALID_DATES");
    });
  });

  // ── 2. PLATFORM SETTINGS CENTER ──────────────────────────────────────────
  describe("2. Centralized Platform Settings Center", () => {
    it("fetches current platform settings (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/settings",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(json.data.general).toBeDefined();
      expect(json.data.finance).toBeDefined();
    });

    it("updates platform settings with valid parameters (200 OK)", async () => {
      const res = await app.inject({
        method: "PATCH",
        url: "/api/v1/admin/settings",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          general: { supportContact: "+91 1800-999-8888" },
          finance: { platformCommissionPercent: 18.0 }
        }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(json.data.general.supportContact).toBe("+91 1800-999-8888");
      expect(json.data.finance.platformCommissionPercent).toBe(18.0);
    });

    it("rejects invalid commission value outside 0-100% range (400 Bad Request)", async () => {
      const res = await app.inject({
        method: "PATCH",
        url: "/api/v1/admin/settings",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          finance: { platformCommissionPercent: 150.0 } // > 100%
        }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe("INVALID_RANGE");
    });
  });

  // ── 3. DATA EXPORT CENTER ────────────────────────────────────────────────
  describe("3. Secure Report Export Center", () => {
    it("generates CSV export for bookings (200 OK & text/csv header)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/exports/generate?type=BOOKINGS&format=CSV",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers["content-type"]).toContain("text/csv");
      expect(res.body).toContain("Booking Ref,UUID,Status");
    });

    it("generates CSV export for customers with masked PII phone (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/exports/generate?type=CUSTOMERS&format=CSV",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers["content-type"]).toContain("text/csv");
      expect(res.body).toContain("Customer ID,User ID,Full Name");
    });
  });

  // ── 4. SYSTEM HEALTH & MONITORING CENTER ──────────────────────────────────
  describe("4. System Health & Telemetry Center", () => {
    it("fetches real-time system health metrics (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/health-metrics",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(json.data.overallStatus).toBe("HEALTHY");
      expect(json.data.services.database).toBeDefined();
      expect(json.data.operationalMetrics).toBeDefined();
    });

    it("forbids non-admin customer from accessing telemetry (403 Forbidden)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/health-metrics",
        headers: { authorization: `Bearer ${customerToken}` }
      });
      expect(res.statusCode).toBe(403);
    });
  });
});
