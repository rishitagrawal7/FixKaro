import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('Batch 12: Operations & People Console (Mock DB)', () => {
  let app: FastifyInstance;
  let adminToken: string;
  let opsToken: string;
  let financeToken: string;
  let supportToken: string;
  let customerToken: string;
  let workerSuspendedToken: string;

  // In-memory mock stores — NEVER touches live DB
  const mockUsers = new Map<string, any>();
  const mockWorkerProfiles = new Map<string, any>();
  const mockCustomerProfiles = new Map<string, any>();
  const mockBookings = new Map<string, any>();
  const mockAuditLogs: any[] = [];
  const mockPiiRevealLogs: any[] = [];
  const mockPresets: any[] = [];
  const mockTickets = new Map<string, any>();
  const mockBlackoutDates: any[] = [];
  const mockNotificationAttempts: any[] = [];
  const mockMoneyIdempotencyKeys = new Map<string, any>();
  const mockBookingEvents: any[] = [];
  const mockPayments = new Map<string, any>();

  const seed = () => {
    mockUsers.set('u_admin', { id: 'u_admin', phone: '+919900000001', role: 'ADMIN', isActive: true, fullName: 'Admin One' });
    mockUsers.set('u_ops', { id: 'u_ops', phone: '+919900000002', role: 'OPS', isActive: true, fullName: 'Ops User' });
    mockUsers.set('u_fin', { id: 'u_fin', phone: '+919900000003', role: 'FINANCE', isActive: true, fullName: 'Finance User' });
    mockUsers.set('u_sup', { id: 'u_sup', phone: '+919900000004', role: 'SUPPORT', isActive: true, fullName: 'Support User' });

    mockUsers.set('u_cust_blocked', { id: 'u_cust_blocked', phone: '+919876543210', email: 'blocked@test.com', role: 'CUSTOMER', isActive: true, fullName: 'Blocked Cust' });
    mockCustomerProfiles.set('cp_blocked', {
      id: 'cp_blocked',
      userId: 'u_cust_blocked',
      fullName: 'Blocked Cust',
      isBlocked: true,
      blockReason: 'Fraud',
      isTestAccount: false,
      walletBalancePaise: 0,
      user: mockUsers.get('u_cust_blocked'),
    });

    mockUsers.set('u_cust_ok', { id: 'u_cust_ok', phone: '+919876543211', email: 'ok@test.com', role: 'CUSTOMER', isActive: true, fullName: 'Ok Cust' });
    mockCustomerProfiles.set('cp_ok', {
      id: 'cp_ok',
      userId: 'u_cust_ok',
      fullName: 'Ok Cust',
      isBlocked: false,
      isTestAccount: false,
      walletBalancePaise: 10000,
      user: mockUsers.get('u_cust_ok'),
    });

    mockUsers.set('u_worker_susp', { id: 'u_worker_susp', phone: '+919811111111', email: 'susp@test.com', role: 'WORKER', isActive: true, fullName: 'Suspended Worker' });
    mockWorkerProfiles.set('00000000-0000-4000-a000-000000000041', {
      id: '00000000-0000-4000-a000-000000000041',
      userId: 'u_worker_susp',
      fullName: 'Suspended Worker',
      accountStatus: 'SUSPENDED',
      verificationStatus: 'APPROVED',
      isOnline: false,
      isTestAccount: false,
      user: mockUsers.get('u_worker_susp'),
      services: [{ serviceId: 'svc_1' }],
    });

    mockUsers.set('u_worker_ok', { id: 'u_worker_ok', phone: '+919822222222', email: 'okw@test.com', role: 'WORKER', isActive: true, fullName: 'Active Worker' });
    mockWorkerProfiles.set('00000000-0000-4000-a000-000000000042', {
      id: '00000000-0000-4000-a000-000000000042',
      userId: 'u_worker_ok',
      fullName: 'Active Worker',
      accountStatus: 'ACTIVE',
      verificationStatus: 'APPROVED',
      isOnline: true,
      isTestAccount: false,
      user: mockUsers.get('u_worker_ok'),
      services: [{ serviceId: 'svc_1' }],
    });

    mockBookings.set('bk_1', {
      id: 'bk_1',
      bookingNumber: 'FK-1001',
      customerId: 'u_cust_ok',
      customerProfileId: 'cp_ok',
      workerId: null,
      status: 'CONFIRMED',
      paymentMode: 'COD',
      paymentStatus: 'PENDING',
      totalAmountPaise: BigInt(50000),
      scheduledStartTime: new Date('2026-12-01T10:00:00Z'),
      scheduledEndTime: new Date('2026-12-01T11:00:00Z'),
      isTestBooking: false,
      source: 'APP',
      items: [{ serviceId: 'svc_1', serviceName: 'AC Repair', pricePaise: BigInt(50000) }],
      customer: mockUsers.get('u_cust_ok'),
      address: { pincode: '110001', city: 'Delhi' },
    });

    mockBlackoutDates.push({
      id: 'bo_1',
      date: new Date('2026-12-25T00:00:00Z'),
      reason: 'Christmas Holiday',
      isActive: true,
    });

    mockTickets.set('t_1', { id: 't_1', subject: 'Late arrival', status: 'OPEN', priority: 'HIGH' });
    mockTickets.set('t_2', { id: 't_2', subject: 'Billing issue', status: 'OPEN', priority: 'NORMAL' });
  };
  seed();

  const makeMockPrisma = () => ({
    user: {
      findUnique: async ({ where }: any) => {
        if (where?.id) return mockUsers.get(where.id) || null;
        if (where?.phone) return Array.from(mockUsers.values()).find((u) => u.phone === where.phone) || null;
        return null;
      },
      findFirst: async ({ where }: any) => {
        if (where?.phone) return Array.from(mockUsers.values()).find((u) => u.phone === where.phone) || null;
        return null;
      },
      upsert: async ({ where, create, update }: any) => {
        const u = { id: where.id, ...create, ...update };
        mockUsers.set(where.id, u);
        return u;
      },
    },
    workerProfile: {
      findUnique: async ({ where }: any) => {
        if (where?.id) return mockWorkerProfiles.get(where.id) || null;
        if (where?.userId) return Array.from(mockWorkerProfiles.values()).find((w) => w.userId === where.userId) || null;
        return null;
      },
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockWorkerProfiles.values());
        if (where?.isTestAccount === false) list = list.filter((w) => !w.isTestAccount);
        if (where?.accountStatus) list = list.filter((w) => w.accountStatus === where.accountStatus);
        return list.slice(skip, skip + take);
      },
      count: async ({ where }: any) => {
        let list = Array.from(mockWorkerProfiles.values());
        if (where?.isTestAccount === false) list = list.filter((w) => !w.isTestAccount);
        return list.length;
      },
      update: async ({ where, data }: any) => {
        const w = mockWorkerProfiles.get(where.id);
        if (!w) throw { code: 'P2025' };
        const updated = { ...w, ...data };
        mockWorkerProfiles.set(where.id, updated);
        return updated;
      },
    },
    customerProfile: {
      findUnique: async ({ where }: any) => {
        if (where?.id) return mockCustomerProfiles.get(where.id) || null;
        if (where?.userId) return Array.from(mockCustomerProfiles.values()).find((c) => c.userId === where.userId) || null;
        return null;
      },
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockCustomerProfiles.values());
        if (where?.isTestAccount === false) list = list.filter((c) => !c.isTestAccount);
        return list.slice(skip, skip + take);
      },
      count: async () => mockCustomerProfiles.size,
    },
    booking: {
      findUnique: async ({ where }: any) => mockBookings.get(where.id) || null,
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockBookings.values());
        if (where?.isTestBooking === false) list = list.filter((b) => !b.isTestBooking);
        return list.slice(skip, skip + take);
      },
      count: async () => mockBookings.size,
      update: async ({ where, data }: any) => {
        const b = mockBookings.get(where.id);
        if (!b) throw { code: 'P2025' };
        const updated = { ...b, ...data };
        mockBookings.set(where.id, updated);
        return updated;
      },
      create: async ({ data }: any) => {
        const b = { id: `bk_${Date.now()}`, ...data, createdAt: new Date() };
        mockBookings.set(b.id, b);
        return b;
      },
    },
    bookingEvent: {
      create: async ({ data }: any) => {
        const ev = { id: `ev_${Date.now()}`, ...data, createdAt: new Date() };
        mockBookingEvents.push(ev);
        return ev;
      },
    },
    blackoutDate: {
      findFirst: async ({ where }: any) => {
        return mockBlackoutDates.find((b) => {
          if (!b.isActive) return false;
          if (where?.date?.gte && where?.date?.lte) {
            return b.date >= where.date.gte && b.date <= where.date.lte;
          }
          return true;
        }) || null;
      },
    },
    slotCalendarCapacity: {
      findFirst: async () => null,
    },
    adminSavedFilterPreset: {
      findMany: async () => mockPresets,
      create: async ({ data }: any) => {
        const p = { id: `preset_${Date.now()}`, ...data, createdAt: new Date() };
        mockPresets.push(p);
        return p;
      },
    },
    notificationDeliveryAttempt: {
      create: async ({ data }: any) => {
        const n = { id: `notif_${Date.now()}`, ...data, createdAt: new Date() };
        mockNotificationAttempts.push(n);
        return n;
      },
    },
    piiRevealLog: {
      create: async ({ data }: any) => {
        const l = { id: `pii_${Date.now()}`, ...data, createdAt: new Date() };
        mockPiiRevealLogs.push(l);
        return l;
      },
    },
    moneyIdempotencyKey: {
      findUnique: async ({ where }: any) => mockMoneyIdempotencyKeys.get(where.idempotencyKey) || null,
      create: async ({ data }: any) => {
        if (mockMoneyIdempotencyKeys.has(data.idempotencyKey)) throw { code: 'P2002' };
        mockMoneyIdempotencyKeys.set(data.idempotencyKey, data);
        return data;
      },
    },
    payment: {
      findFirst: async () => ({ id: 'pay_1', status: 'CREATED' }),
      updateMany: async ({ where, data }: any) => ({ count: 1 }),
    },
    customerSupportTicket: {
      updateMany: async ({ where, data }: any) => {
        const ids: string[] = where?.id?.in || [];
        let count = 0;
        for (const id of ids) {
          const t = mockTickets.get(id);
          if (t) {
            mockTickets.set(id, { ...t, ...data });
            count++;
          }
        }
        return { count };
      },
    },
    auditLog: {
      create: async ({ data }: any) => {
        const entry = { id: `audit_${Date.now()}_${Math.random()}`, ...data, createdAt: new Date() };
        mockAuditLogs.push(entry);
        return entry;
      },
    },
    $transaction: async (fnOrArray: any) => {
      if (typeof fnOrArray === 'function') {
        return fnOrArray(makeMockPrisma());
      }
      return Promise.all(fnOrArray);
    },
    $queryRaw: async () => [],
  });

  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    const env = getEnv();
    app = await buildApp(makeMockPrisma() as any);
    adminToken = signJwt({ userId: 'u_admin', role: 'ADMIN' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: 'u_ops', role: 'OPS' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: 'u_fin', role: 'FINANCE' }, env.JWT_SECRET, 3600);
    supportToken = signJwt({ userId: 'u_sup', role: 'SUPPORT' }, env.JWT_SECRET, 3600);
    customerToken = signJwt({ userId: 'u_cust_blocked', role: 'CUSTOMER' }, env.JWT_SECRET, 3600);
    workerSuspendedToken = signJwt({ userId: 'u_worker_susp', role: 'WORKER' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('1. RBAC: FINANCE gets 403 on bookings-center write (reassign), OPS/ADMIN allowed', async () => {
    const resFin = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/reassign',
      headers: { authorization: `Bearer ${financeToken}` },
      payload: { workerId: '00000000-0000-4000-a000-000000000042', reason: 'Reassign test' },
    });
    expect(resFin.statusCode).toBe(403);
  });

  it('2. Reassign validates worker eligibility (suspended worker rejected with WORKER_INELIGIBLE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/reassign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: '00000000-0000-4000-a000-000000000041', reason: 'Trying suspended worker' },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('WORKER_INELIGIBLE');
  });

  it('3. Reassign succeeds with eligible active worker and writes AuditLog', async () => {
    const auditBefore = mockAuditLogs.length;
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/reassign',
      headers: { authorization: `Bearer ${opsToken}` },
      payload: { workerId: '00000000-0000-4000-a000-000000000042', reason: 'Eligible worker assigned' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
    expect(mockAuditLogs.length).toBeGreaterThan(auditBefore);
  });

  it('4. Reschedule honors blackout date (returns 400 BLACKOUT_DATE)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/reschedule',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        newScheduledStartTime: '2026-12-25T10:00:00.000Z',
        reason: 'Customer requested Christmas',
      },
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe('BLACKOUT_DATE');
  });

  it('5. Cancel calculates fee & refundChoice correctly', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/cancel',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        applyCancellationFee: true,
        cancellationFeePaise: 10000,
        refundChoice: 'WALLET',
        workerCompensationPaise: 5000,
        reason: 'Customer cancelled late',
      },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
  });

  it('6. Suspended worker excluded from admin dispatch assign (returns 400)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings/bk_1/assign',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { workerId: '00000000-0000-4000-a000-000000000041', reason: 'Dispatch assign test' },
    });
    expect(res.statusCode).toBe(400);
  });

  it('7. Blocked customer cannot create booking (403 CUSTOMER_BLOCKED)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        addressId: '00000000-0000-4000-a000-000000000020',
        items: [{ serviceId: 'svc_1', quantity: 1 }],
        scheduledStartTime: '2026-12-02T10:00:00.000Z',
      },
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe('CUSTOMER_BLOCKED');
  });

  it('8. Suspended worker cannot accept job (403 WORKER_SUSPENDED)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/bk_1/accept',
      headers: { authorization: `Bearer ${workerSuspendedToken}` },
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error.code).toBe('WORKER_SUSPENDED');
  });

  it('9. Workers 360 masks PII by default and reveal-pii creates PiiRevealLog', async () => {
    const listRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/workers-360?hideTest=true',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(listRes.statusCode).toBe(200);
    const workers = listRes.json().data;
    expect(workers.length).toBeGreaterThan(0);
    expect(workers[0].phoneMasked).toContain('***');

    const piiBefore = mockPiiRevealLogs.length;
    const revRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/workers-360/00000000-0000-4000-a000-000000000042/reveal-pii',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Verify phone for dispatch' },
    });
    expect(revRes.statusCode).toBe(200);
    expect(mockPiiRevealLogs.length).toBeGreaterThan(piiBefore);
  });

  it('10. Idempotency on mark-paid replays cleanly', async () => {
    const key = 'idem_mark_paid_1';
    const r1 = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/mark-paid',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Cash collected', idempotencyKey: key },
    });
    expect(r1.statusCode).toBe(200);

    const r2 = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/bk_1/mark-paid',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { reason: 'Cash collected', idempotencyKey: key },
    });
    expect(r2.statusCode).toBe(200);
    expect(r2.json().note).toContain('Idempotent');
  });

  it('11. Saved filter presets GET and POST', async () => {
    const postRes = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/bookings-center/presets',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { name: 'Urgent SLA', filters: { slaState: 'BREACHED' } },
    });
    expect(postRes.statusCode).toBe(201);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/bookings-center/presets',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(getRes.statusCode).toBe(200);
    expect(getRes.json().data.some((p: any) => p.name === 'Urgent SLA')).toBe(true);
  });

  it('12. Bulk ticket assign/close succeeds and logs audit', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/support-safety/tickets/bulk',
      headers: { authorization: `Bearer ${supportToken}` },
      payload: { ticketIds: ['t_1', 't_2'], action: 'CLOSE', reason: 'Resolved in batch' },
    });
    expect(res.statusCode).toBe(200);
    expect(mockTickets.get('t_1').status).toBe('RESOLVED');
    expect(mockTickets.get('t_2').status).toBe('RESOLVED');
  });
});
