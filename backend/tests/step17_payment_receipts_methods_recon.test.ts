import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";
import { PaymentStatus } from "@prisma/client";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0,8)}-${h.slice(8,12)}-4${h.slice(13,16)}-8${h.slice(17,20)}-${h.slice(20,32)}`;
}

class Step17MockPrisma {
  _paymentReceipts: any[] = [];
  _customerPaymentMethods: any[] = [];
  _paymentReconciliations: any[] = [];
  payments: any[] = [];
  paymentRefunds: any[] = [];
  paymentEvents: any[] = [];
  _ledger: any[] = [];
  users: any[] = [];
  customerProfiles: any[] = [];
  bookings: any[] = [];

  user = { findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find((c) => c.userId === where.userId) || null,
  };

  booking = {
    findUnique: async ({ where }: any) => this.bookings.find((b) => b.id === where.id) || null,
    findMany: async () => [],
    update: async ({ where, data }: any) => ({ id: where.id, ...data }),
  };

  payment = {
    findUnique: async ({ where, include }: any) => {
      const p = this.payments.find((pay) => pay.id === where.id);
      if (!p) return null;
      const refunds = include?.refunds ? this.paymentRefunds.filter((r) => r.paymentId === p.id) : [];
      const existingReceipt = this._paymentReceipts.find((r) => r.paymentId === p.id);
      const receipt = include?.receipt !== undefined ? (existingReceipt || null) : undefined;
      const booking = include?.booking
        ? { id: p.bookingId, totalPaise: p.amountPaise, customerId: p.custProfileId, customer: { userId: p.ownerUserId } }
        : undefined;
      return { ...p, refunds, receipt, booking };
    },
    findFirst: async () => null,
    create: async ({ data }: any) => {
      const rec = { id: `pay_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this.payments.push(rec); return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex((p) => p.id === where.id);
      if (idx >= 0) { this.payments[idx] = { ...this.payments[idx], ...data }; return this.payments[idx]; }
      throw new Error("Payment not found");
    },
  };

  paymentReceipt = {
    create: async ({ data }: any) => {
      const rec = { id: `rcpt_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this._paymentReceipts.push(rec); return rec;
    },
  };

  customerPaymentMethod = {
    findMany: async ({ where, orderBy }: any) =>
      this._customerPaymentMethods.filter((m) => m.customerId === where.customerId),
    findUnique: async ({ where }: any) =>
      this._customerPaymentMethods.find((m) => m.id === where.id) || null,
    create: async ({ data }: any) => {
      const rec = { id: `method_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
      this._customerPaymentMethods.push(rec); return rec;
    },
    updateMany: async ({ where, data }: any) => {
      this._customerPaymentMethods.filter((m) => m.customerId === where.customerId).forEach((m) => Object.assign(m, data));
    },
    update: async ({ where, data }: any) => {
      const m = this._customerPaymentMethods.find((m) => m.id === where.id);
      if (!m) throw new Error("Not found"); Object.assign(m, data); return m;
    },
    delete: async ({ where }: any) => {
      const idx = this._customerPaymentMethods.findIndex((m) => m.id === where.id);
      if (idx >= 0) this._customerPaymentMethods.splice(idx, 1);
    },
  };

  paymentReconciliation = {
    upsert: async ({ where, update, create: createData }: any) => {
      const idx = this._paymentReconciliations.findIndex((r) => r.paymentId === where.paymentId);
      if (idx >= 0) { Object.assign(this._paymentReconciliations[idx], update); return this._paymentReconciliations[idx]; }
      const rec = { id: `recon_${Date.now()}`, ...createData, createdAt: new Date(), updatedAt: new Date() };
      this._paymentReconciliations.push(rec); return rec;
    },
  };

  paymentRefund = { findMany: async () => [], create: async ({ data }: any) => ({ id: `rfnd_${Date.now()}`, ...data }) };

  paymentEvent = {
    create: async ({ data }: any) => {
      if (this.paymentEvents.find((e) => e.idempotencyKey === data.idempotencyKey)) {
        const err: any = new Error("Unique constraint failed"); err.code = "P2002"; throw err;
      }
      const r = { id: `pevt_${Date.now()}`, ...data }; this.paymentEvents.push(r); return r;
    },
  };

  financialLedger = {
    create: async ({ data }: any) => { const r = { id: `ldgr_${Date.now()}`, ...data }; this._ledger.push(r); return r; },
  };

  auditLog = { create: async ({ data }: any) => ({ id: `audit_${Date.now()}`, ...data }) };

  async $transaction(fnOrArr: any) {
    if (Array.isArray(fnOrArr)) return Promise.all(fnOrArr);
    return fnOrArr(this);
  }
}

let app: FastifyInstance;
let mockPrisma: Step17MockPrisma;
let custToken: string;
let otherUserToken: string;
let adminToken: string;

const ownerUserId = uuid("s17-owner-user");
const otherUserId = uuid("s17-other-user");
const adminUserId = uuid("s17-admin-user");
const ownerProfileId = uuid("s17-owner-profile");
const capturedPaymentId = "pay_captured_s17";
let savedMethodId: string;

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step17MockPrisma();

  mockPrisma.users.push(
    { id: ownerUserId, phone: "+919800000001", role: "CUSTOMER" },
    { id: otherUserId, phone: "+919800000002", role: "CUSTOMER" },
    { id: adminUserId, phone: "+919800000003", role: "ADMIN" }
  );
  mockPrisma.customerProfiles.push({ id: ownerProfileId, userId: ownerUserId, fullName: "Test Owner" });

  // Captured payment owned by ownerUserId
  mockPrisma.payments.push({
    id: capturedPaymentId,
    bookingId: uuid("s17-booking"),
    custProfileId: ownerProfileId,
    ownerUserId,
    amountPaise: 50000n,
    status: PaymentStatus.CAPTURED,
    gatewayOrderId: "order_rzp_abc123",
    gatewayPaymentId: "pay_rzp_xyz789",
    gateway: "RAZORPAY",
    currency: "INR",
    createdAt: new Date(),
    updatedAt: new Date(),
  });

  // Failed payment
  mockPrisma.payments.push({
    id: "pay_failed_s17",
    bookingId: uuid("s17-booking2"),
    custProfileId: ownerProfileId,
    ownerUserId,
    amountPaise: 30000n,
    status: PaymentStatus.FAILED,
    gatewayOrderId: "order_rzp_zzz",
    gatewayPaymentId: null,
    gateway: "RAZORPAY",
    currency: "INR",
    createdAt: new Date(),
    updatedAt: new Date(),
  });

  app = await buildApp(mockPrisma as any);
  custToken = signJwt({ userId: ownerUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  otherUserToken = signJwt({ userId: otherUserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  adminToken = signJwt({ userId: adminUserId, role: "ADMIN" }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

describe("Phase 6 � Payment Receipts, Saved Methods & Reconciliation", () => {
  // -- RECEIPTS -------------------------------------------------------------
  it("generates receipt for captured payment", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(201);
    const data = res.json().data;
    expect(data.receiptNumber).toMatch(/^INV-FXK-/);
    expect(Number(data.amountPaise)).toBe(50000);
    expect(mockPrisma._paymentReceipts.length).toBe(1);
  });

  it("returns existing receipt on duplicate request � idempotent", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(mockPrisma._paymentReceipts.length).toBe(1); // no duplicate
  });

  it("rejects receipt generation for failed payment", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/payments/pay_failed_s17/receipt",
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("UNPAID_PAYMENT");
  });

  it("rejects receipt from a different customer (ownership enforcement)", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/payments/${capturedPaymentId}/receipt`,
      headers: { authorization: `Bearer ${otherUserToken}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it("returns 404 for unknown payment", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/payments/nonexistent-pay/receipt",
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(404);
  });

  // -- SAVED PAYMENT METHODS ------------------------------------------------
  it("returns empty saved methods list", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/payments/saved-methods",
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toEqual([]);
  });

  it("adds a saved payment method with masked details", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/saved-methods",
      headers: { authorization: `Bearer ${custToken}` },
      payload: { methodType: "card", maskedDetails: "Visa ���� 4242", isDefault: true },
    });
    expect(res.statusCode).toBe(201);
    savedMethodId = res.json().data.id;
    expect(mockPrisma._customerPaymentMethods.length).toBe(1);
    expect(mockPrisma._customerPaymentMethods[0].isDefault).toBe(true);
  });

  it("rejects adding raw card number (security gate)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/saved-methods",
      headers: { authorization: `Bearer ${custToken}` },
      payload: { methodType: "card", maskedDetails: "4111111111111111" },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("SECURITY_VIOLATION");
  });

  it("sets a method as default", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/payments/saved-methods/${savedMethodId}/default`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
  });

  it("removes a saved payment method", async () => {
    const res = await app.inject({
      method: "DELETE",
      url: `/api/v1/payments/saved-methods/${savedMethodId}`,
      headers: { authorization: `Bearer ${custToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(mockPrisma._customerPaymentMethods.length).toBe(0);
  });

  // -- RECONCILIATION -------------------------------------------------------
  it("rejects payment reconciliation when requested by customer (requires ADMIN/STAFF role)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/reconcile",
      headers: { authorization: `Bearer ${custToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe("FORBIDDEN");
  });

  it("reconciles a matched captured payment (ADMIN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/reconcile",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.status).toBe("MATCHED");
    expect(mockPrisma._paymentReconciliations.length).toBe(1);
  });

  it("reconciliation is idempotent - no duplicate record on second call", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/reconcile",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: capturedPaymentId },
    });
    expect(res.statusCode).toBe(200);
    expect(mockPrisma._paymentReconciliations.length).toBe(1);
  });

  it("returns 404 reconciling unknown payment (ADMIN)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/payments/reconcile",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { paymentId: "nonexistent-pay" },
    });
    expect(res.statusCode).toBe(404);
  });
});
