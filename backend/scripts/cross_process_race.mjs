import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const backendDir = path.resolve(__dirname, '..');
dotenv.config({ path: path.join(backendDir, '.env.test'), override: true });

const require = createRequire(path.join(backendDir, 'package.json'));
const { PrismaClient, BookingStatus, VerificationStatus, UserRole } = require('@prisma/client');
const { signJwt } = require(path.join(backendDir, 'src/utils/crypto.ts')); // or load via tsx

// Use tsx to run this script so TS imports work cleanly, or use pure JS with jsonwebtoken/crypto
const prisma = new PrismaClient();
const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_development_key_change_me_32_chars';
const crypto = await import('node:crypto');

function makeJwt(payload) {
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const body = Buffer.from(JSON.stringify({ ...payload, iat: now, exp: now + 3600 })).toString('base64url');
  const sig = crypto.createHmac('sha256', JWT_SECRET).update(`${header}.${body}`).digest('base64url');
  return `${header}.${body}.${sig}`;
}

async function waitForHealth(url, timeoutMs = 25000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    try {
      const res = await fetch(`${url}/health`);
      if (res.ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 400));
  }
  throw new Error(`Server at ${url} did not become healthy within ${timeoutMs}ms`);
}

function startServer(port) {
  const isWin = process.platform === 'win32';
  const child = spawn(isWin ? 'npx.cmd' : 'npx', ['tsx', 'src/server.ts'], {
    cwd: backendDir,
    shell: isWin,
    env: {
      ...process.env,
      NODE_ENV: 'development',
      PORT: String(port),
      HOST: '127.0.0.1',
      SMS_PROVIDER: 'dev_test',
      LOG_LEVEL: 'error',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  return child;
}

async function main() {
  const p1Url = 'http://127.0.0.1:3101';
  const p2Url = 'http://127.0.0.1:3102';
  console.log('Spawning two independent backend server processes on :3101 and :3102...');
  const proc1 = startServer(3101);
  const proc2 = startServer(3102);

  const createdUserIds = [];
  const createdBookingIds = [];
  let addressId = null;
  let customerProfileId = null;

  try {
    await Promise.all([waitForHealth(p1Url), waitForHealth(p2Url)]);
    console.log('Both server processes healthy on :3101 and :3102 against fixkaro_test_b.');

    const suffix = Date.now().toString().slice(-5);

    // Seed Customer
    const custUser = await prisma.user.create({
      data: { phone: `+91710${suffix}00`, role: UserRole.CUSTOMER, isActive: true },
    });
    createdUserIds.push(custUser.id);
    const custProf = await prisma.customerProfile.create({
      data: { userId: custUser.id, fullName: 'CrossProc Customer', referralCode: `XP${suffix}` },
    });
    customerProfileId = custProf.id;
    const addr = await prisma.address.create({
      data: {
        customerId: customerProfileId,
        houseFlat: '1', streetArea: 'Race St', city: 'Gwalior', state: 'MP', pincode: '474001',
        label: 'HOME', isDefault: true,
      },
    });
    addressId = addr.id;
    const customerToken = makeJwt({ userId: custUser.id, role: 'CUSTOMER' });

    // Seed 100 Workers
    const workerTokens = [];
    for (let i = 0; i < 100; i++) {
      const idx = String(i).padStart(3, '0');
      const wUser = await prisma.user.create({
        data: { phone: `+9172${suffix}${idx}`, role: UserRole.WORKER, isActive: true },
      });
      createdUserIds.push(wUser.id);
      await prisma.workerProfile.create({
        data: {
          userId: wUser.id,
          fullName: `Race Worker ${idx}`,
          verificationStatus: VerificationStatus.VERIFIED,
          isOnline: true,
          accountStatus: 'ACTIVE',
        },
      });
      workerTokens.push(makeJwt({ userId: wUser.id, role: 'WORKER' }));
    }

    // ── RACE 1: 100-worker accept across 2 processes ──────────────────────
    const bk1 = await prisma.booking.create({
      data: {
        bookingReference: `FXK-XPR1-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        totalPaise: 50000n,
        subtotalPaise: 50000n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    createdBookingIds.push(bk1.id);

    const t0 = Date.now();
    const race1Results = await Promise.all(
      workerTokens.map((tok, i) => {
        const baseUrl = i < 50 ? p1Url : p2Url;
        return fetch(`${baseUrl}/api/v1/worker/jobs/${bk1.id}/accept`, {
          method: 'POST',
          headers: { authorization: `Bearer ${tok}` },
        }).then(async (r) => ({ status: r.status, proc: i < 50 ? 'P1(:3101)' : 'P2(:3102)', workerIdx: i }));
      })
    );
    const race1Ms = Date.now() - t0;

    const r1Winners = race1Results.filter((r) => r.status === 200);
    const r1Losers = race1Results.filter((r) => r.status !== 200);
    const r1AuditCount = await prisma.auditLog.count({
      where: { entityId: bk1.id, action: 'WORKER_ACCEPTED_JOB' },
    });
    const r1Booking = await prisma.booking.findUnique({ where: { id: bk1.id } });

    console.log('\n--- RACE 1: 100-Worker Accept Across 2 Processes (50 -> :3101, 50 -> :3102) ---');
    console.log(`Duration: ${race1Ms}ms`);
    console.log(`Winners (200 OK): ${r1Winners.length} ->`, r1Winners);
    console.log(`Losers (non-200): ${r1Losers.length} (statuses: ${JSON.stringify(r1Losers.reduce((acc, x) => { acc[x.status] = (acc[x.status] || 0) + 1; return acc; }, {}))})`);
    console.log(`DB Booking status: ${r1Booking?.status}, WORKER_ACCEPTED_JOB audit logs: ${r1AuditCount}`);

    if (r1Winners.length !== 1 || r1AuditCount !== 1 || r1Booking?.status !== 'ASSIGNED') {
      throw new Error(`RACE 1 FAILED: winners=${r1Winners.length}, audit=${r1AuditCount}, status=${r1Booking?.status}`);
    }

    // ── RACE 2: Parallel Cancel (:3102) + Accept (:3101) ──────────────────
    const bk2 = await prisma.booking.create({
      data: {
        bookingReference: `FXK-XPR2-${suffix}`,
        customerId: customerProfileId,
        addressId,
        status: BookingStatus.CONFIRMED,
        totalPaise: 50000n,
        subtotalPaise: 50000n,
        scheduledStartTime: new Date(Date.now() + 3600000),
        scheduledEndTime: new Date(Date.now() + 7200000),
      },
    });
    createdBookingIds.push(bk2.id);

    // Use workers 50..74 (unused in race 1? Wait: workers 0..99 except winner of race 1 are free!)
    const freeTokens = workerTokens.filter((_, i) => i !== r1Winners[0].workerIdx).slice(0, 25);
    const t1 = Date.now();
    const acceptCalls = freeTokens.map((tok, i) =>
      fetch(`${p1Url}/api/v1/worker/jobs/${bk2.id}/accept`, {
        method: 'POST',
        headers: { authorization: `Bearer ${tok}` },
      }).then((r) => ({ kind: 'ACCEPT', proc: 'P1(:3101)', status: r.status }))
    );
    const cancelCalls = Array.from({ length: 25 }, () =>
      fetch(`${p2Url}/api/v1/bookings/${bk2.id}/cancel`, {
        method: 'POST',
        headers: { authorization: `Bearer ${customerToken}`, 'content-type': 'application/json' },
        body: JSON.stringify({ reason: 'Cross-process cancel race' }),
      }).then((r) => ({ kind: 'CANCEL', proc: 'P2(:3102)', status: r.status }))
    );

    const race2Results = await Promise.all([...acceptCalls, ...cancelCalls]);
    const race2Ms = Date.now() - t1;

    const acceptWins = race2Results.filter((r) => r.kind === 'ACCEPT' && r.status === 200).length;
    const cancelWins = race2Results.filter((r) => r.kind === 'CANCEL' && r.status === 200).length;
    const r2Booking = await prisma.booking.findUnique({ where: { id: bk2.id } });
    const r2AcceptAudits = await prisma.auditLog.count({
      where: { entityId: bk2.id, action: 'WORKER_ACCEPTED_JOB' },
    });

    console.log('\n--- RACE 2: Parallel Accept (:3101) + Cancel (:3102) ---');
    console.log(`Duration: ${race2Ms}ms`);
    console.log(`Accept 200s: ${acceptWins}, Cancel 200s: ${cancelWins}`);
    console.log(`Final DB Booking status: ${r2Booking?.status}, WORKER_ACCEPTED_JOB audit logs: ${r2AcceptAudits}`);

    if (acceptWins > 1) {
      throw new Error(`RACE 2 FAILED: multiple accepts won (${acceptWins})`);
    }
    if (r2Booking?.status !== 'ASSIGNED' && r2Booking?.status !== 'CANCELLED') {
      throw new Error(`RACE 2 FAILED: unexpected final status ${r2Booking?.status}`);
    }

    console.log('\nCROSS-PROCESS RACE SAFETY VERIFIED: PostgreSQL FOR UPDATE lock serialized both races across 2 processes.');
  } finally {
    for (const p of [proc1, proc2]) {
      try {
        if (process.platform === 'win32' && p.pid) {
          spawn('taskkill', ['/pid', String(p.pid), '/f', '/t'], { stdio: 'ignore' });
        } else {
          p.kill('SIGTERM');
        }
      } catch {}
    }
    try {
      for (const bkId of createdBookingIds) {
        await prisma.auditLog.deleteMany({ where: { entityId: bkId } });
        await prisma.booking.deleteMany({ where: { id: bkId } });
      }
      if (addressId) await prisma.address.deleteMany({ where: { id: addressId } });
      if (customerProfileId) await prisma.customerProfile.deleteMany({ where: { id: customerProfileId } });
      await prisma.workerProfile.deleteMany({ where: { userId: { in: createdUserIds } } });
      await prisma.user.deleteMany({ where: { id: { in: createdUserIds } } });
    } catch {}
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
