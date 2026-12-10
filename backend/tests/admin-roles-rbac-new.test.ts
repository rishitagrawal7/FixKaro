import { describe, it, expect, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('Governance Roles Endpoint – SUPER_ADMIN vs ADMIN RBAC', () => {
  let rolesApp: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockUsers: any[];
  let mockAdminUsers: any[];
  let mockAdminUserRoles: any[];
  let mockRoles: any[];
  let mockAuditLogs: any[];

  const mockPrisma: any = {
    user: {
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id || u.phone === where.phone),
      findFirst: async ({ where }: any) => {
        if (where?.role) return mockUsers.find(u => u.role === where.role);
        return mockUsers[0];
      },
      findMany: async () => mockUsers,
      update: async ({ where, data }: any) => { const u = mockUsers.find(u => u.id === where.id); if (u) Object.assign(u, data); return u; },
    },
    adminUser: {
      findFirst: async ({ where }: any) => {
        const au = mockAdminUsers.find(a => {
          if (where?.userId && a.userId === where.userId) return true;
          if (where?.id && a.id === where.id) return true;
          if (where?.OR) return where.OR.some((c: any) => c.id === a.id || c.userId === a.userId);
          return false;
        });
        if (!au) return null;
        const userRoles = mockAdminUserRoles.filter(aur => aur.adminUserId === au.id);
        const adminUserRolesWithDetails = userRoles.map(aur => {
          const role = mockRoles.find(r => r.id === aur.roleId);
          return { ...aur, role };
        });
        return { ...au, user: mockUsers.find(u => u.id === au.userId), adminUserRoles: adminUserRolesWithDetails };
      },
      findMany: async () => mockAdminUsers.map(au => ({
        ...au,
        user: mockUsers.find(u => u.id === au.userId),
        adminUserRoles: mockAdminUserRoles
          .filter(aur => aur.adminUserId === au.id)
          .map(aur => ({ ...aur, role: mockRoles.find(r => r.id === aur.roleId), rolePermissions: [] })),
      })),
      update: async ({ where, data }: any) => {
        const au = mockAdminUsers.find(a => a.id === where.id);
        if (au) Object.assign(au, data);
        return au;
      },
      count: async () => 1,
    },
    role: {
      findMany: async () => mockRoles,
      findUnique: async ({ where }: any) => mockRoles.find(r => r.id === where.id),
      create: async ({ data }: any) => {
        const r = { id: `role-new-${Date.now()}`, ...data };
        mockRoles.push(r);
        return r;
      },
      update: async ({ where, data }: any) => {
        const r = mockRoles.find(r => r.id === where.id);
        if (r) Object.assign(r, data);
        return r;
      },
    },
    rolePermission: {
      deleteMany: async () => ({ count: 0 }),
      create: async ({ data }: any) => ({ id: `rp-${Date.now()}`, ...data }),
      findMany: async () => [],
    },
    permission: {
      findUnique: async ({ where }: any) => null,
      create: async ({ data }: any) => ({ id: `p-${Date.now()}`, ...data }),
      findMany: async () => [],
    },
    auditLog: {
      create: async ({ data }: any) => { const l = { id: `l-${mockAuditLogs.length}`, ...data }; mockAuditLogs.push(l); return l; },
      findMany: async () => mockAuditLogs,
    },
    service: {
      findUnique: async ({ where }: any) => ({ id: where.id, title: 'Test Service', basePricePaise: BigInt(29900), isActive: true }),
      update: async ({ where, data }: any) => ({ id: where.id, title: 'Test Service', basePricePaise: BigInt(29900), isActive: data.isActive ?? true, ...data }),
    },
    serviceCategory: { findMany: async () => [] },
    workerProfile: { findFirst: async () => null },
    adminUserRole: { deleteMany: async () => ({}), create: async ({ data }: any) => data },
    $transaction: async (ops: any[]) => Promise.all(ops),
  };

  beforeEach(() => {
    mockUsers = [
      { id: 'u-super', phone: '+919109048346', role: 'ADMIN', isActive: true },
      { id: 'u-admin-regular', phone: '+919000099002', role: 'ADMIN', isActive: true },
    ];
    mockRoles = [
      { id: 'r-super', name: 'SUPER_ADMIN', description: 'Super admin', rolePermissions: [] },
      { id: 'r-regular', name: 'FINANCE', description: 'Finance only', rolePermissions: [] },
    ];
    mockAdminUsers = [
      { id: 'au-super', userId: 'u-super', fullName: 'Rishit (Founder)', department: 'Exec', customPermissions: [] },
      { id: 'au-regular', userId: 'u-admin-regular', fullName: 'Regular Admin', department: 'Finance', customPermissions: [] },
    ];
    mockAdminUserRoles = [
      { adminUserId: 'au-super', roleId: 'r-super' },
      { adminUserId: 'au-regular', roleId: 'r-regular' },
    ];
    mockAuditLogs = [];
    rolesApp = buildApp(mockPrisma);
  });

  it('SUPER_ADMIN token gets 200 on GET /api/v1/admin/governance/roles', async () => {
    const token = signJwt({ sub: 'u-super', userId: 'u-super', role: 'ADMIN' }, jwtSecret);
    const res = await rolesApp.inject({
      method: 'GET',
      url: '/api/v1/admin/governance/roles',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
  });

  it('SUPER_ADMIN token gets 201 on POST /api/v1/admin/governance/roles', async () => {
    const token = signJwt({ sub: 'u-super', userId: 'u-super', role: 'ADMIN' }, jwtSecret);
    const res = await rolesApp.inject({
      method: 'POST',
      url: '/api/v1/admin/governance/roles',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      payload: { name: 'CUSTOM_TEST_ROLE', description: 'Test role description' },
    });
    expect(res.statusCode).toBe(201);
  });

  it('Non-SUPER_ADMIN ADMIN token gets 403 on GET /api/v1/admin/governance/roles', async () => {
    const token = signJwt({ sub: 'u-admin-regular', userId: 'u-admin-regular', role: 'ADMIN' }, jwtSecret);
    const res = await rolesApp.inject({
      method: 'GET',
      url: '/api/v1/admin/governance/roles',
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(['SUPER_ADMIN_REQUIRED', 'FORBIDDEN']).toContain(body.error?.code);
  });

  it('SUPER_ADMIN patch on service returns 200', async () => {
    const token = signJwt({ sub: 'u-super', userId: 'u-super', role: 'ADMIN' }, jwtSecret);
    const res = await rolesApp.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-test-1',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      payload: { isActive: false, reason: 'Temporarily disabled' },
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
  });
});
