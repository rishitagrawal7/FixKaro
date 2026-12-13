import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { getEffectivePermissions, hasPermission } from '../src/utils/rbac.helper.js';
import { resolveModuleAndAction } from '../src/routes/admin.routes.js';
import { assertAllowedTestDatabase, requireDatabaseUrl } from '../src/utils/test-db-guard.js';

// These tests exercise admin tools that are switched off by default (their data is not saved)
process.env.ADMIN_UNSAVED_TOOLS = 'true';

const dbUrl = requireDatabaseUrl();
assertAllowedTestDatabase(dbUrl);

describe('admin-complete Role x Route Matrix', () => {
  let prisma: PrismaClient;
  let app: FastifyInstance;
  const tokens: Record<string, string> = {};
  let deactivatedUserId: string;
  let realAdminUserId: string;
  let realSuperAdminUserId: string;

  const ROLES = ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'SUPPORT', 'STAFF', 'DEACTIVATED', 'CUSTOMER', 'WORKER', 'NO_TOKEN'] as const;

  const TARGET_ROUTES: Array<{ method: 'GET' | 'POST' | 'PATCH' | 'DELETE'; url: string; payload?: any; superAdminOnly?: boolean }> = [
    { method: 'GET', url: '/api/v1/admin/bookings-center/eligible-workers/00000000-0000-4000-8000-000000000099' },
    { method: 'GET', url: '/api/v1/admin/bookings-center/00000000-0000-4000-8000-000000000099' },
    { method: 'GET', url: '/api/v1/admin/bookings-center/00000000-0000-4000-8000-000000000099/notes' },
    { method: 'POST', url: '/api/v1/admin/bookings-center/00000000-0000-4000-8000-000000000099/notes', payload: { note: 'RBAC check' } },
    { method: 'GET', url: '/api/v1/admin/services/00000000-0000-4000-8000-000000000099/price-history' },
    { method: 'GET', url: '/api/v1/admin/controls', superAdminOnly: true },
    { method: 'PATCH', url: '/api/v1/admin/controls', payload: { expressFeePaise: 10000 }, superAdminOnly: true },
    { method: 'GET', url: '/api/v1/admin/governance/sessions' },
    { method: 'DELETE', url: '/api/v1/admin/governance/sessions/00000000-0000-4000-8000-000000000099' },
    { method: 'GET', url: '/api/v1/admin/view-as/sessions', superAdminOnly: true },
  ];

  beforeAll(async () => {
    process.env.DATABASE_URL = dbUrl;
    prisma = new PrismaClient({ datasources: { db: { url: dbUrl } } });
    await prisma.$connect();

    const tag = Date.now();
    const deactUser = await prisma.user.create({
      data: { phone: `+9192221${String(tag).slice(-5)}`, role: 'STAFF', isActive: false },
    });
    deactivatedUserId = deactUser.id;

    const admUser = await prisma.user.create({
      data: { phone: `+9192222${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true },
    });
    realAdminUserId = admUser.id;
    const roleAdmin = await prisma.role.upsert({
      where: { name: 'ADMIN' },
      update: {},
      create: { name: 'ADMIN', description: 'Admin' },
    });
    const au = await prisma.adminUser.create({
      data: { userId: realAdminUserId, fullName: 'Matrix Admin', department: 'Operations' },
    });
    await prisma.adminUserRole.create({ data: { adminUserId: au.id, roleId: roleAdmin.id } });

    const superUser = await prisma.user.create({
      data: { phone: `+9192223${String(tag).slice(-5)}`, role: 'ADMIN', isActive: true },
    });
    realSuperAdminUserId = superUser.id;
    const roleSuper = await prisma.role.upsert({
      where: { name: 'SUPER_ADMIN' },
      update: {},
      create: { name: 'SUPER_ADMIN', description: 'Super Admin' },
    });
    const sau = await prisma.adminUser.create({
      data: { userId: realSuperAdminUserId, fullName: 'Matrix Super Admin', department: 'Executive' },
    });
    await prisma.adminUserRole.create({ data: { adminUserId: sau.id, roleId: roleSuper.id } });

    app = await buildApp(prisma as any);
    await app.ready();

    const secret = getEnv().JWT_SECRET;
    for (const role of ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'SUPPORT', 'STAFF', 'CUSTOMER', 'WORKER']) {
      tokens[role] = signJwt({
        userId: role === 'SUPER_ADMIN' ? realSuperAdminUserId : (role === 'ADMIN' ? realAdminUserId : `00000000-0000-4000-8000-00000000000${['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'SUPPORT', 'STAFF', 'CUSTOMER', 'WORKER'].indexOf(role) + 1}`),
        role,
        name: `Test ${role}`,
        isSuperAdmin: role === 'SUPER_ADMIN',
      }, secret, 3600);
    }
    tokens['DEACTIVATED'] = signJwt({ userId: deactivatedUserId, role: 'STAFF', name: 'Deactivated', isSuperAdmin: false }, secret, 3600);
  });

  afterAll(async () => {
    await prisma.adminUser.deleteMany({ where: { userId: { in: [realAdminUserId, realSuperAdminUserId] } } }).catch(() => {});
    await prisma.user.deleteMany({ where: { id: { in: [deactivatedUserId, realAdminUserId, realSuperAdminUserId] } } }).catch(() => {});
    await app?.close();
    await prisma.$disconnect();
  });

  it('verifies Role x Route matrix for all admin-complete routes', async () => {
    const mismatches: string[] = [];
    for (const r of TARGET_ROUTES) {
      const { module: mod, action } = resolveModuleAndAction(r.url, r.method);
      const row: Record<string, number> = {};
      for (const role of ROLES) {
        const res = await app.inject({
          method: r.method,
          url: r.url,
          headers: role === 'NO_TOKEN' ? undefined : { authorization: `Bearer ${tokens[role]}` },
          payload: r.payload,
        });
        row[role] = res.statusCode;

        if (role === 'NO_TOKEN') {
          if (res.statusCode !== 401) mismatches.push(`${r.method} ${r.url} NO_TOKEN expected 401 got ${res.statusCode}`);
        } else if (role === 'DEACTIVATED' || role === 'CUSTOMER' || role === 'WORKER') {
          if (res.statusCode !== 401 && res.statusCode !== 403) {
            mismatches.push(`${r.method} ${r.url} ${role} expected 401/403 got ${res.statusCode}`);
          }
        } else {
          const isSuper = role === 'SUPER_ADMIN';
          const perms = getEffectivePermissions(role);
          const expectedAllowed = r.superAdminOnly ? isSuper : (mod === null ? role === 'ADMIN' : hasPermission(perms, `${mod}:${action}`, isSuper));
          if (expectedAllowed && res.statusCode === 403) {
            mismatches.push(`${r.method} ${r.url} ${role} expected ALLOWED got 403`);
          }
          if (!expectedAllowed && res.statusCode !== 403) {
            mismatches.push(`${r.method} ${r.url} ${role} expected 403 got ${res.statusCode}`);
          }
        }
      }
      console.log(`MATRIX ${r.method} ${r.url} -> ${JSON.stringify(row)}`);
    }
    expect(mismatches).toEqual([]);
  });
});
