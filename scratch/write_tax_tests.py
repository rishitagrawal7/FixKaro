import os

test_path = r"c:\FixKaro\fixkaro_app\backend\tests\step74_admin_tax_compliance.test.ts"

test_code = '''import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step74MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe('INDEX 57 — Tax / GST Compliance & Reconciliation Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step74MockPrisma;
  let adminToken: string;

  const adminId = 'usr_admin_tax_74';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step74MockPrisma();
    mockPrisma.users.push({ id: adminId, role: 'ADMIN', phone: '+919876574001', email: 'taxadmin@fixkaro.com' });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/tax/dashboard returns aggregate metrics & state/service breakdowns', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/tax/dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json().data;
    expect(body.taxableRevenuePaise).toBeGreaterThan(0);
    expect(body.totalTaxPaise).toBeGreaterThan(0);
    expect(Array.isArray(body.stateBreakdown)).toBe(true);
    expect(Array.isArray(body.serviceBreakdown)).toBe(true);
  });

  it('GET /api/v1/admin/tax/ledger returns GST transaction list with correct tax breakdowns', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/tax/ledger',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const list = res.json().data;
    expect(Array.isArray(list)).toBe(true);
    expect(list.length).toBeGreaterThan(0);
    expect(list[0].bookingId).toBeDefined();
    expect(list[0].taxRatePct).toBe(18.0);
  });

  it('POST /api/v1/admin/tax/adjustments creates immutable credit/refund tax adjustment', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/tax/adjustments',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        bookingId: 'book_801',
        refundId: 'ref_991',
        refundAmountPaise: 50000, // ₹500.00 refund
        customerState: 'Maharashtra',
        providerState: 'Maharashtra'
      }
    });
    expect(res.statusCode).toBe(201);
    const body = res.json().data;
    expect(body.taxableAmountPaise).toBe(-50000);
    expect(body.totalGstPaise).toBe(-9000); // 18% of 50000 = 9000 paise
    expect(body.taxStatus).toBe('ADJUSTED');
  });

  it('GET /api/v1/admin/tax/reports/generate creates PII-safe CSV report content', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/tax/reports/generate',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json().data;
    expect(body.reportType).toBe('GST_SUMMARY_CSV');
    expect(body.csvContent).toContain('Booking ID,Invoice Ref,Taxable (INR)');
  });
});
'''

with open(test_path, "w", encoding="utf-8") as f:
    f.write(test_code)

print("Created step74_admin_tax_compliance.test.ts")
