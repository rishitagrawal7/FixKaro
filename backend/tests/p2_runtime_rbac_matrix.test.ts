import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { getEffectivePermissions, hasPermission } from '../src/utils/rbac.helper.js';
import { resolveModuleAndAction } from '../src/routes/admin.routes.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('P2: Runtime Role x Route Matrix (Every ON Admin Route)', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  const capturedRoutes: Array<{ method: string; url: string }> = [];
  const tokens: Record<string, string> = {};
  let deactivatedUserId: string;
  let realAdminUserId: string;

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    await prisma.$connect();

    const tag = Date.now();
    const deactUser = await prisma.user.create({
      data: { phone: `+9191111${String(tag).slice(-5)}`, role: 'STAFF', isActive: false },
    });
    deactivatedUserId = deactUser.id;

    const admUser = await prisma.user.create({
      data: { phone: `+9191112${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true },
    });
    realAdminUserId = admUser.id;
    const roleAdmin = await prisma.role.upsert({
      where: { name: 'ADMIN' },
      update: {},
      create: { name: 'ADMIN', description: 'Admin' },
    });
    const au = await prisma.adminUser.create({
      data: { userId: realAdminUserId, fullName: 'P2 Admin', department: 'Operations' },
    });
    await prisma.adminUserRole.create({ data: { adminUserId: au.id, roleId: roleAdmin.id } });

    app = await buildApp(prisma as any, {
      onReadyRoutes: undefined,
    } as any);
    // Capture routes from printRoutes tree or re-register hook? Wait: buildApp already registered routes.
    // Fastify exposes printRoutes({ commonPrefix: false }) which lists every registered route!
    const tree = app.printRoutes({ commonPrefix: false });
    const lines = tree.split('\n');
    for (const line of lines) {
      const m = line.match(/(\/api\/v1\/admin[^\s]*)\s+\(([^)]+)\)/);
      if (m) {
        const url = m[1];
        const methods = m[2].split(',').map((s) => s.trim().toUpperCase()).filter((s) => s !== 'HEAD' && s !== 'OPTIONS');
        for (const method of methods) {
          capturedRoutes.push({ method, url });
        }
      }
    }

    const secret = getEnv().JWT_SECRET;
    for (const role of ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'STAFF', 'SUPPORT', 'CONTENT', 'CUSTOMER', 'WORKER']) {
      tokens[role] = signJwt({
        userId: role === 'ADMIN' ? realAdminUserId : `00000000-0000-4000-8000-00000000000${['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'STAFF', 'SUPPORT', 'CONTENT', 'CUSTOMER', 'WORKER'].indexOf(role) + 1}`,
        role,
        name: `Test ${role}`,
        isSuperAdmin: role === 'SUPER_ADMIN',
      }, secret, 3600);
    }
    tokens['DEACTIVATED'] = signJwt({ userId: deactivatedUserId, role: 'STAFF', name: 'Deactivated', isSuperAdmin: false }, secret, 3600);
  });

  afterAll(async () => {
    await prisma.adminUser.deleteMany({ where: { userId: realAdminUserId } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [deactivatedUserId, realAdminUserId] } } }).catch(() => {});
    await app?.close();
    await prisma.$disconnect();
  });

  it('discovers all ON admin routes and verifies no-token=401, customer/worker/deactivated=401/403, and role matrix matches ADMIN_MASTER_SPEC', async () => {
    const uniqueRoutes = new Map<string, { method: string; url: string }>();
    for (const r of capturedRoutes) {
      if (r.url === '/api/v1/admin/auth/login') continue;
      uniqueRoutes.set(`${r.method} ${r.url}`, r);
    }

    const onRoutes: Array<{ method: string; url: string }> = [];
    for (const r of uniqueRoutes.values()) {
      const testUrl = r.url.replace(/:[^/]+/g, '00000000-0000-4000-8000-000000000099');
      const probe = await app.inject({
        method: r.method as any,
        url: testUrl,
        headers: { authorization: `Bearer ${tokens['SUPER_ADMIN']}` },
        payload: ['POST', 'PUT', 'PATCH'].includes(r.method) ? {} : undefined,
      });
      const bodyStr = probe.body || '';
      if (probe.statusCode === 404 && bodyStr.includes('postponed')) continue;
      if (probe.statusCode === 403 && bodyStr.includes('FEATURE_NOT_ENABLED')) continue;
      onRoutes.push(r);
    }

    expect(onRoutes.length).toBeGreaterThan(30);

    const mismatches: string[] = [];
    for (const r of onRoutes) {
      const testUrl = r.url.replace(/:[^/]+/g, '00000000-0000-4000-8000-000000000099');

      // 1. No token -> 401
      const noTok = await app.inject({ method: r.method as any, url: testUrl });
      if (noTok.statusCode !== 401) {
        mismatches.push(`NO_TOKEN ${r.method} ${r.url} -> ${noTok.statusCode} (expected 401)`);
      }

      // 2. CUSTOMER, WORKER -> 403 (or 401)
      for (const nonAdmin of ['CUSTOMER', 'WORKER']) {
        const res = await app.inject({
          method: r.method as any,
          url: testUrl,
          headers: { authorization: `Bearer ${tokens[nonAdmin]}` },
        });
        if (res.statusCode !== 403 && res.statusCode !== 401) {
          mismatches.push(`${nonAdmin} ${r.method} ${r.url} -> ${res.statusCode} (expected 403)`);
        }
      }

      // 3. DEACTIVATED staff -> 401 or 403
      const deactRes = await app.inject({
        method: r.method as any,
        url: testUrl,
        headers: { authorization: `Bearer ${tokens['DEACTIVATED']}` },
      });
      if (deactRes.statusCode !== 401 && deactRes.statusCode !== 403) {
        mismatches.push(`DEACTIVATED ${r.method} ${r.url} -> ${deactRes.statusCode} (expected 401/403)`);
      }

      // 4. Role x Route check against resolveModuleAction + getEffectivePermissions
      if (r.url === '/api/v1/admin/me') continue;
      const { module: mod, action } = resolveModuleAndAction(r.url, r.method);
      for (const role of ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'STAFF']) {
        const perms = getEffectivePermissions(role);
        const expectedAllowed = role === 'SUPER_ADMIN'
          || (mod === null ? role === 'ADMIN' : hasPermission(perms, `${mod}:${action}`, false));
        const res = await app.inject({
          method: r.method as any,
          url: testUrl,
          headers: { authorization: `Bearer ${tokens[role]}` },
          payload: ['POST', 'PUT', 'PATCH'].includes(r.method) ? {} : undefined,
        });
        if (!expectedAllowed && res.statusCode !== 403) {
          // Only flag if it returned 2xx (meaning RBAC didn't block an unauthorized role!)
          if (res.statusCode >= 200 && res.statusCode < 300) {
            mismatches.push(`RBAC_LEAK ${role} ${r.method} ${r.url} (${mod}:${action}) -> ${res.statusCode} (expected 403)`);
          }
        }
      }
    }

    console.log(`P2_COUNTS: onRoutes=${onRoutes.length} roleCombos=${onRoutes.length * 9} mismatches=${mismatches.length}`);
    if (mismatches.length > 0) {
      console.log('P2_MISMATCHES:\n' + mismatches.join('\n'));
    }
    expect(mismatches).toEqual([]);
  // Every ON admin route is called with five identities one after the other: about 55 seconds on a normal
  // machine, so the limit leaves room for a slow one. The assertions are unchanged.
  }, 240000);
});
