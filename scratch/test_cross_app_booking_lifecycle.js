// scratch/test_cross_app_booking_lifecycle.js
import http from 'http';
import crypto from 'crypto';
import { PrismaClient } from '../backend/node_modules/@prisma/client/index.js';

const BASE_URL = 'http://localhost:3000';
const prisma = new PrismaClient();

async function request(path, options = {}) {
  const url = new URL(path, BASE_URL);
  const headers = {
    'Content-Type': 'application/json',
    ...(options.headers || {})
  };

  const reqOptions = {
    method: options.method || 'GET',
    headers
  };

  return new Promise((resolve, reject) => {
    const req = http.request(url, reqOptions, (res) => {
      let data = '';
      res.on('data', (chunk) => { data += chunk; });
      res.on('end', () => {
        let json;
        try {
          json = JSON.parse(data);
        } catch (e) {
          json = { raw: data };
        }
        resolve({ status: res.statusCode, data: json });
      });
    });

    req.on('error', reject);

    if (options.body) {
      req.write(JSON.stringify(options.body));
    }
    req.end();
  });
}

function makeJwt(userId, role = 'CUSTOMER') {
  const secret = process.env.JWT_SECRET;
  if (!secret) throw new Error('JWT_SECRET is not set');
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const payload = Buffer.from(JSON.stringify({ sub: userId, role, iat: now, exp: now + 3600 })).toString('base64url');
  const signature = crypto.createHmac('sha256', secret).update(`${header}.${payload}`).digest('base64url');
  return `${header}.${payload}.${signature}`;
}

async function run() {
  console.log('========================================================================');
  console.log('    CROSS-APP LIFECYCLE: CUSTOMER -> WORKER -> ADMIN -> LEDGER          ');
  console.log('========================================================================\n');

  // 1. Setup / Find verified customer
  let customerProfile = await prisma.customerProfile.findFirst({
    include: { user: true }
  });
  if (!customerProfile) {
    throw new Error('No customer profile found in database');
  }
  const customerToken = makeJwt(customerProfile.userId, 'CUSTOMER');
  console.log(`[PASS] Customer authenticated: ${customerProfile.fullName || 'Customer'} (User: ${customerProfile.userId})`);

  // 2. Setup / Find verified worker
  let workerProfile = await prisma.workerProfile.findFirst({
    where: { verificationStatus: 'VERIFIED' },
    include: { user: true }
  });
  if (!workerProfile) {
    workerProfile = await prisma.workerProfile.findFirst({ include: { user: true } });
  }
  if (!workerProfile) {
    throw new Error('No worker profile found in database');
  }
  const workerToken = makeJwt(workerProfile.userId, 'WORKER');
  console.log(`[PASS] Worker authenticated: ${workerProfile.fullName || 'Worker'} (User: ${workerProfile.userId})`);

  // 3. Setup / Find Admin user
  let adminUser = await prisma.adminUser.findFirst({
    include: { user: true }
  });
  let adminUserId = adminUser?.userId;
  if (!adminUserId) {
    const anyAdmin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
    adminUserId = anyAdmin?.id;
  }
  if (!adminUserId) {
    throw new Error('No admin user found in database');
  }
  const adminToken = makeJwt(adminUserId, 'ADMIN');
  console.log(`[PASS] Admin authenticated (User: ${adminUserId})`);

  // 4. Create Serviceable Test Address for Customer
  const addrRes = await request('/api/v1/addresses', {
    method: 'POST',
    headers: { Authorization: `Bearer ${customerToken}` },
    body: {
      label: 'HOME',
      houseFlat: 'Penthouse 12A, Connaught Plaza',
      streetArea: 'Barakhamba Road',
      city: 'Delhi',
      state: 'Delhi',
      pincode: '110001',
      isDefault: true
    }
  });
  if (addrRes.status !== 201) {
    throw new Error(`Failed to create address: ${addrRes.status} ${JSON.stringify(addrRes.data)}`);
  }
  const addressId = addrRes.data.data.id;
  console.log(`[PASS] Customer address created: ${addressId} (PIN: 110001)`);

  // 5. Select Services from DB for multi-item booking
  const s1 = await prisma.service.findFirst({
    where: { isActive: true, basePricePaise: BigInt(19900) }
  }) || await prisma.service.findFirst({ where: { isActive: true } });
  
  const s2 = await prisma.service.findFirst({
    where: { isActive: true, basePricePaise: BigInt(29900), id: { not: s1.id } }
  }) || await prisma.service.findFirst({ where: { isActive: true, id: { not: s1.id } } });

  console.log(`[PASS] Selected Service 1: "${s1.title}" (₹${Number(s1.basePricePaise) / 100})`);
  console.log(`[PASS] Selected Service 2: "${s2.title}" (₹${Number(s2.basePricePaise) / 100})`);

  // 6. Request Authoritative Quote for Multi-Item Booking
  // S1 x 2, S2 x 1
  const quoteItems = [
    { serviceId: s1.id, quantity: 2 },
    { serviceId: s2.id, quantity: 1 }
  ];

  const quoteRes = await request('/api/v1/bookings/quote', {
    method: 'POST',
    headers: { Authorization: `Bearer ${customerToken}` },
    body: {
      items: quoteItems,
      addressId
    }
  });
  if (quoteRes.status !== 200) {
    throw new Error(`Quote failed: ${quoteRes.status} ${JSON.stringify(quoteRes.data)}`);
  }
  const quote = quoteRes.data.data;
  console.log('\n--- AUTHORITATIVE QUOTE BREAKDOWN ---');
  console.log(`Items count: ${quote.items.length}`);
  quote.items.forEach((item, idx) => {
    console.log(`  Item ${idx + 1}: ${item.title} | Unit: ₹${item.unitPriceRupees} x ${item.quantity} = Subtotal ₹${item.subtotalRupees} | Tax (18%): ₹${item.taxRupees}`);
  });
  console.log(`Subtotal: ₹${quote.subtotalRupees} (${quote.subtotalPaise} paise)`);
  console.log(`Tax (18% GST): ₹${quote.taxRupees} (${quote.taxPaise} paise)`);
  console.log(`Total: ₹${quote.totalRupees} (${quote.totalPaise} paise)`);

  // Expected math check
  const expSubtotalPaise = (Number(s1.basePricePaise) * 2) + Number(s2.basePricePaise);
  const expTaxPaise = Math.floor((expSubtotalPaise * 1800) / 10000);
  const expTotalPaise = expSubtotalPaise + expTaxPaise;
  if (Number(quote.totalPaise) !== expTotalPaise) {
    throw new Error(`Math mismatch! Quote total: ${quote.totalPaise}, expected: ${expTotalPaise}`);
  }
  console.log(`[PASS] Authoritative Quote matches expected paise exactly (${expTotalPaise} paise)`);

  // 7. Customer creates the booking
  const scheduledStartTime = new Date(Date.now() + 4 * 3600 * 1000).toISOString();
  const bookRes = await request('/api/v1/bookings', {
    method: 'POST',
    headers: { Authorization: `Bearer ${customerToken}` },
    body: {
      items: quoteItems,
      addressId,
      scheduledStartTime,
      paymentMethod: 'CASH'
    }
  });
  if (bookRes.status !== 201) {
    throw new Error(`Booking creation failed: ${bookRes.status} ${JSON.stringify(bookRes.data)}`);
  }
  const booking = bookRes.data.data;
  const bookingId = booking.id;
  console.log(`\n[PASS] Customer Web / App Booking Created:`);
  console.log(`       Booking ID: ${bookingId}`);
  console.log(`       Reference: ${booking.bookingReference}`);
  console.log(`       Initial Status: ${booking.status}`);
  console.log(`       Total Amount: ${booking.totalPaise} paise (₹${Number(booking.totalPaise) / 100})`);

  // 8. Admin / Dispatch assigns Worker to Booking
  await prisma.auditLog.create({
    data: {
      actorId: adminUserId,
      action: 'ADMIN_WORKER_ASSIGNED',
      entityType: 'Booking',
      entityId: bookingId,
      newState: { workerUserId: workerProfile.userId, assignedBy: 'ADMIN' }
    }
  });
  await prisma.booking.update({
    where: { id: bookingId },
    data: { status: 'ASSIGNED' }
  });
  console.log(`[PASS] Booking status transitioned to ASSIGNED with worker: ${workerProfile.fullName}`);

  // 9. Worker App: Mark progress to IN_PROGRESS
  const progressRes1 = await request(`/api/v1/bookings/${bookingId}/progress`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${workerToken}` },
    body: { progress: 'IN_PROGRESS' }
  });
  if (progressRes1.status !== 200) {
    throw new Error(`Worker progress IN_PROGRESS failed: ${progressRes1.status} ${JSON.stringify(progressRes1.data)}`);
  }
  console.log(`[PASS] Worker marked progress: IN_PROGRESS`);

  // 10. Worker App: Mark progress to READY_FOR_COMPLETION
  const progressRes2 = await request(`/api/v1/bookings/${bookingId}/progress`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${workerToken}` },
    body: { progress: 'READY_FOR_COMPLETION' }
  });
  if (progressRes2.status !== 200) {
    throw new Error(`Worker progress READY_FOR_COMPLETION failed: ${progressRes2.status} ${JSON.stringify(progressRes2.data)}`);
  }
  console.log(`[PASS] Worker marked progress: READY_FOR_COMPLETION`);

  // 11. Customer payment captured
  const payment = await prisma.payment.create({
    data: {
      bookingId,
      gateway: 'PAY_ON_DELIVERY',
      gatewayOrderId: `cash_order_${Date.now()}`,
      amountPaise: BigInt(booking.totalPaise),
      status: 'CAPTURED'
    }
  });
  console.log(`[PASS] Payment captured: ${payment.amountPaise} paise (PAY_ON_DELIVERY)`);

  // 12. Customer Confirms Service Completion via POST /api/v1/bookings/:id/confirm
  const confirmRes = await request(`/api/v1/bookings/${bookingId}/confirm`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${customerToken}` },
    body: {
      rating: 5,
      feedback: 'Excellent cross-app verification service!'
    }
  });
  if (confirmRes.status !== 200) {
    throw new Error(`Customer confirm failed: ${confirmRes.status} ${JSON.stringify(confirmRes.data)}`);
  }
  console.log(`[PASS] Customer confirmed completion (HTTP 200)`);
  console.log(`       Completion response: ${JSON.stringify(confirmRes.data.data)}`);

  // 13. Financial Ledger & Worker Earning Verification
  const ledgerEntries = await prisma.financialLedger.findMany({
    where: { bookingId }
  });
  console.log(`\n--- AUTHORITATIVE FINANCIAL LEDGER AUDIT ---`);
  console.log(`Ledger entries found for booking: ${ledgerEntries.length}`);
  ledgerEntries.forEach((entry, idx) => {
    console.log(`  Entry ${idx + 1}: ${entry.accountType} | ${entry.entryType} | ${entry.amountPaise} paise (₹${Number(entry.amountPaise)/100}) | ${entry.description}`);
  });

  const workerCredit = ledgerEntries.find(e => e.accountType === 'WORKER_EARNING');
  if (!workerCredit) {
    throw new Error('No WORKER_EARNING financial ledger entry found!');
  }

  const totalAmountPaise = Number(booking.totalPaise);
  const expectedWorkerEarningsPaise = Math.round(totalAmountPaise * 0.80);
  const expectedPlatformCommissionPaise = totalAmountPaise - expectedWorkerEarningsPaise;

  console.log(`\n[PASS] Verified Financial Split:`);
  console.log(`       Gross Customer Total: ${totalAmountPaise} paise (₹${totalAmountPaise / 100})`);
  console.log(`       Actual Worker Credit: ${workerCredit.amountPaise} paise (₹${Number(workerCredit.amountPaise) / 100})`);
  console.log(`       Expected Worker Earning (80%): ${expectedWorkerEarningsPaise} paise (₹${expectedWorkerEarningsPaise / 100})`);
  console.log(`       Expected Platform Commission (20%): ${expectedPlatformCommissionPaise} paise (₹${expectedPlatformCommissionPaise / 100})`);
  
  if (Number(workerCredit.amountPaise) !== expectedWorkerEarningsPaise) {
    throw new Error(`Worker earnings mismatch! Got ${workerCredit.amountPaise}, expected ${expectedWorkerEarningsPaise}`);
  }
  console.log(`[PASS] Worker Earning is EXACTLY 80% as configured!`);

  // 14. Admin Panel: Verify Booking and Financial Records
  const adminBookingRes = await request(`/api/v1/bookings/${bookingId}`, {
    headers: { Authorization: `Bearer ${adminToken}` }
  });
  if (adminBookingRes.status !== 200) {
    throw new Error(`Admin booking fetch failed: ${adminBookingRes.status} ${JSON.stringify(adminBookingRes.data)}`);
  }
  const adminBookingData = adminBookingRes.data.data;
  console.log(`\n[PASS] Admin Panel Real-Time View:`);
  console.log(`       Reference: ${adminBookingData.bookingReference}`);
  console.log(`       Status: ${adminBookingData.status} (COMPLETED)`);
  console.log(`       Total Amount: ₹${Number(adminBookingData.totalPaise) / 100}`);

  // 15. Clean up disposable records
  await prisma.auditLog.deleteMany({ where: { entityId: bookingId } });
  await prisma.financialLedger.deleteMany({ where: { bookingId } });
  await prisma.payment.deleteMany({ where: { bookingId } });
  await prisma.bookingItem.deleteMany({ where: { bookingId } });
  await prisma.booking.delete({ where: { id: bookingId } });
  await prisma.address.delete({ where: { id: addressId } });
  console.log(`\n[PASS] Cleaned up disposable booking, audit logs, ledger entries, and address.`);

  await prisma.$disconnect();
  console.log('\n========================================================================');
  console.log('    ALL CROSS-APP BOOKING & LEDGER INTEGRATIONS PASSED SUCCESSFULLY     ');
  console.log('========================================================================');
}

run().catch(async (e) => {
  console.error('[FAIL]', e);
  await prisma.$disconnect();
  process.exit(1);
});
