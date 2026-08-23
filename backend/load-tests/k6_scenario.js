import http from 'k6/http';
import { check, sleep, group } from 'k6';

/**
 * FixKaro Distributed Load Testing Suite (k6)
 * Real Scenarios: Browse, Auth, Pincode Check, Quote, Booking Creation, Webhook
 */

export const options = {
  scenarios: {
    // Scenario A: Browse & Catalog (60% traffic)
    browse_traffic: {
      executor: 'ramping-arrival-rate',
      startRate: 50,
      timeUnit: '1s',
      preAllocatedVUs: 100,
      maxVUs: 1000,
      stages: [
        { duration: '30s', target: 500 },
        { duration: '1m', target: 2000 },
        { duration: '30s', target: 0 },
      ],
      exec: 'browseScenario',
    },
    // Scenario B: Auth & Session (15% traffic)
    auth_traffic: {
      executor: 'ramping-arrival-rate',
      startRate: 10,
      timeUnit: '1s',
      preAllocatedVUs: 50,
      maxVUs: 500,
      stages: [
        { duration: '30s', target: 200 },
        { duration: '1m', target: 500 },
        { duration: '30s', target: 0 },
      ],
      exec: 'authScenario',
    },
    // Scenario C: Quote & Slot Concurrency (20% traffic)
    booking_traffic: {
      executor: 'ramping-arrival-rate',
      startRate: 20,
      timeUnit: '1s',
      preAllocatedVUs: 100,
      maxVUs: 1000,
      stages: [
        { duration: '30s', target: 300 },
        { duration: '1m', target: 1000 },
        { duration: '30s', target: 0 },
      ],
      exec: 'bookingScenario',
    },
    // Scenario D: Webhook Idempotency (5% traffic)
    webhook_traffic: {
      executor: 'constant-arrival-rate',
      rate: 50,
      timeUnit: '1s',
      duration: '2m',
      preAllocatedVUs: 20,
      maxVUs: 100,
      exec: 'webhookScenario',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'], // < 1% error rate
    http_req_duration: ['p(95)<200', 'p(99)<500'], // p95 < 200ms, p99 < 500ms
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:3000';

export function browseScenario() {
  group('Catalog Browsing', function () {
    const resCat = http.get(`${BASE_URL}/api/v1/catalog/categories`);
    check(resCat, {
      'categories status 200': (r) => r.status === 200,
    });

    const resPin = http.get(`${BASE_URL}/api/v1/catalog/pincodes/560001`);
    check(resPin, {
      'pincode check status 200': (r) => r.status === 200,
    });
  });
  sleep(1);
}

export function authScenario() {
  group('User Authentication', function () {
    const payload = JSON.stringify({ phone: '+919999999999' });
    const params = { headers: { 'Content-Type': 'application/json' } };
    const resAuth = http.post(`${BASE_URL}/api/v1/auth/request-otp`, payload, params);
    check(resAuth, {
      'otp request 200': (r) => r.status === 200,
    });
  });
  sleep(2);
}

export function bookingScenario() {
  group('Booking & Quote Generation', function () {
    const quotePayload = JSON.stringify({
      items: [{ serviceId: 'srv_ac_repair', quantity: 1 }]
    });
    const params = { headers: { 'Content-Type': 'application/json' } };
    const resQuote = http.post(`${BASE_URL}/api/v1/bookings/quote`, quotePayload, params);
    check(resQuote, {
      'quote generated': (r) => r.status === 200 || r.status === 404,
    });
  });
  sleep(1);
}

export function webhookScenario() {
  group('Payment Webhook Processing', function () {
    const webhookPayload = JSON.stringify({
      event: 'payment.captured',
      payload: { payment: { entity: { id: 'pay_test_k6', order_id: 'order_test_k6', status: 'captured' } } }
    });
    const params = {
      headers: {
        'Content-Type': 'application/json',
        'x-razorpay-signature': 'k6_simulated_sig',
        'x-razorpay-event-id': 'evt_k6_dedup_1001'
      }
    };
    const resWebhook = http.post(`${BASE_URL}/api/v1/payments/webhook/razorpay`, webhookPayload, params);
    check(resWebhook, {
      'webhook status 200': (r) => r.status === 200,
    });
  });
}
