import { describe, it, expect, beforeAll, afterAll, vi } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { setEnvForTesting, resetEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

// ── JWT helper ──────────────────────────────────────────────────────────────

const TEST_SECRET = 'super_secret_change_me_in_production_min_32_chars';

function makeToken(userId: string, role = 'CUSTOMER') {
  return signJwt({ userId, role }, TEST_SECRET, 3600);
}

// ── Shared mock state ───────────────────────────────────────────────────────

const CUST_USER_ID  = 'user-cust-001';
const REFER_USER_ID = 'user-ref-001';

const baseCustomerProfile = {
  id: 'profile-cust-001',
  referralCode: 'FKABC12345',
  referralsMade: [],
  referralReceived: null,
  bookings: [],
};

const referrerProfile = {
  id: 'profile-ref-001',
  referralCode: 'FKREF99999',
};

// Mutable overrides so individual tests can change behavior
let profileOverride: Record<string, any> | null = null;
let referralCreateOverride: (() => Promise<any>) | null = null;

function makeMockPrisma() {
  return {
    customerProfile: {
      findUnique: vi.fn(({ where }: any) => {
        // allow per-test override for the customer profile lookup
        if (profileOverride !== null && where?.userId === CUST_USER_ID) {
          return Promise.resolve(profileOverride);
        }
        if (where?.userId === CUST_USER_ID)  return Promise.resolve(baseCustomerProfile);
        if (where?.userId === REFER_USER_ID) return Promise.resolve(referrerProfile);
        if (where?.referralCode === 'FKREF99999') return Promise.resolve(referrerProfile);
        if (where?.referralCode === 'FKABC12345') return Promise.resolve(baseCustomerProfile);
        return Promise.resolve(null);
      }),
      update: vi.fn(({ data }: any) =>
        Promise.resolve({ ...baseCustomerProfile, ...data }),
      ),
    },
    referral: {
      create: vi.fn(() => {
        if (referralCreateOverride) return referralCreateOverride();
        return Promise.resolve({ id: 'ref-001', status: 'PENDING', appliedAt: new Date() });
      }),
      update: vi.fn(),
    },
    financialLedger: { create: vi.fn(() => Promise.resolve({})) },
    $transaction: vi.fn((ops: any[]) => Promise.all(ops)),
  } as any;
}

// ── Single shared app ───────────────────────────────────────────────────────

let app: FastifyInstance;

beforeAll(async () => {
  setEnvForTesting({ REFERRAL_REWARD_PAISE: 5000, JWT_SECRET: TEST_SECRET });
  app = buildApp(makeMockPrisma());
  await app.ready();
});

afterAll(async () => {
  await app.close();
  resetEnvForTesting();
});

// ── GET /referrals/me ───────────────────────────────────────────────────────

describe('GET /referrals/me', () => {
  it('returns 401 without auth token', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/referrals/me' });
    expect(res.statusCode).toBe(401);
  });

  it('returns 403 for non-customer role (WORKER)', async () => {
    const token = makeToken('worker-001', 'WORKER');
    const res = await app.inject({
      method: 'GET', url: '/api/v1/referrals/me',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(403);
  });

  it('returns 200 with referral code and reward config for authenticated customer', async () => {
    profileOverride = null; // use default
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'GET', url: '/api/v1/referrals/me',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(typeof body.data.referralCode).toBe('string');
    expect(body.data.rewardPerReferralPaise).toBe(5000);
    expect(Array.isArray(body.data.referrals)).toBe(true);
  });

  it('returns 404 when customer profile does not exist', async () => {
    profileOverride = null;
    // override findUnique to return null for unknown user
    const token = makeToken('user-unknown-9999');
    const res = await app.inject({
      method: 'GET', url: '/api/v1/referrals/me',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(404);
  });
});

// ── POST /referrals/apply ───────────────────────────────────────────────────

describe('POST /referrals/apply', () => {
  beforeAll(() => {
    profileOverride = null;
    referralCreateOverride = null;
  });

  it('returns 401 without auth token', async () => {
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply', payload: { code: 'FKREF99999' },
    });
    expect(res.statusCode).toBe(401);
  });

  it('returns 400 for empty code', async () => {
    profileOverride = null;
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: '' },
    });
    expect(res.statusCode).toBe(400);
    expect(JSON.parse(res.body).error.code).toBe('INVALID_CODE');
  });

  it('returns 400 for self-referral', async () => {
    profileOverride = null;
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: 'FKABC12345' }, // customer's own code
    });
    expect(res.statusCode).toBe(400);
    expect(JSON.parse(res.body).error.code).toBe('SELF_REFERRAL');
  });

  it('returns 404 for nonexistent code', async () => {
    profileOverride = null;
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: 'FKINVALID' },
    });
    expect(res.statusCode).toBe(404);
    expect(JSON.parse(res.body).error.code).toBe('INVALID_CODE');
  });

  it('returns 409 when referral already applied', async () => {
    profileOverride = { ...baseCustomerProfile, referralReceived: { id: 'existing-ref' } };
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: 'FKREF99999' },
    });
    profileOverride = null;
    expect(res.statusCode).toBe(409);
    expect(JSON.parse(res.body).error.code).toBe('ALREADY_APPLIED');
  });

  it('returns 201 PENDING for valid application', async () => {
    profileOverride = null;
    referralCreateOverride = null;
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: 'FKREF99999' },
    });
    expect(res.statusCode).toBe(201);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.status).toBe('PENDING');
    expect(body.data.referralId).toBeDefined();
  });

  it('returns 409 on race/concurrent duplicate (P2002)', async () => {
    profileOverride = null;
    const { PrismaClientKnownRequestError } = await import('@prisma/client/runtime/library');
    referralCreateOverride = () =>
      Promise.reject(
        new PrismaClientKnownRequestError('Unique constraint', {
          code: 'P2002',
          clientVersion: '5.0.0',
        }),
      );
    const token = makeToken(CUST_USER_ID);
    const res = await app.inject({
      method: 'POST', url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${token}` },
      payload: { code: 'FKREF99999' },
    });
    referralCreateOverride = null;
    expect(res.statusCode).toBe(409);
    expect(JSON.parse(res.body).error.code).toBe('ALREADY_APPLIED');
  });
});
