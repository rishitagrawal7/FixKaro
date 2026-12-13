import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step30MockPrisma {
  users: any[] = [];
  workerProfiles: any[] = [];
  bookings: any[] = [];
  auditLogs: any[] = [];
  workerSupportTickets: any[] = [];
  financialLedgers: any[] = [];
  payments: any[] = [];
  paymentRefunds: any[] = [];
  customerProfiles: any[] = [];
  workerKycDocuments: any[] = [];

  user = {
    findMany: async () => this.users,
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null
  };

  workerProfile = {
    findMany: async () => this.workerProfiles,
    findUnique: async ({ where }: any) =>
      this.workerProfiles.find(w => w.id === where.id || w.userId === where.userId) || null,
    update: async ({ where, data }: any) => {
      const idx = this.workerProfiles.findIndex(w => w.id === where.id || w.userId === where.id);
      if (idx !== -1) { this.workerProfiles[idx] = { ...this.workerProfiles[idx], ...data }; return this.workerProfiles[idx]; }
      return null;
    }
  };

  booking = {
    findMany: async () => this.bookings,
    findUnique: async ({ where }: any) => {
      const b = this.bookings.find(bk => bk.id === where.id);
      if (!b) return null;
      const bookingPayments = this.payments.filter(p => p.bookingId === b.id);
      return { ...b, bookingItems: [], payments: bookingPayments, customer: null };
    },
    update: async ({ where, data }: any) => {
      const idx = this.bookings.findIndex(bk => bk.id === where.id);
      if (idx !== -1) { this.bookings[idx] = { ...this.bookings[idx], ...data }; return this.bookings[idx]; }
      return null;
    },
    create: async ({ data }: any) => {
      const b = { id: uuid("bk-new"), bookingReference: "FXK-NEW", ...data, createdAt: new Date() };
      this.bookings.push(b);
      return b;
    }
  };

  auditLog = {
    findMany: async ({ where, orderBy, take }: any = {}) => {
      let logs = [...this.auditLogs];
      if (where?.action?.in) logs = logs.filter(l => where.action.in.includes(l.action));
      if (where?.actorId) logs = logs.filter(l => l.actorId === where.actorId);
      if (where?.action === 'ADMIN_INCIDENT_CREATED') logs = logs.filter(l => l.action === 'ADMIN_INCIDENT_CREATED');
      return take ? logs.slice(0, take) : logs;
    },
    findFirst: async ({ where }: any) => {
      let logs = [...this.auditLogs];
      if (where?.action) logs = logs.filter(l => l.action === where.action);
      return logs[0] || null;
    },
    create: async ({ data }: any) => {
      const a = { id: uuid("aud"), ...data, createdAt: new Date() };
      this.auditLogs.push(a);
      return a;
    }
  };

  workerSupportTicket = {
    findMany: async () => this.workerSupportTickets,
    findUnique: async ({ where, include }: any) => {
      const t = this.workerSupportTickets.find(tk => tk.id === where.id);
      if (!t) return null;
      if (include?.messages) return { ...t, messages: [] };
      return t;
    },
    update: async ({ where, data }: any) => {
      const idx = this.workerSupportTickets.findIndex(tk => tk.id === where.id);
      if (idx !== -1) { this.workerSupportTickets[idx] = { ...this.workerSupportTickets[idx], ...data }; return this.workerSupportTickets[idx]; }
      return null;
    }
  };

  financialLedger = {
    findMany: async () => this.financialLedgers,
    findFirst: async ({ where }: any) => this.financialLedgers.find(l => l.id === where?.id) || null,
    create: async ({ data }: any) => {
      const l = { id: uuid("led"), ...data, createdAt: new Date() };
      this.financialLedgers.push(l);
      return l;
    }
  };

  payment = {
    findMany: async () => this.payments,
    findUnique: async ({ where }: any) => {
      const p = this.payments.find(pay => pay.id === where.id);
      if (!p) return null;
      const refunds = this.paymentRefunds.filter(r => r.paymentId === p.id);
      return { ...p, refunds };
    },
    update: async ({ where, data }: any) => {
      const idx = this.payments.findIndex(p => p.id === where.id);
      if (idx !== -1) { this.payments[idx] = { ...this.payments[idx], ...data }; return this.payments[idx]; }
      return null;
    }
  };

  paymentRefund = {
    create: async ({ data }: any) => {
      const r = { id: uuid("rfnd"), ...data, createdAt: new Date() };
      this.paymentRefunds.push(r);
      return r;
    }
  };

  customerProfile = {
    findMany: async () => this.customerProfiles,
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.userId === where.userId || c.id === where.id) || null
  };

  workerKycDocument = {
    findMany: async () => this.workerKycDocuments,
    findUnique: async ({ where }: any) => this.workerKycDocuments.find(k => k.id === where.id) || null,
    update: async ({ where, data }: any) => {
      const idx = this.workerKycDocuments.findIndex(k => k.id === where.id);
      if (idx !== -1) { this.workerKycDocuments[idx] = { ...this.workerKycDocuments[idx], ...data }; return this.workerKycDocuments[idx]; }
      return null;
    }
  };

  $transaction = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let mockPrisma: Step30MockPrisma;
let adminToken: string;
let staffToken: string;
let customerToken: string;
let workerToken: string;

const adminId       = uuid("s30-admin");
const staffId       = uuid("s30-staff");
const customerId    = uuid("s30-cust");
const workerId      = uuid("s30-wrk");
const unverifiedWId = uuid("s30-unver-wrk");
const openBookingId = uuid("s30-bk-open");
const terminalBkId  = uuid("s30-bk-done");
const ticketId      = uuid("s30-ticket");
const workerProfileId = uuid("s30-wprof");
const unverifiedPId   = uuid("s30-unverprof");

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step30MockPrisma();

  mockPrisma.users.push(
    { id: adminId,       role: "ADMIN",    phone: "9110000091" },
    { id: staffId,       role: "STAFF",    phone: "9110000092" },
    { id: customerId,    role: "CUSTOMER", phone: "9110000093" },
    { id: workerId,      role: "WORKER",   phone: "9110000094" },
    { id: unverifiedWId, role: "WORKER",   phone: "9110000095" }
  );

  mockPrisma.workerProfiles.push(
    {
      id: workerProfileId,
      userId: workerId,
      fullName: "Rajan Verified",
      verificationStatus: "VERIFIED",
      isOnline: true,
      ratingAvg: 4.5,
      totalJobs: 12,
      user: { phone: "9110000094" }
    },
    {
      id: unverifiedPId,
      userId: unverifiedWId,
      fullName: "Rajan Unverified",
      verificationStatus: "PENDING",
      isOnline: false,
      ratingAvg: 0,
      totalJobs: 0,
      user: { phone: "9110000095" }
    }
  );

  mockPrisma.bookings.push(
    { id: openBookingId, customerId, status: "CONFIRMED", bookingReference: "FXK-3001", totalPaise: BigInt(29900), createdAt: new Date() },
    { id: terminalBkId,  customerId, status: "COMPLETED", bookingReference: "FXK-3002", totalPaise: BigInt(29900), createdAt: new Date() }
  );

  mockPrisma.workerSupportTickets.push({
    id: ticketId,
    bookingId: openBookingId,
    status: "OPEN",
    category: "SERVICE_QUALITY",
    subject: "Worker arrived late",
    priority: "MEDIUM",
    createdAt: new Date()
  });

  app = await buildApp(mockPrisma as any);

  adminToken    = signJwt({ userId: adminId,       role: "ADMIN"    }, env.JWT_SECRET, 3600);
  staffToken    = signJwt({ userId: staffId,        role: "STAFF"    }, env.JWT_SECRET, 3600);
  customerToken = signJwt({ userId: customerId,    role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  workerToken   = signJwt({ userId: workerId,      role: "WORKER"   }, env.JWT_SECRET, 3600);
});

afterAll(async () => { await app.close(); });

// ── ADMIN WORKER OPERATIONAL DETAIL ──────────────────────────────────────────
describe("Admin worker operational detail", () => {
  it("ADMIN fetches worker detail — 200 with masked phone", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/workers/${workerProfileId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data).toHaveProperty("verificationStatus", "VERIFIED");
    expect(data).toHaveProperty("isOnline", true);
    expect(data).toHaveProperty("ratingAvg");
    if (data.phone) expect(data.phone).toMatch(/^••••••\d{4}$/);
  });

  it("STAFF fetches worker detail — 200", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/workers/${workerProfileId}`,
      headers: { authorization: `Bearer ${staffToken}` }
    });
    expect(res.statusCode).toBe(200);
  });

  it("CUSTOMER blocked from worker detail — 403", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/workers/${workerProfileId}`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe("FORBIDDEN");
  });

  it("WORKER blocked from worker detail — 403", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/workers/${workerProfileId}`,
      headers: { authorization: `Bearer ${workerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });

  it("unknown worker returns 404", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/workers/${uuid("nonexistent")}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(404);
  });
});

// ── ADMIN MANUAL ASSIGNMENT ───────────────────────────────────────────────────
describe("Admin manual worker assignment", () => {
  it("assigns eligible verified worker to open booking — 200", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: workerProfileId, reason: "Admin ops assignment test" }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.assignedWorkerId).toBe(workerProfileId);
  });

  it("rejects unverified/suspended worker — 400 INVALID_WORKER", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: unverifiedPId, reason: "should fail" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_WORKER");
  });

  it("rejects assignment to terminal (COMPLETED) booking — 400 TERMINAL_BOOKING_ERROR", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${terminalBkId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: workerProfileId, reason: "terminal test" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("TERMINAL_BOOKING_ERROR");
  });

  it("rejects missing workerId — 400 INVALID_INPUT", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/assign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: "no workerId" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_INPUT");
  });

  it("CUSTOMER blocked from assignment — 403", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/assign`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { workerId: workerProfileId }
    });
    expect(res.statusCode).toBe(403);
  });

  it("WORKER blocked from assignment — 403", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/assign`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { workerId: workerProfileId }
    });
    expect(res.statusCode).toBe(403);
  });

  it("AuditLog entry created for assignment", async () => {
    const log = mockPrisma.auditLogs.find(l => l.action === "ADMIN_WORKER_ASSIGNED");
    expect(log).toBeTruthy();
    expect(log?.entityType).toBe("Booking");
  });
});

// ── ADMIN UNASSIGNMENT ────────────────────────────────────────────────────────
describe("Admin worker unassignment", () => {
  it("blocks unassignment from terminal (COMPLETED) booking — 400", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${terminalBkId}/unassign`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: "should fail — terminal booking" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("TERMINAL_BOOKING_ERROR");
  });

  it("CUSTOMER blocked from unassignment — 403", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/api/v1/admin/bookings/${openBookingId}/unassign`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { reason: "customer can't unassign" }
    });
    expect(res.statusCode).toBe(403);
  });
});

// ── ADMIN DISPUTE CASE MANAGEMENT ─────────────────────────────────────────────
describe("Admin dispute detail and status management", () => {
  it("ADMIN fetches dispute detail — 200", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/disputes/${ticketId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.id).toBe(ticketId);
    expect(data.status).toBe("OPEN");
    expect(data.category).toBe("SERVICE_QUALITY");
  });

  it("CUSTOMER blocked from dispute detail — 403", async () => {
    const res = await app.inject({
      method: "GET",
      url: `/api/v1/admin/disputes/${ticketId}`,
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(403);
  });

  it("ADMIN moves dispute OPEN → IN_PROGRESS — 200", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/disputes/${ticketId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "IN_PROGRESS", reason: "Reviewing evidence" }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("IN_PROGRESS");
  });

  it("ADMIN resolves dispute — 200", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/disputes/${ticketId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "RESOLVED", reason: "Resolved in favour of customer", resolutionNotes: "Partial refund issued separately" }
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.status).toBe("RESOLVED");
  });

  it("invalid status is rejected — 400 INVALID_STATUS", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/disputes/${ticketId}/status`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "UNKNOWN_STATE" }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("INVALID_STATUS");
  });

  it("WORKER blocked from dispute status mutation — 403", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/disputes/${ticketId}/status`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { status: "CLOSED" }
    });
    expect(res.statusCode).toBe(403);
  });

  it("AuditLog entry created for dispute status mutation", async () => {
    const log = mockPrisma.auditLogs.find(l => l.action?.startsWith("ADMIN_DISPUTE_"));
    expect(log).toBeTruthy();
    expect(log?.entityType).toBe("DisputeTicket");
  });
});

// ── ADMIN INCIDENT MANAGEMENT ────────────────────────────────────────────────
describe("Admin incident management", () => {
  const entityId = `fraud-entity-${Date.now()}`;

  it("ADMIN creates an incident — 201", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/incidents",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { incidentType: "FRAUD_FLAG", severity: "HIGH", entityType: "User", entityId, description: "Rapid cancellation pattern" }
    });
    expect(res.statusCode).toBe(201);
    const data = res.json().data;
    expect(data.status).toBe("OPEN");
    expect(data.severity).toBe("HIGH");
    expect(data.incidentType).toBe("FRAUD_FLAG");
  });

  it("prevents duplicate OPEN incident for same entityId+incidentType — 409 DUPLICATE_INCIDENT", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/incidents",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { incidentType: "FRAUD_FLAG", severity: "HIGH", entityType: "User", entityId, description: "Duplicate" }
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error.code).toBe("DUPLICATE_INCIDENT");
  });

  it("CUSTOMER blocked from creating incident — 403", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/incidents",
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { incidentType: "FRAUD_FLAG", severity: "HIGH", entityType: "User", entityId: "x" }
    });
    expect(res.statusCode).toBe(403);
  });

  it("WORKER blocked from creating incident — 403", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/admin/incidents",
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { incidentType: "FRAUD_FLAG", severity: "HIGH", entityType: "User", entityId: "x" }
    });
    expect(res.statusCode).toBe(403);
  });

  it("ADMIN lists incidents with severity filter — 200", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/incidents?severity=HIGH",
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(Array.isArray(data)).toBe(true);
    data.forEach((i: any) => expect(i.severity).toBe("HIGH"));
  });

  it("ADMIN lists incidents with status filter — 200", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/incidents?status=OPEN",
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(Array.isArray(data)).toBe(true);
  });

  it("ADMIN resolves an incident — 200 with resolvedAt", async () => {
    // Create a new resolvable incident
    const createRes = await app.inject({
      method: "POST",
      url: "/api/v1/admin/incidents",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { incidentType: "PAYOUT_FAILURE", severity: "MEDIUM", entityType: "Payout", entityId: `po-${Date.now()}`, description: "Payout failure spike" }
    });
    const incidentId = createRes.json().data.id;

    const resolveRes = await app.inject({
      method: "PATCH",
      url: `/api/v1/admin/incidents/${incidentId}`,
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "RESOLVED", resolutionNotes: "Retried payout — succeeded" }
    });
    expect(resolveRes.statusCode).toBe(200);
    const resolved = resolveRes.json().data;
    expect(resolved.status).toBe("RESOLVED");
    expect(resolved.resolutionNotes).toBe("Retried payout — succeeded");
    expect(resolved.resolvedAt).toBeTruthy();
  });

  it("returns 404 for unknown incident ID — 404", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: "/api/v1/admin/incidents/nonexistent-incident-id",
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { status: "RESOLVED" }
    });
    expect(res.statusCode).toBe(404);
  });

  it("AuditLog entry created for incident creation", async () => {
    const log = mockPrisma.auditLogs.find(l => l.action === "ADMIN_INCIDENT_CREATED");
    expect(log).toBeTruthy();
    expect(log?.entityType).toBe("Incident");
  });
});
