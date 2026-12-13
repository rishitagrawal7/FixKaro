import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawn, execSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '../..');
const backendDir = path.join(repoRoot, 'backend');

const require = createRequire(path.join(backendDir, 'package.json'));
const autocannon = require('autocannon');
const { PrismaClient } = require('@prisma/client');

function signHs256Jwt(payload, secret, expiresInSeconds = 3600) {
  const now = Math.floor(Date.now() / 1000);
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const body = Buffer.from(JSON.stringify({
    iss: 'fixkaro-auth',
    aud: 'fixkaro-api',
    ...payload,
    sub: payload.userId,
    iat: now,
    exp: now + expiresInSeconds,
  })).toString('base64url');
  const sig = crypto.createHmac('sha256', secret).update(`${header}.${body}`).digest('base64url');
  return `${header}.${body}.${sig}`;
}

function loadEnvFile(filePath) {
  if (!fs.existsSync(filePath)) return;
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq === -1) continue;
    const key = trimmed.slice(0, eq).trim();
    let val = trimmed.slice(eq + 1).trim();
    if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
      val = val.slice(1, -1);
    }
    if (!process.env[key]) process.env[key] = val;
  }
}

loadEnvFile(path.join(backendDir, '.env.test'));
loadEnvFile(path.join(backendDir, '.env'));

const ALLOWED_LOAD_DBS = new Set(['fixkaro_test_load', 'fixkaro_test', 'fixkaro_ci']);
const rawDbUrl = process.env.DATABASE_URL || '';
const dbNameMatch = rawDbUrl.match(/\/([^/?]+)(?:\?|$)/);
const dbName = dbNameMatch ? dbNameMatch[1] : '';
if (!ALLOWED_LOAD_DBS.has(dbName)) {
  console.error(`REFUSING TO RUN: DATABASE_URL points to '${dbName}', expected one of ${[...ALLOWED_LOAD_DBS].join(', ')}`);
  process.exit(1);
}

const POOL_SIZE = Number(process.env.POOL_SIZE || 40);
function withPoolParams(url) {
  const sep = url.includes('?') ? '&' : '?';
  const params = [];
  if (!url.includes('connection_limit=')) params.push(`connection_limit=${POOL_SIZE}`);
  if (!url.includes('pool_timeout=')) params.push('pool_timeout=30');
  return params.length ? `${url}${sep}${params.join('&')}` : url;
}

const pooledDbUrl = withPoolParams(rawDbUrl);
process.env.DATABASE_URL = pooledDbUrl;

const PORT = Number(process.env.LOAD_PORT || 4010);
const BASE_URL = `http://127.0.0.1:${PORT}`;
const DURATION_SECONDS = Number(process.env.DURATION_SECONDS || 600);
const CUSTOMER_CONNS = Number(process.env.CUSTOMER_CONNS || 200);
const WORKER_CONNS = Number(process.env.WORKER_CONNS || 50);
const ADMIN_CONNS = Number(process.env.ADMIN_CONNS || 10);

const prisma = new PrismaClient({ datasources: { db: { url: pooledDbUrl } } });

async function waitForReady(url, timeoutMs = 30000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${url}/ready`);
      if (res.status === 200) return true;
    } catch {}
    await new Promise((r) => setTimeout(r, 400));
  }
  throw new Error(`Backend did not become ready at ${url}/ready within ${timeoutMs}ms`);
}

async function seedLoadActors() {
  console.log('[load] Seeding/verifying 200 customers, 50 workers, 10 admins, and sample bookings...');
  const service = await prisma.service.findFirst({ where: { isActive: true } });
  if (!service) {
    throw new Error('No active Service found in DB. Run prisma/seed_demo.ts first.');
  }

  const customerTokens = [];
  const addressIds = [];
  const customerPhones = [];

  for (let i = 1; i <= 200; i++) {
    const phone = `+91999910${String(i).padStart(4, '0')}`;
    customerPhones.push(phone);
    const user = await prisma.user.upsert({
      where: { phone },
      update: { isActive: true, role: 'CUSTOMER' },
      create: { phone, role: 'CUSTOMER', isActive: true },
    });
    const cp = await prisma.customerProfile.upsert({
      where: { userId: user.id },
      update: {},
      create: { userId: user.id, fullName: `Load Customer ${i}`, referralCode: `LC${String(i).padStart(4, '0')}` },
    });
    let addr = await prisma.address.findFirst({ where: { customerId: cp.id } });
    if (!addr) {
      addr = await prisma.address.create({
        data: {
          customerId: cp.id,
          label: 'HOME',
          houseFlat: `${i}A`,
          streetArea: 'City Center',
          city: 'Gwalior',
          state: 'MP',
          pincode: '474001',
          latitude: 26.2183,
          longitude: 78.1828,
        },
      });
    }
    addressIds.push(addr.id);
  }

  const workerPhones = [];
  for (let i = 1; i <= 50; i++) {
    const phone = `+91999920${String(i).padStart(4, '0')}`;
    workerPhones.push(phone);
    const user = await prisma.user.upsert({
      where: { phone },
      update: { isActive: true, role: 'WORKER' },
      create: { phone, role: 'WORKER', isActive: true },
    });
    const wp = await prisma.workerProfile.upsert({
      where: { userId: user.id },
      update: { isOnline: true, verificationStatus: 'VERIFIED', accountStatus: 'ACTIVE', maxConcurrentJobs: 10 },
      create: {
        userId: user.id,
        fullName: `Load Worker ${i}`,
        verificationStatus: 'VERIFIED',
        isOnline: true,
        accountStatus: 'ACTIVE',
        isTestAccount: true,
        maxConcurrentJobs: 10,
        city: 'Gwalior',
        pincode: '474001',
      },
    });
  }

  const adminUserIds = [];
  for (let i = 1; i <= 10; i++) {
    const phone = `+91999930${String(i).padStart(4, '0')}`;
    const u = await prisma.user.upsert({
      where: { phone },
      update: { isActive: true, role: 'ADMIN' },
      create: {
        phone,
        role: 'ADMIN',
        isActive: true,
      },
    });
    adminUserIds.push(u.id);
  }

  // Create 30 confirmed unassigned bookings for tracking + worker eligible/accept
  const firstCustomer = await prisma.customerProfile.findFirst({ where: { user: { phone: customerPhones[0] } } });
  const trackingBookingIds = [];
  const existingPool = await prisma.booking.findMany({
    where: { bookingReference: { startsWith: 'LOADPOOL-' }, status: 'CONFIRMED' },
    take: 30,
    select: { id: true },
  });
  for (const b of existingPool) trackingBookingIds.push(b.id);
  const toCreate = Math.max(0, 30 - trackingBookingIds.length);
  for (let i = 0; i < toCreate; i++) {
    const b = await prisma.booking.create({
      data: {
        bookingReference: `LOADPOOL-${Date.now().toString().slice(-6)}-${i}`,
        customerId: firstCustomer.id,
        addressId: addressIds[0],
        status: 'CONFIRMED',
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
        subtotalPaise: BigInt(service.basePricePaise || 49900),
        totalPaise: BigInt(service.basePricePaise || 49900),
        isTestBooking: true,
      },
    });
    trackingBookingIds.push(b.id);
  }

  return { serviceId: service.id, customerPhones, addressIds, workerPhones, adminUserIds, trackingBookingIds };
}

async function loginPhone(phone) {
  await fetch(`${BASE_URL}/api/v1/auth/request-otp`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ phone }),
  });
  let otp = '000000';
  const otpRes = await fetch(`${BASE_URL}/dev/otp?phone=${encodeURIComponent(phone)}`);
  if (otpRes.ok) {
    const otpJson = await otpRes.json();
    if (otpJson?.data?.otp) otp = otpJson.data.otp;
  }
  const res = await fetch(`${BASE_URL}/api/v1/auth/verify-otp`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ phone, otp }),
  });
  const json = await res.json();
  const token = json?.data?.tokens?.accessToken || json?.data?.accessToken;
  if (!res.ok || !token) {
    throw new Error(`Failed login for ${phone}: ${res.status} ${JSON.stringify(json)}`);
  }
  return token;
}

function getProcessRssMb(pid) {
  try {
    if (process.platform === 'win32') {
      const out = execSync(
        `powershell -NoProfile -Command "(Get-Process -Id ${pid} -ErrorAction SilentlyContinue).WorkingSet64"`,
        { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }
      ).trim();
      const bytes = Number(out);
      return Number.isFinite(bytes) && bytes > 0 ? +(bytes / (1024 * 1024)).toFixed(1) : null;
    }
    const statm = fs.readFileSync(`/proc/${pid}/statm`, 'utf8').split(' ');
    return +((Number(statm[1]) * 4096) / (1024 * 1024)).toFixed(1);
  } catch {
    return null;
  }
}

function runAutocannon(opts) {
  return new Promise((resolve, reject) => {
    const inst = autocannon(opts, (err, res) => {
      if (err) reject(err);
      else resolve(res);
    });
  });
}

function summarizeResult(name, res) {
  const total = res.requests.total;
  const non2xx = res.non2xx || 0;
  const errors = res.errors || 0;
  const timeouts = res.timeouts || 0;
  const statusCodes = res.statusCodeStats || {};
  const err5xx = Object.entries(statusCodes)
    .filter(([code]) => Number(code) >= 500)
    .reduce((acc, [, info]) => acc + (info.count || 0), 0);
  const errRatePct = total > 0 ? +(((errors + timeouts + err5xx) / total) * 100).toFixed(3) : 0;
  return {
    scenario: name,
    connections: res.connections,
    durationSec: res.duration,
    requestsTotal: total,
    rpsAvg: res.requests.average,
    p50Ms: res.latency.p50,
    p95Ms: res.latency.p95 ?? res.latency.p97_5,
    p99Ms: res.latency.p99,
    non2xx,
    err5xx,
    networkErrors: errors + timeouts,
    serverErrorRatePct: errRatePct,
    statusCodeStats: statusCodes,
  };
}

async function analyzeCoreQueries(seed) {
  console.log('\n[load] Running EXPLAIN (ANALYZE, BUFFERS) on core scenario queries...');
  const queries = [
    {
      name: 'GET /services (active services)',
      sql: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT id, title, category_id, base_price_paise FROM services WHERE is_active = true ORDER BY title ASC`,
    },
    {
      name: 'GET /bookings/:id/tracking',
      sql: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT b.id, b.status, b.worker_id, a.latitude, a.longitude FROM bookings b JOIN addresses a ON a.id = b.address_id WHERE b.id = '${seed.trackingBookingIds[0]}'::uuid`,
    },
    {
      name: 'GET /worker/jobs/eligible (open confirmed bookings)',
      sql: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT b.id, b.status, b.scheduled_start_time FROM bookings b WHERE b.status IN ('CONFIRMED', 'ASSIGNING_WORKER') AND b.worker_id IS NULL ORDER BY b.created_at DESC LIMIT 50`,
    },
    {
      name: 'GET /admin/today (today bookings + stats)',
      sql: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT status, COUNT(*) FROM bookings WHERE scheduled_start_time >= CURRENT_DATE AND scheduled_start_time < CURRENT_DATE + INTERVAL '1 day' GROUP BY status`,
    },
    {
      name: 'POST /auth/verify-otp (user + active otp lookup)',
      sql: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT u.id, u.role FROM users u WHERE u.phone = '${seed.customerPhones[0]}' LIMIT 1`,
    },
  ];

  const timings = [];
  for (const q of queries) {
    const raw = await prisma.$queryRawUnsafe(q.sql);
    const plan = raw?.[0]?.['QUERY PLAN']?.[0];
    timings.push({
      query: q.name,
      executionTimeMs: +(plan?.['Execution Time'] ?? 0).toFixed(2),
      planningTimeMs: +(plan?.['Planning Time'] ?? 0).toFixed(2),
    });
  }
  timings.sort((a, b) => b.executionTimeMs - a.executionTimeMs);
  return timings;
}

async function main() {
  const distServer = path.join(backendDir, 'dist', 'server.js');
  if (!fs.existsSync(distServer)) {
    throw new Error(`Missing ${distServer}. Run 'npm run build' in backend/ first.`);
  }

  console.log(`[load] Starting backend on ${BASE_URL} (DURATION=${DURATION_SECONDS}s, C=${CUSTOMER_CONNS}, W=${WORKER_CONNS}, A=${ADMIN_CONNS})...`);
  const backendProc = spawn(
    process.execPath,
    [path.join(__dirname, 'start_backend.mjs')],
    {
    cwd: backendDir,
    env: {
      ...process.env,
      NODE_ENV: 'test',
      LOAD_PORT: String(PORT),
      DEV_SKIP_OTP: 'true',
      TEST_RATE_LIMIT_MULTIPLIER: '100000',
      TEST_DISABLE_OTP_COOLDOWN: 'true',
      LOG_LEVEL: 'error',
      DATABASE_URL: pooledDbUrl,
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  let backendStderr = '';
  backendProc.stderr.on('data', (d) => { backendStderr += d.toString(); });

  try {
    await waitForReady(BASE_URL, 30000);
    const seed = await seedLoadActors();

    console.log('[load] Authenticating customer/worker/admin tokens...');
    const customerTokens = [];
    for (let i = 0; i < 40; i++) customerTokens.push(await loginPhone(seed.customerPhones[i]));
    const workerTokens = [];
    for (let i = 0; i < 50; i++) workerTokens.push(await loginPhone(seed.workerPhones[i]));
    const jwtSecret = process.env.JWT_SECRET;
    const adminTokens = seed.adminUserIds.map((userId) =>
      signHs256Jwt({ userId, role: 'ADMIN' }, jwtSecret, 3600)
    );

    const samples = [];
    const sampler = setInterval(async () => {
      try {
        const rows = await prisma.$queryRaw`
          SELECT state, COUNT(*)::int AS cnt
          FROM pg_stat_activity
          WHERE datname = ${dbName}
          GROUP BY state
        `;
        const rssMb = getProcessRssMb(backendProc.pid);
        samples.push({ ts: new Date().toISOString(), dbConns: rows, rssMb });
      } catch {}
    }, 15000);

    const startSchedule = new Date(Date.now() + 86400000).toISOString();
    let reqCounter = 0;

    console.log(`[load] Launching 3 concurrent autocannon scenarios for ${DURATION_SECONDS}s...`);
    const [custRes, workerRes, adminRes] = await Promise.all([
      runAutocannon({
        url: BASE_URL,
        connections: CUSTOMER_CONNS,
        duration: DURATION_SECONDS,
        requests: [
          {
            method: 'GET',
            path: '/api/v1/services',
          },
          {
            method: 'POST',
            path: '/api/v1/auth/request-otp',
            headers: { 'content-type': 'application/json' },
            setupRequest: (req) => {
              const p = seed.customerPhones[reqCounter++ % seed.customerPhones.length];
              req.body = JSON.stringify({ phone: p });
              return req;
            },
          },
          {
            method: 'POST',
            path: '/api/v1/auth/verify-otp',
            headers: { 'content-type': 'application/json' },
            setupRequest: (req) => {
              req.body = JSON.stringify({ phone: '+919999000003', otp: '000000' });
              return req;
            },
          },
          {
            method: 'GET',
            path: `/api/v1/bookings/${seed.trackingBookingIds[0]}/tracking`,
            setupRequest: (req) => {
              const idx = reqCounter++ % customerTokens.length;
              const bid = seed.trackingBookingIds[idx % seed.trackingBookingIds.length];
              req.path = `/api/v1/bookings/${bid}/tracking`;
              req.headers = { ...req.headers, authorization: `Bearer ${customerTokens[0]}` };
              return req;
            },
          },
          {
            method: 'POST',
            path: '/api/v1/bookings',
            headers: { 'content-type': 'application/json' },
            setupRequest: (req) => {
              const idx = reqCounter++;
              const tokIdx = idx % customerTokens.length;
              const tok = customerTokens[tokIdx];
              const addr = seed.addressIds[tokIdx];
              req.headers = {
                ...req.headers,
                authorization: `Bearer ${tok}`,
                'idempotency-key': `load-${Date.now()}-${idx}`,
              };
              req.body = JSON.stringify({
                addressId: addr,
                scheduledStartTime: startSchedule,
                items: [{ serviceId: seed.serviceId, quantity: 1 }],
              });
              return req;
            },
          },
        ],
      }),
      runAutocannon({
        url: BASE_URL,
        connections: WORKER_CONNS,
        duration: DURATION_SECONDS,
        requests: [
          {
            method: 'GET',
            path: '/api/v1/worker/jobs/eligible',
            setupRequest: (req) => {
              const tok = workerTokens[reqCounter++ % workerTokens.length];
              req.headers = { ...req.headers, authorization: `Bearer ${tok}` };
              return req;
            },
          },
          {
            method: 'POST',
            path: `/api/v1/worker/jobs/${seed.trackingBookingIds[0]}/accept`,
            setupRequest: (req) => {
              const idx = reqCounter++;
              const tok = workerTokens[idx % workerTokens.length];
              const bid = seed.trackingBookingIds[idx % seed.trackingBookingIds.length];
              req.path = `/api/v1/worker/jobs/${bid}/accept`;
              req.headers = { ...req.headers, authorization: `Bearer ${tok}` };
              return req;
            },
          },
        ],
      }),
      runAutocannon({
        url: BASE_URL,
        connections: ADMIN_CONNS,
        duration: DURATION_SECONDS,
        requests: [
          {
            method: 'GET',
            path: '/api/v1/admin/today',
            setupRequest: (req) => {
              const tok = adminTokens[reqCounter++ % adminTokens.length];
              req.headers = { ...req.headers, authorization: `Bearer ${tok}` };
              return req;
            },
          },
        ],
      }),
    ]);

    clearInterval(sampler);

    const summaries = [
      summarizeResult('Customers (200 conns: OTP, services, booking, tracking)', custRes),
      summarizeResult('Workers (50 conns: eligible jobs, accept)', workerRes),
      summarizeResult('Admins (10 conns: admin/today)', adminRes),
    ];

    const queryTimings = await analyzeCoreQueries(seed);
    const maxRssMb = samples.reduce((m, s) => (s.rssMb && s.rssMb > m ? s.rssMb : m), 0);
    const maxDbConns = samples.reduce((m, s) => {
      const tot = (s.dbConns || []).reduce((a, r) => a + Number(r.cnt || 0), 0);
      return tot > m ? tot : m;
    }, 0);

    const perfProfilePath = path.join(__dirname, '.perf_profile.json');
    const perfProfile = process.env.PERF_PROFILE === '1' && fs.existsSync(perfProfilePath)
      ? JSON.parse(fs.readFileSync(perfProfilePath, 'utf8'))
      : undefined;

    const report = {
      durationSeconds: DURATION_SECONDS,
      poolSize: POOL_SIZE,
      scenarios: summaries,
      maxRssMb,
      maxDbConns,
      slowest5Queries: queryTimings.slice(0, 5),
      sampleCount: samples.length,
      ...(perfProfile ? { perfProfile } : {}),
    };

    console.log('\n=== LOAD TEST REPORT ===');
    console.log(JSON.stringify(report, null, 2));

    if (backendStderr.trim()) {
      console.error('\n[backend stderr tail]:\n', backendStderr.slice(-1500));
    }
  } finally {
    backendProc.kill('SIGTERM');
    try {
      await prisma.rateLimitRecord.deleteMany({
        where: {
          OR: [
            { key: { contains: '+919999000003' } },
            { key: { contains: '+91999910' } },
            { key: { contains: '+91999920' } },
          ],
        },
      });
      await prisma.booking.deleteMany({
        where: { bookingReference: { startsWith: 'LOADPOOL-' } },
      });
    } catch {}
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
