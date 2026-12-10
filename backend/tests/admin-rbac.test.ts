import { describe, it, expect, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('FixKaro Universal Admin RBAC & Permission Management Security Tests', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockUsers: any[] = [];
  let mockAdminUsers: any[] = [];
  let mockPermissions: any[] = [];
  let mockRoles: any[] = [];
  let mockRolePermissions: any[] = [];
  let mockAdminUserRoles: any[] = [];
  let mockAuditLogs: any[] = [];
  let mockBookings: any[] = [];
  let mockPayments: any[] = [];

  const mockPrisma: any = {
    user: {
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id || u.phone === where.phone),
      findMany: async () => mockUsers,
      count: async ({ where }: any) => {
        return mockUsers.filter(u => {
          if (where?.role && u.role !== where.role) return false;
          if (where?.id?.not && u.id === where.id.not) return false;
          return true;
        }).length;
      },
      update: async ({ where, data }: any) => {
        const u = mockUsers.find(user => user.id === where.id);
        if (u) Object.assign(u, data);
        return u;
      }
    },
    adminUser: {
      findFirst: async ({ where }: any) => {
        const au = mockAdminUsers.find(a => {
          if (where?.userId && a.userId === where.userId) return true;
          if (where?.id && a.id === where.id) return true;
          if (where?.OR) {
            return where.OR.some((cond: any) => cond.id === a.id || cond.userId === a.userId);
          }
          return false;
        });
        if (!au) return null;

        // Dynamically resolve adminUserRoles and rolePermissions
        const userRoles = mockAdminUserRoles.filter(aur => aur.adminUserId === au.id);
        const adminUserRolesWithDetails = userRoles.map(aur => {
          const role = mockRoles.find(r => r.id === aur.roleId);
          const rps = mockRolePermissions
            .filter(rp => rp.roleId === aur.roleId)
            .map(rp => ({
              ...rp,
              permission: mockPermissions.find(p => p.id === rp.permissionId)
            }));

          return {
            ...aur,
            role: {
              ...role,
              rolePermissions: rps
            }
          };
        });

        return {
          ...au,
          user: mockUsers.find(u => u.id === au.userId),
          adminUserRoles: adminUserRolesWithDetails
        };
      },
      findMany: async () => {
        return mockAdminUsers.map(au => {
          const userRoles = mockAdminUserRoles.filter(aur => aur.adminUserId === au.id);
          const adminUserRolesWithDetails = userRoles.map(aur => {
            const role = mockRoles.find(r => r.id === aur.roleId);
            const rps = mockRolePermissions
              .filter(rp => rp.roleId === aur.roleId)
              .map(rp => ({
                ...rp,
                permission: mockPermissions.find(p => p.id === rp.permissionId)
              }));

            return {
              ...aur,
              role: {
                ...role,
                rolePermissions: rps
              }
            };
          });

          return {
            ...au,
            user: mockUsers.find(u => u.id === au.userId),
            adminUserRoles: adminUserRolesWithDetails
          };
        });
      },
      update: async ({ where, data }: any) => {
        const au = mockAdminUsers.find(a => a.id === where.id || a.userId === where.userId);
        if (au) Object.assign(au, data);
        return au;
      }
    },
    permission: {
      findMany: async ({ where }: any) => {
        if (where?.code?.in) {
          return mockPermissions.filter(p => where.code.in.includes(p.code));
        }
        return mockPermissions;
      },
      upsert: async ({ where, create, update }: any) => {
        let p = mockPermissions.find(item => item.code === where.code);
        if (!p) {
          p = { id: `perm-${mockPermissions.length + 1}`, ...create };
          mockPermissions.push(p);
        } else {
          Object.assign(p, update);
        }
        return p;
      }
    },
    role: {
      upsert: async ({ where, create, update }: any) => {
        let r = mockRoles.find(item => item.name === where.name);
        if (!r) {
          r = { id: `role-${mockRoles.length + 1}`, ...create };
          mockRoles.push(r);
        } else {
          Object.assign(r, update);
        }
        return r;
      }
    },
    adminUserRole: {
      upsert: async ({ where, create }: any) => {
        let aur = mockAdminUserRoles.find(
          item => item.adminUserId === create.adminUserId && item.roleId === create.roleId
        );
        if (!aur) {
          aur = { ...create };
          mockAdminUserRoles.push(aur);
        }
        return aur;
      }
    },
    rolePermission: {
      deleteMany: async ({ where }: any) => {
        mockRolePermissions = mockRolePermissions.filter(rp => rp.roleId !== where.roleId);
        return { count: 1 };
      },
      create: async ({ data }: any) => {
        mockRolePermissions.push(data);
        return data;
      }
    },
    booking: {
      findMany: async () => mockBookings
    },
    payment: {
      findUnique: async ({ where }: any) => mockPayments.find(p => p.id === where.id)
    },
    auditLog: {
      create: async ({ data }: any) => {
        const log = { id: `log-${mockAuditLogs.length + 1}`, ...data, createdAt: new Date() };
        mockAuditLogs.push(log);
        return log;
      },
      findMany: async () => mockAuditLogs
    }
  };

  beforeEach(() => {
    mockUsers = [
      { id: 'usr-customer-1', phone: '+919000000001', role: 'CUSTOMER', isActive: true },
      { id: 'usr-worker-1', phone: '+919000000002', role: 'WORKER', isActive: true },
      { id: 'usr-staff-1', phone: '+919000000003', role: 'STAFF', isActive: true },
      { id: 'usr-admin-1', phone: '+919000000004', role: 'ADMIN', isActive: true },
    ];

    mockPermissions = [
      { id: 'p1', code: 'bookings:view', description: 'View Bookings' },
      { id: 'p2', code: 'bookings:manage', description: 'Manage Bookings' },
      { id: 'p3', code: 'payments:refund', description: 'Issue Refunds' },
      { id: 'p4', code: 'staff:manage', description: 'Manage Staff' }
    ];

    mockRoles = [
      { id: 'role-1', name: 'BookingViewer', description: 'Can view bookings' }
    ];

    mockRolePermissions = [
      { roleId: 'role-1', permissionId: 'p1' }
    ];

    mockAdminUsers = [
      {
        id: 'adm-1',
        userId: 'usr-staff-1',
        fullName: 'Operations Staff',
        department: 'Operations'
      },
      {
        id: 'adm-super-1',
        userId: 'usr-admin-1',
        fullName: 'Super Admin User',
        department: 'Executive'
      }
    ];

    mockAdminUserRoles = [
      { adminUserId: 'adm-1', roleId: 'role-1' }
    ];

    mockBookings = [
      {
        id: 'b-1',
        bookingReference: 'BK-001',
        customerId: 'usr-customer-1',
        status: 'CONFIRMED',
        customer: { id: 'usr-customer-1' },
        address: null,
        bookingItems: []
      }
    ];

    mockPayments = [
      {
        id: 'pay-123',
        bookingId: 'b-1',
        amountPaise: 100000,
        status: 'CAPTURED',
        refunds: []
      }
    ];

    mockAuditLogs = [];
    app = buildApp(mockPrisma);
  });

  it('CUSTOMER attempting to call admin API is rejected with 403 FORBIDDEN', async () => {
    const token = signJwt({ userId: 'usr-customer-1', role: 'CUSTOMER' }, jwtSecret);
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/me',
      headers: { authorization: `Bearer ${token}` }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('WORKER attempting to call admin API is rejected with 403 FORBIDDEN', async () => {
    const token = signJwt({ userId: 'usr-worker-1', role: 'WORKER' }, jwtSecret);
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/me',
      headers: { authorization: `Bearer ${token}` }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('FORBIDDEN');
  });

  it('Restricted STAFF lacking permission is rejected with 403 INSUFFICIENT_PERMISSIONS', async () => {
    const staffToken = signJwt({ userId: 'usr-staff-1', role: 'STAFF' }, jwtSecret);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/payments/pay-123/refund',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { amountPaise: 50000, reason: 'Customer test' }
    });

    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('INSUFFICIENT_PERMISSIONS');
  });

  it('Authorized STAFF with bookings:view can access bookings API', async () => {
    const staffToken = signJwt({ userId: 'usr-staff-1', role: 'STAFF' }, jwtSecret);

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/bookings',
      headers: { authorization: `Bearer ${staffToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data).toBeInstanceOf(Array);
  });

  it('SUPER_ADMIN (ADMIN role) receives wildcard permissions and bypasses checks', async () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/me',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.role).toBe('ADMIN');
    expect(body.data.isAdmin).toBe(true);
    expect(body.data.isSuperAdmin).toBe(true);
    expect(body.data.permissions).toContain('bookings:view');
    expect(body.data.permissions).toContain('payments:refund');
  });

  it('SUPER_ADMIN can grant new permissions to STAFF and change is saved', async () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    const updateRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/staff/adm-1/permissions',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        permissions: ['bookings:view', 'payments:refund']
      }
    });

    expect(updateRes.statusCode).toBe(200);
    const updateBody = JSON.parse(updateRes.body);
    expect(updateBody.success).toBe(true);
    expect(updateBody.data.permissions).toEqual(['bookings:view', 'payments:refund']);
  });

  it('Newly granted permission allows previously denied action', async () => {
    const staffToken = signJwt({ userId: 'usr-staff-1', role: 'STAFF' }, jwtSecret);
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    // Grant payments:refund to staff
    const grantRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/staff/adm-1/permissions',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { permissions: ['bookings:view', 'payments:refund'] }
    });
    expect(grantRes.statusCode).toBe(200);

    // Now call payments refund endpoint again
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/payments/pay-123/refund',
      headers: { authorization: `Bearer ${staffToken}` },
      payload: { amountPaise: 50000, reason: 'Customer test' }
    });

    // Permission guard passed (no 403 INSUFFICIENT_PERMISSIONS)
    const body = JSON.parse(res.body);
    expect(body.error?.code).not.toBe('INSUFFICIENT_PERMISSIONS');
  });

  it('Permission change generates authoritative audit log entry', async () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/staff/adm-1/permissions',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { permissions: ['bookings:view', 'staff:manage'] }
    });

    expect(mockAuditLogs.length).toBeGreaterThan(0);
    const audit = mockAuditLogs.find(l => l.action === 'ADMIN_PERMISSIONS_UPDATED');
    expect(audit).toBeDefined();
    expect(audit.actorId).toBe('usr-admin-1');
    expect(audit.entityType).toBe('AdminUser');
    expect(audit.entityId).toBe('adm-1');
    expect(audit.newState.permissions).toContain('staff:manage');
  });

  it('Super Admin cannot revoke their own Super Admin role when they are the only one remaining', async () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/staff/adm-super-1/permissions',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { role: 'STAFF' }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(false);
    expect(body.error.code).toBe('LAST_SUPER_ADMIN_PROTECTED');
  });
});
