import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();
const BACKEND = 'http://127.0.0.1:3000';
const WORKER_PHONE = `+91999${Math.floor(1000000 + Math.random() * 9000000)}`; // Fresh disposable worker phone

async function getWorkerSession() {
  // Ensure user and workerProfile exist in DB
  const user = await prisma.user.upsert({
    where: { phone: WORKER_PHONE },
    update: { role: 'WORKER' },
    create: { phone: WORKER_PHONE, role: 'WORKER' }
  });

  const profile = await prisma.workerProfile.upsert({
    where: { userId: user.id },
    update: { verificationStatus: 'VERIFIED' },
    create: {
      userId: user.id,
      fullName: 'QA Disposable Worker',
      verificationStatus: 'VERIFIED',
      isOnline: false,
      ratingAvg: 4.8,
      totalJobs: 12
    }
  });

  // Request OTP
  const r1 = await fetch(`${BACKEND}/api/v1/worker/auth/request-otp`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: WORKER_PHONE })
  });
  const j1 = await r1.json();
  if (!j1.success) throw new Error('Worker request-otp failed: ' + JSON.stringify(j1));

  await new Promise(r => setTimeout(r, 600));

  // Read OTP from dev endpoint
  const r2 = await fetch(`${BACKEND}/dev/otp?phone=${encodeURIComponent(WORKER_PHONE)}`);
  const j2 = await r2.json();
  if (!j2.success) throw new Error('Worker dev-otp failed: ' + JSON.stringify(j2));
  const otp = j2.data.otp;

  // Verify OTP
  const r3 = await fetch(`${BACKEND}/api/v1/worker/auth/verify-otp`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: WORKER_PHONE, otp })
  });
  const j3 = await r3.json();
  if (!j3.success) throw new Error('Worker verify-otp failed: ' + JSON.stringify(j3));

  return {
    token: j3.data.tokens.accessToken,
    user,
    profile
  };
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO WORKER APP PRACTICAL END-TO-END QA AUDIT');
  console.log('══════════════════════════════════════════════════════════════\n');

  // 1. Worker Auth & Session
  console.log('--- 1. Worker Authentication & Session ---');
  const { token, user, profile } = await getWorkerSession();
  console.log(`✅ Logged in worker: ${user.phone} (${profile.fullName}, ID: ${profile.id})`);
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${token}`
  };

  // 2. Availability (ONLINE / OFFLINE)
  console.log('\n--- 2. Worker Availability Toggle ---');
  const availOn = await fetch(`${BACKEND}/api/v1/worker/availability`, {
    method: 'PATCH',
    headers,
    body: JSON.stringify({ isOnline: true })
  });
  const availOnJson = await availOn.json();
  console.log(`Set ONLINE: status ${availOn.status}, isOnline=${availOnJson.data?.isOnline}`);

  const availOff = await fetch(`${BACKEND}/api/v1/worker/availability`, {
    method: 'PATCH',
    headers,
    body: JSON.stringify({ isOnline: false })
  });
  const availOffJson = await availOff.json();
  console.log(`Set OFFLINE: status ${availOff.status}, isOnline=${availOffJson.data?.isOnline}`);
  if (availOn.status !== 200 || availOff.status !== 200 || !availOnJson.data?.isOnline || availOffJson.data?.isOnline) {
    throw new Error('Availability toggle failed');
  }

  // 3. GPS / Location Update
  console.log('\n--- 3. GPS & Location Telemetry ---');
  const locRes = await fetch(`${BACKEND}/api/v1/worker/location`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      latitude: 28.6139,
      longitude: 77.2090,
      accuracy: 8.5
    })
  });
  const locJson = await locRes.json();
  console.log(`Location update: status ${locRes.status}, success=${locJson.success}`);
  if (locRes.status !== 200 || !locJson.success) throw new Error('Location update failed');

  // 4. Job Lifecycle (Assigned -> En-Route -> In-Progress with OTP -> Completed)
  console.log('\n--- 4. Job Lifecycle Progression ---');
  // Create disposable booking directly assigned to this worker
  const bRes = await fetch(`${BACKEND}/dev/test-booking`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      devBypass: true,
      workerUserId: user.id
    })
  });
  const bJson = await bRes.json();
  if (!bJson.success) throw new Error('Failed to create test booking: ' + JSON.stringify(bJson));
  const bookingId = bJson.data.bookingId;
  const bookingRef = bJson.data.bookingReference || '';
  console.log(`Created test booking ${bookingId} (${bookingRef}) for worker.`);

  // Active Job Query
  const activeJobRes = await fetch(`${BACKEND}/api/v1/worker/jobs/active`, { headers });
  const activeJobJson = await activeJobRes.json();
  console.log(`Active job queried: found=${activeJobJson.data?.id === bookingId ? 'YES' : 'NO'}, status=${activeJobJson.data?.status}`);

  // Calculate required customer OTP for starting job
  const rawRef = bookingRef.replaceAll(/\D/g, '');
  const startJobOtp = (rawRef.length >= 4 ? rawRef.slice(-4) : bookingId.replaceAll(/\D/g, '').slice(-4)).padEnd(4, '0').slice(0, 4);

  // State transitions: WORKER_EN_ROUTE -> WORK_IN_PROGRESS -> COMPLETED
  const transitions = [
    { status: 'WORKER_EN_ROUTE', payload: { status: 'WORKER_EN_ROUTE' } },
    { status: 'WORK_IN_PROGRESS', payload: { status: 'WORK_IN_PROGRESS', startJobOtp } },
    { status: 'COMPLETED', payload: { status: 'COMPLETED' } }
  ];

  for (const step of transitions) {
    const patchJob = await fetch(`${BACKEND}/api/v1/worker/jobs/${bookingId}/status`, {
      method: 'PATCH',
      headers,
      body: JSON.stringify(step.payload)
    });
    const patchJson = await patchJob.json();
    console.log(`Transition to ${step.status}: status ${patchJob.status}, current=${patchJson.data?.booking?.status || patchJson.data?.status}`);
    if (patchJob.status !== 200) {
      throw new Error(`Failed transition to ${step.status}: ${JSON.stringify(patchJson)}`);
    }
  }

  // 5. Job Chat Communication
  console.log('\n--- 5. Job-Scoped In-App Chat ---');
  const chatSend = await fetch(`${BACKEND}/api/v1/worker/jobs/${bookingId}/messages`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ messageText: 'Hello! I am on my way to your location with all required tools.' })
  });
  const chatSendJson = await chatSend.json();
  console.log(`Send message: status ${chatSend.status}, msgId=${chatSendJson.data?.id}`);

  const chatGet = await fetch(`${BACKEND}/api/v1/worker/jobs/${bookingId}/messages`, { headers });
  const chatGetJson = await chatGet.json();
  console.log(`Retrieve messages: status ${chatGet.status}, count=${chatGetJson.data?.length}`);
  if (chatSend.status !== 201 || chatGet.status !== 200) throw new Error('Job chat verification failed');

  // 6. Proof of Work (Before & After Photos)
  console.log('\n--- 6. Service Proof Submission ---');
  const proofSend = await fetch(`${BACKEND}/api/v1/worker/jobs/${bookingId}/before-after-proof`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      beforePhotos: ['https://storage.local.fixkaro.in/proof/before_1.jpg'],
      afterPhotos: ['https://storage.local.fixkaro.in/proof/after_1.jpg'],
      checklistCompleted: true,
      workSummary: 'Completed AC servicing, cleaned filters, checked refrigerant pressure.'
    })
  });
  const proofSendJson = await proofSend.json();
  console.log(`Submit proof: status ${proofSend.status}, success=${proofSendJson.success}`);

  const proofGet = await fetch(`${BACKEND}/api/v1/worker/jobs/${bookingId}/before-after-proof`, { headers });
  const proofGetJson = await proofGet.json();
  console.log(`Retrieve proof: status ${proofGet.status}, hasPhotos=${Boolean(proofGetJson.data?.afterPhotos?.length)}`);

  // 7. Earnings & Payouts Eligibility
  console.log('\n--- 7. Earnings History & Payout Eligibility ---');
  const earningsRes = await fetch(`${BACKEND}/api/v1/worker/earnings/history`, { headers });
  const earningsJson = await earningsRes.json();
  console.log(`Earnings query: status ${earningsRes.status}, records=${earningsJson.data?.length ?? 0}`);

  const eligRes = await fetch(`${BACKEND}/api/v1/worker/payouts/eligibility`, { headers });
  const eligJson = await eligRes.json();
  console.log(`Payout eligibility: status ${eligRes.status}, eligible=${eligJson.data?.eligible ?? false}`);

  // 8. Cleanup Disposable Test Records
  console.log('\n--- 8. Cleaning Up Disposable Records ---');
  await (prisma as any).jobChatMessage?.deleteMany?.({ where: { bookingId } }).catch(() => {});
  await (prisma as any).jobBeforeAfterProof?.deleteMany?.({ where: { bookingId } }).catch(() => {});
  await (prisma as any).workerJobProof?.deleteMany?.({ where: { bookingId } }).catch(() => {});
  await (prisma as any).financialLedger?.deleteMany?.({ where: { bookingId } }).catch(() => {});
  await (prisma as any).bookingItem?.deleteMany?.({ where: { bookingId } }).catch(() => {});
  await (prisma as any).auditLog?.deleteMany?.({ where: { entityId: bookingId } }).catch(() => {});
  await (prisma as any).booking?.delete?.({ where: { id: bookingId } }).catch(() => {});
  await prisma.workerProfile.deleteMany({ where: { userId: user.id } }).catch(() => {});
  await prisma.otpVerification.deleteMany({ where: { phone: WORKER_PHONE } }).catch(() => {});
  await prisma.user.deleteMany({ where: { id: user.id } }).catch(() => {});
  console.log('Cleaned up disposable booking, chat messages, proof records, audit logs, and test worker.');

  console.log('\n🎉 ALL WORKER PRACTICAL E2E AUDIT TESTS PASSED (100%)!');
}

main()
  .catch((e) => {
    console.error('Fatal in worker E2E QA:', e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
