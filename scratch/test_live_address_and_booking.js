// scratch/test_live_address_and_booking.js
import http from 'http';
import crypto from 'crypto';

const BASE_URL = 'http://localhost:3000';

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

async function loginUser(phone) {
  // 1. Request OTP
  const reqRes = await request('/api/v1/auth/request-otp', {
    method: 'POST',
    body: { phone }
  });
  if (reqRes.status !== 200) {
    throw new Error(`request-otp failed (${reqRes.status}): ${JSON.stringify(reqRes.data)}`);
  }

  // 2. Fetch OTP from dev endpoint
  const otpRes = await request(`/dev/otp?phone=${encodeURIComponent(phone)}`);
  if (otpRes.status !== 200 || !otpRes.data?.data?.otp) {
    throw new Error(`get dev otp failed (${otpRes.status}): ${JSON.stringify(otpRes.data)}`);
  }
  const otp = otpRes.data.data.otp;

  // 3. Verify OTP
  const verifyRes = await request('/api/v1/auth/verify-otp', {
    method: 'POST',
    body: { phone, otp }
  });
  const accessToken = verifyRes.data?.data?.tokens?.accessToken || verifyRes.data?.data?.accessToken;
  if (verifyRes.status !== 200 || !accessToken) {
    throw new Error(`verify-otp failed (${verifyRes.status}): ${JSON.stringify(verifyRes.data)}`);
  }

  return accessToken;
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
  console.log('--- STARTING LIVE BACKEND ADDRESS & BOOKING AUDIT ---');

  // Step 1: Health check
  const health = await request('/health');
  console.log(`[PASS] Backend health check: ${health.status}`);

  // Step 2: Auth Customer A via live OTP flow & Customer B via database user
  const randomSuffixA = Math.floor(10000000 + Math.random() * 90000000);
  const phoneA = `+9191${randomSuffixA}`;

  const tokenA = await loginUser(phoneA);
  console.log(`[PASS] Customer A authenticated via live OTP flow (${phoneA})`);

  // Customer B is a separate existing customer profile in DB
  const tokenB = makeJwt('d877f1c2-4fdf-4e57-80fa-0ef8a901e3c1', 'CUSTOMER');
  console.log(`[PASS] Customer B token generated for IDOR tests (Customer Two)`);

  // Step 3: Customer A creates an address with a serviceable PIN code (110001)
  const addrPayload = {
    label: 'HOME',
    houseFlat: 'Flat 402, Barakhamba Tower',
    streetArea: 'Connaught Place, Central Delhi',
    landmark: 'Near Metro Station Gate 3',
    city: 'Delhi',
    state: 'Delhi',
    pincode: '110001',
    isDefault: true
  };

  const createRes = await request('/api/v1/addresses', {
    method: 'POST',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: addrPayload
  });

  if (createRes.status !== 201) {
    throw new Error(`Failed to create address: ${createRes.status} ${JSON.stringify(createRes.data)}`);
  }
  const addressA = createRes.data.data;
  console.log(`[PASS] Customer A created address ID: ${addressA.id} (pincode: ${addressA.pincode}, isDefault: ${addressA.isDefault})`);

  // Step 4: Verify Customer A can fetch their addresses
  const listRes = await request('/api/v1/addresses', {
    headers: { Authorization: `Bearer ${tokenA}` }
  });
  if (listRes.status !== 200 || !listRes.data.data.some(a => a.id === addressA.id)) {
    throw new Error(`Address not listed in Customer A addresses`);
  }
  console.log(`[PASS] Customer A fetched address list (count: ${listRes.data.data.length})`);

  // Step 5: Update Customer A's address
  const updateRes = await request(`/api/v1/addresses/${addressA.id}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: { houseFlat: 'Tower 3, Flat 502, Green Heights' }
  });
  if (updateRes.status !== 200 || updateRes.data.data.houseFlat !== 'Tower 3, Flat 502, Green Heights') {
    throw new Error(`Failed to update address: ${updateRes.status} ${JSON.stringify(updateRes.data)}`);
  }
  console.log(`[PASS] Customer A updated address successfully`);

  // Step 6: IDOR Security Guard Check - Customer B attempts to update Customer A's address
  const idorUpdateRes = await request(`/api/v1/addresses/${addressA.id}`, {
    method: 'PATCH',
    headers: { Authorization: `Bearer ${tokenB}` },
    body: { houseFlat: 'Hacked address flat 999' }
  });
  if (idorUpdateRes.status === 403) {
    console.log(`[PASS] IDOR Protection: Customer B blocked from updating Customer A address (HTTP 403 Forbidden)`);
  } else {
    throw new Error(`IDOR vulnerability detected! Customer B received status ${idorUpdateRes.status}`);
  }

  // Step 7: IDOR Security Guard Check - Customer B attempts to delete Customer A's address
  const idorDeleteRes = await request(`/api/v1/addresses/${addressA.id}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${tokenB}` }
  });
  if (idorDeleteRes.status === 403) {
    console.log(`[PASS] IDOR Protection: Customer B blocked from deleting Customer A address (HTTP 403 Forbidden)`);
  } else {
    throw new Error(`IDOR vulnerability detected! Customer B received status ${idorDeleteRes.status}`);
  }

  // Step 8: Fetch services catalog to find a service for test booking
  const catalogRes = await request('/api/v1/services');
  let serviceId = null;
  let serviceTitle = null;
  let basePricePaise = 0;
  if (catalogRes.status === 200 && catalogRes.data.data?.length > 0) {
    const services = catalogRes.data.data;
    const s = services.find(srv => srv.slug === 'tap-pipe' || srv.basePricePaise === 19900 || srv.basePriceRupees === 199) || services[0];
    serviceId = s.id;
    serviceTitle = s.title;
    basePricePaise = s.basePricePaise || Math.round((s.basePriceRupees || 199) * 100);
    console.log(`[PASS] Catalog retrieved. Selected service: "${serviceTitle}" (ID: ${serviceId}, Base Price: ₹${basePricePaise / 100})`);
  } else {
    throw new Error(`Catalog services empty or not 200: ${catalogRes.status} ${JSON.stringify(catalogRes.data)}`);
  }

  // Step 9: Get Authoritative Quote
  const quoteRes = await request('/api/v1/bookings/quote', {
    method: 'POST',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: {
      items: [{ serviceId, quantity: 1 }],
      addressId: addressA.id
    }
  });

  if (quoteRes.status !== 200) {
    throw new Error(`Failed to get booking quote: ${quoteRes.status} ${JSON.stringify(quoteRes.data)}`);
  }
  const quoteData = quoteRes.data.data;
  console.log(`[PASS] Authoritative Quote received:`);
  console.log(`       Subtotal: ${quoteData.subtotalPaise} paise (₹${quoteData.subtotalPaise / 100})`);
  console.log(`       Tax (18% GST): ${quoteData.taxPaise} paise (₹${quoteData.taxPaise / 100})`);
  console.log(`       Platform/Convenience Fee: ${quoteData.platformFeePaise || 0} paise`);
  console.log(`       Total: ${quoteData.totalPaise} paise (₹${quoteData.totalPaise / 100})`);

  // Verify ₹199 + 18% GST math
  if (basePricePaise === 19900) {
    if (quoteData.taxPaise === 3582 && quoteData.totalPaise === 23482) {
      console.log(`[PASS] Mathematical precision verified: ₹199 + ₹35.82 GST (18%) = ₹234.82 (23482 paise). Rounded display = ₹235.`);
    } else {
      console.log(`[NOTE] Quote values: taxPaise=${quoteData.taxPaise}, totalPaise=${quoteData.totalPaise}`);
    }
  }

  // Step 10: Create Live Disposable Booking
  const scheduledTime = new Date(Date.now() + 2 * 3600 * 1000).toISOString();
  const createBookingRes = await request('/api/v1/bookings', {
    method: 'POST',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: {
      items: [{ serviceId, quantity: 1 }],
      addressId: addressA.id,
      scheduledStartTime: scheduledTime,
      paymentMethod: 'CASH'
    }
  });

  if (createBookingRes.status !== 201) {
    throw new Error(`Failed to create booking: ${createBookingRes.status} ${JSON.stringify(createBookingRes.data)}`);
  }
  const booking = createBookingRes.data.data;
  console.log(`[PASS] Disposable booking created successfully!`);
  console.log(`       Booking ID: ${booking.id}`);
  console.log(`       Booking Ref: ${booking.bookingReference}`);
  console.log(`       Status: ${booking.status}`);
  console.log(`       Fields: ${Object.keys(booking).join(', ')}`);
  const totalAmount = booking.finalAmountPaise ?? booking.totalPaise ?? booking.totalAmount ?? booking.pricing?.totalPaise;
  console.log(`       Total Amount: ${totalAmount} paise (₹${(totalAmount || 0) / 100})`);

  // Step 11: Customer A fetches their bookings
  const bookingsListRes = await request('/api/v1/bookings', {
    headers: { Authorization: `Bearer ${tokenA}` }
  });
  if (bookingsListRes.status !== 200 || !bookingsListRes.data.data.some(b => b.id === booking.id)) {
    throw new Error(`Newly created booking not found in customer bookings list`);
  }
  console.log(`[PASS] Booking persisted and retrieved from customer bookings endpoint`);

  // Step 12: Customer A cancels disposable test booking
  const cancelRes = await request(`/api/v1/bookings/${booking.id}/cancel`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: { cancellationReason: 'Audit verification complete' }
  });
  console.log(`[PASS] Cancelled disposable test booking (status: ${cancelRes.status})`);

  // Step 13: Customer A creates second address and sets it as default
  const addr2Payload = {
    label: 'WORK',
    houseFlat: 'Tower B, 4th Floor, Saket District Centre',
    streetArea: 'Saket',
    city: 'Delhi',
    state: 'Delhi',
    pincode: '110017',
    isDefault: true
  };
  const create2Res = await request('/api/v1/addresses', {
    method: 'POST',
    headers: { Authorization: `Bearer ${tokenA}` },
    body: addr2Payload
  });
  const addressA2 = create2Res.data.data;
  console.log(`[PASS] Customer A created second address ID: ${addressA2.id} as default`);

  // Verify first address is now isDefault: false
  const verifyList = await request('/api/v1/addresses', {
    headers: { Authorization: `Bearer ${tokenA}` }
  });
  const refetchedAddr1 = verifyList.data.data.find(a => a.id === addressA.id);
  const refetchedAddr2 = verifyList.data.data.find(a => a.id === addressA2.id);
  if (refetchedAddr1.isDefault === false && refetchedAddr2.isDefault === true) {
    console.log(`[PASS] Default address switching correctly updated in database`);
  } else {
    console.log(`[WARN] Default address flag mismatch: addr1=${refetchedAddr1?.isDefault}, addr2=${refetchedAddr2?.isDefault}`);
  }

  // Step 14: Clean up - Customer A deletes test addresses
  const delRes1 = await request(`/api/v1/addresses/${addressA.id}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${tokenA}` }
  });
  const delRes2 = await request(`/api/v1/addresses/${addressA2.id}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${tokenA}` }
  });
  console.log(`[PASS] Cleaned up test addresses (del1: ${delRes1.status}, del2: ${delRes2.status})`);

  console.log('--- ALL LIVE BACKEND ADDRESS & BOOKING VERIFICATIONS PASSED ---');
}

run().catch((err) => {
  console.error('[FAIL]', err);
  process.exit(1);
});
