// Payout batches are off in the pilot; these tests cover them switched on
process.env.PAYOUT_BATCHES_ENABLED = 'true';
import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

describe('Batch 6: Money Hub & Financial Operations', () => {
  let app: FastifyInstance;
  let adminToken: string;
  let superAdminToken: string;
  let financeToken: string;
  let opsToken: string;

  let testBatchId: string;
  let testRefundId: string;
  let testCommissionId: string;

  // ----------------------------------------------------------------
  // In-memory mock stores — NEVER touches live DB
  // ----------------------------------------------------------------
  const mockUsers = new Map<string, any>();
  const mockAuditLogs: any[] = [];
  const mockCommissions = new Map<string, any>();
  const mockRefunds = new Map<string, any>();
  const mockBatches = new Map<string, any>();
  const mockBatchItems = new Map<string, any[]>();
  const mockAdjustments = new Map<string, any>();
  const mockIdempotencyKeys = new Set<string>();
  const mockSettings = new Map<string, any>();
  const mockCreditNotes = new Map<string, any>();
  const mockNumberSequences = new Map<string, { current: number; prefix: string }>();
  const mockLedgerEntries: any[] = [];
  const mockPayments = new Map<string, any>();
  const mockReconciliations = new Map<string, any>();
  const mockInvoices = new Map<string, any>();
  const mockMoneyIdempotencyKeys = new Map<string, any>();
  let mockPrismaInstance: any;

  // Seed balanced ledger so invariant test passes from the start
  const seedLedger = () => {
    mockLedgerEntries.push(
      { id: 'led_seed_d1', direction: 'DEBIT', amountPaise: 150000, bookingId: 'BK-101', entityType: 'CUSTOMER', entityId: 'cust_1', entryType: 'CUSTOMER_PAYMENT', narrative: 'Seed BK-101 debit', transactionGroupId: 'grp_1', createdAt: new Date() },
      { id: 'led_seed_c1', direction: 'CREDIT', amountPaise: 150000, bookingId: 'BK-101', entityType: 'PLATFORM', entityId: 'platform', entryType: 'PLATFORM_COMMISSION', narrative: 'Seed BK-101 credit', transactionGroupId: 'grp_1', createdAt: new Date() },
    );
  };
  seedLedger();

  // Seed payments
  mockPayments.set('pay_1', { id: 'pay_1', bookingId: 'BK-101', status: 'PENDING', amountPaise: 150000, feePaise: 0 });
  mockPayments.set('pay_2', { id: 'pay_2', bookingId: 'BK-102', status: 'PENDING', amountPaise: 250000, feePaise: 0 });
  // Seed default settings
  ['refundApprovalLimitPaise:200000', 'payoutBatchApprovalLimitPaise:5000000', 'cashInHandLimitPaise:500000', 'payoutSchedule:WEEKLY_TUESDAY', 'bankFileFormat:HDFC_CMS_NEFT', 'refundSlaHours:24'].forEach(s => {
    const [k, v] = s.split(':');
    mockSettings.set(k, { settingKey: k, settingValue: v });
  });

  // ----------------------------------------------------------------
  // Mock Prisma implementation
  // ----------------------------------------------------------------
  const capturedPayment = (id: string) => ({ id, status: 'CAPTURED', amountPaise: 100000n, gatewayOrderId: 'order_ref', gatewayPaymentId: 'pay_refund_test' });
  const makeMockPrisma = () => ({
    user: {
      upsert: async ({ where, update, create }: any) => {
        const u = { id: where.id, ...create, ...update };
        mockUsers.set(where.id, u);
        return u;
      },
      findUnique: async ({ where }: any) => mockUsers.get(where.id) || null,
    },
    auditLog: {
      create: async ({ data }: any) => {
        const entry = { id: `log_${Date.now()}_${Math.random()}`, createdAt: new Date(), ...data };
        mockAuditLogs.push(entry);
        return entry;
      },
    },
    commissionRule: {
      findMany: async () => Array.from(mockCommissions.values()),
      create: async ({ data }: any) => {
        const r = { id: `comm_${Date.now()}`, ...data, createdAt: new Date(), updatedAt: new Date() };
        mockCommissions.set(r.id, r);
        return r;
      },
      update: async ({ where, data }: any) => {
        const existing = mockCommissions.get(where.id);
        if (!existing) throw { code: 'P2025' };
        const updated = { ...existing, ...data, updatedAt: new Date() };
        mockCommissions.set(where.id, updated);
        return updated;
      },
    },
    paymentRefund: {
      findMany: async ({ where, orderBy, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockRefunds.values());
        if (where?.status) list = list.filter(r => r.status === where.status);
        return list.slice(skip, skip + take).map(r => ({ ...r, amountPaise: BigInt(r.amountPaise) }));
      },
      count: async ({ where }: any) => {
        let list = Array.from(mockRefunds.values());
        if (where?.status) list = list.filter(r => r.status === where.status);
        return list.length;
      },
      create: async ({ data }: any) => {
        // idempotency_key unique check
        if (data.idempotencyKey) {
          const dup = Array.from(mockRefunds.values()).find(r => r.idempotencyKey === data.idempotencyKey);
          if (dup) throw { code: 'P2002' };
        }
        const r = { id: `ref_${Date.now()}`, ...data, amountPaise: BigInt(data.amountPaise), createdAt: new Date(), updatedAt: new Date() };
        mockRefunds.set(r.id, r);
        return r;
      },
      findFirst: async ({ where }: any) => {
        const found = Array.from(mockRefunds.values()).find(r => (!where.idempotencyKey || r.idempotencyKey === where.idempotencyKey));
        return found ? { ...found, amountPaise: BigInt(found.amountPaise) } : null;
      },
      findUnique: async ({ where }: any) => {
        const found = mockRefunds.get(where.id);
        return found ? { ...found, amountPaise: BigInt(found.amountPaise) } : null;
      },
      update: async ({ where, data }: any) => {
        const existing = mockRefunds.get(where.id);
        if (!existing) throw { code: 'P2025' };
        const updated = { ...existing, ...data, amountPaise: BigInt(existing.amountPaise), updatedAt: new Date() };
        mockRefunds.set(where.id, updated);
        return updated;
      },
      updateMany: async ({ where, data }: any) => {
        const existing = mockRefunds.get(where.id);
        if (!existing || existing.status !== where.status) return { count: 0 };
        mockRefunds.set(where.id, { ...existing, ...data });
        return { count: 1 };
      },
      aggregate: async ({ where }: any) => {
        let list = Array.from(mockRefunds.values());
        if (where?.paymentId) list = list.filter(r => r.paymentId === where.paymentId);
        if (where?.status?.not) list = list.filter(r => r.status !== where.status.not);
        if (where?.status?.notIn) list = list.filter(r => !where.status.notIn.includes(r.status));
        if (typeof where?.status === 'string') list = list.filter(r => r.status === where.status);
        if (where?.id?.not) list = list.filter(r => r.id !== where.id.not);
        const sum = list.reduce((acc, r) => acc + Number(r.amountPaise), 0);
        return { _sum: { amountPaise: BigInt(sum) } };
      },
    },
    payment: {
      findUnique: async ({ where }: any) => mockPayments.get(where.id) || (where.id.startsWith('refpay_') ? capturedPayment(where.id) : null),
      findFirst: async ({ where }: any) => capturedPayment(`refpay_${where.bookingId}`),
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockPayments.values());
        if (where?.status) list = list.filter(p => p.status === where.status);
        return list.slice(skip, skip + take);
      },
      count: async ({ where }: any) => {
        let list = Array.from(mockPayments.values());
        if (where?.status) list = list.filter(p => p.status === where.status);
        return list.length;
      },
      aggregate: async ({ where }: any) => {
        let list = Array.from(mockPayments.values());
        if (where?.status === 'CAPTURED') list = list.filter(p => p.status === 'CAPTURED' || p.status === 'PAID');
        else if (where?.status?.in) list = list.filter(p => where.status.in.includes(p.status));
        else if (where?.status) list = list.filter(p => p.status === where.status);
        const sum = list.reduce((acc, p) => acc + Number(p.amountPaise || 0), 0);
        return { _sum: { amountPaise: BigInt(sum) } };
      },
      update: async ({ where, data }: any) => {
        const existing = mockPayments.get(where.id);
        if (!existing) throw { code: 'P2025' };
        const updated = { ...existing, ...data };
        mockPayments.set(where.id, updated);
        return updated;
      },
    },
    payoutBatch: {
      findMany: async ({ orderBy, include }: any) => {
        const list = Array.from(mockBatches.values());
        return list.map(b => ({
          ...b,
          totalAmountPaise: BigInt(b.totalAmountPaise),
          items: include?.items ? (mockBatchItems.get(b.id) || []).map(i => ({ ...i, amountPaise: BigInt(i.amountPaise) })) : undefined,
        }));
      },
      create: async ({ data, include }: any) => {
        const id = `batch_${Date.now()}`;
        const items = data.items?.create?.map((it: any, idx: number) => ({
          id: `bitem_${Date.now()}_${idx}`,
          batchId: id,
          ...it,
          amountPaise: Number(it.amountPaise),
        })) || [];
        const batch = {
          id,
          batchNumber: data.batchNumber,
          totalAmountPaise: Number(data.totalAmountPaise),
          workerCount: data.workerCount,
          status: data.status,
          requesterId: data.requesterId || null,
          requesterName: data.requesterName || null,
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        mockBatches.set(id, batch);
        mockBatchItems.set(id, items);
        return { ...batch, totalAmountPaise: BigInt(batch.totalAmountPaise), items: items.map((i: any) => ({ ...i, amountPaise: BigInt(i.amountPaise) })) };
      },
      findUnique: async ({ where, include }: any) => {
        const b = mockBatches.get(where.id);
        if (!b) return null;
        return {
          ...b,
          totalAmountPaise: BigInt(b.totalAmountPaise),
          items: include?.items ? (mockBatchItems.get(b.id) || []).map((i: any) => ({ ...i, amountPaise: BigInt(i.amountPaise) })) : undefined,
        };
      },
      update: async ({ where, data, include }: any) => {
        const existing = mockBatches.get(where.id);
        if (!existing) throw { code: 'P2025' };
        const updated = { ...existing, ...data, updatedAt: new Date() };
        mockBatches.set(where.id, updated);
        return {
          ...updated,
          totalAmountPaise: BigInt(updated.totalAmountPaise),
          items: include?.items ? (mockBatchItems.get(where.id) || []).map((i: any) => ({ ...i, amountPaise: BigInt(i.amountPaise) })) : undefined,
        };
      },
      count: async ({ where }: any) => {
        let list = Array.from(mockBatches.values());
        if (where?.status?.in) list = list.filter(b => where.status.in.includes(b.status));
        if (where?.utrNumber) list = list.filter(b => b.utrNumber === where.utrNumber && b.id !== where.id?.not);
        return list.length;
      },
      updateMany: async ({ where, data }: any) => {
        const existing = mockBatches.get(where.id);
        if (!existing || existing.status !== where.status) return { count: 0 };
        mockBatches.set(where.id, { ...existing, ...data });
        return { count: 1 };
      },
    },
    payoutBatchItem: {
      findMany: async ({ where }: any) => {
        const items = mockBatchItems.get(where.batchId) || [];
        return items.map(i => ({ ...i, amountPaise: BigInt(i.amountPaise) }));
      },
      updateMany: async ({ where, data }: any) => {
        const items = mockBatchItems.get(where.batchId) || [];
        mockBatchItems.set(where.batchId, items.map(i => ({ ...i, ...data })));
        return { count: items.length };
      },
    },
    workerAdjustment: {
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockAdjustments.values());
        if (where?.workerId) list = list.filter(a => a.workerId === where.workerId);
        if (where?.type) list = list.filter(a => a.type === where.type);
        return list.slice(skip, skip + take).map(a => ({ ...a, amountPaise: BigInt(a.amountPaise) }));
      },
      count: async ({ where }: any) => {
        let list = Array.from(mockAdjustments.values());
        if (where?.workerId) list = list.filter(a => a.workerId === where.workerId);
        return list.length;
      },
      create: async ({ data }: any) => {
        if (data.idempotencyKey) {
          const dup = Array.from(mockAdjustments.values()).find(a => a.idempotencyKey === data.idempotencyKey);
          if (dup) throw { code: 'P2002' };
        }
        const a = { id: `adj_${Date.now()}`, ...data, amountPaise: Number(data.amountPaise), createdAt: new Date() };
        mockAdjustments.set(a.id, a);
        return { ...a, amountPaise: BigInt(a.amountPaise) };
      },
      findFirst: async ({ where }: any) => {
        const found = Array.from(mockAdjustments.values()).find(a => !where.idempotencyKey || a.idempotencyKey === where.idempotencyKey);
        return found ? { ...found, amountPaise: BigInt(found.amountPaise) } : null;
      },
      findUnique: async ({ where }: any) => {
        const found = mockAdjustments.get(where.id);
        return found ? { ...found, amountPaise: BigInt(found.amountPaise) } : null;
      },
    },
    booking: {
      aggregate: async () => ({ _sum: { totalPaise: 0n, discountPaise: 0n } }),
      findMany: async () => [],
      findFirst: async ({ where }: any) => ({ id: where.id ?? where.bookingReference, customerId: 'cust_refund' }),
    },
    financialLedger: {
      create: async ({ data }: any) => data,
      aggregate: async ({ where }: any) => {
        let list = Array.from(mockPayments.values());
        if (where?.status === 'CAPTURED') list = list.filter(p => p.status === 'CAPTURED' || p.status === 'PAID');
        else if (where?.status?.in) list = list.filter(p => where.status.in.includes(p.status));
        else if (where?.status) list = list.filter(p => p.status === where.status);
        const sum = list.reduce((acc, p) => acc + Number(p.amountPaise || 0), 0);
        return { _sum: { amountPaise: BigInt(sum) } };
      },
      findMany: async () => [],
    },
    workerPayout: {
      updateMany: async () => ({ count: 0 }),
      aggregate: async ({ where }: any) => {
        let list = Array.from(mockPayments.values());
        if (where?.status === 'CAPTURED') list = list.filter(p => p.status === 'CAPTURED' || p.status === 'PAID');
        else if (where?.status?.in) list = list.filter(p => where.status.in.includes(p.status));
        else if (where?.status) list = list.filter(p => p.status === where.status);
        const sum = list.reduce((acc, p) => acc + Number(p.amountPaise || 0), 0);
        return { _sum: { amountPaise: BigInt(sum) } };
      },
      findMany: async () => [],
    },
    workerProfile: {
      findMany: async () => [],
      aggregate: async () => ({ _sum: { cashInHandPaise: 0n } }),
      count: async () => 0,
    },
    financialLedgerEntry: {
      findMany: async ({ where, skip = 0, take = 50 }: any) => {
        let list = [...mockLedgerEntries];
        if (where?.bookingId) list = list.filter(e => e.bookingId === where.bookingId);
        return list.slice(skip, skip + take);
      },
      create: async ({ data }: any) => {
        const e = { id: `led_${Date.now()}_${Math.random()}`, ...data, createdAt: new Date() };
        mockLedgerEntries.push(e);
        return e;
      },
      createMany: async ({ data }: any) => {
        for (const d of data) {
          mockLedgerEntries.push({ id: `led_${Date.now()}_${Math.random()}`, ...d, createdAt: new Date() });
        }
        return { count: data.length };
      },
      groupBy: async ({ by, where, _sum }: any) => {
        let list = [...mockLedgerEntries];
        if (where?.bookingId) list = list.filter(e => e.bookingId === where.bookingId);
        const groups: Record<string, number> = {};
        for (const e of list) {
          if (!groups[e.direction]) groups[e.direction] = 0;
          groups[e.direction] += Number(e.amountPaise);
        }
        return Object.entries(groups).map(([direction, sum]) => ({ direction, _sum: { amountPaise: sum } }));
      },
      aggregate: async () => ({ _sum: { amountPaise: mockLedgerEntries.reduce((acc, e) => acc + Number(e.amountPaise), 0) } }),
    },
    paymentReconciliation: {
      findMany: async ({ where, take = 100 }: any) => {
        let list = Array.from(mockReconciliations.values());
        if (where?.status) list = list.filter(r => r.status === where.status);
        return list.slice(0, take);
      },
    },
    invoiceTaxDocument: {
      findMany: async ({ where, skip = 0, take = 20 }: any) => {
        let list = Array.from(mockInvoices.values());
        if (where?.status) list = list.filter(inv => inv.status === where.status);
        return list.slice(skip, skip + take);
      },
      count: async () => mockInvoices.size,
    },
    invoiceCreditNote: {
      create: async ({ data }: any) => {
        const cn = { id: `cn_${Date.now()}`, ...data, amountPaise: Number(data.amountPaise), createdAt: new Date() };
        mockCreditNotes.set(cn.id, cn);
        return { ...cn, amountPaise: BigInt(cn.amountPaise) };
      },
    },
    moneyHubSetting: {
      findMany: async () => Array.from(mockSettings.values()),
      upsert: async ({ where, create, update }: any) => {
        const existing = mockSettings.get(where.settingKey);
        const record = existing ? { ...existing, ...update } : { ...create };
        mockSettings.set(where.settingKey, record);
        return record;
      },
    },
    moneyIdempotencyKey: {
      create: async ({ data }: any) => {
        if (mockMoneyIdempotencyKeys.has(data.idempotencyKey)) throw { code: 'P2002' };
        const rec = { id: `midk_${Date.now()}`, ...data, createdAt: new Date() };
        mockMoneyIdempotencyKeys.set(data.idempotencyKey, rec);
        return rec;
      },
      createMany: async ({ data, skipDuplicates }: any) => {
        let count = 0;
        for (const item of data) {
          if (mockMoneyIdempotencyKeys.has(item.idempotencyKey)) {
            if (!skipDuplicates) throw { code: 'P2002' };
            continue;
          }
          mockMoneyIdempotencyKeys.set(item.idempotencyKey, {
            id: `midk_${Date.now()}`,
            ...item,
            createdAt: new Date(),
          });
          count += 1;
        }
        return { count };
      },
      findUnique: async ({ where }: any) => mockMoneyIdempotencyKeys.get(where.idempotencyKey) || null,
      update: async ({ where, data }: any) => {
        const existing = mockMoneyIdempotencyKeys.get(where.idempotencyKey);
        if (!existing) throw { code: 'P2025' };
        const updated = { ...existing, ...data };
        mockMoneyIdempotencyKeys.set(where.idempotencyKey, updated);
        return updated;
      },
    },
    // Number sequences — mock atomic update
    $queryRaw: async (query: any, ...params: any[]): Promise<any[]> => {
      const q = String(query);
      if (q.includes('number_sequences') && q.includes('UPDATE')) {
        const name = params[0];
        const year = params[1];
        const key = `${name}_${year}`;
        const seq = mockNumberSequences.get(key) || { current: 0, prefix: name === 'CREDIT_NOTE' ? 'CN' : 'INV' };
        seq.current += 1;
        mockNumberSequences.set(key, seq);
        return [{ current_value: BigInt(seq.current), prefix: seq.prefix }];
      }
      if (q.includes('payout_batches') && q.includes('FOR UPDATE')) {
        const batchId = params[0];
        const b = mockBatches.get(batchId);
        if (!b) return [];
        return [{ requester_id: b.requesterId, status: b.status }];
      }
      return [];
    },
    $executeRaw: async () => 1,
    $transaction: async (fn: any) => {
      if (typeof fn === 'function') return fn(mockPrismaInstance);
      const results = [];
      for (const op of fn) results.push(await op);
      return results;
    },
    $disconnect: async () => {},
  });

  beforeAll(async () => {
    process.env.NODE_ENV = 'test';
    process.env.DATABASE_URL = 'postgresql://postgres:postgres@localhost:5432/fixkaro_test?schema=public';
    const env = getEnv();

    const mockPrisma = makeMockPrisma();
    mockPrismaInstance = mockPrisma;
    await mockPrisma.user.upsert({ where: { id: '00000000-0000-4000-a000-000000000001' }, update: { role: 'ADMIN' }, create: { id: '00000000-0000-4000-a000-000000000001', phone: '+919999900001', role: 'ADMIN' } });
    await mockPrisma.user.upsert({ where: { id: '00000000-0000-4000-a000-000000000002' }, update: { role: 'SUPER_ADMIN' }, create: { id: '00000000-0000-4000-a000-000000000002', phone: '+919999900002', role: 'SUPER_ADMIN' } });
    await mockPrisma.user.upsert({ where: { id: '00000000-0000-4000-a000-000000000003' }, update: { role: 'STAFF' }, create: { id: '00000000-0000-4000-a000-000000000003', phone: '+919999900003', role: 'STAFF' } });

    app = await buildApp(mockPrisma as any);

    adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
    superAdminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000002', role: 'SUPER_ADMIN' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  // ================================================================
  describe('1. RBAC & Access Controls', () => {
    it('FINANCE role has access to money-hub commissions', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/commissions', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });

    it('OPS/STAFF role is denied access (403) to money hub writes', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/commissions',
        headers: { authorization: `Bearer ${opsToken}` },
        payload: { scope: 'GLOBAL', ratePercent: 18.0, reason: 'Test unauthorized commission change' },
      });
      expect(res.statusCode).toBe(403);
    });
  });

  // ================================================================
  describe('2. Commission Rules (Global, Service, Tier)', () => {
    it('POST /commissions validates mandatory reason and rate bounds', async () => {
      const badRes = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/commissions',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { scope: 'GLOBAL', ratePercent: 150 },
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/commissions',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { scope: 'TIER', workerTier: 'GOLD', ratePercent: 10.0, reason: 'Incentive commission rate of 10% for Gold tier' },
      });
      expect(okRes.statusCode).toBe(201);
      testCommissionId = okRes.json().data.id;
    });

    it('GET /commissions returns list of commission rules', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/commissions', headers: { authorization: `Bearer ${adminToken}` } });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('PATCH /commissions/:id updates commission rule', async () => {
      const res = await app.inject({
        method: 'PATCH', url: `/api/v1/admin/money-hub/commissions/${testCommissionId}`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { ratePercent: 12.0, reason: 'Adjusting Gold tier commission from 10% to 12%' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.ratePercent).toBe(12.0);
    });
  });

  // ================================================================
  describe('3. Refunds (Maker-Checker, idempotency, over-refund guard)', () => {
    it('POST /refunds/request validates positive amount and reason', async () => {
      const badRes = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/refunds/request',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { bookingId: 'bk_1', amountPaise: -500 },
      });
      expect(badRes.statusCode).toBe(400);

      const okRes = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/refunds/request',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { bookingId: 'bk_sample_refund_1', amountPaise: 49900, reason: 'Customer cancelled prior to dispatch; full refund approved' },
      });
      expect(okRes.statusCode).toBe(201);
      expect(okRes.json().data.status).toBe('PENDING_APPROVAL');
      testRefundId = okRes.json().data.id;
    });

    it('GET /refunds returns list with status filter', async () => {
      const res = await app.inject({
        method: 'GET', url: '/api/v1/admin/money-hub/refunds?status=PENDING_APPROVAL',
        headers: { authorization: `Bearer ${adminToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('POST /refunds/:id/approve records maker-checker decision', async () => {
      const res = await app.inject({
        method: 'POST', url: `/api/v1/admin/money-hub/refunds/${testRefundId}/approve`,
        headers: { authorization: `Bearer ${superAdminToken}` }, // userId 000...002, different from requester 000...001
        payload: { decision: 'APPROVE', reason: 'Finance maker-checker verified and approved Rs 499 refund' },
      });
      expect(res.statusCode).toBe(200);
      // Approval sends the money; it used to stop at a status change
      expect(res.json().data.status).toBe('PROCESSED');
      expect(res.json().data.gatewayRefundId).toBeTruthy();
    });

    it('INVARIANT: maker-checker — same actor cannot be requester AND approver', async () => {
      // Create refund as ADMIN (userId 000...001)
      const reqRes = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/refunds/request',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { bookingId: 'bk_makercheck_test', amountPaise: 10000, reason: 'Maker-checker test refund request' },
      });
      expect(reqRes.statusCode).toBe(201);
      const refundId = reqRes.json().data.id;

      // Inject requesterId into the mock refund
      const ref = Array.from(mockRefunds.values()).find(r => r.id === refundId);
      if (ref) {
        ref.requesterId = '00000000-0000-4000-a000-000000000001'; // same as adminToken userId
        mockRefunds.set(ref.id, ref);
      }

      // Try to approve with the same actor — should get 403
      const approveRes = await app.inject({
        method: 'POST', url: `/api/v1/admin/money-hub/refunds/${refundId}/approve`,
        headers: { authorization: `Bearer ${adminToken}` }, // same user
        payload: { decision: 'APPROVE', reason: 'Self-approval attempt — should fail' },
      });
      expect(approveRes.statusCode).toBe(403);
      expect(approveRes.json().error.code).toBe('MAKER_CHECKER_VIOLATION');
    });
  });

  // ================================================================
  describe('4. Payout Batches (Maker-Checker, UTR unique, no negative)', () => {
    it('POST /payout-batches/create refuses typed amounts', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/payout-batches/create',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { items: [{ workerId: '00000000-0000-4000-a000-000000000001', workerName: 'Test', amountPaise: 100 }], reason: 'Typed amounts are not accepted' },
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('MANUAL_BATCH_REMOVED');

      // The batch the steps below approve and pay
      testBatchId = 'batch_seeded';
      mockBatches.set(testBatchId, { id: testBatchId, batchNumber: 'PB-SEEDED', totalAmountPaise: 770000, workerCount: 2, status: 'PENDING_APPROVAL', requesterId: '00000000-0000-4000-a000-000000000001', requesterName: 'Finance', createdAt: new Date(), updatedAt: new Date() } as any);
      mockBatchItems.set(testBatchId, [
        { id: 'bitem_s1', batchId: testBatchId, workerId: '00000000-0000-4000-a000-000000000001', workerName: 'Vikram Singh', amountPaise: 450000, bankAccount: '98765432101', ifscCode: 'HDFC0001234', status: 'PENDING' },
        { id: 'bitem_s2', batchId: testBatchId, workerId: '00000000-0000-4000-a000-000000000002', workerName: 'Amit Verma', amountPaise: 320000, bankAccount: '12345678901', ifscCode: 'SBIN0004321', status: 'PENDING' },
      ] as any);
    });

    it('GET /payout-batches returns list of payout cycles', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/payout-batches', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('INVARIANT: payout maker-checker — requester cannot approve own batch', async () => {
      // The batch was created with financeToken userId = 000...001
      // Inject requesterId so it matches
      const b = mockBatches.get(testBatchId);
      if (b) { b.requesterId = '00000000-0000-4000-a000-000000000001'; mockBatches.set(testBatchId, b); }

      // Try to approve with same user (financeToken = userId 000...001)
      const res = await app.inject({
        method: 'POST', url: `/api/v1/admin/money-hub/payout-batches/${testBatchId}/approve`,
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Self-approval attempt' },
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.message).toContain('maker-checker');

      // Reset requesterId so the subsequent approve (by adminToken) passes
      if (b) { b.requesterId = '99999999-0000-4000-a000-000000000099'; mockBatches.set(testBatchId, b); }
    });

    it('POST /payout-batches/:id/approve approves batch (different actor)', async () => {
      const res = await app.inject({
        method: 'POST', url: `/api/v1/admin/money-hub/payout-batches/${testBatchId}/approve`,
        headers: { authorization: `Bearer ${adminToken}` },
        payload: { reason: 'Audit confirmed all jobs completed without dispute; payout approved' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('APPROVED');
    });

    it('GET /payout-batches/:id/bank-csv exports bank disbursement CSV', async () => {
      const res = await app.inject({
        method: 'GET', url: `/api/v1/admin/money-hub/payout-batches/${testBatchId}/bank-csv`,
        headers: { authorization: `Bearer ${financeToken}` },
      });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('WorkerID,WorkerName,AccountNumber,IFSC,AmountRs');
      expect(res.body).toContain('4500.00');
    });

    it('POST /payout-batches/:id/mark-paid records UTR reference atomically', async () => {
      const res = await app.inject({
        method: 'POST', url: `/api/v1/admin/money-hub/payout-batches/${testBatchId}/mark-paid`,
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { utrNumber: 'HDFCR52026102800192837', reason: 'Bank transfer executed and settled via corporate portal' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('DISBURSED');
      expect(res.json().data.utrNumber).toBe('HDFCR52026102800192837');
    });
  });

  // ================================================================
  describe('5. Reconciliation', () => {
    it('GET /reconciliation returns items and summary', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/reconciliation', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
      expect(res.json().summary).toBeDefined();
    });

    it('POST /reconciliation/sync triggers sync with audit reason', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/reconciliation/sync',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Daily scheduled gateway reconciliation' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().success).toBe(true);
    });
  });

  // ================================================================
  describe('6. GST Invoices & P&L', () => {
    it('GET /invoices returns tax documents', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/invoices', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });

    it('GET /pnl returns economics with margin%', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/pnl?date=2026-10-28', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.grossRevenuePaise).toBe(0);
      expect(data.marginPercent).toBeDefined();
    });
  });

  // ================================================================
  describe('7. Audited CSV Export', () => {
    it('GET /export returns CSV and logs audit entry', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/export?type=commissions', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(res.headers['content-type']).toContain('text/csv');
      expect(res.body).toContain('ID,Scope,RatePercent');
    });
  });

  // ================================================================
  describe('8. INVARIANT: Double-Entry Ledger (Debits === Credits)', () => {
    it('GET /ledger verifies sum(debits) === sum(credits) after all ops', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/ledger', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      const { totalDebitsPaise, totalCreditsPaise, isBalanced } = res.json().data;
      expect(totalDebitsPaise).toBe(totalCreditsPaise);
      expect(isBalanced).toBe(true);
    });
  });

  // ================================================================
  describe('9. Idempotency — money writes', () => {
    it('POST /payments/:id/mark-paid is idempotent with idempotencyKey', async () => {
      const key = `idem_test_${Date.now()}`;
      const first = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/payments/pay_1/mark-paid',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Direct bank credit confirmed', idempotencyKey: key },
      });
      expect(first.statusCode).toBe(200);

      // Replay — same key
      const replay = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/payments/pay_1/mark-paid',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Direct bank credit confirmed', idempotencyKey: key },
      });
      expect(replay.statusCode).toBe(200);
      expect(replay.json().note).toContain('Idempotent');

      const ledgerEntriesBeforeConflict = mockLedgerEntries.length;
      const conflict = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/payments/pay_2/mark-paid',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { reason: 'Direct bank credit confirmed', idempotencyKey: key },
      });
      expect(conflict.statusCode).toBe(409);
      expect(mockLedgerEntries).toHaveLength(ledgerEntriesBeforeConflict);
    });

    it('POST /adjustments is idempotent with idempotencyKey', async () => {
      const key = `adj_idem_${Date.now()}`;
      const first = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/adjustments',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { workerId: 'wkr_idempotent', workerName: 'Test Worker', type: 'BONUS', amountPaise: 10000, reasonCode: 'TEST', reason: 'Idempotency bonus test', idempotencyKey: key },
      });
      expect(first.statusCode).toBe(200);
      const ledgerCount = mockLedgerEntries.length;

      const replay = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/adjustments',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { workerId: 'wkr_idempotent', workerName: 'Test Worker', type: 'BONUS', amountPaise: 10000, reasonCode: 'TEST', reason: 'Idempotency bonus test', idempotencyKey: key },
      });
      expect(replay.statusCode).toBe(200);
      expect(replay.json().note).toContain('Idempotent');
      expect(mockLedgerEntries).toHaveLength(ledgerCount);

      const conflict = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/adjustments',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { workerId: 'another_worker', workerName: 'Another Worker', type: 'BONUS', amountPaise: 10000, reasonCode: 'TEST', reason: 'Conflicting idempotency bonus', idempotencyKey: key },
      });
      expect(conflict.statusCode).toBe(409);
      expect(mockLedgerEntries).toHaveLength(ledgerCount);
    });
  });

  // ================================================================
  describe('10. Worker Adjustments (Penalties/Bonuses) — DB-backed', () => {
    it('POST /adjustments creates bonus and posts balanced ledger entries', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/adjustments',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { workerId: 'wkr_test_99', workerName: 'Kishore Kumar', type: 'BONUS', amountPaise: 75000, reasonCode: 'SUPER_FAST_DISPATCH', reason: 'Arrived within 15 minutes of booking creation' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.status).toBe('APPROVED');
      expect(Number(res.json().data.amountPaise)).toBe(75000);

      // Ledger must remain balanced
      const ledger = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/ledger', headers: { authorization: `Bearer ${financeToken}` } });
      expect(ledger.json().data.isBalanced).toBe(true);
    });

    it('GET /adjustments supports workerId filter', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/adjustments?workerId=wkr_test_99', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });
  });

  // ================================================================
  describe('11. Overview & Simulation', () => {
    it('GET /overview returns multi-period KPIs and DB-backed alerts', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/overview?range=7d', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(200);
      const d = res.json().data;
      expect(d.grossBookingValuePaise).toBe(0);
      expect(d.alerts).toBeDefined();
      expect(typeof d.alerts.failedPayments).toBe('number');
      expect(typeof d.alerts.refundsPendingApproval).toBe('number');
      expect(Array.isArray(d.trend)).toBe(true);
    });

    it('GET /overview rejects unknown range rather than using a misleading fallback', async () => {
      const res = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/overview?range=quarter', headers: { authorization: `Bearer ${financeToken}` } });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('INVALID_RANGE');
    });

    it('POST /commissions/simulate returns projected impact', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/commissions/simulate',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { ratePercent: 20.0, scope: 'GLOBAL' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.simulatedRatePercent).toBe(20.0);
      expect(res.json().data.deltaPaise).toBeGreaterThan(0);
    });
  });

  // ================================================================
  describe('12. Invoices — Credit Notes with sequential numbers', () => {
    it('POST /invoices/:id/credit-note issues sequential immutable credit note with CA note', async () => {
      const res = await app.inject({
        method: 'POST', url: '/api/v1/admin/money-hub/invoices/inv_1/credit-note',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { amountPaise: 150000, reason: 'Full refund on damaged part' },
      });
      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.creditNoteNumber).toMatch(/^CN-\d{4}-\d{4}$/);
      expect(data.isImmutable).toBe(true);
      expect(data.caNote).toContain('Chartered Accountant');
    });
  });

  // ================================================================
  describe('13. Financial Settings (SUPER_ADMIN guard) — DB-backed', () => {
    it('FINANCE role cannot update approval limits (403)', async () => {
      const res = await app.inject({
        method: 'PATCH', url: '/api/v1/admin/money-hub/settings',
        headers: { authorization: `Bearer ${financeToken}` },
        payload: { refundApprovalLimitPaise: 500000 },
      });
      expect(res.statusCode).toBe(403);
    });

    it('SUPER_ADMIN updates financial limits and they persist via DB upsert', async () => {
      const res = await app.inject({
        method: 'PATCH', url: '/api/v1/admin/money-hub/settings',
        headers: { authorization: `Bearer ${superAdminToken}` },
        payload: { refundApprovalLimitPaise: 300000, payoutSchedule: 'BIWEEKLY' },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.refundApprovalLimitPaise).toBe(300000);
      expect(res.json().data.payoutSchedule).toBe('BIWEEKLY');

      // Verify persistence: GET settings reflects updated values
      const getRes = await app.inject({ method: 'GET', url: '/api/v1/admin/money-hub/settings', headers: { authorization: `Bearer ${superAdminToken}` } });
      expect(getRes.json().data.refundApprovalLimitPaise).toBe(300000);
    });
  });
});
