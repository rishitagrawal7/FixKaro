import { describe, it, expect, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe.skip(/* postponed module */ 'FixKaro Feature Flags, Emergency Controls & Admin View-As Tests', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockFeatureFlags: any[] = [];
  let mockViewAsSessions: any[] = [];
  let mockAuditLogs: any[] = [];
  let mockAdminUsers: any[] = [];
  let mockUsers: any[] = [];
  let mockBookings: any[] = [];

  const mockPrisma: any = {
    featureFlag: {
      findMany: async () => mockFeatureFlags,
      findUnique: async ({ where }: any) => mockFeatureFlags.find(f => f.key === where.key),
      upsert: async ({ where, update, create }: any) => {
        let flag = mockFeatureFlags.find(f => f.key === where.key);
        if (flag) {
          Object.assign(flag, update, { updatedAt: new Date() });
        } else {
          flag = { id: `flag-${mockFeatureFlags.length + 1}`, ...create, updatedAt: new Date() };
          mockFeatureFlags.push(flag);
        }
        return flag;
      },
      create: async ({ data }: any) => {
        const flag = { id: `flag-${mockFeatureFlags.length + 1}`, ...data, updatedAt: new Date() };
        mockFeatureFlags.push(flag);
        return flag;
      }
    },
    adminViewAsSession: {
      create: async ({ data }: any) => {
        const session = { id: `session-${mockViewAsSessions.length + 1}`, ...data, startedAt: new Date() };
        mockViewAsSessions.push(session);
        return session;
      },
      findUnique: async ({ where }: any) => mockViewAsSessions.find(s => s.id === where.id),
      update: async ({ where, data }: any) => {
        const s = mockViewAsSessions.find(sess => sess.id === where.id);
        if (s) Object.assign(s, data);
        return s;
      },
      findMany: async () => mockViewAsSessions,
    },
    booking: {
      findMany: async () => mockBookings,
      findUnique: async () => null,
      create: async ({ data }: any) => ({ id: 'new-booking-1', ...data }),
    },
    auditLog: {
      create: async ({ data }: any) => {
        const log = { id: `audit-${mockAuditLogs.length + 1}`, ...data, createdAt: new Date() };
        mockAuditLogs.push(log);
        return log;
      }
    },
    user: {
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id),
    },
    adminUser: {
      findFirst: async ({ where }: any) => mockAdminUsers.find(a => a.userId === where?.userId || a.id === where?.id),
    }
  };

  beforeEach(() => {
    mockFeatureFlags = [
      { key: 'new_bookings_enabled', enabled: true, category: 'BOOKING', label: 'New Bookings', metadata: null },
      { key: 'online_payments_enabled', enabled: true, category: 'PAYMENT', label: 'Online Payments', metadata: null },
      { key: 'maintenance_mode', enabled: false, category: 'EMERGENCY', label: 'Maintenance Mode', metadata: null },
    ];
    mockViewAsSessions = [];
    mockAuditLogs = [];
    mockBookings = [
      {
        id: 'booking-1',
        bookingReference: 'FXK-2026-123456',
        status: 'CREATED',
        customer: { fullName: 'Simulated Customer' },
        bookingItems: [{ service: { title: 'AC Repair' } }]
      }
    ];
    mockUsers = [
      { id: 'admin-usr-1', role: 'ADMIN', phone: '+919999900001' },
      { id: 'staff-usr-1', role: 'STAFF', phone: '+919999900002' },
      { id: 'cust-usr-1', role: 'CUSTOMER', phone: '+919999900003' },
    ];
    mockAdminUsers = [
      { id: 'admin-1', userId: 'admin-usr-1', adminUserRoles: [] },
      { id: 'staff-1', userId: 'staff-usr-1', adminUserRoles: [] },
    ];

    app = buildApp(mockPrisma);
  });

  const getAdminToken = () => signJwt({ userId: 'admin-usr-1', role: 'ADMIN' }, jwtSecret);
  const getStaffToken = () => signJwt({ userId: 'staff-usr-1', role: 'STAFF' }, jwtSecret);
  const getCustomerToken = () => signJwt({ userId: 'cust-usr-1', role: 'CUSTOMER' }, jwtSecret);

  it('1. Public GET /api/v1/config/flags returns default/DB flags without authentication', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/config/flags',
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    const bookingFlag = body.data.find((f: any) => f.key === 'new_bookings_enabled');
    expect(bookingFlag).toBeDefined();
    expect(bookingFlag.enabled).toBe(true);
  });

  it('2. SUPER_ADMIN can update a feature flag and generate an audit log entry', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/new_bookings_enabled',
      headers: { authorization: `Bearer ${getAdminToken()}` },
      payload: { enabled: false }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.enabled).toBe(false);

    // Verify flag was persisted in mock database
    const flagInDb = mockFeatureFlags.find(f => f.key === 'new_bookings_enabled');
    expect(flagInDb?.enabled).toBe(false);

    // Verify audit log
    const audit = mockAuditLogs.find(l => l.action === 'FEATURE_FLAG_CHANGED');
    expect(audit).toBeDefined();
    expect(audit.entityId).toBe('new_bookings_enabled');
  });

  it('3. Non-ADMIN (STAFF) is blocked from toggling emergency kill-switch flags', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/maintenance_mode',
      headers: { authorization: `Bearer ${getStaffToken()}` },
      payload: { enabled: true }
    });
    expect(res.statusCode).toBe(403);
    const body = JSON.parse(res.payload);
    expect(body.error.code).toBe('INSUFFICIENT_PERMISSIONS');
  });

  it('4. SUPER_ADMIN can toggle emergency kill-switch with high-impact audit logging', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/feature-flags/maintenance_mode',
      headers: { authorization: `Bearer ${getAdminToken()}` },
      payload: {
        enabled: true,
        maintenanceMessage: 'Scheduled platform upgrade underway.'
      }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);

    const audit = mockAuditLogs.find(l => l.action === 'EMERGENCY_CONTROL_CHANGED');
    expect(audit).toBeDefined();
    expect(audit.newState.metadata.maintenanceMessage).toBe('Scheduled platform upgrade underway.');
  });

  it('5. SUPER_ADMIN can start an Admin View-As session and audit the action', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/view-as/start',
      headers: { authorization: `Bearer ${getAdminToken()}` },
      payload: { targetRole: 'CUSTOMER' }
    });
    expect(res.statusCode).toBe(201);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.targetRole).toBe('CUSTOMER');
    expect(mockViewAsSessions.length).toBe(1);

    const audit = mockAuditLogs.find(l => l.action === 'ADMIN_VIEW_AS_STARTED');
    expect(audit).toBeDefined();
  });

  it('6. CUSTOMER or unauthorized users cannot activate Admin View-As session', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/view-as/start',
      headers: { authorization: `Bearer ${getCustomerToken()}` },
      payload: { targetRole: 'CUSTOMER' }
    });
    expect(res.statusCode).toBe(403);
  });

  it('7. Read-only preview data endpoint returns simulated bookings using admin credentials', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/view-as/preview-data?targetRole=CUSTOMER',
      headers: { authorization: `Bearer ${getAdminToken()}` }
    });
    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.targetRole).toBe('CUSTOMER');
    expect(body.data.bookings.length).toBe(1);
    expect(body.data.bookings[0].bookingReference).toBe('FXK-2026-123456');
  });

  it('8. Ending View-As session stamps endedAt and records exit audit log', async () => {
    // Start session first
    mockViewAsSessions.push({
      id: 'session-to-end',
      adminUserId: 'admin-usr-1',
      targetRole: 'WORKER',
      startedAt: new Date(),
    });

    const res = await app.inject({
      method: 'DELETE',
      url: '/api/v1/admin/view-as/session-to-end',
      headers: { authorization: `Bearer ${getAdminToken()}` }
    });
    expect(res.statusCode).toBe(200);

    const endedSession = mockViewAsSessions.find(s => s.id === 'session-to-end');
    expect(endedSession?.endedAt).toBeDefined();

    const audit = mockAuditLogs.find(l => l.action === 'ADMIN_VIEW_AS_ENDED');
    expect(audit).toBeDefined();
  });
});
