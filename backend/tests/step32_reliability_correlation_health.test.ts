/**
 * step32_reliability_correlation_health.test.ts
 *
 * Targeted regression tests for Phase 11 — Production Reliability:
 *  - Request correlation ID generation and propagation
 *  - Correlation ID returned in response header
 *  - Unexpected error sanitization (no stack traces, no SQL, no secrets)
 *  - Prisma/DB error sanitization
 *  - GET /health/live (liveness endpoint)
 *  - GET /health/ready (readiness endpoint — DB connected)
 *  - GET /health/ready — DB unavailable → 503, no credentials exposed
 *  - Existing business errors (400/401/403/404/409) are NOT converted to 500
 *  - No sensitive data leaked in any error response
 */

import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

// ── TOGGLABLE MOCK PRISMA — avoids module-singleton clobbering ────────────────
let simulateDbFailure = false;

class TogglableMockPrisma {
  // Called as tagged template: prismaClient.$queryRaw`SELECT 1`
  $queryRaw = Object.assign(
    async (_strings: TemplateStringsArray | any, ..._values: any[]): Promise<any> => {
      if (simulateDbFailure) throw new Error("ECONNREFUSED: db offline");
      return [{ "1": 1 }];
    },
    { unsafe: async (): Promise<any> => { if (simulateDbFailure) throw new Error("ECONNREFUSED"); return []; } }
  );
  auditLog      = { create: async () => ({}), findMany: async () => [], findFirst: async () => null };
  workerProfile = { findMany: async () => [], findUnique: async () => null };
  booking       = { findMany: async () => [], findUnique: async () => null, update: async () => null };
  payment       = { findMany: async () => [], findUnique: async () => null, update: async () => null };
  paymentRefund = { create: async () => ({}) };
  financialLedger = { findMany: async () => [], findFirst: async () => null, create: async () => ({}) };
  customerProfile = { findMany: async () => [], findUnique: async () => null };
  workerKycDocument = { findMany: async () => [], findUnique: async () => null, update: async () => null };
  service       = { findMany: async () => [], findUnique: async () => null, create: async () => ({}), update: async () => ({}) };
  user          = { findMany: async () => [], findUnique: async () => null };
  referral      = { findMany: async () => [], findUnique: async () => null };
  address       = { findMany: async () => [], findUnique: async () => null };
  $transaction  = async (fn: any) => fn(this);
}

let app: FastifyInstance;
let customerToken: string;

const customerId = uuid("s32-cust");

beforeAll(async () => {
  simulateDbFailure = false;
  const env = getEnv();
  const mockPrisma = new TogglableMockPrisma();
  app = await buildApp(mockPrisma as any);
  customerToken = signJwt({ userId: customerId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
});


// ── CORRELATION ID — GENERATION ───────────────────────────────────────────────
describe("Correlation ID — generation", () => {
  it("generates a server-side correlation ID when none is supplied", async () => {
    const res = await app.inject({ method: "GET", url: "/health" });
    const id = res.headers["x-request-id"];
    expect(id).toBeTruthy();
    expect(typeof id).toBe("string");
    expect((id as string).length).toBeGreaterThan(0);
  });

  it("different requests receive different correlation IDs", async () => {
    const r1 = await app.inject({ method: "GET", url: "/health" });
    const r2 = await app.inject({ method: "GET", url: "/health" });
    expect(r1.headers["x-request-id"]).not.toBe(r2.headers["x-request-id"]);
  });

  it("a client-supplied x-request-id is echoed back unchanged", async () => {
    const clientId = "client-trace-abc-9876";
    const res = await app.inject({
      method: "GET",
      url: "/health",
      headers: { "x-request-id": clientId }
    });
    expect(res.headers["x-request-id"]).toBe(clientId);
  });
});

// ── CORRELATION ID — ERROR RESPONSE PROPAGATION ───────────────────────────────
describe("Correlation ID — propagated into error responses", () => {
  it("404 response includes requestId matching x-request-id header", async () => {
    const res = await app.inject({ method: "GET", url: "/no/such/route" });
    expect(res.statusCode).toBe(404);
    const body = res.json();
    const headerId = res.headers["x-request-id"];
    expect(body.error.requestId).toBeTruthy();
    expect(body.error.requestId).toBe(headerId);
  });

  it("401 response includes requestId", async () => {
    const res = await app.inject({ method: "GET", url: "/api/v1/admin/dashboard" });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.requestId).toBeTruthy();
  });

  it("403 response includes requestId", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/dashboard",
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.requestId).toBeTruthy();
  });

  it("supplied x-request-id appears in error body requestId", async () => {
    const clientId = "trace-error-test-001";
    const res = await app.inject({
      method: "GET",
      url: "/no/such/route",
      headers: { "x-request-id": clientId }
    });
    expect(res.json().error.requestId).toBe(clientId);
  });
});

// ── UNEXPECTED ERROR SANITIZATION ────────────────────────────────────────────
describe("Unexpected error sanitization", () => {
  it("404 response exposes no stack trace, SQL, or internal paths", async () => {
    const res = await app.inject({ method: "GET", url: "/nonexistent" });
    const text = res.body;
    expect(text).not.toContain("at Object.");
    expect(text).not.toContain("at Module.");
    expect(text).not.toContain("Error: ");
    expect(text).not.toContain("node_modules");
    expect(text).not.toContain("SELECT");
    expect(text).not.toContain("prisma");
  });

  it("401 response does not leak JWT_SECRET or token internals", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/dashboard",
      headers: { authorization: "Bearer MALFORMED_TOKEN" }
    });
    expect(res.statusCode).toBe(401);
    const text = res.body;
    expect(text).not.toContain("JWT_SECRET");
    expect(text).not.toContain("super_secret");
    expect(text).not.toContain("JsonWebTokenError");
    expect(text).not.toContain("stack");
  });

  it("error response body is stable: success=false, error.code, error.message, error.requestId", async () => {
    const res = await app.inject({ method: "GET", url: "/no/route" });
    const body = res.json();
    expect(body.success).toBe(false);
    expect(body.error).toHaveProperty("code");
    expect(body.error).toHaveProperty("message");
    expect(body.error).toHaveProperty("requestId");
  });

  it("environment variables are never returned in any error response", async () => {
    const res = await app.inject({ method: "GET", url: "/api/v1/admin/dashboard" });
    const text = res.body;
    expect(text).not.toContain("DATABASE_URL");
    expect(text).not.toContain("RAZORPAY_KEY_SECRET");
    expect(text).not.toContain("RAZORPAY_WEBHOOK_SECRET");
    expect(text).not.toContain("JWT_SECRET");
    expect(text).not.toContain("REDIS_URL");
  });
});

// ── EXISTING BUSINESS ERRORS ARE NOT SWALLOWED ───────────────────────────────
describe("Existing business error compatibility", () => {
  it("intentional 401 (missing token) is preserved — not converted to 500", async () => {
    const res = await app.inject({ method: "GET", url: "/api/v1/admin/dashboard" });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("UNAUTHORIZED");
  });

  it("intentional 403 (wrong role) is preserved — not converted to 500", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/admin/dashboard",
      headers: { authorization: `Bearer ${customerToken}` }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe("FORBIDDEN");
  });

  it("intentional 404 (unknown route) is preserved — not converted to 500", async () => {
    const res = await app.inject({ method: "GET", url: "/api/v1/unknown/resource" });
    expect(res.statusCode).toBe(404);
    expect(res.json().error.code).toBe("NOT_FOUND");
  });
});

// ── LIVENESS: GET /health/live ────────────────────────────────────────────────
describe("GET /health/live (liveness)", () => {
  it("returns 200 with status=ok", async () => {
    const res = await app.inject({ method: "GET", url: "/health/live" });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.status).toBe("ok");
    expect(body.service).toBe("fixkaro-backend");
    expect(body.uptime).toBeTypeOf("number");
    expect(body.timestamp).toBeTruthy();
  });

  it("does not expose secrets or credentials", async () => {
    const res = await app.inject({ method: "GET", url: "/health/live" });
    const text = res.body;
    const forbidden = ["DATABASE_URL", "JWT_SECRET", "RAZORPAY", "password", "secret", "token"];
    for (const f of forbidden) {
      expect(text.toLowerCase()).not.toContain(f.toLowerCase());
    }
  });

  it("includes required security headers", async () => {
    const res = await app.inject({ method: "GET", url: "/health/live" });
    expect(res.headers["x-content-type-options"]).toBe("nosniff");
    expect(res.headers["x-frame-options"]).toBe("DENY");
    expect(res.headers["x-request-id"]).toBeTruthy();
  });
});

// ── LIVENESS: GET /health (original path still works) ─────────────────────────
describe("GET /health (primary liveness)", () => {
  it("returns 200 with status=ok", async () => {
    const res = await app.inject({ method: "GET", url: "/health" });
    expect(res.statusCode).toBe(200);
    expect(res.json().status).toBe("ok");
  });
});

// ── READINESS: GET /health/ready ──────────────────────────────────────────────
describe("GET /health/ready (readiness)", () => {
  it("returns 200 with status=ready when DB is healthy", async () => {
    simulateDbFailure = false;
    const res = await app.inject({ method: "GET", url: "/health/ready" });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.status).toBe("ready");
    expect(body.database).toBe("connected");
    expect(body.service).toBe("fixkaro-backend");
  });

  it("does NOT expose DATABASE_URL or credentials in ready response", async () => {
    simulateDbFailure = false;
    const res = await app.inject({ method: "GET", url: "/health/ready" });
    const text = res.body;
    expect(text).not.toContain("DATABASE_URL");
    expect(text).not.toContain("postgresql://");
    expect(text).not.toContain("password");
    expect(text).not.toContain("JWT_SECRET");
  });

  it("returns 503 with status=not_ready when DB is unavailable", async () => {
    simulateDbFailure = true;
    const res = await app.inject({ method: "GET", url: "/health/ready" });
    simulateDbFailure = false;
    expect(res.statusCode).toBe(503);
    const body = res.json();
    expect(body.status).toBe("not_ready");
    expect(body.database).toBeTruthy();
    expect(body.database).not.toContain("postgresql://");
    expect(res.body).not.toContain("DATABASE_URL");
  });

  it("503 not_ready response does not expose DB connection strings or passwords", async () => {
    simulateDbFailure = true;
    const res = await app.inject({ method: "GET", url: "/health/ready" });
    simulateDbFailure = false;
    const text = res.body;
    const forbidden = ["postgresql://", "DATABASE_URL", "password", "JWT_SECRET", "ECONNREFUSED"];
    for (const f of forbidden) {
      expect(text).not.toContain(f);
    }
  });
});

// ── READINESS: GET /ready (original path still works) ─────────────────────────
describe("GET /ready (primary readiness)", () => {
  it("healthy app returns 200", async () => {
    simulateDbFailure = false;
    const res = await app.inject({ method: "GET", url: "/ready" });
    expect(res.statusCode).toBe(200);
    expect(res.json().status).toBe("ready");
  });

  it("broken DB returns 503", async () => {
    simulateDbFailure = true;
    const res = await app.inject({ method: "GET", url: "/ready" });
    simulateDbFailure = false;
    expect(res.statusCode).toBe(503);
    expect(res.json().status).toBe("not_ready");
  });
});


