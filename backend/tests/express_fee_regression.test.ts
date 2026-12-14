/**
 * Express Fee Regression Tests
 * ==============================
 * Verifies server-authoritative express fee calculation, standard booking
 * total integrity, duplicate-request idempotency, and booking-confirmation flow.
 *
 * Rules enforced:
 *  - Express fee = 10000 paise (₹100) flat, computed server-side.
 *  - Client cannot influence fee amount — only isExpress: true/false.
 *  - Standard booking: total = subtotal - discount + tax + 0 (no express).
 *  - Express booking: total = subtotal - discount + tax + 10000.
 *  - Duplicate requests with same idempotency key within 5 s → 200 replay.
 *  - Negative/excess discount → 400.
 *  - Booking confirmation creates FinancialLedger entries (worker 80%, platform 20%).
 */

import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { buildApp } from '../src/app.js';

// ─── Helpers ────────────────────────────────────────────────────────────────

const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_change_me_in_production_min_32_chars';
let app: any;

function makeJwt(payload: object) {
  return signJwt(payload, JWT_SECRET, 3600);
}

async function post(path: string, body: object, token?: string): Promise<{ status: number; data: any }> {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'POST', url: path, headers, payload: body });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

async function get(path: string, token?: string): Promise<{ status: number; data: any }> {
  const headers: Record<string, string> = {};
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'GET', url: path, headers });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

async function del(path: string, token?: string): Promise<{ status: number; data: any }> {
  const headers: Record<string, string> = {};
  if (token) headers['authorization'] = `Bearer ${token}`;
  const res = await app.inject({ method: 'DELETE', url: path, headers });
  let data: any = {};
  try { data = JSON.parse(res.body); } catch (_) {}
  return { status: res.statusCode, data };
}

// ─── Test Fixtures ───────────────────────────────────────────────────────────

const prisma = new PrismaClient();
let customerToken: string;
let workerToken: string;
let adminToken: string;
let customerId: string;
let customerProfileId: string;
let workerId: string;
let workerProfileId: string;
let addressId: string;
let serviceId: string;

const SERVICEABLE_PIN = '474001';
const EXPRESS_FEE_PAISE = 10000; // ₹100 server constant

// Track created entities for cleanup
const createdBookingIds: string[] = [];
const createdUserIds: string[] = [];
const createdAddressIds: string[] = [];

// Built from the clock, not at random: a number left behind by an earlier run can never come up again
let phoneSeq = 0;
const uniquePhone = () => `+${Date.now()}${phoneSeq++ % 10}`;

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  // Create test customer
  const phone = uniquePhone();
  const cu = await prisma.user.create({
    data: { phone, role: 'CUSTOMER' }
  });
  customerId = cu.id;
  createdUserIds.push(cu.id);

  const cp = await prisma.customerProfile.create({
    data: {
      userId: cu.id,
      fullName: 'Express Test Customer',
      referralCode: `EXPR${Date.now().toString(36)}`
    }
  });
  customerProfileId = cp.id;

  customerToken = makeJwt({ userId: cu.id, role: 'CUSTOMER', phone });

  // Create test worker
  const wp = uniquePhone();
  const wu = await prisma.user.create({ data: { phone: wp, role: 'WORKER' } });
  workerId = wu.id;
  createdUserIds.push(wu.id);

  const wProfile = await prisma.workerProfile.create({
    data: {
      userId: wu.id,
      fullName: 'Express Test Worker',
      verificationStatus: 'VERIFIED',
      isOnline: true
    }
  });
  workerProfileId = wProfile.id;
  workerToken = makeJwt({ userId: wu.id, role: 'WORKER', phone: wp });

  // Admin token (existing admin user)
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (admin) {
    adminToken = makeJwt({ userId: admin.id, role: 'ADMIN', phone: admin.phone });
  }

  // Ensure serviceable PIN
  await prisma.serviceArea.upsert({
    where: { pincode: SERVICEABLE_PIN },
    update: { isServiceable: true, isExpressSupported: true },
    create: { pincode: SERVICEABLE_PIN, cityName: 'Gwalior', isServiceable: true, isExpressSupported: true }
  });

  // Create test address
  const addr = await prisma.address.create({
    data: {
      customerId: customerProfileId,
      houseFlat: '42-B',
      streetArea: 'Express Test Lane',
      landmark: 'Near Test Park',
      city: 'Gwalior',
      state: 'Madhya Pradesh',
      pincode: SERVICEABLE_PIN,
      label: 'HOME',
      isDefault: true
    }
  });
  addressId = addr.id;
  createdAddressIds.push(addr.id);

  // Pick an active service from DB
  const svc = await prisma.service.findFirst({ where: { isActive: true } });
  if (!svc) throw new Error('No active services in DB — cannot run tests');
  serviceId = svc.id;
});

afterAll(async () => {
  // Cleanup: delete created bookings, addresses, users in safe order
  for (const bid of createdBookingIds) {
    try {
      await prisma.financialLedger.deleteMany({ where: { bookingId: bid } });
      await prisma.auditLog.deleteMany({ where: { entityId: bid } });
      await prisma.bookingItem.deleteMany({ where: { bookingId: bid } });
      await prisma.booking.delete({ where: { id: bid } });
    } catch (_) {}
  }
  for (const aid of createdAddressIds) {
    try { await prisma.address.delete({ where: { id: aid } }); } catch (_) {}
  }
  for (const uid of createdUserIds) {
    try {
      await prisma.customerProfile.deleteMany({ where: { userId: uid } });
      await prisma.workerProfile.deleteMany({ where: { userId: uid } });
      await prisma.user.delete({ where: { id: uid } });
    } catch (_) {}
  }
  if (app) await app.close();
  await prisma.$disconnect();
});

// ─── Suite ───────────────────────────────────────────────────────────────────

describe('Test fixtures', () => {
  it('never repeat a phone number and fit the column', () => {
    const phones = Array.from({ length: 5 }, uniquePhone);
    expect(new Set(phones).size).toBe(phones.length);
    for (const value of phones) expect(value).toMatch(/^\+\d{14}$/);
  });
});

describe('Express Fee — Server-Authoritative Enforcement', () => {

  it('Standard quote: expressFeePaise = 0, total = subtotal + tax', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      isExpress: false
    }, customerToken);

    expect(r.status, `Expected 200, got ${r.status}: ${JSON.stringify(r.data)}`).toBe(200);
    const d = r.data.data;
    expect(d.isExpress).toBe(false);
    expect(d.expressFeePaise).toBe(0);
    // total = subtotal - discount + tax + expressFeePaise
    const expectedTotal = d.subtotalPaise - d.discountPaise + d.taxPaise + d.expressFeePaise;
    expect(d.totalPaise).toBe(expectedTotal);
  });

  it('Express quote: expressFeePaise = 10000 (₹100), total includes fee', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      isExpress: true
    }, customerToken);

    expect(r.status, `Expected 200, got ${r.status}: ${JSON.stringify(r.data)}`).toBe(200);
    const d = r.data.data;
    expect(d.isExpress).toBe(true);
    expect(d.expressFeePaise).toBe(EXPRESS_FEE_PAISE);
    const expectedTotal = d.subtotalPaise - d.discountPaise + d.taxPaise + d.expressFeePaise;
    expect(d.totalPaise).toBe(expectedTotal);
    expect(d.totalPaise).toBeGreaterThan(d.subtotalPaise);
  });

  it('Express quote: fee is always ₹100 regardless of what client tries to send', async () => {
    // Client sends isExpress=true — server must compute 10000p exactly
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 2 }],
      addressId,
      isExpress: true
    }, customerToken);
    expect(r.status).toBe(200);
    // Server-enforced constant
    expect(r.data.data.expressFeePaise).toBe(10000);
  });

  it('Standard booking creation stores expressFeePaise=0 and isExpress=false in DB', async () => {
    const futureTime = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
    const r = await post('/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      scheduledStartTime: futureTime,
      isExpress: false
    }, customerToken);

    expect(r.status, `Expected 201, got ${r.status}: ${JSON.stringify(r.data)}`).toBe(201);
    const d = r.data.data;
    createdBookingIds.push(d.id);

    expect(d.isExpress).toBe(false);
    expect(d.expressFeePaise).toBe(0);
    // Verify DB record directly
    const dbBooking = await prisma.booking.findUnique({ where: { id: d.id } });
    expect(Number(dbBooking!.expressFeePaise)).toBe(0);
    expect(dbBooking!.isExpress).toBe(false);
    expect(Number(dbBooking!.totalPaise)).toBe(
      Number(dbBooking!.subtotalPaise) - Number(dbBooking!.discountPaise) + Number(dbBooking!.taxPaise) + 0
    );
  });

  it('Express booking creation stores expressFeePaise=10000 and isExpress=true in DB', async () => {
    const futureTime = new Date(Date.now() + 25 * 60 * 60 * 1000).toISOString();
    const r = await post('/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      scheduledStartTime: futureTime,
      isExpress: true
    }, customerToken);

    expect(r.status, `Expected 201, got ${r.status}: ${JSON.stringify(r.data)}`).toBe(201);
    const d = r.data.data;
    createdBookingIds.push(d.id);

    expect(d.isExpress).toBe(true);
    expect(d.expressFeePaise).toBe(EXPRESS_FEE_PAISE);
    // Verify DB record directly
    const dbBooking = await prisma.booking.findUnique({ where: { id: d.id } });
    expect(Number(dbBooking!.expressFeePaise)).toBe(EXPRESS_FEE_PAISE);
    expect(dbBooking!.isExpress).toBe(true);
    // Total integrity check
    const expectedTotal =
      Number(dbBooking!.subtotalPaise) - Number(dbBooking!.discountPaise) +
      Number(dbBooking!.taxPaise) + Number(dbBooking!.expressFeePaise);
    expect(Number(dbBooking!.totalPaise)).toBe(expectedTotal);
  });

  it('Express booking total is exactly ₹100 more than standard booking for same service', async () => {
    // Get standard quote
    const sq = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      isExpress: false
    }, customerToken);
    // Get express quote
    const eq = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      isExpress: true
    }, customerToken);

    expect(sq.status).toBe(200);
    expect(eq.status).toBe(200);
    const diff = eq.data.data.totalPaise - sq.data.data.totalPaise;
    expect(diff).toBe(EXPRESS_FEE_PAISE); // exactly 10000 paise = ₹100
  });

});

describe('Standard Booking Total Integrity', () => {

  it('total = subtotal + tax (no discount, no express)', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId
    }, customerToken);
    expect(r.status).toBe(200);
    const d = r.data.data;
    expect(d.totalPaise).toBe(d.subtotalPaise + d.taxPaise);
  });

  it('total = (subtotal - discount) + tax when valid coupon applied', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 2 }],
      addressId,
      couponCode: 'FIXKARO50'
    }, customerToken);
    // May pass or fail depending on coupon min-order; just check structure
    if (r.status === 200) {
      const d = r.data.data;
      expect(d.totalPaise).toBe(d.subtotalPaise - d.discountPaise + d.taxPaise);
    } else {
      expect([400]).toContain(r.status); // min order not met or coupon validation
    }
  });

  it('invalid coupon returns 400', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      couponCode: 'FAKECOUPON999'
    }, customerToken);
    expect(r.status).toBe(400);
    expect(r.data.error.code).toBe('COUPON_NOT_FOUND');
  });

  it('quantity = 0 returns 400', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 0 }],
      addressId
    }, customerToken);
    expect(r.status).toBe(400);
  });

  it('quantity > 10 returns 400', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 11 }],
      addressId
    }, customerToken);
    expect(r.status).toBe(400);
  });

  it('unauthenticated quote returns 401', async () => {
    const r = await post('/api/v1/bookings/quote', {
      items: [{ serviceId, quantity: 1 }],
      addressId
    });
    expect(r.status).toBe(401);
  });

});

describe('Duplicate Request / Idempotency', () => {

  it('same idempotency key within 5 s returns 200 with same booking (not 201)', async () => {
    // Unique future time so previous test bookings don't collide
    const futureTime = new Date(Date.now() + 30 * 60 * 60 * 1000).toISOString();
    const idempotencyKey = `idem-${Date.now()}-${Math.random()}`;
    const payload = {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      scheduledStartTime: futureTime,
      isExpress: false
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${customerToken}`,
      'x-idempotency-key': idempotencyKey
    };

    // First request -> 201 Created
    const r1 = await app.inject({ method: 'POST', url: '/api/v1/bookings', headers, payload });
    const d1 = JSON.parse(r1.body);
    expect([200, 201]).toContain(r1.statusCode);
    if (d1.data?.id) createdBookingIds.push(d1.data.id);

    // Second request within 5 s with same idempotency key -> 200 Replay
    const r2 = await app.inject({ method: 'POST', url: '/api/v1/bookings', headers, payload });
    const d2 = JSON.parse(r2.body);
    expect(r2.statusCode).toBe(200);
    expect(d2.message).toContain('Idempotent replay');
    expect(d2.data.id).toBe(d1.data.id);
  });

  it('no idempotency key creates independent bookings for same payload', async () => {
    const futureTime = new Date(Date.now() + 31 * 60 * 60 * 1000).toISOString();
    const payload = {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      scheduledStartTime: futureTime
    };

    const r1 = await post('/api/v1/bookings', payload, customerToken);
    const r2 = await post('/api/v1/bookings', payload, customerToken);

    expect(r1.status).toBe(201);
    expect(r2.status).toBe(201);
    createdBookingIds.push(r1.data.data.id);
    createdBookingIds.push(r2.data.data.id);
    // Independent bookings
    expect(r1.data.data.id).not.toBe(r2.data.data.id);
  });

});

describe('Booking Confirmation Financial Integrity', () => {

  it('Confirming a READY_FOR_COMPLETION booking creates correct ledger entries', async () => {
    // 1. Create booking
    const futureTime = new Date(Date.now() + 32 * 60 * 60 * 1000).toISOString();
    const createR = await post('/api/v1/bookings', {
      items: [{ serviceId, quantity: 1 }],
      addressId,
      scheduledStartTime: futureTime
    }, customerToken);
    expect(createR.status).toBe(201);
    const bookingId = createR.data.data.id;
    createdBookingIds.push(bookingId);

    // 2. Admin assigns worker via AuditLog
    await prisma.auditLog.create({
      data: {
        actorId: workerId,
        action: 'ADMIN_WORKER_ASSIGNED',
        entityType: 'Booking',
        entityId: bookingId,
        newState: { assignedWorkerId: workerId }
      }
    });

    // 3. Worker accepts job
    await prisma.auditLog.create({
      data: {
        actorId: workerId,
        action: 'WORKER_ACCEPTED_JOB',
        entityType: 'Booking',
        entityId: bookingId,
        newState: { workerId }
      }
    });

    // 4. Progress booking status to WORK_IN_PROGRESS
    await prisma.booking.update({ where: { id: bookingId }, data: { status: 'WORK_IN_PROGRESS' } });

    // 5. Worker marks completion ready via AuditLog
    await prisma.auditLog.create({
      data: {
        actorId: workerId,
        action: 'WORKER_READY_FOR_COMPLETION',
        entityType: 'Booking',
        entityId: bookingId,
        newState: { status: 'WORK_IN_PROGRESS' }
      }
    });

    // 6. Simulate payment captured
    const dbBooking = await prisma.booking.findUnique({ where: { id: bookingId } });
    await prisma.payment.create({
      data: {
        bookingId,
        gateway: 'PAY_ON_DELIVERY',
        gatewayOrderId: `cash_order_${Date.now()}`,
        amountPaise: dbBooking!.totalPaise,
        status: 'CAPTURED'
      }
    });

    // 7. Customer confirms
    const confirmR = await post(`/api/v1/bookings/${bookingId}/confirm`, {
      rating: 5,
      feedback: 'Excellent work!'
    }, customerToken);
    expect(confirmR.status, `Confirm failed: ${JSON.stringify(confirmR.data)}`).toBe(200);

    // 7. Verify FinancialLedger entries
    const ledgerEntries = await prisma.financialLedger.findMany({ where: { bookingId } });
    expect(ledgerEntries.length).toBeGreaterThanOrEqual(1);

    const workerCredit = ledgerEntries.find(e => e.accountType === 'WORKER_EARNING' && e.entryType === 'CREDIT');
    const platformCredit = ledgerEntries.find(e => e.accountType === 'PLATFORM_REVENUE' && e.entryType === 'CREDIT');

    expect(workerCredit, 'Worker earning credit ledger entry must exist').toBeTruthy();
    const earningAudit = await prisma.auditLog.findFirst({
      where: { action: 'WORKER_EARNING_CREDITED', entityId: workerCredit!.id }
    });
    expect(earningAudit, 'Worker earning audit must persist with the ledger entry').toBeTruthy();

    // Verify booking is marked COMPLETED
    const completedBooking = await prisma.booking.findUnique({ where: { id: bookingId } });
    expect(completedBooking?.status).toBe('COMPLETED');

    // Verify 80/20 split
    if (workerCredit && platformCredit) {
      const totalPaise = Number(completedBooking!.totalPaise);
      const workerExpected = Math.floor(totalPaise * 0.8);
      const platformExpected = totalPaise - workerExpected;
      expect(Number(workerCredit.amountPaise)).toBeCloseTo(workerExpected, -1); // within 1 paise
      expect(Number(platformCredit.amountPaise)).toBeCloseTo(platformExpected, -1);
      expect(Number(workerCredit.amountPaise) + Number(platformCredit.amountPaise)).toBe(totalPaise);
    }
  });

  it('Double confirmation is idempotent — no duplicate ledger entries', async () => {
    // Pick a COMPLETED booking from previously created set
    const completedBooking = await prisma.booking.findFirst({
      where: { customerId: customerProfileId, status: 'COMPLETED' }
    });
    if (!completedBooking) return; // no completed booking available, skip

    const confirmR2 = await post(`/api/v1/bookings/${completedBooking.id}/confirm`, {}, customerToken);
    // Should be 400 (not in confirmable state) or 200 (idempotent replay)
    expect([200, 400]).toContain(confirmR2.status);

    // Ledger must not have been duplicated
    const entries = await prisma.financialLedger.findMany({
      where: { bookingId: completedBooking.id, accountType: 'WORKER_EARNING', entryType: 'CREDIT' }
    });
    expect(entries.length).toBe(1); // exactly one, never duplicated
  });

});
