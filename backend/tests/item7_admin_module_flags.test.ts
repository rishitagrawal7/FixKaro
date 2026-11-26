import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { NON_CRITICAL_ADMIN_MODULE_FLAGS } from '../src/config/admin-module-flags.js';
import { isFeatureEnabled } from '../src/services/feature-flag.service.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const app = buildApp(prisma);

let adminToken = '';

describe('Item 7: Non-critical admin module runtime feature flags (default OFF)', () => {
  beforeAll(async () => {
    await app.ready();
    adminToken = signJwt({
      userId: '00000000-0000-0000-0000-000000000001',
      role: 'ADMIN',
      isSuperAdmin: true,
    }, getEnv().JWT_SECRET);
    // Ensure non-critical flags are not left enabled from any prior run
    await (prisma as any).featureFlag.deleteMany({
      where: {
        key: { in: NON_CRITICAL_ADMIN_MODULE_FLAGS.map((f) => f.key) },
      },
    });
  });

  afterAll(async () => {
    await (prisma as any).featureFlag.deleteMany({
      where: {
        key: { in: NON_CRITICAL_ADMIN_MODULE_FLAGS.map((f) => f.key) },
      },
    });
    await app.close();
    await prisma.$disconnect();
  });

  it('defaults every non-critical admin module flag to false (OFF)', async () => {
    expect(NON_CRITICAL_ADMIN_MODULE_FLAGS.length).toBeGreaterThanOrEqual(10);
    for (const flag of NON_CRITICAL_ADMIN_MODULE_FLAGS) {
      expect(flag.defaultEnabled).toBe(false);
      const enabled = await isFeatureEnabled(prisma, flag.key);
      expect(enabled).toBe(false);
    }
  });

  it('rejects disabled non-critical admin module API requests with 403 FEATURE_NOT_ENABLED', async () => {
    const res1 = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/loyalty/overview',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res1.statusCode).toBe(403);
    expect(res1.json().error.code).toBe('FEATURE_NOT_ENABLED');
    expect(res1.json().error.flagKey).toBe('admin_module_loyalty');

    const res2 = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/b17/checkout-rules',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res2.statusCode).toBe(403);
    expect(res2.json().error.code).toBe('FEATURE_NOT_ENABLED');
    expect(res2.json().error.flagKey).toBe('admin_module_b17_extended');
  });

  it('allows gated admin API endpoint once its runtime feature flag is enabled in DB', async () => {
    await (prisma as any).featureFlag.upsert({
      where: { key: 'admin_module_loyalty' },
      update: { enabled: true },
      create: {
        key: 'admin_module_loyalty',
        label: 'Admin: Loyalty Center',
        category: 'ADMIN_MODULE',
        description: 'Test enable',
        enabled: true,
      },
    });

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/loyalty/overview',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).not.toBe(403);
  });

  it('does not block pilot-critical admin endpoints', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/dashboard',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).not.toBe(403);
  });
});
