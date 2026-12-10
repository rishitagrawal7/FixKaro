import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const BACKEND = 'http://127.0.0.1:3000';
const ADMIN_PHONE = '+919999999999';

async function getAdminToken() {
  const r1 = await fetch(`${BACKEND}/api/v1/auth/request-otp`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: ADMIN_PHONE }),
  });
  const j1 = await r1.json();
  if (!j1.success) throw new Error('OTP request failed: ' + JSON.stringify(j1));
  await new Promise(r => setTimeout(r, 600));

  const r2 = await fetch(`${BACKEND}/dev/otp?phone=${encodeURIComponent(ADMIN_PHONE)}`);
  const j2 = await r2.json();
  if (!j2.success) throw new Error('Dev OTP read failed: ' + JSON.stringify(j2));
  const otp = j2.data.otp;

  const r3 = await fetch(`${BACKEND}/api/v1/auth/verify-otp`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: ADMIN_PHONE, otp }),
  });
  const j3 = await r3.json();
  if (!j3.success) throw new Error('OTP verify failed: ' + JSON.stringify(j3));

  return j3.data.tokens.accessToken;
}

async function main() {
  console.log('--- 1. Database Seed for Payout Verification ---');
  const workers = await prisma.workerProfile.findMany({
    take: 2,
    select: { id: true, userId: true, fullName: true }
  });

  if (workers.length === 0) {
    throw new Error('No worker profiles found to attach test payouts');
  }

  const testWorker = workers[0];
  console.log(`Using worker ${testWorker.id} (${testWorker.fullName}) for disposable payout testing.`);

  // Clean up any previous test payouts
  await prisma.workerPayout.deleteMany({
    where: { failureReason: { startsWith: 'TEST_DISPOSABLE_' } }
  });

  // Create 4 test payouts with distinct statuses and amounts
  const p1 = await prisma.workerPayout.create({
    data: {
      workerId: testWorker.id,
      amountPaise: 50000n, // ₹500.00
      status: 'REQUESTED',
      providerReference: 'test_ref_001',
      failureReason: 'TEST_DISPOSABLE_1'
    }
  });

  const p2 = await prisma.workerPayout.create({
    data: {
      workerId: testWorker.id,
      amountPaise: 125000n, // ₹1,250.00
      status: 'PROCESSING',
      providerReference: 'test_ref_002',
      failureReason: 'TEST_DISPOSABLE_2'
    }
  });

  const p3 = await prisma.workerPayout.create({
    data: {
      workerId: testWorker.id,
      amountPaise: 200000n, // ₹2,000.00
      status: 'PAID',
      providerReference: 'test_ref_003',
      failureReason: 'TEST_DISPOSABLE_3'
    }
  });

  const p4 = await prisma.workerPayout.create({
    data: {
      workerId: testWorker.id,
      amountPaise: 75000n, // ₹750.00
      status: 'FAILED',
      providerReference: 'test_ref_004',
      failureReason: 'TEST_DISPOSABLE_4'
    }
  });

  console.log('Created 4 disposable payouts with real records in DB.');

  // --- 2. Authenticate Admin ---
  console.log('\n--- 2. Fetching Admin Token ---');
  const token = await getAdminToken();

  // --- 3. Test API Pagination ---
  console.log('\n--- 3. Testing Pagination on GET /api/v1/admin/payouts ---');
  const page1Res = await fetch(`${BACKEND}/api/v1/admin/payouts?page=1&limit=2`, {
    headers: { Authorization: `Bearer ${token}` }
  });
  const page1 = await page1Res.json();
  console.log(`Page 1 (limit=2): status=${page1Res.status}, count=${page1.pagination.count}, total=${page1.pagination.total}`);
  console.log('Page 1 items:', page1.data.map((x: any) => ({ id: x.id, status: x.status, amountPaise: x.amountPaise })));

  if (page1.pagination.count !== 2 || page1.pagination.total < 4) {
    throw new Error('Pagination page 1 assertion failed');
  }

  const page2Res = await fetch(`${BACKEND}/api/v1/admin/payouts?page=2&limit=2`, {
    headers: { Authorization: `Bearer ${token}` }
  });
  const page2 = await page2Res.json();
  console.log(`Page 2 (limit=2): status=${page2Res.status}, count=${page2.pagination.count}, total=${page2.pagination.total}`);
  console.log('Page 2 items:', page2.data.map((x: any) => ({ id: x.id, status: x.status, amountPaise: x.amountPaise })));

  // Ensure page 1 and page 2 items are distinct
  const p1Ids = new Set(page1.data.map((x: any) => x.id));
  for (const item of page2.data) {
    if (p1Ids.has(item.id)) throw new Error('Pagination overlap detected between page 1 and page 2');
  }

  // --- 4. Test Status Filters ---
  console.log('\n--- 4. Testing Status Filters on GET /api/v1/admin/payouts ---');
  for (const st of ['REQUESTED', 'PROCESSING', 'PAID', 'FAILED']) {
    const filterRes = await fetch(`${BACKEND}/api/v1/admin/payouts?status=${st}`, {
      headers: { Authorization: `Bearer ${token}` }
    });
    const filterData = await filterRes.json();
    console.log(`Filter ?status=${st}: HTTP ${filterRes.status}, count=${filterData.pagination.count}, total=${filterData.pagination.total}`);
    for (const item of filterData.data) {
      if (item.status !== st) throw new Error(`Filter mismatch: expected ${st}, got ${item.status}`);
    }
  }

  // --- 5. Verify Payout Status Mutation (PATCH /api/v1/admin/payouts/:id/status) ---
  console.log('\n--- 5. Testing Status Mutation on Disposable Record ---');
  const patchRes = await fetch(`${BACKEND}/api/v1/admin/payouts/${p1.id}/status`, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ status: 'PROCESSING', providerReference: 'payout_batch_999' })
  });
  console.log(`PATCH status code: ${patchRes.status}`);
  const patchJson = await patchRes.json();
  console.log('PATCH response:', patchJson);

  // Check updated record in DB
  const updatedP1 = await prisma.workerPayout.findUnique({ where: { id: p1.id } });
  console.log(`DB Verification: Status after patch is '${updatedP1?.status}', ref: '${updatedP1?.providerReference}'`);
  if (updatedP1?.status !== 'PROCESSING') {
    throw new Error('Database status did not update as expected');
  }

  // --- 6. Cleanup Disposable Records ---
  console.log('\n--- 6. Cleaning Up Disposable Records ---');
  const deleted = await prisma.workerPayout.deleteMany({
    where: { failureReason: { startsWith: 'TEST_DISPOSABLE_' } }
  });
  console.log(`Cleaned up ${deleted.count} disposable test records from database.`);

  console.log('\n✅ ALL PAYOUT REAL DATABASE & CRUD TESTS PASSED SUCCESSFULLY.');
}

main()
  .catch((e) => {
    console.error('FAILED:', e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
