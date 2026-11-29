import { describe, it, expect, beforeEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { setAdminPrismaClient } from '../src/controllers/admin.controller.js';
import { setCatalogPrismaClient } from '../src/controllers/catalog.controller.js';

describe('Admin Services Persistence & Catalog Lifecycle End-to-End', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockServices: any[];
  let mockCategories: any[];
  let mockPriceHistory: any[];
  let mockAuditLogs: any[];
  let mockBookings: any[];
  let mockBookingItems: any[];
  let mockUsers: any[];
  let mockAdminUsers: any[];
  let mockAdminUserRoles: any[];
  let mockRoles: any[];

  beforeEach(async () => {
    mockCategories = [
      { id: 'cat-1', name: 'Plumbing', slug: 'plumbing' }
    ];

    mockServices = [
      {
        id: 'svc-1',
        categoryId: 'cat-1',
        title: 'Tap Repair & Fitting',
        description: 'Fix leaking taps and fit new ones',
        basePricePaise: BigInt(29900),
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true,
        createdAt: new Date(),
        updatedAt: new Date(),
      },
      {
        id: 'svc-2',
        categoryId: 'cat-1',
        title: 'Pipe Leakage Repair',
        description: 'Repair major internal and external pipe leaks',
        basePricePaise: BigInt(49900),
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true,
        createdAt: new Date(),
        updatedAt: new Date(),
      }
    ];

    mockPriceHistory = [];
    mockAuditLogs = [];
    mockBookings = [
      { id: 'b-1', bookingReference: 'BK-1001', status: 'CONFIRMED', scheduledStartTime: new Date(Date.now() + 86400000) }
    ];
    mockBookingItems = [
      { id: 'bi-1', bookingId: 'b-1', serviceId: 'svc-1' }
    ];

    mockUsers = [
      { id: 'usr-super', phone: '+919109048346', role: 'ADMIN', fullName: 'Rishit (Founder)' },
      { id: 'usr-admin', phone: '+919876543210', role: 'ADMIN', fullName: 'Standard Admin' },
    ];

    mockRoles = [
      { id: 'role-super', name: 'SUPER_ADMIN' },
      { id: 'role-admin', name: 'ADMIN' },
    ];

    mockAdminUsers = [
      { id: 'au-super', userId: 'usr-super', isActive: true },
      { id: 'au-admin', userId: 'usr-admin', isActive: true },
    ];

    mockAdminUserRoles = [
      { adminUserId: 'au-super', roleId: 'role-super' },
      { adminUserId: 'au-admin', roleId: 'role-admin' },
    ];

    const mockPrisma: any = {
      service: {
        findMany: async ({ where, include }: any) => {
          let list = mockServices;
          if (where?.id?.in) {
            list = list.filter(s => where.id.in.includes(s.id));
          }
          if (where?.isActive !== undefined) {
            list = list.filter(s => s.isActive === where.isActive);
          }
          return list.map(s => ({
            ...s,
            category: mockCategories.find(c => c.id === s.categoryId),
            _count: {
              bookingItems: mockBookingItems.filter(bi => bi.serviceId === s.id).length
            }
          }));
        },
        findUnique: async ({ where }: any) => {
          return mockServices.find(s => s.id === where.id) || null;
        },
        create: async ({ data }: any) => {
          const item = {
            id: 'svc-' + (mockServices.length + 1),
            ...data,
            basePricePaise: BigInt(data.basePricePaise),
            createdAt: new Date(),
            updatedAt: new Date(),
          };
          mockServices.push(item);
          return item;
        },
        update: async ({ where, data }: any) => {
          const s = mockServices.find(svc => svc.id === where.id);
          if (s) {
            Object.assign(s, data);
            s.updatedAt = new Date();
          }
          return s;
        },
        updateMany: async ({ where, data }: any) => {
          let count = 0;
          for (const s of mockServices) {
            if (!where?.id?.in || where.id.in.includes(s.id)) {
              Object.assign(s, data);
              s.updatedAt = new Date();
              count++;
            }
          }
          return { count };
        }
      },
      serviceCategory: {
        findMany: async () => mockCategories,
        findFirst: async () => mockCategories[0],
      },
      servicePriceHistory: {
        create: async ({ data }: any) => {
          const r = { id: 'sph-' + (mockPriceHistory.length + 1), ...data, createdAt: new Date() };
          mockPriceHistory.push(r);
          return r;
        },
        findMany: async ({ where }: any) => {
          return mockPriceHistory.filter(h => h.serviceId === where.serviceId);
        }
      },
      bookingItem: {
        findMany: async ({ where }: any) => {
          const items = mockBookingItems.filter(bi => bi.serviceId === where.serviceId);
          return items.map(bi => ({
            ...bi,
            booking: mockBookings.find(b => b.id === bi.bookingId)
          }));
        }
      },
      auditLog: {
        create: async ({ data }: any) => {
          const a = { id: 'audit-' + (mockAuditLogs.length + 1), ...data, createdAt: new Date() };
          mockAuditLogs.push(a);
          return a;
        },
        findMany: async ({ where }: any) => {
          return mockAuditLogs.filter(l => l.entityType === where.entityType && l.entityId === where.entityId);
        }
      },
      user: {
        findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id || u.phone === where.phone),
        findFirst: async () => mockUsers[0],
      },
      adminUser: {
        findFirst: async ({ where }: any) => {
          const au = mockAdminUsers.find(a => (where?.userId && a.userId === where.userId) || (where?.id && a.id === where.id));
          if (!au) return null;
          const userRoles = mockAdminUserRoles.filter(aur => aur.adminUserId === au.id);
          const adminUserRolesWithDetails = userRoles.map(aur => ({
            ...aur,
            role: mockRoles.find(r => r.id === aur.roleId)
          }));
          return { ...au, user: mockUsers.find(u => u.id === au.userId), adminUserRoles: adminUserRolesWithDetails };
        }
      },
      areaServicePrice: {
        findMany: async () => [],
        upsert: async ({ create }: any) => create,
      },
      platformRuleDefinition: {
        create: async ({ data }: any) => data,
      },
    };
    mockPrisma.$transaction = async (operation: any) => operation(mockPrisma);

    setAdminPrismaClient(mockPrisma);
    setCatalogPrismaClient(mockPrisma);

    app = await buildApp(mockPrisma);
  });

  const getSuperAdminToken = () => {
    return signJwt({
      userId: 'usr-super',
      role: 'ADMIN',
      phone: '+919109048346',
      fullName: 'Rishit (Founder)',
      isSuperAdmin: true
    }, jwtSecret);
  };

  const getAdminToken = () => {
    return signJwt({
      userId: 'usr-admin',
      role: 'ADMIN',
      phone: '+919876543210',
      fullName: 'Standard Admin',
      isSuperAdmin: false
    }, jwtSecret);
  };

  const getFinanceToken = () => {
    return signJwt({
      userId: 'usr-fin',
      role: 'FINANCE',
      phone: '+919876540001',
      fullName: 'Finance Officer',
      isSuperAdmin: false
    }, jwtSecret);
  };

  const getOpsToken = () => {
    return signJwt({
      userId: 'usr-ops',
      role: 'OPS',
      phone: '+919876540002',
      fullName: 'Ops Manager',
      isSuperAdmin: false
    }, jwtSecret);
  };

  it('1. GET /api/v1/admin/services returns services with BigInt mapped to Number without crashing', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/services',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.length).toBe(2);
    expect(typeof body.data[0].basePricePaise).toBe('number');
    expect(body.data[0].basePricePaise).toBe(29900);
    expect(body.data[0].bookingsCount).toBe(1);
  });

  it('2. Toggle persists in DB and writes audit log with actorName & reason', async () => {
    const patchRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` },
      payload: {
        isActive: false,
        reason: 'Temporary monsoon hold'
      }
    });

    expect(patchRes.statusCode).toBe(200);
    const patchBody = JSON.parse(patchRes.payload);
    expect(patchBody.success).toBe(true);
    expect(patchBody.data.isActive).toBe(false);

    // Verify DB state persisted
    const disabledSvc = mockServices.find(s => s.id === 'svc-1');
    expect(disabledSvc.isActive).toBe(false);

    // Verify AuditLog written
    const auditEntry = mockAuditLogs.find(l => l.entityId === 'svc-1');
    expect(auditEntry).toBeDefined();
    expect(auditEntry.action).toBe('ADMIN_SERVICE_UPDATED');
    expect(auditEntry.newState.isActive).toBe(false);
    expect(auditEntry.newState.reason).toBe('Temporary monsoon hold');
    expect(auditEntry.newState.actorName).toBe('Rishit (Founder)');
  });

  it('3. Disabled service disappears from public /api/v1/services endpoint', async () => {
    // Disable svc-1
    await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` },
      payload: { isActive: false, reason: 'Disable test' }
    });

    // Public catalog query
    const publicRes = await app.inject({
      method: 'GET',
      url: '/api/v1/services'
    });

    expect(publicRes.statusCode).toBe(200);
    const publicBody = JSON.parse(publicRes.payload);
    const publicList = publicBody.data || publicBody;
    const foundSvc1 = publicList.find((s: any) => s.id === 'svc-1');
    expect(foundSvc1).toBeUndefined(); // Must NOT appear in public catalog

    const foundSvc2 = publicList.find((s: any) => s.id === 'svc-2');
    expect(foundSvc2).toBeDefined(); // svc-2 is still active
  });

  it('4. Future bookings endpoint returns count of active non-terminal bookings', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/services/svc-1/future-bookings',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.count).toBe(1);
    expect(body.data.bookings[0].bookingReference).toBe('BK-1001');
  });

  it('5. Duplicate creates inactive copy with (Copy) suffix', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services/svc-1/duplicate',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` }
    });

    expect(res.statusCode).toBe(201);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.title).toBe('Tap Repair & Fitting (Copy)');
    expect(body.data.isActive).toBe(false);
    expect(body.data.basePricePaise).toBe(29900);
  });

  it('6. Bulk price update applies percentage change and records price history', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/services/bulk-price',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` },
      payload: {
        serviceIds: ['svc-1', 'svc-2'],
        percent: 10,
        direction: 'INCREASE',
        reason: 'Annual cost inflation update'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.data.length).toBe(2);

    // svc-1: 29900 + 2990 = 32890
    expect(body.data[0].newPricePaise).toBe(32890);
    expect(mockPriceHistory.length).toBe(2);
    expect(mockPriceHistory[0].reason).toBe('Annual cost inflation update');
  });

  it('7. ADMIN small price change returns 200; large change routes to maker-checker approval; FINANCE/OPS get 403', async () => {
    // 7a: ADMIN small price change within limits (e.g., 29900 -> 32000, ~7% change)
    const smallRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1/price',
      headers: { authorization: `Bearer ${getAdminToken()}` },
      payload: {
        newPricePaise: 32000,
        reason: 'Inflation indexation'
      }
    });
    expect(smallRes.statusCode).toBe(200);
    const smallBody = JSON.parse(smallRes.payload);
    expect(smallBody.success).toBe(true);

    // 7b: ADMIN large change (>25% or >limit, e.g. 32000 -> 60000) creates approval request (202 Accepted)
    const largeRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1/price',
      headers: { authorization: `Bearer ${getAdminToken()}` },
      payload: {
        newPricePaise: 60000,
        reason: 'Major premium revision'
      }
    });
    expect(largeRes.statusCode).toBe(202);
    const largeBody = JSON.parse(largeRes.payload);
    expect(largeBody.pendingApproval).toBe(true);
    expect(largeBody.message).toContain('sent for approval');

    // 7c: FINANCE has pricing:edit (200); OPS gets 403 (no pricing:edit)
    const finRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1/price',
      headers: { authorization: `Bearer ${getFinanceToken()}` },
      payload: { newPricePaise: 33000, reason: 'Finance pricing update' }
    });
    expect(finRes.statusCode).toBe(200);

    const opsRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1/price',
      headers: { authorization: `Bearer ${getOpsToken()}` },
      payload: { newPricePaise: 33000, reason: 'Ops attempt' }
    });
    expect(opsRes.statusCode).toBe(403);
  });

  it('8. Public services endpoint returns Cache-Control, ETag and version metadata', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/services'
    });

    expect(res.statusCode).toBe(200);
    expect(res.headers['cache-control']).toBe('public, max-age=180, s-maxage=1800, stale-while-revalidate=86400');
    expect(res.headers['etag']).toBeDefined();
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(body.version).toBeDefined();
    expect(body.lastUpdated).toBeDefined();
  });

  it('9. Scheduled price change records effectiveFrom in price history', async () => {
    const effectiveDate = new Date(Date.now() + 7 * 86400000).toISOString();
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/services/svc-1/price',
      headers: { authorization: `Bearer ${getSuperAdminToken()}` },
      payload: {
        basePricePaise: 34900,
        reason: 'Future price adjustment',
        effectiveFrom: effectiveDate
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.payload);
    expect(body.success).toBe(true);
    expect(mockPriceHistory.length).toBeGreaterThan(0);
    const latestHistory = mockPriceHistory[mockPriceHistory.length - 1];
    expect(latestHistory.effectiveFrom).toBeDefined();
    expect(new Date(latestHistory.effectiveFrom).toISOString()).toBe(new Date(effectiveDate).toISOString());
  });

  it('10. GET /api/v1/admin/pricing/unit-economics returns rows for services with zero bookings and allows ADMIN', async () => {
    // 10a: Allowed for ADMIN
    const adminRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/pricing/unit-economics',
      headers: { authorization: `Bearer ${getAdminToken()}` },
    });
    expect(adminRes.statusCode).toBe(200);
    const body = JSON.parse(adminRes.payload);
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data.unitEconomics)).toBe(true);
    expect(body.data.unitEconomics.length).toBeGreaterThan(0);

    // 10b: Service with 0 bookings has calculated breakdown with zeros, not empty or error
    const row = body.data.unitEconomics.find((r: any) => r.serviceId === 'svc-2');
    expect(row).toBeDefined();
    expect(row.basePriceRupees).toBe(499);
    expect(row.bookingCount).toBe(0);
    expect(row.totalRevenueRupees).toBe(0);
    expect(row.workerPayoutRupees).toBeGreaterThan(0);
    expect(row.platformFeeRupees).toBeGreaterThan(0);
  });
});
