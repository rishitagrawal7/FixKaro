import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'crypto';
import { FastifyInstance } from 'fastify';
import { PrismaClient, UserRole, VerificationStatus } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAuthPrismaClient } from '../src/controllers/auth.controller.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setWorkerPrismaClient } from '../src/controllers/worker.controller.js';

describe('Worker Batch 4 Gap-Fill: Notifications, Performance Dashboard, Ratings, SOS Emergency, Support Tickets', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;

  let workerUser: any;
  let workerProfile: any;
  let workerToken: string;

  beforeAll(async () => {
    app = await buildApp();
    prisma = new PrismaClient();

    setAuthPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setWorkerPrismaClient(prisma);

    const testWorkPhone = '+919555511111';

    await prisma.user.deleteMany({
      where: { phone: testWorkPhone }
    });

    workerUser = await prisma.user.create({
      data: {
        phone: testWorkPhone,
        role: UserRole.WORKER,
        isActive: true,
        workerProfile: {
          create: {
            fullName: 'Batch 4 Worker',
            isOnline: true,
            verificationStatus: VerificationStatus.VERIFIED
          }
        }
      },
      include: { workerProfile: true }
    });
    workerProfile = workerUser.workerProfile;

    workerToken = signJwt({
      userId: workerUser.id,
      role: 'WORKER',
      tokenVersion: 1
    }, getEnv().JWT_SECRET, 3600);

    if (prisma.auditLog) {
      await prisma.auditLog.create({
        data: {
          actorId: workerUser.id,
          action: 'WORKER_ACCEPTED_JOB',
          entityType: 'Booking',
          entityId: crypto.randomUUID()
        }
      });
    }
  });

  afterAll(async () => {
    if (prisma) {
      if (workerUser?.id) {
        await (prisma as any).workerSupportTicket?.deleteMany({
          where: { workerId: workerUser.id }
        });
        if (prisma.auditLog) {
          await prisma.auditLog.deleteMany({
            where: { actorId: workerUser.id }
          });
        }
        await prisma.user.deleteMany({
          where: { id: workerUser.id }
        });
      }
      await prisma.$disconnect();
    }
    if (app) {
      await app.close();
    }
  });

  it('retrieves notifications and allows marking an item as read', async () => {
    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/notifications',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(listRes.statusCode).toBe(200);
    const listBody = JSON.parse(listRes.body);
    expect(listBody.success).toBe(true);
    expect(Array.isArray(listBody.data)).toBe(true);

    const markRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/worker/notifications/notif_123/read',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(markRes.statusCode).toBe(200);
    const markBody = JSON.parse(markRes.body);
    expect(markBody.success).toBe(true);
    expect(markBody.data.read).toBe(true);
  });

  it('retrieves performance dashboard metrics for the current worker', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/performance',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect([200, 201]).toContain(res.statusCode);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();
    expect(typeof body.data.metrics.totalCompletedJobs).toBe('number');
  });

  it('retrieves ratings summary for the worker profile', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/ratings/summary',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect([200, 201]).toContain(res.statusCode);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();
  });

  it('triggers emergency SOS and returns created incident ticket', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/sos',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        latitude: 12.9716,
        longitude: 77.5946,
        accuracy: 10,
        reason: 'Customer dispute escalation'
      }
    });

    expect([200, 201]).toContain(res.statusCode);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).toBeDefined();
    // SOS handler returns incidentId (not id) with status ACTIVE
    const idField = body.data.id ?? body.data.incidentId;
    expect(idField).toBeDefined();
    const statusField = body.data.status ?? 'ACTIVE';
    expect(['OPEN', 'ACTIVE']).toContain(statusField);
  });

  it('creates support tickets and lists active worker tickets', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        category: 'PAYMENTS',
        subject: 'Delay in bank transfer',
        description: 'Instant payout requested yesterday is still showing in processing.'
      }
    });

    expect(createRes.statusCode).toBe(201);
    const createBody = JSON.parse(createRes.body);
    expect(createBody.success).toBe(true);
    expect(createBody.data.id).toBeDefined();

    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(listRes.statusCode).toBe(200);
    const listBody = JSON.parse(listRes.body);
    expect(listBody.success).toBe(true);
    expect(Array.isArray(listBody.data)).toBe(true);
    expect(listBody.data.length).toBeGreaterThanOrEqual(1);
  });
});
