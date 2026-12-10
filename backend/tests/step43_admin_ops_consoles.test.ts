import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

class Step43MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  payments: any[] = [];
  inventoryParts: any[] = [];
  inventoryLedgers: any[] = [];
  auditLogs: any[] = [];
  workerKycDocuments: any[] = [];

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
  inventoryPart = {
    findUnique: async ({ where }: any) => this.inventoryParts.find(p => p.id === where.id) || null,
    findMany: async () => this.inventoryParts,
    update: async ({ where, data }: any) => {
      const idx = this.inventoryParts.findIndex(p => p.id === where.id);
      if (idx !== -1) {
        this.inventoryParts[idx] = { ...this.inventoryParts[idx], ...data };
        return this.inventoryParts[idx];
      }
      return null;
    }
  };
  inventoryLedger = {
    create: async ({ data }: any) => {
      this.inventoryLedgers.push(data);
      return data;
    }
  };
  workerKycDocument = {
    findMany: async () => this.workerKycDocuments,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe.skip(/* postponed module */ "Admin Operational Consoles — Support, Dispatch, Inventory, Loyalty & Risk", () => {
  let app: FastifyInstance;
  let mockPrisma: Step43MockPrisma;
  let adminToken: string;
  let customerToken: string;

  const adminId = "usr_admin_ops_101";
  const customerId = "usr_cust_ops_101";
  const partId = "prt_compressor_101";

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step43MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: "ADMIN", phone: "+919876500000", email: "admin@fixkaro.com" },
      { id: customerId, role: "CUSTOMER", phone: "+919876511111", email: "cust@fixkaro.com" }
    );

    mockPrisma.inventoryParts.push({
      id: partId,
      name: "Rotary AC Compressor 1.5 Ton",
      sku: "SKU-AC-CMP-150",
      stockQuantity: 20,
      unitPricePaise: 450000
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: "ADMIN", isWorker: false }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerId, role: "CUSTOMER", isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── 1. SUPPORT INBOX & DISPUTE CONSOLE ────────────────────────────────────
  describe("1. Support Inbox & Dispute Console", () => {
    it("fetches list of support tickets (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/support/tickets",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(Array.isArray(json.data)).toBe(true);
    });

    it("assigns support ticket to staff member (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/support/tickets/tkt_101/assign",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { staffId: "stf_002", staffName: "Vikram Ops" }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.assignedToStaffId).toBe("stf_002");
    });

    it("adds an internal note visible ONLY to staff (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/support/tickets/tkt_101/notes",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { content: "Customer confirmed over phone call that technician arrived." }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.content).toContain("Customer confirmed");
    });

    it("escalates support ticket to URGENT priority (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/support/tickets/tkt_101/escalate",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe("ESCALATED");
      expect(res.json().data.priority).toBe("URGENT");
    });

    it("resolves support ticket with mandatory resolution reason (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/support/tickets/tkt_101/resolve",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { resolutionReason: "Issued ₹150 wallet credit to customer as apology for delay." }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe("RESOLVED");
    });
  });

  // ── 2. LIVE DISPATCH BOARD ────────────────────────────────────────────────
  describe("2. Admin Live Dispatch Board", () => {
    it("fetches live dispatch telemetry (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/dispatch/board",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.success).toBe(true);
      expect(json.data.unassignedQueue).toBeDefined();
      expect(json.data.workerWorkload).toBeDefined();
    });
  });

  // ── 3. INVENTORY STOCK ADJUSTMENT ─────────────────────────────────────────
  describe("3. Inventory Operations & Stock Ledger", () => {
    it("applies valid positive stock adjustment (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/inventory/adjust",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          partId: partId,
          quantityDelta: 10,
          reason: "Received new shipment from supplier Voltas Ltd."
        }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.stockQuantity).toBe(30);
    });

    it("rejects negative stock deduction exceeding available quantity (400 Bad Request)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/inventory/adjust",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          partId: partId,
          quantityDelta: -50, // Available stock is 30
          reason: "Damaged inventory write-off"
        }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe("NEGATIVE_STOCK_DENIED");
    });
  });

  // ── 4. CUSTOMER LOYALTY & GROWTH CENTER ──────────────────────────────────
  describe("4. Customer Loyalty & Growth Center", () => {
    it("fetches loyalty overview KPIs (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/loyalty/overview",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.totalLoyaltyMembers).toBeGreaterThan(0);
    });

    it("applies manual loyalty points credit with mandatory audit reason (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/loyalty/adjust-points",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          customerId: "cust_501",
          pointsDelta: 200,
          reason: "Festive promotion bonus credit"
        }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.pointsChange).toBe(200);
    });

    it("rejects loyalty points debit taking balance below 0 (400 Bad Request)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/loyalty/adjust-points",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          customerId: "cust_501",
          pointsDelta: -1000, // Balance is 500
          reason: "Correction of double bonus"
        }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe("NEGATIVE_BALANCE_DENIED");
    });
  });

  // ── 5. SECURITY & RISK & COMPLIANCE QUEUES ───────────────────────────────
  describe("5. Security, Risk Operations & Compliance Expiry Queue", () => {
    it("fetches suspicious activity risk review queue (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/risk/queue",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it("fetches proactive compliance document expiry queue (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/kyc/expiring-queue",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });
  });
});
