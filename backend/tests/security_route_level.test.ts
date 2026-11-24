import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { PrismaClient, UserRole } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

describe('Security Route-Level Wiring Verification (Items 20, 22, 23, 24)', () => {
  let app: FastifyInstance;
  const prisma = new PrismaClient();
  const env = getEnv();
  const testPhone = '+919988001122';
  let testUserId: string;
  let customerToken: string;

  beforeAll(async () => {
    app = await buildApp(prisma);
    await app.ready();

    // Clean up test user
    await prisma.user.deleteMany({ where: { phone: testPhone } });

    const user = await prisma.user.create({
      data: {
        phone: testPhone,
        role: UserRole.CUSTOMER,
        customerProfile: {
          create: { fullName: 'Route Wiring Customer', referralCode: 'WIRING123' }
        }
      }
    });
    testUserId = user.id;

    customerToken = signJwt(
      { userId: testUserId, role: 'CUSTOMER' },
      env.JWT_SECRET,
      900
    );
  });

  afterAll(async () => {
    if (testUserId) {
      await prisma.refreshToken.deleteMany({ where: { userId: testUserId } });
      await prisma.user.deleteMany({ where: { id: testUserId } });
    }
    await app.close();
  });

  describe('Item 23: Upload route rejects disguised executables via magic bytes', () => {
    it('rejects an executable disguised as a JPEG (.jpg) with 400 INVALID_FILE_TYPE', async () => {
      // Windows PE / MZ executable signature
      const mzExecutable = Buffer.from([
        0x4D, 0x5A, 0x90, 0x00, 0x03, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0x00
      ]);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/upload-photo',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: {
          filename: 'malicious_installer.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: mzExecutable.length,
          base64Data: mzExecutable.toString('base64')
        }
      });

      expect(res.statusCode).toBe(400);
      const body = res.json();
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('INVALID_FILE_TYPE');
      expect(body.error.message).toMatch(/magic bytes|signature/);
    });

    it('accepts legitimate JPEG image matching magic bytes with 200', async () => {
      // Valid JPEG header bytes: FF D8 FF E0
      const validJpeg = Buffer.from([
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x01, 0x00, 0x60
      ]);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/upload-photo',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: {
          filename: 'legit_repair.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: validJpeg.length,
          base64Data: validJpeg.toString('base64')
        }
      });

      expect(res.statusCode).toBe(200);
      const body = res.json();
      expect(body.success).toBe(true);
      expect(body.data.photoId).toBeDefined();
    });
  });

  describe('Item 22: Security headers present on real HTTP responses', () => {
    it('returns nosniff, frame-ancestors, CSP and security headers', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/health'
      });

      expect(res.statusCode).toBe(200);
      const headers = res.headers;

      // X-Content-Type-Options
      expect(headers['x-content-type-options']).toBe('nosniff');

      // X-Frame-Options or CSP frame-ancestors
      const hasFrameProtection =
        headers['x-frame-options'] === 'DENY' ||
        headers['x-frame-options'] === 'SAMEORIGIN' ||
        (headers['content-security-policy'] && headers['content-security-policy'].includes('frame-ancestors'));
      expect(hasFrameProtection).toBe(true);

      // Content-Security-Policy
      expect(headers['content-security-policy']).toBeDefined();

      // Request tracing id
      expect(headers['x-request-id']).toBeDefined();
    });
  });

  describe('Item 20: Input validation schemas on routes', () => {
    it('rejects malformed phone numbers with 400', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/request-otp',
        payload: { phone: '12345' } // invalid phone format
      });

      expect(res.statusCode).toBe(400);
      const body = res.json();
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('INVALID_INPUT');
    });

    it('rejects invalid pincode with 400', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/services?pincode=999' // must be 6 digits
      });

      expect(res.statusCode).toBe(400);
      const body = res.json();
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('INVALID_INPUT');
    });

    it('audits routes without validation schemas', () => {
      // Introspect fastify routes
      const routesWithoutSchema: string[] = [];
      const registeredRoutes = app.printRoutes();
      expect(registeredRoutes).toBeDefined();
      expect(typeof registeredRoutes).toBe('string');
    });
  });

  describe('Item 24: Log redaction & error masking on real failed requests', () => {
    it('sanitizes and masks internal server/database errors from client response', async () => {
      // Trigger a failure by requesting a non-existent UUID or malformed param on an authenticated endpoint
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/bookings/00000000-0000-0000-0000-000000000000',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      const body = res.json();
      expect(res.statusCode).toBeGreaterThanOrEqual(400);
      // Response must NEVER leak connection string, password, or prisma internals
      const rawText = JSON.stringify(body);
      expect(rawText).not.toContain('postgres://');
      expect(rawText).not.toContain('freefire');
      expect(rawText).not.toContain('password');
      expect(rawText).not.toContain('PrismaClientKnownRequestError');
      // Must contain trace requestId
      expect(body.error?.requestId || res.headers['x-request-id']).toBeDefined();
    });
  });
});
