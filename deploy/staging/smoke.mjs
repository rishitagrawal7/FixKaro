// Staging smoke test, end to end against the real staging API and database:
// health -> OTP login (code read from the SMS stand-in) -> address -> booking (pay after service)
// -> booking is CONFIRMED -> cancel -> booking is CANCELLED. Exits non-zero on the first failure.
//
// Run on the server (the SMS stand-in is only reachable there):
//   node deploy/staging/smoke.mjs --api https://staging-api.example.in --phone +919000000001 --pincode 474001
// Or from your PC with an SSH tunnel:  ssh -L 8025:127.0.0.1:8025 ubuntu@<static-ip>
// Use a phone number reserved for testing; the test creates a customer, an address and one cancelled booking.
const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, v, i, all) => (v.startsWith('--') ? [...acc, [v.slice(2), all[i + 1]]] : acc), [])
);
const API = (args.api ?? process.env.SMOKE_API ?? '').replace(/\/$/, '');
const SMS = (args.sms ?? process.env.SMOKE_SMS ?? 'http://127.0.0.1:8025').replace(/\/$/, '');
const PHONE = args.phone ?? process.env.SMOKE_PHONE ?? '';
const PINCODE = args.pincode ?? process.env.SMOKE_PINCODE ?? '';
if (!/^https?:\/\//.test(API) || !/^\+91[6-9]\d{9}$/.test(PHONE) || !/^\d{6}$/.test(PINCODE)) {
  console.error('Usage: node smoke.mjs --api https://staging-api.<domain> --phone +91XXXXXXXXXX --pincode 474001 [--sms http://127.0.0.1:8025]');
  process.exit(2);
}

let token = '';
const results = [];
const step = async (name, fn) => {
  const t0 = Date.now();
  try {
    const detail = await fn();
    results.push(name);
    console.log(`PASS ${name} (${Date.now() - t0} ms)${detail ? ` - ${detail}` : ''}`);
  } catch (err) {
    console.error(`FAIL ${name}: ${err.message}`);
    console.error(`Passed before failing: ${results.join(', ') || 'none'}`);
    process.exit(1);
  }
};
const call = async (method, path, body) => {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: { ...(body ? { 'content-type': 'application/json' } : {}), ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(20000)
  });
  const text = await res.text();
  let json = {};
  try { json = text ? JSON.parse(text) : {}; } catch { /* not JSON */ }
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status} ${json.error?.code ?? ''} ${json.error?.message ?? text.slice(0, 120)}`);
  return json.data ?? json;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

await step('health and readiness', async () => {
  await call('GET', '/health');
  await call('GET', '/ready');
});

await step('OTP login through the SMS gateway', async () => {
  const before = await fetch(`${SMS}/last?to=${encodeURIComponent(PHONE)}`).then((r) => (r.ok ? r.json() : null)).catch(() => null);
  await call('POST', '/api/v1/auth/request-otp', { phone: PHONE });
  let otp = '';
  for (let i = 0; i < 20 && !otp; i++) {
    const last = await fetch(`${SMS}/last?to=${encodeURIComponent(PHONE)}`).then((r) => (r.ok ? r.json() : null)).catch(() => null);
    if (last && last.at !== before?.at) otp = (last.message.match(/\b(\d{6})\b/) ?? [])[1] ?? '';
    if (!otp) await sleep(500);
  }
  if (!otp) throw new Error(`no OTP reached the SMS gateway at ${SMS} (is the tunnel open?)`);
  const data = await call('POST', '/api/v1/auth/verify-otp', { phone: PHONE, otp });
  token = data.tokens?.accessToken ?? data.accessToken ?? '';
  if (!token) throw new Error('verify-otp returned no access token');
});

let service;
await step('catalog has a bookable service', async () => {
  const list = await call('GET', '/api/v1/services');
  service = (Array.isArray(list) ? list : list.services ?? []).find((s) => s.id);
  if (!service) throw new Error('no services in the catalog');
  return service.title ?? service.name ?? service.id;
});

let addressId;
await step('address in a served pincode', async () => {
  const served = await call('GET', `/api/v1/service-areas/check?pincode=${PINCODE}`);
  if (served.isServed === false) throw new Error(`pincode ${PINCODE} is not served: add it in admin first (runbook step 15)`);
  const addr = await call('POST', '/api/v1/addresses', {
    label: 'OTHER', houseFlat: 'Smoke test', streetArea: 'Staging check', city: 'Gwalior', state: 'Madhya Pradesh', pincode: PINCODE
  });
  addressId = addr.id;
  if (!addressId) throw new Error('address create returned no id');
});

let booking;
await step('booking, pay after service', async () => {
  const start = new Date(Date.now() + 2 * 86400000);
  start.setUTCHours(5, 30, 0, 0); // 11:00 IST, two days ahead
  booking = await call('POST', '/api/v1/bookings', {
    items: [{ serviceId: service.id, quantity: 1 }], addressId, paymentMethod: 'Pay on Completion',
    scheduledStartTime: start.toISOString(), notes: 'Staging smoke test, safe to ignore'
  });
  if (!booking.id) throw new Error('booking create returned no id');
  const saved = await call('GET', `/api/v1/bookings/${booking.id}`);
  if (saved.status !== 'CONFIRMED') throw new Error(`expected CONFIRMED, got ${saved.status}`);
  return `${saved.bookingReference ?? booking.id} CONFIRMED`;
});

await step('cancel', async () => {
  await call('POST', `/api/v1/bookings/${booking.id}/cancel`, { reason: 'Staging smoke test' });
  const saved = await call('GET', `/api/v1/bookings/${booking.id}`);
  if (saved.status !== 'CANCELLED') throw new Error(`expected CANCELLED, got ${saved.status}`);
  return 'CANCELLED';
});

await step('clean up the test address', async () => {
  await call('DELETE', `/api/v1/addresses/${addressId}`);
});

console.log(`\nSMOKE TEST PASSED: ${results.length} steps against ${API}`);
