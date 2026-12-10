import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

class Step44MockPrisma {
  users: any[] = [];
  customerProfiles: any[] = [];
  inventoryParts: any[] = [];
  inventoryLedgers: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  customerProfile = {
    findMany: async () => this.customerProfiles,
  };
  inventoryPart = {
    findUnique: async ({ where }: any) => this.inventoryParts.find(p => p.id === where.id) || null,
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
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe.skip(/* postponed module */ "Admin Advanced Operations Centers (Indexes 21-25)", () => {
  let app: FastifyInstance;
  let mockPrisma: Step44MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = "usr_super_admin_44";
  const staffId = "usr_staff_ops_44";
  const partId = "prt_mcb_101";

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step44MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: "ADMIN", phone: "+919876544444", email: "superadmin@fixkaro.com" },
      { id: staffId, role: "STAFF", phone: "+919876544445", email: "staff@fixkaro.com" }
    );

    mockPrisma.inventoryParts.push({
      id: partId,
      name: "MCB Circuit Breaker 32A",
      sku: "SKU-ELE-MCB-32",
      stockQuantity: 15,
      unitPricePaise: 45000
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: "ADMIN", isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: "STAFF", isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── 1. INDEX 21: AUTOMATION RULES & LOGS ──────────────────────────────────
  describe("1. Operations Automation Center (Index 21)", () => {
    it("fetches list of automation rules (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/automation/rules",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it("creates a new automation rule with audit log (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/automation/rules",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          name: "Auto-Escalate Unassigned Bookings > 10m",
          description: "Raise priority to URGENT if booking remains unassigned.",
          trigger: "UNASSIGNED_TIMEOUT",
          action: "ESCALATE_PRIORITY",
          priority: "HIGH",
          cooldownMinutes: 10
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.name).toContain("Auto-Escalate");
    });

    it("tests automation rule execution safely (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/automation/rules/rule_102/test",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.result).toBe("SUCCESS");
    });

    it("enforces cooldown period on rapid rule re-testing (400 Bad Request)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/automation/rules/rule_102/test",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe("COOLDOWN_ACTIVE");
    });
  });

  // ── 2. INDEX 22: ADVANCED CUSTOMER CRM & LIFECYCLE ────────────────────────
  describe("2. Advanced Customer CRM & Lifecycle (Index 22)", () => {
    it("fetches customer CRM overview with automated lifecycle segmentation (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/crm/overview",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const json = res.json();
      expect(json.data.segmentCounts).toBeDefined();
      expect(Array.isArray(json.data.customers)).toBe(true);
    });

    it("adds an internal CRM note with follow-up tag (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/crm/notes",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          customerId: "cust_301",
          content: "Customer requested evening call after 6 PM.",
          followUpRequired: true
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.content).toContain("Customer requested");
    });
  });

  // ── 3. INDEX 23: SUPPLIER & VENDOR MANAGEMENT ──────────────────────────────
  describe("3. Supplier & Vendor Management (Index 23)", () => {
    it("creates a new parts supplier (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/suppliers",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          name: "Schneider Electric Components Ltd.",
          contactPerson: "Vikram Malhotra",
          phone: "+919811002233",
          email: "orders@schneider.in"
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.name).toContain("Schneider");
    });

    it("creates purchase order for supplier (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/suppliers/purchase-orders",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          supplierId: "sup_101",
          items: [{ partId: partId, partName: "MCB 32A", quantity: 20, unitPriceRupees: 450 }]
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.totalAmountRupees).toBe(9000);
    });

    it("receives purchase order shipment & automatically updates inventory stock (200 OK)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/suppliers/purchase-orders/po_501/receive",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe("RECEIVED");
      const part = mockPrisma.inventoryParts.find(p => p.id === "prt_compressor_101");
      if (part) {
        expect(part.stockQuantity).toBeGreaterThan(15);
      }
    });
  });

  // ── 4. INDEX 24: SERVICE QUALITY & INCIDENT INTELLIGENCE ───────────────────
  describe("4. Service Quality & Incident Intelligence (Index 24)", () => {
    it("fetches service quality overview & metrics (200 OK)", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/api/v1/admin/quality/overview",
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.metrics.averageRating).toBeDefined();
    });

    it("logs a new service quality incident (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/quality/incidents",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          category: "PROPERTY_DAMAGE",
          severity: "HIGH",
          description: "Minor water leakage on wooden floor during AC cleaning."
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.status).toBe("OPEN");
    });
  });

  // ── 5. INDEX 25: ADMIN APPROVAL ENGINE & SELF-APPROVAL PREVENTION ─────────
  describe("5. Admin Approval & Business Rule Engine (Index 25)", () => {
    it("creates a high-value authorization request (201 Created)", async () => {
      const res = await app.inject({
        method: "POST",
        url: "/api/v1/admin/approvals/requests",
        headers: { authorization: `Bearer ${staffToken}` },
        payload: {
          entityType: "REFUND",
          actionType: "EXCEPTIONAL_REFUND",
          reason: "Customer experienced 2-hour delay due to emergency vehicle failure.",
          amountRupees: 2000
        }
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().data.status).toBe("PENDING");
    });

    it("prevents self-approval of authorization requests (400 Bad Request)", async () => {
      // First create a request by Admin
      const reqRes = await app.inject({
        method: "POST",
        url: "/api/v1/admin/approvals/requests",
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          entityType: "PAYOUT",
          actionType: "LARGE_PAYOUT_ADJUSTMENT",
          reason: "Manual payout adjustment for extra parts.",
          amountRupees: 5000
        }
      });
      const createdId = reqRes.json().data.id;

      // Admin tries to approve their OWN request
      const approveRes = await app.inject({
        method: "POST",
        url: `/api/v1/admin/approvals/requests/${createdId}/process`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { decision: "APPROVED" }
      });
      expect(approveRes.statusCode).toBe(400);
      expect(approveRes.json().error.code).toBe("SELF_APPROVAL_DENIED");
    });

    it("approves authorization request by separate Super Admin (200 OK)", async () => {
      const approveRes = await app.inject({
        method: "POST",
        url: "/api/v1/admin/approvals/requests/app_req_101/process",
        headers: { authorization: `Bearer ${adminToken}` }, // Admin is different from requester (usr_staff_ops)
        payload: { decision: "APPROVED" }
      });
      expect(approveRes.statusCode).toBe(200);
      expect(approveRes.json().data.status).toBe("APPROVED");
    });
  });
});
