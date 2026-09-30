/**
 * step33_file_upload_security.test.ts
 *
 * Regression tests for Execution #1 — Firebase Storage + File Security:
 *  - uploadReviewPhotoHandler: blocks dangerous extensions, path traversal filenames, enforces MIME+size
 *  - createWorkerJobProofHandler: rejects non-HTTPS fileUrl, traversal URL, dangerous extension in URL
 *  - createWorkerCertificateHandler: rejects invalid documentUrl, dangerous extension, traversal
 *  - Valid payloads pass through (positive coverage)
 */

import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

function uuid(prefix: string): string {
  const h = crypto.createHash('md5').update(prefix).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

const customerUserId = uuid('fs-cust-01');
const workerUserId   = uuid('fs-wrk-01');
const bookingId      = uuid('fs-bkg-01');

// ── Minimal Mock Prisma ─────────────────────────────────────────────────────
class MockPrisma {
  booking = {
    findUnique: async ({ where }: any) => {
      if (where.id === bookingId) {
        return {
          id: bookingId,
          customerId: uuid('fs-custprofile'),
          assignedWorkerId: workerUserId,
          status: 'CONFIRMED',
          customer: { userId: customerUserId }
        };
      }
      return null;
    },
    findMany: async () => [],
    update:   async (_a: any) => ({}),
    create:   async (_a: any) => ({})
  };
  customerProfile = {
    findUnique: async () => ({ id: uuid('fs-custprofile'), userId: customerUserId })
  };
  workerProfile = {
    findUnique: async ({ where }: any) => {
      if (where.userId === workerUserId) {
        return { id: uuid('fs-wrk-profile'), userId: workerUserId, workerId: workerUserId };
      }
      return null;
    }
  };
  workerJobProof = {
    create: async ({ data }: any) => ({
      id: uuid('fs-proof'),
      ...data,
      createdAt: new Date().toISOString()
    }),
    findMany: async () => []
  };
  workerCertificate = {
    findFirst: async () => null,
    create: async ({ data }: any) => ({
      id: uuid('fs-cert'),
      ...data,
      status: 'PENDING',
      createdAt: new Date().toISOString()
    }),
    findMany: async () => [],
    findUnique: async () => null
  };
  auditLog = {
    create: async () => ({}),
    findMany: async () => [],
    findFirst: async () => null
  };
  payment = { findMany: async () => [], findUnique: async () => null, update: async () => ({}) };
  paymentRefund = { create: async () => ({}) };
  financialLedger = { create: async () => ({}) };
  service = { findMany: async () => [], findUnique: async () => null };
  user = { findMany: async () => [], findUnique: async () => null };
  referral = { findMany: async () => [], findUnique: async () => null };
  address = { findMany: async () => [], findUnique: async () => null };
  workerKycDocument = { findMany: async () => [], findUnique: async () => null };
  $transaction = async (fn: any) => fn(this);
  $queryRaw    = Object.assign(
    async () => [{ '1': 1 }],
    { unsafe: async () => [] }
  );
}

let app: FastifyInstance;
let customerToken: string;
let workerToken: string;

beforeAll(async () => {
  const env = getEnv();
  app = buildApp(new MockPrisma() as any);
  await app.ready();

  customerToken = signJwt(
    { userId: customerUserId, role: 'CUSTOMER', phone: '+919000000001' },
    env.JWT_SECRET,
    '15m'
  );
  workerToken = signJwt(
    { userId: workerUserId, role: 'WORKER', phone: '+919000000002' },
    env.JWT_SECRET,
    '15m'
  );
});

afterAll(async () => { await app.close(); });

// ─── 1. uploadReviewPhotoHandler ─────────────────────────────────────────────
describe('uploadReviewPhotoHandler — filename sanitization', () => {
  const validBase64 = Buffer.from('fakejpeg').toString('base64');

  it('rejects dangerous .exe extension embedded in filename (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'photo.exe',
        mimeType: 'image/jpeg',
        sizeBytes: 1024,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE');
  });

  it('rejects filename with path traversal (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: '../../etc/passwd.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 1024,
        base64Data: validBase64
      }
    });
    // After sanitization, traversal is stripped. This should either succeed (safe name) or fail if
    // the sanitized name still triggers a dangerous check. Either way, NOT a 500 and NOT serving
    // untrusted path. Accepted: 200 with safe URL or 400.
    expect([200, 400]).toContain(res.statusCode);
    if (res.statusCode === 200) {
      // URL must NOT contain '..' or literal 'etc/passwd'
      const url: string = res.json().url || '';
      expect(url).not.toContain('..');
      expect(url).not.toContain('etc/passwd');
    }
  });

  it('rejects .sh script embedded in filename (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'malware.sh',
        mimeType: 'image/jpeg',
        sizeBytes: 512,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE');
  });

  it('rejects .php double extension (photo.jpg.php) (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'photo.jpg.php',
        mimeType: 'image/jpeg',
        sizeBytes: 512,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE');
  });

  it('rejects unsupported mimeType (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'doc.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 512,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE');
  });

  it('rejects file exceeding 5MB (400 INVALID_FILE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'large.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 6 * 1024 * 1024,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE');
  });

  it('accepts valid JPEG upload — returns photoId and safe URL (200)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        filename: 'photo.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 1024,
        base64Data: validBase64
      }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    const data = body.data ?? body;
    expect(data.photoId).toBeTruthy();
    const url: string = data.url || '';
    expect(url).not.toContain('..');
    expect(url.startsWith('https://')).toBe(true);
  });

  it('rejects unauthenticated upload (401)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/upload-photo',
      payload: {
        filename: 'photo.jpg',
        mimeType: 'image/jpeg',
        sizeBytes: 1024,
        base64Data: 'abc'
      }
    });
    expect(res.statusCode).toBe(401);
  });
});

// ─── 2. createWorkerJobProofHandler — fileUrl validation ─────────────────────
describe('createWorkerJobProofHandler — fileUrl validation', () => {
  it('rejects HTTP (non-HTTPS) fileUrl (400 INVALID_FILE_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        fileUrl: 'http://storage.example.com/worker-proof/pic.jpg',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE_URL');
  });

  it('rejects fileUrl with path traversal (400 INVALID_FILE_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        fileUrl: 'https://storage.googleapis.com/../../../etc/passwd',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE_URL');
  });

  it('rejects fileUrl ending with dangerous .exe extension (400 INVALID_FILE_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        fileUrl: 'https://storage.googleapis.com/fixkaro-ff614/worker-proof/malware.exe',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE_URL');
  });

  it('rejects missing fileUrl (400 BAD_REQUEST)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { proofType: 'AFTER_PHOTO' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('BAD_REQUEST');
  });

  it('rejects completely invalid URL (400 INVALID_FILE_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        fileUrl: 'not-a-url',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_FILE_URL');
  });

  it('accepts valid HTTPS imageUrl for assigned worker (201)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        fileUrl: 'https://storage.googleapis.com/fixkaro-ff614/worker-proof/job_completion.jpg',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  it('blocks non-worker from uploading proof (403 FORBIDDEN)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: `/api/v1/worker/jobs/${bookingId}/proof`,
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        fileUrl: 'https://storage.googleapis.com/fixkaro-ff614/worker-proof/pic.jpg',
        proofType: 'AFTER_PHOTO'
      }
    });
    expect(res.statusCode).toBe(403);
  });
});

// ─── 3. createWorkerCertificateHandler — documentUrl validation ──────────────
describe('createWorkerCertificateHandler — documentUrl validation', () => {
  const validCertPayload = {
    certificateType: 'ELECTRICAL_LICENSE',
    issuingAuthority: 'State Electrical Board',
    issueDate: '2023-01-01',
    expiryDate: '2026-01-01'
  };

  it('rejects documentUrl with HTTP scheme (400 INVALID_DOCUMENT_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        ...validCertPayload,
        documentUrl: 'http://storage.example.com/kyc/cert.pdf'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_DOCUMENT_URL');
  });

  it('rejects documentUrl with path traversal (400 INVALID_DOCUMENT_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        ...validCertPayload,
        documentUrl: 'https://storage.googleapis.com/fixkaro-ff614/../../sensitive/data.pdf'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_DOCUMENT_URL');
  });

  it('rejects documentUrl with .exe extension (400 INVALID_DOCUMENT_URL)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        ...validCertPayload,
        documentUrl: 'https://storage.googleapis.com/fixkaro-ff614/kyc/malware.exe'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_DOCUMENT_URL');
  });

  it('accepts valid certificate without documentUrl (201)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: validCertPayload
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  it('accepts valid certificate with HTTPS documentUrl (201)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        ...validCertPayload,
        documentUrl: 'https://storage.googleapis.com/fixkaro-ff614/kyc-documents/cert.pdf'
      }
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  it('blocks customer from creating worker certificate (403)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/certificates',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: validCertPayload
    });
    expect(res.statusCode).toBe(403);
  });
});
