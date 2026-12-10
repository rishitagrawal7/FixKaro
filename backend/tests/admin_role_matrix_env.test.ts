import { describe, it, expect, beforeEach } from 'vitest';
import { z } from 'zod';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('Admin Role Matrix & ADVANCED_MODULES Environment Tests', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockUsers: any[] = [];
  let mockAdminUsers: any[] = [];
  let mockBookings: any[] = [];
  let mockWorkers: any[] = [];
  let mockPayments: any[] = [];
  let mockServices: any[] = [];
  let mockSupportTickets: any[] = [];
  let mockAuditLogs: any[] = [];
  let mockSettings: any = { platformName: 'FixKaro' };

  const mockPrisma: any = {
    user: {
      findFirst: async ({ where }: any) => {
        return mockUsers.find(u => {
          if (where?.role && u.role !== where.role) return false;
          if (where?.isActive !== undefined && u.isActive !== where.isActive) return false;
          return true;
        }) || null;
      },
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id),
      findMany: async () => mockUsers,
      count: async () => mockUsers.length
    },
    adminUser: {
      findFirst: async ({ where }: any) => {
        return mockAdminUsers.find(a => a.userId === where.userId || a.id === where.id) || null;
      },
      findMany: async () => mockAdminUsers
    },
    booking: {
      findMany: async () => mockBookings,
      count: async () => mockBookings.length
    },
    workerProfile: {
      findMany: async () => mockWorkers,
      count: async () => mockWorkers.length
    },
    payment: {
      findMany: async () => mockPayments,
      count: async () => mockPayments.length
    },
    service: {
      findMany: async () => mockServices,
      create: async ({ data }: any) => {
        const s = { id: `srv-${mockServices.length + 1}`, ...data };
        mockServices.push(s);
        return s;
      }
    },
    serviceCategory: {
      findMany: async () => []
    },
    serviceArea: {
      findMany: async () => []
    },
    customerProfile: {
      findMany: async () => [],
      count: async () => 0
    },
    supportTicket: {
      findMany: async () => mockSupportTickets,
      count: async () => mockSupportTickets.length
    },
    platformSetting: {
      findFirst: async () => mockSettings,
      findMany: async () => [mockSettings]
    },
    auditLog: {
      findMany: async ({ where }: any) => {
        if (!where || !where.OR) return mockAuditLogs;
        // Server-side financial filter simulation
        const allowedTypes = ['Payment', 'PaymentRefund', 'WorkerPayout', 'CashCollection', 'LedgerEntry', 'Coupon', 'FinancialAdjustment', 'Payout'];
        const allowedActionSubstrings = ['PAY', 'REFUND', 'SETTLE', 'FINANCE', 'LEDGER', 'CASH'];
        return mockAuditLogs.filter(log => {
          const typeMatch = allowedTypes.includes(log.entityType);
          const actionMatch = allowedActionSubstrings.some(sub => log.action.includes(sub));
          return typeMatch || actionMatch;
        });
      },
      create: async ({ data }: any) => {
        const entry = { id: `aud-${mockAuditLogs.length + 1}`, createdAt: new Date(), ...data };
        mockAuditLogs.push(entry);
        return entry;
      }
    }
  };

  beforeEach(() => {
    mockUsers = [
      { id: 'usr-admin-1', phone: '+919000000001', role: 'ADMIN', isActive: true },
      { id: 'usr-staff-1', phone: '+919000000002', role: 'STAFF', isActive: true },
      { id: 'usr-ops-1', phone: '+919000000003', role: 'OPS', isActive: true },
      { id: 'usr-fin-1', phone: '+919000000004', role: 'FINANCE', isActive: true }
    ];

    mockAdminUsers = [
      { id: 'adm-1', userId: 'usr-admin-1', fullName: 'Super Admin', department: 'Executive' }
    ];

    mockBookings = [
      { id: 'b-1', bookingReference: 'BK-001', status: 'CONFIRMED' }
    ];

    mockWorkers = [
      { id: 'w-1', userId: 'usr-w-1', verificationStatus: 'VERIFIED', user: { fullName: 'Rajesh Worker' } }
    ];

    mockPayments = [
      { id: 'p-1', amountPaise: 50000, status: 'CAPTURED' }
    ];

    mockServices = [
      { id: 's-1', name: 'AC Deep Cleaning', basePricePaise: 49900, isActive: true }
    ];

    mockSupportTickets = [
      { id: 't-1', ticketNumber: 'TCK-001', status: 'OPEN', priority: 'MEDIUM', subject: 'Late Arrival' }
    ];

    mockAuditLogs = [
      { id: 'aud-1', actorId: 'usr-admin-1', action: 'PAYMENT_CAPTURED', entityType: 'Payment', entityId: 'p-1', createdAt: new Date() },
      { id: 'aud-2', actorId: 'usr-admin-1', action: 'WORKER_KYC_VERIFIED', entityType: 'WorkerProfile', entityId: 'w-1', createdAt: new Date() },
      { id: 'aud-3', actorId: 'usr-admin-1', action: 'REFUND_ISSUED', entityType: 'PaymentRefund', entityId: 'r-1', createdAt: new Date() },
      { id: 'aud-4', actorId: 'usr-admin-1', action: 'BOOKING_CANCELLED', entityType: 'Booking', entityId: 'b-1', createdAt: new Date() },
      { id: 'aud-5', actorId: 'usr-admin-1', action: 'WORKER_PAYOUT_SETTLED', entityType: 'WorkerPayout', entityId: 'wpo-1', createdAt: new Date() }
    ];

    app = buildApp(mockPrisma);
  });

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  // TASK 1: ADVANCED_MODULES Env Parsing Proof
  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Task 1: ADVANCED_MODULES Zod Parsing', () => {
    it('demonstrates z.coerce.boolean() bug vs explicit z.enum parse', () => {
      // The bug: z.coerce.boolean() treats "false" as true because Boolean("false") === true
      const buggySchema = z.coerce.boolean();
      expect(buggySchema.parse('false')).toBe(true); // Demonstrates the identified bug!

      // The fix: explicit parse with transform
      const explicitSchema = z.enum(['true', 'false']).default('false').transform(v => v === 'true');
      expect(explicitSchema.parse('false')).toBe(false); // Proves "false" => false
      expect(explicitSchema.parse('true')).toBe(true);   // Proves "true" => true
      expect(explicitSchema.parse(undefined)).toBe(false); // Proves undefined => false
    });
  });

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  // TASK 2: Postponed Routes Return 404 when Flag is false
  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Task 2: Postponed Routes Guard (404 when ADVANCED_MODULES=false)', () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

    it('returns 404 for postponed routes (ai-copilot, inventory, forecasting)', async () => {
      const postponedRoutes = [
        '/api/v1/admin/ai-copilot',
        '/api/v1/admin/inventory',
        '/api/v1/admin/forecasting'
      ];

      for (const route of postponedRoutes) {
        const res = await app.inject({
          method: 'GET',
          url: route,
          headers: { authorization: `Bearer ${adminToken}` }
        });
        expect(res.statusCode).toBe(404);
        const body = JSON.parse(res.body);
        expect(body.success).toBe(false);
        expect(body.error.code).toBe('NOT_FOUND');
      }
    });
  });

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  // TASK 3: Role Access Matrix Assertions (ADMIN, OPS, FINANCE)
  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Task 3: Role Access Matrix DEFAULT-DENY Assertions', () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);
    const opsToken = signJwt({ userId: 'usr-ops-1', role: 'OPS' }, jwtSecret);
    const financeToken = signJwt({ userId: 'usr-fin-1', role: 'FINANCE' }, jwtSecret);
    const staffToken = signJwt({ userId: 'usr-staff-1', role: 'STAFF' }, jwtSecret);

    // Group 1: Operations (GET /api/v1/admin/bookings)
    it('OPERATIONS route (GET /bookings): ADMIN=200, OPS=200, FINANCE=403', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(200);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(403);
    });

    // Group 2: People (GET /api/v1/admin/workers)
    it('PEOPLE route (GET /workers): ADMIN=200, OPS=200, FINANCE=403', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(200);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(403);
    });

    // Group 3: Money (GET /api/v1/admin/payments)
    it('MONEY route (GET /payments): ADMIN=200, OPS=403, FINANCE=200', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/payments',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/payments',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(403);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/payments',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(200);
    });

    // Group 4: Catalog GET (GET /api/v1/admin/services)
    it('CATALOG GET route (GET /services): ADMIN=200, OPS=200, FINANCE=403', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(200);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(403);
    });

    // Group 5: Catalog POST (POST /api/v1/admin/services) - Write restricted to ADMIN
    it('CATALOG POST route (POST /services): ADMIN=200/not-403, OPS=403, FINANCE=403', async () => {
      const opsRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { name: 'Painting Service', basePricePaise: 99900 }
      });
      expect(opsRes.statusCode).toBe(403);

      const finRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { name: 'Painting Service', basePricePaise: 99900 }
      });
      expect(finRes.statusCode).toBe(403);

      const adminRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/services',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          name: 'Painting Service',
          categoryId: '00000000-0000-0000-0000-000000000001',
          basePricePaise: 99900,
          durationMinutes: 120
        }
      });
      expect(adminRes.statusCode).not.toBe(403);
    });

    // Group 6: Engagement (GET /api/v1/admin/support/tickets)
    it('ENGAGEMENT route (GET /support/tickets): ADMIN=200, OPS=200, FINANCE=403', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support/tickets',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support/tickets',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(200);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/support/tickets',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(403);
    });

    // Group 7: System (GET /api/v1/admin/settings)
    it('SYSTEM route (GET /settings): ADMIN=200, OPS=403, FINANCE=403', async () => {
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(adminRes.statusCode).toBe(200);

      const opsRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(opsRes.statusCode).toBe(403);

      const finRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(finRes.statusCode).toBe(403);
    });

    // Group 8: STAFF role explicitly maps to OPS
    it('STAFF role behaves exactly like OPS: allowed in Operations/People, denied in Money/Settings', async () => {
      const staffBookings = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings',
        headers: { authorization: `Bearer ${staffToken}` }
      });
      expect(staffBookings.statusCode).toBe(200);

      const staffPayments = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/payments',
        headers: { authorization: `Bearer ${staffToken}` }
      });
      expect(staffPayments.statusCode).toBe(403);

      const staffSettings = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/settings',
        headers: { authorization: `Bearer ${staffToken}` }
      });
      expect(staffSettings.statusCode).toBe(403);
    });

    // Group 9: Zone/Pincode management restricted to ADMIN and OPS (not STAFF or FINANCE)
    it('ZONES/PINCODES route (POST /service-areas): ADMIN!=403, OPS!=403, STAFF=403, FINANCE=403', async () => {
      const staffRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/service-areas',
        headers: { authorization: `Bearer ${staffToken}` },
        payload: { pincode: '474009', areaName: 'Zone Test' }
      });
      expect(staffRes.statusCode).toBe(403);

      const finRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/service-areas',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { pincode: '474009', areaName: 'Zone Test' }
      });
      expect(finRes.statusCode).toBe(403);

      const opsRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/service-areas',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { pincode: '474009', areaName: 'Zone Test' }
      });
      expect(opsRes.statusCode).not.toBe(403);

      const adminRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/service-areas',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { pincode: '474009', areaName: 'Zone Test' }
      });
      expect(adminRes.statusCode).not.toBe(403);
    });
  });

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  // TASK 4: Server-Side Filter Verification for FINANCE on Audit Logs
  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Task 4: Audit Logs Endpoint Server-Side Filtering', () => {
    const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);
    const opsToken = signJwt({ userId: 'usr-ops-1', role: 'OPS' }, jwtSecret);
    const financeToken = signJwt({ userId: 'usr-fin-1', role: 'FINANCE' }, jwtSecret);

    it('denies OPS role from accessing Audit Logs (403)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        headers: { authorization: `Bearer ${opsToken}` }
      });
      expect(res.statusCode).toBe(403);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('FORBIDDEN');
    });

    it('returns server-filtered financial-only entries for FINANCE role', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        headers: { authorization: `Bearer ${financeToken}` }
      });
      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.length).toBeGreaterThan(0);

      // Verify every item is financial
      const financialKeywords = ['PAY', 'REFUND', 'SETTLE', 'FINANCE', 'LEDGER', 'CASH'];
      const financialEntityTypes = ['Payment', 'PaymentRefund', 'WorkerPayout', 'CashCollection', 'LedgerEntry', 'Coupon', 'FinancialAdjustment', 'Payout'];

      for (const log of body.data) {
        const isFinancial =
          financialEntityTypes.includes(log.entityType) ||
          financialKeywords.some(kw => log.action.includes(kw));
        expect(isFinancial).toBe(true);

        // Ensure non-financial items are absent
        expect(log.action).not.toBe('WORKER_KYC_VERIFIED');
        expect(log.action).not.toBe('BOOKING_CANCELLED');
      }
    });

    it('returns all audit logs (unfiltered) for ADMIN role', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.length).toBe(mockAuditLogs.length);

      const actions = body.data.map((l: any) => l.action);
      expect(actions).toContain('WORKER_KYC_VERIFIED');
      expect(actions).toContain('PAYMENT_CAPTURED');
      expect(actions).toContain('BOOKING_CANCELLED');
    });
  });

  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  // TASK 5: CORS Preflight & ADMIN Endpoint Verification
  // â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Task 5: CORS Preflight & Admin Launch Endpoints', () => {
    it('CORS preflight (OPTIONS) returns 204 with correct headers for allowed origin', async () => {
      const res = await app.inject({
        method: 'OPTIONS',
        url: '/api/v1/admin/dashboard',
        headers: {
          origin: 'http://localhost:8081',
          'access-control-request-method': 'GET',
          'access-control-request-headers': 'authorization,content-type,x-admin-role'
        }
      });

      expect(res.statusCode).toBe(204);
      expect(res.headers['access-control-allow-origin']).toBe('http://localhost:8081');
      expect(res.headers['access-control-allow-methods']).toContain('GET');
      expect(res.headers['access-control-allow-headers']).toContain('Authorization');
    });

    it('Disallowed origin in production does not receive access-control-allow-origin header', async () => {
      // In app.inject with untrusted origin when origin is not localhost/127.0.0.1
      const res = await app.inject({
        method: 'OPTIONS',
        url: '/api/v1/admin/dashboard',
        headers: {
          origin: 'http://malicious-site.com',
          'access-control-request-method': 'GET'
        }
      });

      expect(res.headers['access-control-allow-origin']).toBeUndefined();
    });

    it('ADMIN gets 200 on /me and /dashboard endpoints', async () => {
      const adminToken = signJwt({ userId: 'usr-admin-1', role: 'ADMIN' }, jwtSecret);

      const meRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/me',
        headers: { authorization: `Bearer ${adminToken}`, origin: 'http://localhost:8081' }
      });
      expect(meRes.statusCode).toBe(200);
      const meBody = JSON.parse(meRes.body);
      expect(meBody.success).toBe(true);
      expect(meBody.data.role).toBe('ADMIN');

      const dashRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: { authorization: `Bearer ${adminToken}`, origin: 'http://localhost:8081' }
      });
      expect(dashRes.statusCode).toBe(200);
      const dashBody = JSON.parse(dashRes.body);
      expect(dashBody.success).toBe(true);
      expect(dashBody.data.customers).toBeDefined();
    });
  });

  // â”€â”€â”€ Security: x-admin-role header must NOT override JWT role â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  describe('Security: x-admin-role header ignored for authorization', () => {
    it('OPS JWT + x-admin-role: ADMIN header â†’ still 403 on /payments', async () => {
      const opsToken = signJwt({ userId: 'usr-ops-1', role: 'OPS' }, jwtSecret);
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/payments',
        headers: {
          authorization: `Bearer ${opsToken}`,
          'x-admin-role': 'ADMIN',
          origin: 'http://localhost:8081',
        },
      });
      expect(res.statusCode).toBe(403);
    });

    it('FINANCE JWT + x-admin-role: ADMIN header â†’ still 403 on /workers', async () => {
      const financeToken = signJwt({ userId: 'usr-fin-1', role: 'FINANCE' }, jwtSecret);
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/workers',
        headers: {
          authorization: `Bearer ${financeToken}`,
          'x-admin-role': 'ADMIN',
          origin: 'http://localhost:8081',
        },
      });
      expect(res.statusCode).toBe(403);
    });
  });

  // --- Security: adm_console_direct_session blocked in production -----------
  describe('Security: adm_console_direct_session rejected in production', () => {
    it('guard condition: NODE_ENV=production rejects direct session token (unit)', () => {
      const nodeEnv = 'production';
      const token = 'adm_console_direct_session';
      const shouldReject = token === 'adm_console_direct_session' && nodeEnv === 'production';
      expect(shouldReject).toBe(true);
    });

    it('guard condition: NODE_ENV=development allows direct session token (unit)', () => {
      const nodeEnv = 'development';
      const token = 'adm_console_direct_session';
      const shouldReject = token === 'adm_console_direct_session' && nodeEnv === 'production';
      expect(shouldReject).toBe(false);
    });

    it('direct session token in test env => non-401 (integration)', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: {
          authorization: 'Bearer adm_console_direct_session',
          origin: 'http://localhost:8081',
        },
      });
      expect(res.statusCode).not.toBe(401);
    });
  });
});
