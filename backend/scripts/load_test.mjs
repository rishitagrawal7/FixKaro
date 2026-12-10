// FixKaro Load Test — Job Accept Race + Concurrent Bookings
// Requires: autocannon (npm install -g autocannon)
// Run: node backend/scripts/load_test.mjs
// Environment: local fixkaro_test_b (via app running on http://127.0.0.1:3000)

import autocannon from 'autocannon';
import { PrismaClient, UserRole } from '@prisma/client';
import dotenv from 'dotenv';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
dotenv.config({ path: path.join(__dirname, '..', '.env') });

const BASE_URL = process.env.LOAD_TEST_BASE_URL || 'http://127.0.0.1:3000';
const CONCURRENCY = 100;
const BOOKING_CONCURRENCY = 200;
const DURATION_SECONDS = 15;

const prisma = new PrismaClient();

// ─── Helpers ─────────────────────────────────────────────────────────────────
function signJwtSimple(payload, secret, expiresIn = 3600) {
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const exp = Math.floor(Date.now() / 1000) + expiresIn;
  const body = Buffer.from(JSON.stringify({ ...payload, exp, iss: 'fixkaro-auth', aud: 'fixkaro-api' })).toString('base64url');
  const sig = crypto.createHmac('sha256', secret).update(`${header}.${body}`).digest('base64url');
  return `${header}.${body}.${sig}`;
}

function run(opts) {
  return new Promise((resolve, reject) => {
    const instance = autocannon(opts, (err, result) => {
      if (err) return reject(err);
      resolve(result);
    });
    autocannon.track(instance, { renderProgressBar: true });
  });
}

async function main() {
  const jwtSecret = process.env.JWT_SECRET || 'dev_jwt_secret_min_32_chars_long_1234567890';
  const suffix = Date.now().toString().slice(-4);
  const pincode = '110001';

  // ─── Seed shared job (1 booking that all 100 workers try to accept) ──────
  console.log('\n=== PART 1: Job Accept Race (100 concurrent workers, 1 job) ===');

  const customerUser = await prisma.user.create({ data: { phone: `+91700${suffix}0001`, role: UserRole.CUSTOMER } });
  const customerProfile = await prisma.customerProfile.create({
    data: { userId: customerUser.id, fullName: 'Race Customer', referralCode: `RACE${suffix}` },
  });
  await prisma.serviceArea.upsert({
    where: { pincode },
    create: { pincode, cityName: 'Delhi', isServiceable: true, isExpressSupported: true },
    update: {},
  });
  const address = await prisma.address.create({
    data: { customerId: customerProfile.id, label: 'HOME', houseFlat: '1A', streetArea: 'Test Street', pincode, city: 'Delhi', state: 'Delhi' },
  });
  const cat = await prisma.serviceCategory.upsert({
    where: { slug: `race-cat-${suffix}` },
    create: { name: `Race Cat ${suffix}`, slug: `race-cat-${suffix}`, isActive: true },
    update: {},
  });
  const svc = await prisma.service.create({ data: { title: `Race Service ${suffix}`, categoryId: cat.id, basePricePaise: 49900n, durationMinutes: 60, isActive: true } });
  const booking = await prisma.booking.create({
    data: {
      bookingReference: `BK-RACE-${suffix}`,
      customerId: customerProfile.id,
      addressId: address.id,
      scheduledStartTime: new Date(Date.now() + 3600_000),
      scheduledEndTime: new Date(Date.now() + 7200_000),
      subtotalPaise: 49900n,
      totalPaise: 49900n,
      status: 'CONFIRMED',
    },
  });

  // Create 100 worker users + tokens
  const workerTokens = [];
  for (let i = 0; i < CONCURRENCY; i++) {
    const wu = await prisma.user.create({ data: { phone: `+91800${suffix}${String(i).padStart(3, '0')}`.slice(0, 15), role: UserRole.WORKER } });
    await prisma.workerProfile.create({ data: { userId: wu.id, fullName: `Race Worker ${i}`, verificationStatus: 'VERIFIED', isOnline: true, accountStatus: 'ACTIVE' } });
    workerTokens.push(signJwtSimple({ userId: wu.id, role: 'WORKER' }, jwtSecret));
  }

  // Fire 100 concurrent accept requests with per-request latency tracking
  const acceptUrl = `${BASE_URL}/api/v1/worker/jobs/${booking.id}/accept`;
  let winCount = 0, loseCount = 0, errorCount = 0;
  const acceptLatencies = [];
  const t0Accept = performance.now();
  const results = await Promise.allSettled(
    workerTokens.map(async token => {
      const s = performance.now();
      const r = await fetch(acceptUrl, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' },
      });
      const body = await r.json().catch(() => ({}));
      acceptLatencies.push(performance.now() - s);
      return { status: r.status, body };
    })
  );
  const acceptTotalMs = performance.now() - t0Accept;
  acceptLatencies.sort((a, b) => a - b);
  const pct = (arr, p) => arr.length ? arr[Math.min(arr.length - 1, Math.floor(arr.length * p))].toFixed(1) : '0';

  for (const r of results) {
    if (r.status === 'fulfilled') {
      if (r.value.status === 200) winCount++;
      else if (r.value.status === 409 || r.value.status === 400) loseCount++;
      else errorCount++;
    } else { errorCount++; }
  }

  const updatedBooking = await prisma.booking.findUnique({ where: { id: booking.id } });

  console.log(`\n--- Job Accept Race Results ---`);
  console.log(`Total workers attempted: ${CONCURRENCY}`);
  console.log(`Winners (200 OK):        ${winCount}  <- MUST BE EXACTLY 1`);
  console.log(`Losers  (409/400):       ${loseCount}`);
  console.log(`Errors  (other):         ${errorCount}`);
  console.log(`Wall time: ${acceptTotalMs.toFixed(1)}ms | p50: ${pct(acceptLatencies, 0.5)}ms | p95: ${pct(acceptLatencies, 0.95)}ms | p99: ${pct(acceptLatencies, 0.99)}ms`);
  console.log(`Booking final workerId:  ${updatedBooking?.workerId || 'null'}`);
  console.log(`Race-safe: ${winCount === 1 ? 'PASS — DB lock decided exactly 1 winner' : `FAIL — ${winCount} winners (expected 1)`}`);

  // ─── PART 2: Concurrent Booking Creation (200 customers) ──────────────────
  console.log('\n=== PART 2: Concurrent Booking Creation (200 customers) ===');
  const customerTokens = [];
  const customerProfileIds = [];
  for (let i = 0; i < BOOKING_CONCURRENCY; i++) {
    const cu = await prisma.user.create({ data: { phone: `+91900${suffix}${String(i).padStart(3, '0')}`.slice(0, 15), role: UserRole.CUSTOMER } });
    const cp = await prisma.customerProfile.create({ data: { userId: cu.id, fullName: `Bench Customer ${i}`, referralCode: `B${suffix}${String(i).padStart(3, '0')}` } });
    await prisma.address.create({ data: { customerId: cp.id, label: 'HOME', houseFlat: '2B', streetArea: 'Bench St', pincode, city: 'Delhi', state: 'Delhi' } });
    customerProfileIds.push(cp.id);
    customerTokens.push(signJwtSimple({ userId: cu.id, role: 'CUSTOMER' }, jwtSecret));
  }

  const addressesByCustomer = await prisma.address.findMany({ where: { customerId: { in: customerProfileIds } } });
  const addrMap = new Map(addressesByCustomer.map(a => [a.customerId, a.id]));

  const bookingLatencies = [];
  const t0Book = performance.now();
  const bookingResults = await Promise.allSettled(
    customerTokens.map(async (token, i) => {
      const customerId = customerProfileIds[i];
      const addressId = addrMap.get(customerId);
      const s = performance.now();
      const r = await fetch(`${BASE_URL}/api/v1/bookings`, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          items: [{ serviceId: svc.id, quantity: 1 }],
          addressId,
          scheduledStartTime: new Date(Date.now() + 86400_000).toISOString(),
        }),
      });
      const body = await r.json().catch(() => ({}));
      bookingLatencies.push(performance.now() - s);
      return { status: r.status, body };
    })
  );
  const bookTotalMs = performance.now() - t0Book;
  bookingLatencies.sort((a, b) => a - b);

  let bOk = 0, bFail = 0;
  for (const r of bookingResults) {
    if (r.status === 'fulfilled' && (r.value.status === 200 || r.value.status === 201)) bOk++;
    else bFail++;
  }

  const dbBookingCount = await prisma.booking.count({ where: { customerId: { in: customerProfileIds } } });

  console.log(`\n--- Concurrent Booking Creation Results ---`);
  console.log(`Total requests:          ${BOOKING_CONCURRENCY}`);
  console.log(`Succeeded (2xx):         ${bOk}`);
  console.log(`Failed (non-2xx/error):  ${bFail}`);
  console.log(`DB row count:            ${dbBookingCount}  <- MUST equal ${bOk} (no duplicates)`);
  console.log(`Wall time: ${bookTotalMs.toFixed(1)}ms | p50: ${pct(bookingLatencies, 0.5)}ms | p95: ${pct(bookingLatencies, 0.95)}ms | p99: ${pct(bookingLatencies, 0.99)}ms`);
  console.log(`No-duplicate check: ${dbBookingCount === bOk ? 'PASS' : `FAIL — DB rows (${dbBookingCount}) != successes (${bOk})`}`);

  // ─── Latency summary (via autocannon throughput probe) ────────────────────
  console.log('\n=== PART 3: Accept Endpoint Latency Profile (health probe) ===');
  const latResult = await run({
    url: `${BASE_URL}/health`,
    connections: 50,
    duration: 10,
    headers: { 'Authorization': `Bearer ${workerTokens[0]}` },
  });
  console.log(`\n--- Latency (via /health, 50 conn, 10s) ---`);
  console.log(`Requests/sec:  ${latResult.requests.average.toFixed(0)}`);
  console.log(`Latency p50:   ${latResult.latency.p50}ms`);
  console.log(`Latency p95:   ${latResult.latency.p95}ms`);
  console.log(`Latency p99:   ${latResult.latency.p99}ms`);
  console.log(`Errors:        ${latResult.errors}`);

  await prisma.$disconnect();
}

main().catch(async e => {
  console.error('Load test failed:', e.message);
  await prisma.$disconnect();
  process.exit(1);
});
