import crypto from 'node:crypto';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, setEnvForTesting } from '../src/config/env.js';
import { clearGoogleTokenCache } from '../src/services/google-auth.service.js';
import { sendPush, sendPushToUser } from '../src/services/push.service.js';
import { MAX_UPLOAD_BYTES } from '../src/routes/upload.routes.js';
import { signJwt } from '../src/utils/crypto.js';

// Mock-only: no database, no network.
const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const FIREBASE = {
  FIREBASE_PROJECT_ID: 'demo',
  FIREBASE_CLIENT_EMAIL: 'svc@demo.iam.gserviceaccount.com',
  // As it usually sits in an env file
  FIREBASE_PRIVATE_KEY: (privateKey.export({ type: 'pkcs8', format: 'pem' }) as string).replace(/\n/g, '\\n'),
  FIREBASE_STORAGE_BUCKET: 'demo.firebasestorage.app'
};
const OFF = { FIREBASE_PROJECT_ID: undefined, FIREBASE_CLIENT_EMAIL: undefined, FIREBASE_PRIVATE_KEY: undefined, FIREBASE_STORAGE_BUCKET: undefined };

const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status });
let calls: Array<{ url: string; init: any }>;
let respond: (url: string, n: number) => Response | Error;

beforeEach(() => {
  clearGoogleTokenCache();
  setEnvForTesting(FIREBASE);
  calls = [];
  respond = () => json(200, {});
  vi.stubGlobal('fetch', async (url: string, init: any) => {
    calls.push({ url, init });
    if (url.includes('oauth2')) return json(200, { access_token: 'google-token', expires_in: 3600 });
    const res = respond(url, calls.filter((c) => !c.url.includes('oauth2')).length);
    if (res instanceof Error) throw res;
    return res;
  });
});

afterEach(() => {
  vi.unstubAllGlobals();
  setEnvForTesting(OFF);
});

describe('Push notifications', () => {
  const msg = { title: 'T', body: 'B', data: { bookingId: 'b1' } };

  it('uses the current FCM API with a correctly signed service-account token', async () => {
    expect(await sendPush('device-1', msg)).toBe('DELIVERED');
    const assertion = new URLSearchParams(calls[0].init.body).get('assertion')!;
    const [h, p, s] = assertion.split('.');
    expect(crypto.createVerify('RSA-SHA256').update(`${h}.${p}`).verify(publicKey, s, 'base64url')).toBe(true);
    expect(calls[1].url).toBe('https://fcm.googleapis.com/v1/projects/demo/messages:send');
    expect(calls[1].init.headers.Authorization).toBe('Bearer google-token');
    expect(JSON.parse(calls[1].init.body).message).toMatchObject({ token: 'device-1', notification: { title: 'T' }, data: { bookingId: 'b1' } });

    await sendPush('device-1', msg);
    expect(calls.filter((c) => c.url.includes('oauth2'))).toHaveLength(1);
  });

  it('retries a timeout or server error, but not a rejected message', async () => {
    respond = (_u, n) => (n === 1 ? new Error('timeout') : json(200, {}));
    expect(await sendPush('d', msg)).toBe('DELIVERED');
    calls = [];
    respond = () => json(503, {});
    expect(await sendPush('d', msg)).toBe('FAILED');
    expect(calls).toHaveLength(2);
    calls = [];
    respond = () => json(400, { error: { details: [{ errorCode: 'INVALID_ARGUMENT' }] } });
    expect(await sendPush('d', msg)).toBe('FAILED');
    expect(calls).toHaveLength(1);
  });

  it('forgets a device that no longer exists', async () => {
    respond = () => json(404, { error: { details: [{ errorCode: 'UNREGISTERED' }] } });
    const deleteMany = vi.fn();
    const prisma = { deviceFcmToken: { findUnique: async () => ({ token: 'dead' }), deleteMany } };
    expect(await sendPushToUser(prisma, 'u1', msg)).toBe(false);
    expect(deleteMany).toHaveBeenCalledWith({ where: { userId: 'u1', token: 'dead' } });
  });

  it('stays off, without errors, until configured', async () => {
    setEnvForTesting(OFF);
    expect(await sendPush('d', msg)).toBe('NOT_CONFIGURED');
    expect(calls).toHaveLength(0);
  });
});

describe('Shared phones', () => {
  it('a new sign-in takes the device over from the previous user', async () => {
    const rows = [{ userId: 'old', token: 'phone-1' }];
    const app = buildApp({
      user: { findUnique: async () => null },
      deviceFcmToken: {
        deleteMany: async ({ where }: any) => {
          for (let i = rows.length - 1; i >= 0; i--) {
            if (rows[i].token === where.token && rows[i].userId !== where.userId.not) rows.splice(i, 1);
          }
        },
        upsert: async ({ create }: any) => void rows.push({ userId: create.userId, token: create.token })
      }
    } as any);
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/notifications/fcm-token',
      headers: { authorization: `Bearer ${signJwt({ userId: 'new', role: 'WORKER' }, getEnv().JWT_SECRET)}` },
      payload: { token: 'phone-1' }
    });
    expect(res.statusCode).toBe(200);
    expect(rows).toEqual([{ userId: 'new', token: 'phone-1' }]);
    await app.close();
  });
});

describe('Uploads', () => {
  const JPEG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(200, 1)]);
  const PDF = Buffer.from('%PDF-1.4 test document');
  let app: FastifyInstance;

  beforeEach(() => {
    app = buildApp({
      user: { findUnique: async () => null },
      booking: {
        findUnique: async () => ({ id: 'bk1', customer: { userId: 'cust' }, assignedWorker: { userId: 'work' } })
      }
    } as any);
  });
  afterEach(() => app.close());

  const upload = (path: string, role: string, userId: string, body: Buffer = JPEG, type = 'image/jpeg') =>
    app.inject({
      method: 'POST',
      url: `/api/v1/uploads/${path}`,
      headers: { authorization: `Bearer ${signJwt({ userId, role }, getEnv().JWT_SECRET)}`, 'content-type': type },
      payload: body
    });

  it('stores a file privately under its owner and returns a tokened link', async () => {
    const res = await upload('kyc', 'WORKER', 'work');
    expect(res.statusCode).toBe(201);
    expect(res.json().data.url).toMatch(/^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/demo\.firebasestorage\.app\/o\/kyc-documents%2Fwork%2F[0-9a-f-]{36}\.jpg\?alt=media&token=[0-9a-f-]{36}$/);
    const sent = calls.at(-1)!;
    expect(sent.url).toContain('storage.googleapis.com/upload');
    expect(Buffer.from(sent.init.body).includes(JPEG)).toBe(true);
  });

  it('accepts booking photos only from the people on that booking', async () => {
    expect((await upload('review?bookingId=bk1', 'CUSTOMER', 'cust')).statusCode).toBe(201);
    expect((await upload('review?bookingId=bk1', 'CUSTOMER', 'stranger')).statusCode).toBe(403);
    expect((await upload('job-proof?bookingId=bk1', 'WORKER', 'work')).statusCode).toBe(201);
    expect((await upload('job-proof?bookingId=bk1', 'WORKER', 'other')).statusCode).toBe(403);
    expect((await upload('review', 'CUSTOMER', 'cust')).statusCode).toBe(400);
    expect((await upload('kyc', 'CUSTOMER', 'cust')).statusCode).toBe(403);
  });

  it('rejects disguised, oversized and unknown uploads', async () => {
    expect((await upload('kyc', 'WORKER', 'work', Buffer.from('<script>alert(1)</script>'))).statusCode).toBe(415);
    expect((await upload('support', 'WORKER', 'work', PDF, 'application/pdf')).statusCode).toBe(415);
    expect((await upload('kyc', 'WORKER', 'work', PDF, 'application/pdf')).statusCode).toBe(201);
    expect((await upload('kyc', 'WORKER', 'work', Buffer.alloc(MAX_UPLOAD_BYTES + 1, 0xff))).statusCode).toBe(413);
    expect((await upload('constructor', 'WORKER', 'work')).statusCode).toBe(404);
  });

  it('needs sign-in, and says so clearly when storage is not set up', async () => {
    const anon = await app.inject({ method: 'POST', url: '/api/v1/uploads/kyc', headers: { 'content-type': 'image/jpeg' }, payload: JPEG });
    expect(anon.statusCode).toBe(401);
    setEnvForTesting(OFF);
    expect((await upload('kyc', 'WORKER', 'work')).json().error.code).toBe('UPLOADS_UNAVAILABLE');
  });
});

describe('Client IP behind a proxy', () => {
  const ipWith = async (trustProxy: string) => {
    const before = getEnv().TRUST_PROXY;
    setEnvForTesting({ TRUST_PROXY: trustProxy });
    const app = buildApp();
    app.get('/test-ip', async (req) => ({ ip: req.ip }));
    const res = await app.inject({
      url: '/test-ip',
      remoteAddress: '172.18.0.5',
      headers: { 'x-forwarded-for': '6.6.6.6, 203.0.113.9' }
    });
    await app.close();
    setEnvForTesting({ TRUST_PROXY: before });
    return res.json().ip;
  };

  it('uses the address nginx saw, and ignores one the client made up', async () => {
    expect(await ipWith('1')).toBe('203.0.113.9');
    expect(await ipWith('false')).toBe('172.18.0.5');
  });
});
