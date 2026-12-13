/**
 * Uploads against a local stand-in for the Cloud Storage API: objects are private (no unsigned read, no
 * listing), reads need a valid unexpired V4 signature, and the API hands out only such URLs.
 * This is the storage API the production code calls (Firebase Storage = Cloud Storage); nothing leaves
 * the machine. It does not prove the real bucket's settings.
 */
import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';
import http from 'node:http';
import crypto from 'node:crypto';
import { AddressInfo } from 'node:net';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { getEnv, resetEnvForTesting } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';
import { clearGoogleTokenCache } from '../src/services/google-auth.service.js';
import { deleteStoredFile, signObjectUrl } from '../src/services/file-storage.service.js';

const BUCKET = 'demo.firebasestorage.app';
const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});

const objects = new Map<string, Buffer>();

/** Verifies a V4 signature the way Cloud Storage does, from the request it received. */
function signatureValid(url: URL, host: string): boolean {
  const signature = url.searchParams.get('X-Goog-Signature');
  const stamp = url.searchParams.get('X-Goog-Date');
  const expires = Number(url.searchParams.get('X-Goog-Expires'));
  if (!signature || !stamp) return false;
  const issued = Date.parse(stamp.replace(/^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)Z$/, '$1-$2-$3T$4:$5:$6Z'));
  if (Date.now() > issued + expires * 1000) return false;
  const query = url.search.slice(1).split('&X-Goog-Signature=')[0];
  const canonical = ['GET', url.pathname, query, `host:${host}`, '', 'host', 'UNSIGNED-PAYLOAD'].join('\n');
  const toSign = ['GOOG4-RSA-SHA256', stamp, `${stamp.slice(0, 8)}/auto/storage/goog4_request`, crypto.createHash('sha256').update(canonical).digest('hex')].join('\n');
  return crypto.createVerify('RSA-SHA256').update(toSign).verify(publicKey, signature, 'hex');
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url!, `http://${req.headers.host}`);
  const chunks: Buffer[] = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    const body = Buffer.concat(chunks);
    const done = (status: number, payload: Buffer | string = '') => { res.writeHead(status); res.end(payload); };
    if (req.method === 'POST' && url.pathname === `/upload/storage/v1/b/${BUCKET}/o`) {
      if (req.headers.authorization !== 'Bearer mock-token') return done(401);
      const text = body.toString('latin1');
      const name = JSON.parse(text.slice(text.indexOf('{'), text.indexOf('}') + 1)).name as string;
      objects.set(name, body);
      return done(200, '{}');
    }
    if (req.method === 'DELETE' && url.pathname.startsWith(`/storage/v1/b/${BUCKET}/o/`)) {
      if (req.headers.authorization !== 'Bearer mock-token') return done(401);
      return done(objects.delete(decodeURIComponent(url.pathname.split('/o/')[1])) ? 204 : 404);
    }
    // A private bucket: no listing, and no read without a signature
    const name = decodeURIComponent(url.pathname.replace(`/${BUCKET}/`, ''));
    if (req.method !== 'GET' || !signatureValid(url, req.headers.host!)) return done(403);
    return objects.has(name) ? done(200, objects.get(name)) : done(404);
  });
});

describe('Uploads are private and opened only by signed URLs', () => {
  assertAllowedTestDatabase(process.env.DATABASE_URL ?? '');
  const prisma = new PrismaClient();
  const tag = String(Date.now()).slice(-7);
  const saved = { ...process.env };
  const realFetch = globalThis.fetch;
  let app: FastifyInstance;
  let base = ''; let worker = ''; let workerId = '';

  beforeAll(async () => {
    await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
    base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
    Object.assign(process.env, {
      STORAGE_API_BASE: base, FIREBASE_STORAGE_BUCKET: BUCKET, FIREBASE_PROJECT_ID: 'demo',
      FIREBASE_CLIENT_EMAIL: 'svc@demo.iam.gserviceaccount.com', FIREBASE_PRIVATE_KEY: privateKey,
    });
    resetEnvForTesting();
    clearGoogleTokenCache();
    // Only Google's token endpoint is faked; storage requests go to the stand-in over real HTTP
    vi.stubGlobal('fetch', async (url: any, init?: any) =>
      String(url).startsWith('https://oauth2.googleapis.com/')
        ? new Response(JSON.stringify({ access_token: 'mock-token', expires_in: 3600 }))
        : realFetch(url, init));
    app = buildApp(prisma);
    await app.ready();
    workerId = (await prisma.user.create({ data: { phone: `+9160${tag}01`, role: 'WORKER' } })).id;
    await prisma.workerProfile.create({ data: { userId: workerId, fullName: 'Storage Worker' } });
    worker = signJwt({ userId: workerId, role: 'WORKER' }, getEnv().JWT_SECRET, 3600);
  }, 60000);

  afterAll(async () => {
    vi.unstubAllGlobals();
    await prisma.workerKycDocument.deleteMany({ where: { workerId } });
    await prisma.workerProfile.deleteMany({ where: { userId: workerId } });
    await prisma.user.deleteMany({ where: { id: workerId } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
    server.close();
    process.env = saved;
    resetEnvForTesting();
    clearGoogleTokenCache();
  });

  const upload = (bytes: Buffer, type = 'image/jpeg', kind = 'kyc') =>
    app.inject({ method: 'POST', url: `/api/v1/uploads/${kind}`, headers: { authorization: `Bearer ${worker}`, 'content-type': type }, payload: bytes });
  const jpeg = (size = 64) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(size, 1)]);

  it('answers with a signed URL; the object cannot be read without it or listed', async () => {
    const response = await upload(jpeg());
    expect(response.statusCode, response.body).toBe(201);
    const url: string = response.json().data.url;
    expect(url).toContain('X-Goog-Signature=');
    expect(url).toContain('X-Goog-Expires=900');
    expect((await realFetch(url)).status).toBe(200);
    expect((await realFetch(url.split('?')[0])).status).toBe(403);
    expect((await realFetch(`${base}/${BUCKET}/`)).status).toBe(403);
    expect((await realFetch(url.replace(/X-Goog-Expires=900/, 'X-Goog-Expires=999999'))).status).toBe(403);
  });

  it('an expired signature opens nothing', async () => {
    const response = await upload(jpeg());
    const name = decodeURIComponent(new URL(response.json().data.url).pathname.replace(`/${BUCKET}/`, ''));
    const old = signObjectUrl(BUCKET, name, 60, new Date(Date.now() - 3600_000));
    expect((await realFetch(old)).status).toBe(403);
  });

  it('stores the plain reference when a client sends a signed URL back, and signs it again when shown', async () => {
    const url: string = (await upload(jpeg())).json().data.url;
    const submitted = await app.inject({
      method: 'POST', url: '/api/v1/worker/kyc/submit', headers: { authorization: `Bearer ${worker}` },
      payload: { documentType: 'AADHAAR', documentNumber: '123412341234', documentUrl: url },
    });
    expect([200, 201], submitted.body).toContain(submitted.statusCode);
    const row = await prisma.workerKycDocument.findFirstOrThrow({ where: { workerId } });
    expect(row.documentUrl).not.toContain('X-Goog');
    expect((await realFetch(row.documentUrl!)).status).toBe(403);
    expect(submitted.body).toContain('X-Goog-Signature=');
  });

  it('a worker cannot attach a file someone else uploaded, so cannot get it signed', async () => {
    const mine: string = (await upload(jpeg())).json().data.url;
    const other = mine.split('?')[0].replace(workerId, '00000000-0000-4000-8000-00000000abcd');
    // Alone, padded, or buried inside other text: all are refused
    for (const sent of [other, ` ${other}`, `see ${other} please`, `x${other}`]) {
      const response = await app.inject({
        method: 'POST', url: '/api/v1/worker/kyc/submit', headers: { authorization: `Bearer ${worker}` },
        payload: { documentType: 'PAN', documentNumber: 'ABCDE1234F', documentUrl: sent },
      });
      expect(response.statusCode, sent).toBe(403);
      expect(response.json().error.code).toBe('FILE_NOT_YOURS');
      expect(response.body).not.toContain('X-Goog-Signature');
    }
  });

  it('refuses files that are too large or not the allowed type', async () => {
    expect((await upload(jpeg(5 * 1024 * 1024 + 10))).statusCode).toBe(413);
    expect((await upload(Buffer.from('MZ this is a program'))).statusCode).toBe(415);
  });

  it('deleting removes the object', async () => {
    const url: string = (await upload(jpeg())).json().data.url;
    const before = objects.size;
    await deleteStoredFile(url);
    expect(objects.size).toBe(before - 1);
    expect((await realFetch(url)).status).toBe(404);
  });
});
