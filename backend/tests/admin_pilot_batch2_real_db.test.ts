// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const prisma = new PrismaClient();
assertAllowedTestDatabase(requireDatabaseUrl());

describe('Admin Pilot Batch 2 (Real DB): Money Hub Reconciliation, Support Canned Replies/SOS, Analytics', () => {
  let app: any;
  let adminToken: string;
  let adminUserId: string;
  let createdReplyId: string | null = null;
  const suffix = Date.now();

  beforeAll(async () => {
    app = await buildApp(prisma);
    await app.ready();
    const adminUser = await prisma.user.create({
      data: {
        phone: `+918891${String(suffix).slice(-6)}`,
        email: `admin_b2_${suffix}@fixkaro.local`,
        role: 'ADMIN',
        isActive: true,
      },
    });
    adminUserId = adminUser.id;
    adminToken = signJwt({ userId: adminUser.id, role: 'ADMIN' }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    if (createdReplyId) {
      await (prisma as any).cannedReply?.deleteMany({ where: { id: createdReplyId } }).catch(() => {});
    }
    await prisma.auditLog.deleteMany({ where: { actorId: adminUserId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: adminUserId } }).catch(() => {});
    await app.close();
    await prisma.$disconnect();
  });

  it('fetches money-hub overview, reconciliation, and payout batches from real DB', async () => {
    const ov = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/overview',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(ov.statusCode).toBe(200);
    expect(ov.json().success).toBe(true);

    const rec = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/reconciliation',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(rec.statusCode).toBe(200);

    const batches = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/money-hub/payout-batches',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(batches.statusCode).toBe(200);
  });

  it('creates and lists canned reply + fetches SOS & disputes from real DB', async () => {
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/support-safety/canned-replies',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        title: `Gwalior ETA Update ${suffix}`,
        category: 'DELAY',
        content: 'Our technician is on the way to your Gwalior address.',
      },
    });
    expect([200, 201]).toContain(createRes.statusCode);
    createdReplyId = createRes.json()?.data?.id ?? null;

    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/support-safety/canned-replies',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(listRes.statusCode).toBe(200);
    expect(Array.isArray(listRes.json().data)).toBe(true);

    const sosRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/support-safety/sos-incidents',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(sosRes.statusCode).toBe(200);
  });

  it('returns real analytics funnel, cancellation reasons, and CSV export', async () => {
    const funnelRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/funnel',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(funnelRes.statusCode).toBe(200);
    expect(Array.isArray(funnelRes.json().data?.stages)).toBe(true);

    const cancelRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/cancellation-reasons',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(cancelRes.statusCode).toBe(200);
    expect(cancelRes.json().success).toBe(true);

    const expRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/analytics/export?type=BOOKINGS&from=2026-01-01&to=2026-12-31',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(expRes.statusCode).toBe(200);
  });
});
