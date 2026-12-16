import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import crypto from 'crypto';
import { uniquePhone, uniqueCode, cleanupCreatedPhones } from './helpers/unique-values.js';

describe('Admin Batch 2 Gap-Fill: Audit Logs (A6), Cash Collection (A7), Dashboard (A8), Platform Controls (A9-A11)', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let adminToken: string;
  let staffToken: string;
  let customerToken: string;
  let adminId: string;
  let workerUserId: string;
  let workerProfileId: string;

  beforeAll(async () => {
    prisma = new PrismaClient();
    app = await buildApp(prisma);
    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);

    const env = getEnv();
    adminId = crypto.randomUUID();

    const adminUser = await prisma.user.create({
      data: {
        id: adminId,
        phone: uniquePhone(),
        role: 'ADMIN',
        isActive: true,
        adminUser: {
          create: {
            fullName: 'Batch 2 Admin',
            department: 'EXECUTIVE',
          }
        }
      }
    });

    const workerUser = await prisma.user.create({
      data: {
        phone: uniquePhone(),
        role: 'WORKER',
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 2 Cash Worker',
            verificationStatus: 'VERIFIED',
            isOnline: true,
            accountStatus: 'ACTIVE',
            cashInHandPaise: BigInt(250000),
          }
        }
      },
      include: { workerProfile: true }
    });
    workerUserId = workerUser.id;
    workerProfileId = workerUser.workerProfile!.id;

    const customerUser = await prisma.user.create({
      data: {
        phone: uniquePhone(),
        role: 'CUSTOMER',
        isActive: true,
        customerProfile: {
          create: {
            fullName: 'Batch 2 Customer',
            referralCode: uniqueCode('REF'),
          }
        }
      }
    });

    adminToken = signJwt({ userId: adminId, role: 'ADMIN', sessionId: crypto.randomUUID() }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: adminId, role: 'STAFF', sessionId: crypto.randomUUID() }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: customerUser.id, role: 'CUSTOMER', sessionId: crypto.randomUUID() }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await prisma.auditLog.deleteMany({ where: { actorId: adminId } }).catch(() => {});
    await prisma.adminUser.deleteMany({ where: { userId: adminId } }).catch(() => {});
    await prisma.workerProfile.deleteMany({ where: { userId: workerUserId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [adminId, workerUserId] } } }).catch(() => {});
    await cleanupCreatedPhones(prisma);
    await prisma.$disconnect();
    await app.close();
  });

  describe('A6 - Audit Logs Center', () => {
    it('admin GET /admin/audit-logs returns audit events list', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs?limit=10',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect([200, 204]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(Array.isArray(body.data) || Array.isArray(body.data?.logs)).toBe(true);
    });

    it('customer cannot access audit logs (RBAC 403)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect([401, 403]).toContain(res.statusCode);
    });
  });

  describe('A7 - Cash Collection Reconciliation', () => {
    it('admin GET /admin/cash-collection/summary returns collection metrics', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/cash-collection/summary',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      if (res.statusCode === 500) {
        console.log('SUMMARY 500 BODY:', res.body);
      }

      expect([200, 204]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data).toBeDefined();
    });

    it('admin GET /admin/cash-collection/workers returns workers with unremitted cash', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/cash-collection/workers',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(Array.isArray(body.data)).toBe(true);
    });

    it('customer cannot access cash collection operations', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/cash-collection/summary',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect([401, 403]).toContain(res.statusCode);
    });
  });

  describe('A8 - Admin Operations Dashboard', () => {
    it('admin GET /admin/dashboard returns operational aggregates', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect([200, 204]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });
  });

  describe('A9-A11 - Platform Controls, Kill Switches & Feature Flags', () => {
    it('admin GET /admin/controls returns platform fee and limit configurations', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data).toBeDefined();
      expect(body.data.platformFeePaise).toBeDefined();
    });

    it('non-superadmin (STAFF) is blocked from platform controls (RBAC 403)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${staffToken}` }
      });

      expect(res.statusCode).toBe(403);
    });

    it('customer cannot access platform controls', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${customerToken}` }
      });

      expect([401, 403]).toContain(res.statusCode);
    });

    it('GET /config/flags evaluates public operational feature gate states', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/config/flags',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect([200, 204]).toContain(res.statusCode);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
    });
  });
});
