import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { invalidateControlConfigCache } from '../src/services/platform-control.service.js';
import { calculateAuthoritativeQuote } from '../src/services/pricing.service.js';

describe('Phase 2.5: Founder Control Layer & Security Guards', () => {
  let app: any;
  const env = getEnv();
  const jwtSecret = env.JWT_SECRET;

  let mockUsers: any[] = [];
  let mockAdminUsers: any[] = [];
  let mockBookings: any[] = [];
  let mockPayments: any[] = [];
  let mockWorkerProfiles: any[] = [];
  let mockCustomerProfiles: any[] = [];
  let mockAuditLogs: any[] = [];
  let mockPlatformControlConfigs: any[] = [];
  let mockPlatformControlHistories: any[] = [];
  let mockPlatformRuleDefinitions: any[] = [];
  let mockPaymentRefunds: any[] = [];
  let mockFinancialLedgers: any[] = [];
  let mockAddresses: any[] = [];
  let mockServices: any[] = [];
  let mockServiceAreas: any[] = [];

  const mockPrisma: any = {
    $transaction: async (fn: any) => fn(mockPrisma),
    user: {
      findFirst: async ({ where }: any) => {
        return mockUsers.find(u => {
          if (where?.role && u.role !== where.role) return false;
          if (where?.isActive !== undefined && u.isActive !== where.isActive) return false;
          if (where?.id && u.id !== where.id) return false;
          return true;
        }) || null;
      },
      findUnique: async ({ where }: any) => mockUsers.find(u => u.id === where.id) || null,
      findMany: async () => mockUsers,
      count: async () => mockUsers.length,
      update: async ({ where, data }: any) => {
        const u = mockUsers.find(item => item.id === where.id);
        if (u) Object.assign(u, data);
        return u;
      }
    },
    adminUser: {
      findFirst: async ({ where }: any) => {
        return mockAdminUsers.find(a => a.userId === where?.userId || a.id === where?.id) || null;
      },
      findUnique: async ({ where }: any) => {
        return mockAdminUsers.find(a => a.userId === where?.userId || a.id === where?.id) || null;
      },
      findMany: async () => mockAdminUsers
    },
    booking: {
      findUnique: async ({ where }: any) => mockBookings.find(b => b.id === where.id) || null,
      findFirst: async ({ where }: any) => mockBookings.find(b => !where?.id || b.id === where.id) || null,
      findMany: async () => mockBookings,
      count: async () => mockBookings.length,
      updateMany: async ({ where, data }: any) => {
        const found = mockBookings.filter(b => b.id === where.id && (!where.status || b.status === where.status));
        found.forEach(b => Object.assign(b, data));
        return { count: found.length };
      },
      update: async ({ where, data }: any) => {
        const b = mockBookings.find(item => item.id === where.id);
        if (b) Object.assign(b, data);
        return b;
      },
      create: async ({ data }: any) => {
        const b = { id: `b-${mockBookings.length + 1}`, ...data };
        mockBookings.push(b);
        return b;
      }
    },
    payment: {
      findUnique: async ({ where }: any) => {
        const payment = mockPayments.find(p => p.id === where.id);
        return payment
          ? { ...payment, booking: mockBookings.find(booking => booking.id === payment.bookingId) || null }
          : null;
      },
      findMany: async () => mockPayments,
      update: async ({ where, data }: any) => {
        const p = mockPayments.find(item => item.id === where.id);
        if (p) Object.assign(p, data);
        return p;
      },
      create: async ({ data }: any) => {
        const p = { id: `pay-${mockPayments.length + 1}`, ...data };
        mockPayments.push(p);
        return p;
      }
    },
    paymentRefund: {
      create: async ({ data }: any) => {
        const r = { id: `rfnd-${mockPaymentRefunds.length + 1}`, ...data };
        mockPaymentRefunds.push(r);
        return r;
      },
      findMany: async ({ where }: any) => {
        return mockPaymentRefunds.filter(r => r.paymentId === where?.paymentId);
      },
      update: async ({ where, data }: any) => {
        const refund = mockPaymentRefunds.find(r => r.id === where.id);
        if (!refund) return null;
        Object.assign(refund, data);
        return refund;
      },
    },
    workerProfile: {
      findUnique: async ({ where }: any) => {
        return mockWorkerProfiles.find(w => w.userId === where?.userId || w.id === where?.id) || null;
      },
      findFirst: async ({ where }: any) => {
        return mockWorkerProfiles.find(w => !where?.verificationStatus || w.verificationStatus === where.verificationStatus) || null;
      },
      findMany: async () => mockWorkerProfiles,
      update: async ({ where, data }: any) => {
        const w = mockWorkerProfiles.find(item => item.userId === where?.userId || item.id === where?.id);
        if (w) Object.assign(w, data);
        return w;
      }
    },
    customerProfile: {
      findUnique: async ({ where }: any) => {
        return mockCustomerProfiles.find(c => c.userId === where?.userId || c.id === where?.id) || null;
      },
      findFirst: async () => mockCustomerProfiles[0] || null,
      findMany: async () => mockCustomerProfiles
    },
    address: {
      findUnique: async ({ where }: any) => mockAddresses.find(a => a.id === where.id) || null
    },
    service: {
      findUnique: async ({ where }: any) => mockServices.find(s => s.id === where.id) || null,
      findFirst: async () => mockServices[0] || null,
      findMany: async () => mockServices
    },
    serviceArea: {
      findUnique: async ({ where }: any) => mockServiceAreas.find(sa => sa.pincode === where.pincode) || null,
      findMany: async () => mockServiceAreas
    },
    financialLedger: {
      create: async ({ data }: any) => {
        const fl = { id: `fl-${mockFinancialLedgers.length + 1}`, createdAt: new Date(), ...data };
        mockFinancialLedgers.push(fl);
        return fl;
      },
      findMany: async () => mockFinancialLedgers
    },
    auditLog: {
      create: async ({ data }: any) => {
        const entry = { id: `aud-${mockAuditLogs.length + 1}`, createdAt: new Date(), ...data };
        mockAuditLogs.push(entry);
        return entry;
      },
      findMany: async () => mockAuditLogs
    },
    platformControlConfig: {
      findFirst: async () => mockPlatformControlConfigs[0] || null,
      upsert: async ({ create, update }: any) => {
        if (mockPlatformControlConfigs.length === 0) {
          const newCfg = { id: 'cfg-1', ...create };
          mockPlatformControlConfigs.push(newCfg);
          return newCfg;
        }
        Object.assign(mockPlatformControlConfigs[0], update);
        return mockPlatformControlConfigs[0];
      },
      create: async ({ data }: any) => {
        const newCfg = { id: 'cfg-1', ...data };
        mockPlatformControlConfigs.push(newCfg);
        return newCfg;
      }
    },
    platformControlHistory: {
      create: async ({ data }: any) => {
        const h = { id: `pch-${mockPlatformControlHistories.length + 1}`, createdAt: new Date(), ...data };
        mockPlatformControlHistories.push(h);
        return h;
      },
      findMany: async () => mockPlatformControlHistories
    },
    platformRuleDefinition: {
      create: async ({ data }: any) => {
        const r = { id: `prd-${mockPlatformRuleDefinitions.length + 1}`, createdAt: new Date(), ...data };
        mockPlatformRuleDefinitions.push(r);
        return r;
      },
      findFirst: async ({ where }: any) => {
        return mockPlatformRuleDefinitions.find(r => r.ruleId === where?.ruleId || r.id === where?.id) || null;
      },
      findMany: async () => mockPlatformRuleDefinitions,
      update: async ({ where, data }: any) => {
        const r = mockPlatformRuleDefinitions.find(item => item.id === where?.id || item.ruleId === where?.ruleId);
        if (r) Object.assign(r, data);
        return r;
      },
      updateMany: async ({ where, data }: any) => {
        let count = 0;
        for (const r of mockPlatformRuleDefinitions) {
          if (!where?.ruleId || r.ruleId === where.ruleId) {
            Object.assign(r, data);
            count++;
          }
        }
        return { count };
      }
    },
    operationalGate: {
      findUnique: async () => null,
      findFirst: async () => null,
      findMany: async () => []
    },
    featureFlag: {
      findUnique: async () => null,
      findMany: async () => []
    }
  };

  beforeEach(() => {
    invalidateControlConfigCache();

    mockUsers = [
      { id: 'usr-founder', phone: '+919999900001', role: 'ADMIN', isActive: true },
      { id: 'usr-founder-dept-only', phone: '+919999900099', role: 'ADMIN', isActive: true },
      { id: 'usr-admin-ops', phone: '+919999900002', role: 'ADMIN', isActive: true },
      { id: 'usr-worker-1', phone: '+919999900003', role: 'WORKER', isActive: true },
      { id: 'usr-cust-1', phone: '+919999900004', role: 'CUSTOMER', isActive: true }
    ];

    mockAdminUsers = [
      // True SuperAdmin via AdminUserRole -> SUPER_ADMIN
      {
        id: 'adm-founder',
        userId: 'usr-founder',
        fullName: 'Founder SuperAdmin',
        department: 'Executive',
        adminUserRoles: [{ role: { name: 'SUPER_ADMIN' } }]
      },
      // Admin with Founder department but NO SUPER_ADMIN role in AdminUserRole
      {
        id: 'adm-dept-only',
        userId: 'usr-founder-dept-only',
        fullName: 'Dept Founder Admin',
        department: 'Founder',
        adminUserRoles: []
      },
      {
        id: 'adm-ops',
        userId: 'usr-admin-ops',
        fullName: 'Ops Admin',
        department: 'Operations',
        adminUserRoles: []
      }
    ];

    mockPlatformControlConfigs = [
      {
        id: 'cfg-1',
        version: 1,
        bookingsEnabled: true,
        codEnabled: true,
        couponsEnabled: true,
        expressFeeEnabled: true,
        workerSignupEnabled: true,
        maintenanceMode: false,
        maintenanceMessage: null,
        commissionPercent: 20.0,
        expressFeePaise: BigInt(10000), // ₹100
        platformFeePaise: BigInt(4900),
        cancellationFeePaise: BigInt(9900),
        cashInHandRiskLimitPaise: BigInt(500000),
        refundApprovalLimitPaise: BigInt(200000), // ₹2,000 limit
        payoutAdjustmentLimitPaise: BigInt(500000),
        couponDiscountLimitPaise: BigInt(100000),
        updatedAt: new Date(),
        updatedBy: 'SYSTEM_INIT'
      }
    ];

    mockPlatformControlHistories = [];
    mockPlatformRuleDefinitions = [];
    mockAuditLogs = [];
    mockPaymentRefunds = [];
    mockFinancialLedgers = [];

    mockCustomerProfiles = [
      { id: 'cp-1', userId: 'usr-cust-1', fullName: 'Test Customer', phone: '+919999900004' }
    ];

    mockAddresses = [
      {
        id: '11111111-1111-1111-1111-111111111111',
        customerId: 'cp-1',
        pincode: '474001',
        customer: { userId: 'usr-cust-1' }
      }
    ];

    mockServiceAreas = [
      {
        id: 'sa-1',
        pincode: '474001',
        isServiceable: true,
        isExpressSupported: true,
        city: 'Gwalior'
      }
    ];

    mockServices = [
      {
        id: 'srv-1',
        title: 'AC Deep Cleaning',
        basePricePaise: BigInt(50000), // ₹500
        taxRateBasisPoints: 0,
        isActive: true
      }
    ];

    mockBookings = [
      {
        id: 'b-active-1',
        bookingReference: 'BK-ACT-1',
        status: 'CONFIRMED',
        subtotalPaise: BigInt(50000), // ₹500
        discountPaise: BigInt(5000),  // ₹50
        expressFeePaise: BigInt(10000), // ₹100
        taxPaise: BigInt(0),
        totalPaise: BigInt(55000),   // ₹550
        assignedWorkerId: 'usr-worker-1',
        payments: [
          {
            id: 'pay-1',
            amountPaise: BigInt(300000), // ₹3,000
            status: 'CAPTURED',
            refunds: []
          }
        ]
      }
    ];

    mockPayments = [
      {
        id: 'pay-1',
        bookingId: 'b-active-1',
        amountPaise: BigInt(300000), // ₹3,000
        status: 'CAPTURED',
        gatewayPaymentId: 'pay_dev_founder_control',
        refunds: []
      }
    ];

    mockWorkerProfiles = [
      {
        id: 'wp-1',
        userId: 'usr-worker-1',
        verificationStatus: 'VERIFIED',
        totalJobs: 10
      }
    ];

    app = buildApp(mockPrisma);
  });

  afterEach(() => {
    invalidateControlConfigCache();
  });

  // ── 1. Kill Switches Enforcement ───────────────────────────────────────────
  describe('Global Kill Switches Enforced in Handlers', () => {
    it('coupons_enabled=false → POST /api/v1/coupons/validate returns 503', async () => {
      mockPlatformControlConfigs[0].couponsEnabled = false;
      invalidateControlConfigCache();

      const custToken = signJwt({ userId: 'usr-cust-1', role: 'CUSTOMER' }, jwtSecret);
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/coupons/validate',
        headers: { authorization: `Bearer ${custToken}` },
        payload: { code: 'FIXKARO50', orderAmountPaise: 50000 }
      });

      expect(res.statusCode).toBe(503);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('COUPONS_SUSPENDED');
    });

    it('worker_signup_enabled=false → POST /api/v1/worker/onboarding returns 503', async () => {
      mockPlatformControlConfigs[0].workerSignupEnabled = false;
      invalidateControlConfigCache();

      const workerToken = signJwt({ userId: 'usr-worker-1', role: 'WORKER' }, jwtSecret);
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/onboarding',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          fullName: 'New Worker',
          phone: '+919876543210',
          city: 'Gwalior',
          experienceYears: 3,
          selectedServices: ['srv-1']
        }
      });

      expect(res.statusCode).toBe(503);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('WORKER_SIGNUP_SUSPENDED');
    });

    it('bookings_enabled=false → POST /api/v1/bookings returns 503 BOOKINGS_SUSPENDED', async () => {
      mockPlatformControlConfigs[0].bookingsEnabled = false;
      invalidateControlConfigCache();

      const custToken = signJwt({ userId: 'usr-cust-1', role: 'CUSTOMER' }, jwtSecret);
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings',
        headers: { authorization: `Bearer ${custToken}` },
        payload: {
          items: [{ serviceId: 'srv-1', quantity: 1 }],
          addressId: '11111111-1111-1111-1111-111111111111',
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
        }
      });

      expect(res.statusCode).toBe(503);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('BOOKINGS_SUSPENDED');
    });

    it('cod_enabled=false → POST /api/v1/bookings with COD returns 503 COD_SUSPENDED', async () => {
      mockPlatformControlConfigs[0].bookingsEnabled = true;
      mockPlatformControlConfigs[0].codEnabled = false;
      invalidateControlConfigCache();

      const custToken = signJwt({ userId: 'usr-cust-1', role: 'CUSTOMER' }, jwtSecret);
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings',
        headers: { authorization: `Bearer ${custToken}` },
        payload: {
          items: [{ serviceId: 'srv-1', quantity: 1 }],
          addressId: '11111111-1111-1111-1111-111111111111',
          scheduledStartTime: new Date(Date.now() + 86400000).toISOString(),
          paymentMethod: 'COD'
        }
      });

      expect(res.statusCode).toBe(503);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('COD_SUSPENDED');
    });

    it('express_fee_enabled=false → pricing quote has expressFeePaise = 0', async () => {
      mockPlatformControlConfigs[0].expressFeeEnabled = false;
      invalidateControlConfigCache();

      const quote = await calculateAuthoritativeQuote(mockPrisma, {
        customerUserId: 'usr-cust-1',
        addressId: '11111111-1111-1111-1111-111111111111',
        items: [{ serviceId: 'srv-1', quantity: 1 }],
        isExpress: true
      });

      expect(quote.isExpress).toBe(false);
      expect(quote.expressFeePaise).toBe(BigInt(0));
    });

    it('maintenance_mode=true → mutating API returns 503 while admin GET remains 200', async () => {
      mockPlatformControlConfigs[0].maintenanceMode = true;
      mockPlatformControlConfigs[0].maintenanceMessage = 'FixKaro scheduled maintenance in progress';
      invalidateControlConfigCache();

      const custToken = signJwt({ userId: 'usr-cust-1', role: 'CUSTOMER' }, jwtSecret);

      // Mutating customer endpoint should be blocked with 503
      const mutRes = await app.inject({
        method: 'POST',
        url: '/api/v1/coupons/validate',
        headers: { authorization: `Bearer ${custToken}` },
        payload: { code: 'FIXKARO50', orderAmountPaise: 50000 }
      });

      expect(mutRes.statusCode).toBe(503);
      const mutBody = JSON.parse(mutRes.body);
      expect(mutBody.error.code).toBe('MAINTENANCE_MODE_ACTIVE');

      // Admin routes must remain accessible
      const founderToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);
      const adminRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/dashboard',
        headers: { authorization: `Bearer ${founderToken}` }
      });

      expect(adminRes.statusCode).toBe(200);
    });
  });

  // ── 2. Founder / SuperAdmin Permissions on Controls ───────────────────────
  describe('Platform Controls SUPER_ADMIN Permission Guard', () => {
    it('non-super-admin ADMIN gets 403 when attempting PATCH /api/v1/admin/controls', async () => {
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          commissionPercent: 25.0,
          reason: 'Attempted unauthorized adjustment'
        }
      });

      expect(res.statusCode).toBe(403);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('SUPER_ADMIN_REQUIRED');
    });

    it('admin with department "Founder" but no SUPER_ADMIN role gets 403', async () => {
      const deptOnlyToken = signJwt({ userId: 'usr-founder-dept-only', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${deptOnlyToken}` },
        payload: {
          commissionPercent: 22.0,
          reason: 'Department-based access attempt'
        }
      });

      expect(res.statusCode).toBe(403);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(false);
      expect(body.error.code).toBe('SUPER_ADMIN_REQUIRED');
    });

    it('Founder / SuperAdmin can update controls → writes history and audit log', async () => {
      const founderToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${founderToken}` },
        payload: {
          commissionPercent: 18.0,
          bookingsEnabled: true,
          reason: 'Adjusting marketplace take-rate for festival promo'
        }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);

      // Verify history created
      expect(mockPlatformControlHistories.length).toBe(1);
      expect(mockPlatformControlHistories[0].reason).toBe('Adjusting marketplace take-rate for festival promo');

      // Verify audit log written
      const audit = mockAuditLogs.find(a => a.action === 'UPDATE_PLATFORM_CONTROLS');
      expect(audit).toBeDefined();
    });
  });

  // ── 3. Dynamic Fees from Controls ──────────────────────────────────────────
  describe('Fees Read Dynamically from Platform Controls', () => {
    it('Express fee updates from PlatformControlConfig and old booking keeps stored amount', async () => {
      // 1. Initial quote with default express fee (₹100 = 10000 paise)
      const quoteInitial = await calculateAuthoritativeQuote(mockPrisma, {
        customerUserId: 'usr-cust-1',
        addressId: '11111111-1111-1111-1111-111111111111',
        items: [{ serviceId: 'srv-1', quantity: 1 }],
        isExpress: true
      });
      expect(quoteInitial.expressFeePaise).toBe(BigInt(10000));

      // 2. Founder updates express fee to ₹150 (15000 paise)
      mockPlatformControlConfigs[0].expressFeePaise = BigInt(15000);
      invalidateControlConfigCache();

      // 3. New quote reflects ₹150
      const quoteUpdated = await calculateAuthoritativeQuote(mockPrisma, {
        customerUserId: 'usr-cust-1',
        addressId: '11111111-1111-1111-1111-111111111111',
        items: [{ serviceId: 'srv-1', quantity: 1 }],
        isExpress: true
      });
      expect(quoteUpdated.expressFeePaise).toBe(BigInt(15000));

      // 4. Pre-existing booking stored amount is NOT altered (immutable audit trail)
      const existingBooking = mockBookings.find(b => b.id === 'b-active-1');
      expect(existingBooking.expressFeePaise).toBe(BigInt(10000));
    });
  });

  // ── 4. Approval Limits & Complete Approval Flow ────────────────────────────
  describe('Approval Limits & Routing', () => {
    it('refund <= refundApprovalLimitPaise (₹2,000) executed immediately (200 OK)', async () => {
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/payments/pay-1/refund',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          amountPaise: 100000, // ₹1,000 (below ₹2,000 threshold and below ₹3,000 balance)
          reason: 'Customer minor dissatisfaction discount'
        }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.refundId).toBeDefined();
    });

    it('refund > refundApprovalLimitPaise by non-super-admin returns 202 and creates approval request (NOT executed)', async () => {
      // Threshold is ₹2,000 (200000 paise). Request ₹2,500 (250000 paise)
      mockPayments[0].amountPaise = BigInt(500000); // Payment of ₹5,000

      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/payments/pay-1/refund',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          amountPaise: 250000, // ₹2,500 (exceeds ₹2,000 limit)
          reason: 'Customer damaged property claim'
        }
      });

      expect(res.statusCode).toBe(202);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.pendingApproval).toBe(true);
      expect(body.approvalId).toBeDefined();

      // Ensure NO actual refund record was created in paymentRefund
      expect(mockPaymentRefunds.length).toBe(0);

      // Ensure AuditLog recorded the approval routing
      const audit = mockAuditLogs.find(a => a.action === 'REFUND_ROUTED_FOR_APPROVAL');
      expect(audit).toBeDefined();
      expect(audit.newState.amountPaise).toBe(250000);

      // Ensure PlatformRuleDefinition holds the pending approval
      expect(mockPlatformRuleDefinitions.length).toBe(1);
      expect(mockPlatformRuleDefinitions[0].category).toBe('APPROVAL_REQUEST');
    });

    it('maker-checker: requester cannot approve own request; SuperAdmin can execute and idempotent replay works', async () => {
      // Step 1: Ops creates over-limit approval request
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);
      mockPayments[0].amountPaise = BigInt(500000);

      const initRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/payments/pay-1/refund',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          amountPaise: 250000,
          reason: 'High-value damage claim'
        }
      });
      const approvalId = JSON.parse(initRes.body).approvalId;

      // Step 2: Maker-checker test: Ops admin tries to approve own request → 403
      const selfApproveRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/approvals/requests/${approvalId}/process`,
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { decision: 'APPROVED' }
      });
      expect(selfApproveRes.statusCode).toBe(403);
      expect(JSON.parse(selfApproveRes.body).error.code).toBe('SELF_APPROVAL_DENIED');

      // Step 3: SuperAdmin approves request → 200 OK & executed
      const founderToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);
      const approveRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/approvals/requests/${approvalId}/process`,
        headers: { authorization: `Bearer ${founderToken}` },
        payload: { decision: 'APPROVED' }
      });
      expect(approveRes.statusCode).toBe(200);
      // SR-03: the approval no longer writes a PROCESSED refund by itself. It pays through the gateway (proved on the
      // real database in security1_real_db.test.ts); this mock database cannot, so the approval stays APPROVED_PENDING.
      expect(JSON.parse(approveRes.body).data.executed).toBe(false);
      expect(JSON.parse(approveRes.body).data.status).toBe('APPROVED_PENDING');

      // Step 4: no refund was invented
      expect(mockPaymentRefunds.filter((r: any) => r.status === 'PROCESSED').length).toBe(0);

      // Step 5: Idempotent replay: approving again does NOT execute a duplicate refund
      const replayRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/approvals/requests/${approvalId}/process`,
        headers: { authorization: `Bearer ${founderToken}` },
        payload: { decision: 'APPROVED' }
      });
      expect(replayRes.statusCode).toBe(200);
      expect(JSON.parse(replayRes.body).data.executed).toBe(false);
      expect(mockPaymentRefunds.filter((r: any) => r.status === 'PROCESSED').length).toBe(0); // still none
    });

    it('rejected approval request does not execute any financial action', async () => {
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);
      mockPayments[0].amountPaise = BigInt(500000);

      const initRes = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/payments/pay-1/refund',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: {
          amountPaise: 250000,
          reason: 'Suspicious damage claim'
        }
      });
      const approvalId = JSON.parse(initRes.body).approvalId;

      const founderToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);
      const rejectRes = await app.inject({
        method: 'POST',
        url: `/api/v1/admin/approvals/requests/${approvalId}/process`,
        headers: { authorization: `Bearer ${founderToken}` },
        payload: {
          decision: 'REJECTED',
          rejectionReason: 'Invalid documentation provided by customer'
        }
      });

      expect(rejectRes.statusCode).toBe(200);
      expect(JSON.parse(rejectRes.body).data.executed).toBe(false);
      expect(mockPaymentRefunds.length).toBe(0); // Nothing executed
    });
  });

  // ── 5. Booking Manual Overrides & Guards ────────────────────────────────────
  describe('Booking Manual Overrides Require Reason & Write Audit Log', () => {
    it('override without reason returns 400 REASON_REQUIRED', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings/b-active-1/override',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          action: 'CANCEL'
          // No reason provided
        }
      });

      expect(res.statusCode).toBe(400);
      const body = JSON.parse(res.body);
      expect(body.error.code).toBe('REASON_REQUIRED');
    });

    it('override with reason executes and writes AuditLog', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings/b-active-1/override',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          action: 'CANCEL',
          reason: 'Customer requested cancellation via emergency hotline'
        }
      });

      expect(res.statusCode).toBe(200);
      const booking = mockBookings.find(b => b.id === 'b-active-1');
      expect(booking.status).toBe('CANCELLED');

      const audit = mockAuditLogs.find(a => a.action === 'MANUAL_OVERRIDE_CANCEL');
      expect(audit).toBeDefined();
      expect(audit.newState.reason).toBe('Customer requested cancellation via emergency hotline');
    });

    it('MARK_PAID on already captured payment returns 400 ALREADY_PAID', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings/b-active-1/override',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          action: 'MARK_PAID',
          reason: 'Attempted duplicate mark paid'
        }
      });

      expect(res.statusCode).toBe(400);
      const body = JSON.parse(res.body);
      expect(body.error.code).toBe('ALREADY_PAID');
    });

    it('ADJUST_PRICE with negative total returns 400 INVALID_PRICE', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/bookings/b-active-1/override',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          action: 'ADJUST_PRICE',
          newTotalPaise: -1000,
          reason: 'Illegal negative price adjustment'
        }
      });

      expect(res.statusCode).toBe(400);
      const body = JSON.parse(res.body);
      expect(body.error.code).toBe('INVALID_PRICE');
    });
  });

  // ── 8. Flutter App Body Round-Trip for PATCH /api/v1/admin/controls ────────
  describe('Flutter App PATCH Controls Round-Trip (exact body from updatePlatformControls)', () => {
    it('returns 200 and creates a platform_control_histories row + AuditLog entry', async () => {
      const superAdminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      // Exact body the Flutter app sends from admin_platform_controls_tab.dart _saveControls()
      const flutterBody = {
        bookingsEnabled: true,
        codEnabled: true,
        couponsEnabled: true,
        expressFeeEnabled: true,
        workerSignupEnabled: true,
        maintenanceMode: false,
        maintenanceMessage: null,
        commissionPercent: 20.0,
        expressFeePaise: 10000,
        platformFeePaise: 4900,
        cancellationFeePaise: 9900,
        cashInHandRiskLimitPaise: 500000,
        refundApprovalLimitPaise: 200000,
        payoutAdjustmentLimitPaise: 500000,
        couponDiscountLimitPaise: 100000,
        reason: 'Seasonal commission adjustment',
      };

      const historyBefore = mockPlatformControlHistories.length;
      const auditBefore = mockAuditLogs.filter((l: any) => l.action === 'UPDATE_PLATFORM_CONTROLS').length;

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${superAdminToken}` },
        payload: flutterBody,
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.message).toBe('Platform controls successfully updated.');

      // Data returned must not contain BigInt serialization errors
      expect(body.data.expressFeePaise).toBe(10000);
      expect(body.data.commissionPercent).toBe(20);

      // History row created
      expect(mockPlatformControlHistories.length).toBe(historyBefore + 1);
      const histEntry = mockPlatformControlHistories[mockPlatformControlHistories.length - 1];
      expect(histEntry.reason).toBe('Seasonal commission adjustment');
      expect(histEntry.action).toBe('UPDATE_PLATFORM_CONTROLS');
      expect(histEntry.actorId).toBe('usr-founder');

      // AuditLog entry created
      const auditEntries = mockAuditLogs.filter((l: any) => l.action === 'UPDATE_PLATFORM_CONTROLS');
      expect(auditEntries.length).toBe(auditBefore + 1);
      expect(auditEntries[auditEntries.length - 1].entityType).toBe('PLATFORM_CONTROL');
    });

    it('returns 403 SUPER_ADMIN_REQUIRED when a regular ADMIN without SUPER_ADMIN role calls PATCH', async () => {
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { bookingsEnabled: false, reason: 'Unauthorized attempt' },
      });

      expect(res.statusCode).toBe(403);
      const body = JSON.parse(res.body);
      expect(body.error.code).toBe('SUPER_ADMIN_REQUIRED');
    });

    it('null maintenanceMessage is serialized correctly (no BigInt error)', async () => {
      const superAdminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${superAdminToken}` },
        payload: {
          maintenanceMessage: null,
          reason: 'Null message test',
        },
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.data.maintenanceMessage).toBeNull();
    });

    it('PATCH /api/v1/admin/controls stores reason in AuditLog and GET /api/v1/admin/audit-logs returns it', async () => {
      const superAdminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      const patchRes = await app.inject({
        method: 'PATCH',
        url: '/api/v1/admin/controls',
        headers: { authorization: `Bearer ${superAdminToken}` },
        payload: {
          bookingsEnabled: true,
          reason: 'Emergency server migration and maintenance audit'
        }
      });
      expect(patchRes.statusCode).toBe(200);

      const auditRes = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/audit-logs',
        headers: { authorization: `Bearer ${superAdminToken}` }
      });
      expect(auditRes.statusCode).toBe(200);
      const auditBody = JSON.parse(auditRes.body);
      expect(auditBody.success).toBe(true);
      expect(Array.isArray(auditBody.data)).toBe(true);

      const updateLog = auditBody.data.find((l: any) => l.action === 'UPDATE_PLATFORM_CONTROLS' && l.reason === 'Emergency server migration and maintenance audit');
      expect(updateLog).toBeDefined();
      expect(updateLog.actorId).toBe('usr-founder');
      expect(updateLog.entityType).toBe('PLATFORM_CONTROL');
      expect(updateLog.reason).toBe('Emergency server migration and maintenance audit');
    });
  });

  // ── 6. Booking Unit Economics ─────────────────────────────────────────────
  describe('Booking Economics Computation (Pre-Discount, Pre-Tax Basis)', () => {
    it('computes correct commission, worker payout, and margin', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      // Booking: subtotal ₹500, discount ₹50, express ₹100, customer total ₹550
      // Commission 20% on ₹500 subtotal = ₹100
      // Worker payout = subtotal - commission = ₹400
      // Platform margin = commission (₹100) + express (₹100) - discount (₹50) = ₹150
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings/b-active-1/economics',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      const econ = body.data;

      expect(econ.customerPaidRupees).toBe(550);
      expect(econ.discountRupees).toBe(50);
      expect(econ.expressFeeRupees).toBe(100);
      expect(econ.platformCommissionRupees).toBe(100);
      expect(econ.workerPayoutRupees).toBe(400);
      expect(econ.platformMarginRupees).toBe(150);
    });

    it('worker payout is identical with and without coupon applied', async () => {
      const adminToken = signJwt({ userId: 'usr-founder', role: 'ADMIN' }, jwtSecret);

      // Booking 1: Subtotal ₹500 with ₹100 coupon (Customer pays ₹400)
      const bWithCoupon = {
        id: 'b-coupon',
        bookingReference: 'BK-COUPON',
        subtotalPaise: BigInt(50000),
        discountPaise: BigInt(10000),
        expressFeePaise: BigInt(0),
        taxPaise: BigInt(0),
        totalPaise: BigInt(40000),
        payments: []
      };

      // Booking 2: Subtotal ₹500 with no coupon (Customer pays ₹500)
      const bWithoutCoupon = {
        id: 'b-nocoupon',
        bookingReference: 'BK-NOCOUPON',
        subtotalPaise: BigInt(50000),
        discountPaise: BigInt(0),
        expressFeePaise: BigInt(0),
        taxPaise: BigInt(0),
        totalPaise: BigInt(50000),
        payments: []
      };

      mockBookings.push(bWithCoupon, bWithoutCoupon);

      const resWith = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings/b-coupon/economics',
        headers: { authorization: `Bearer ${adminToken}` }
      });
      const resWithout = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/bookings/b-nocoupon/economics',
        headers: { authorization: `Bearer ${adminToken}` }
      });

      const econWith = JSON.parse(resWith.body).data;
      const econWithout = JSON.parse(resWithout.body).data;

      // WORKER PAYOUT MUST BE IDENTICAL: Exactly ₹400 (₹500 - 20% commission)
      expect(econWith.workerPayoutRupees).toBe(400);
      expect(econWithout.workerPayoutRupees).toBe(400);
      expect(econWith.workerPayoutRupees).toEqual(econWithout.workerPayoutRupees);

      // The platform absorbs the discount: platform margin is ₹0 with coupon vs ₹100 without coupon
      expect(econWith.platformMarginRupees).toBe(0);
      expect(econWithout.platformMarginRupees).toBe(100);
    });
  });

  // ── 7. Live Alerts Endpoint ────────────────────────────────────────────────
  describe('Live Alerts Endpoint', () => {
    it('GET /api/v1/admin/alerts returns live signals', async () => {
      const opsToken = signJwt({ userId: 'usr-admin-ops', role: 'ADMIN' }, jwtSecret);

      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/alerts',
        headers: { authorization: `Bearer ${opsToken}` }
      });

      expect(res.statusCode).toBe(200);
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(Array.isArray(body.data.alerts)).toBe(true);
    });
  });
});
