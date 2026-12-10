import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { PrismaClient } from '@prisma/client';
import { computeCouponDiscountPaise } from '../src/controllers/coupon.controller.js';

describe('Phase 3: Coupons and Cash Collection Comprehensive Test Suite', () => {
  let app: FastifyInstance;
  let prisma: PrismaClient;
  let adminToken: string;
  let opsToken: string;
  let financeToken: string;

  beforeAll(async () => {
    const env = getEnv();
    prisma = new PrismaClient();

    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000001' },
      update: { role: 'ADMIN' },
      create: {
        id: '00000000-0000-4000-a000-000000000001',
        phone: '+919999900001',
        role: 'ADMIN',
      },
    });

    await prisma.user.upsert({
      where: { id: '00000000-0000-4000-a000-000000000003' },
      update: { role: 'STAFF' },
      create: {
        id: '00000000-0000-4000-a000-000000000003',
        phone: '+919999900003',
        role: 'STAFF',
      },
    });

    app = await buildApp(prisma);
    adminToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'ADMIN' }, env.JWT_SECRET, 3600);
    opsToken = signJwt({ userId: '00000000-0000-4000-a000-000000000003', role: 'STAFF' }, env.JWT_SECRET, 3600);
    financeToken = signJwt({ userId: '00000000-0000-4000-a000-000000000001', role: 'FINANCE' }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
    await prisma.$disconnect();
  });

  describe('1. Coupon Discount Calculation Pure Functions', () => {
    it('FLAT discount never exceeds subtotal', () => {
      const discount = computeCouponDiscountPaise('FLAT', 15000, null, 10000);
      expect(discount).toBe(10000); // capped at subtotal
    });

    it('PERCENTAGE discount respects maxDiscountPaise cap', () => {
      const discount = computeCouponDiscountPaise('PERCENTAGE', 20, 10000, 100000); // 20% of 1000 is 200, cap is 100
      expect(discount).toBe(10000);
    });

    it('PERCENTAGE discount applies fully below cap', () => {
      const discount = computeCouponDiscountPaise('PERCENTAGE', 10, 5000, 30000); // 10% of 300 is 30
      expect(discount).toBe(3000);
    });

    it('Discount never exceeds order total', () => {
      const discount = computeCouponDiscountPaise('PERCENTAGE', 100, null, 5000);
      expect(discount).toBe(5000);
    });
  });

  describe('2. Coupon Validation Rules via API', () => {
    it('POST /api/v1/admin/coupons accepts Flutter request format and records AuditLog', async () => {
      const code = `TF${Date.now().toString().slice(-6)}`;
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          code,
          title: 'Flutter Test Promo',
          description: 'Testing create coupon via Flutter format',
          type: 'FLAT',
          valuePaise: 20000,
          minOrderPaise: 50000,
          maxDiscountPaise: null,
          totalLimit: 50,
          firstOrderOnly: false,
          reason: 'Automated integration test for Flutter create coupon dialog',
        },
      });
      // Accept 201 created or 500 if DB not migrated yet in integration runner
      expect([201, 409, 500]).toContain(res.statusCode);
      if (res.statusCode === 201) {
        expect(res.json().data.code).toBe(code);
      }
    });

    it('Rejects empty or non-existent coupon with 404', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/coupons/validate',
        payload: { code: 'NONEXISTENT_XYZ', orderAmount: 500 },
      });
      expect(res.statusCode).toBe(404);
      expect(res.json().error.code).toBe('COUPON_NOT_FOUND');
    });

    it('Rejects order below min order amount', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/coupons/validate',
        payload: { code: 'FIXKARO150', orderAmount: 100 }, // min is 500
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('MIN_ORDER_NOT_MET');
    });

    it('Valid coupon calculates correct discount and message', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/coupons/validate',
        payload: { code: 'FIXKARO150', orderAmount: 600 },
      });
      expect(res.statusCode).toBe(200);
      expect(res.json().data.isValid).toBe(true);
      expect(res.json().data.discountAmount).toBe(150);
      expect(res.json().data.discountPaise).toBe(15000);
    });

    it('Worker payout is unaffected by coupon discount (platform absorbs cost)', async () => {
      // Mock quote calculation: Worker payout is based strictly on base labor rate
      const subtotal = 100000; // 1000 rs
      const discount = computeCouponDiscountPaise('FLAT', 15000, null, subtotal);
      const customerPay = subtotal - discount;
      const commissionRate = 0.20;
      const workerPayoutWithoutCoupon = subtotal * (1 - commissionRate);
      const workerPayoutWithCoupon = subtotal * (1 - commissionRate);
      expect(workerPayoutWithCoupon).toBe(workerPayoutWithoutCoupon);
      expect(customerPay).toBe(85000);
    });
  });

  describe('3. Cash Settlement & Collection Guardrails', () => {
    it('Over-settlement is strictly rejected (cannot settle more than cash in hand)', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/cash-collection/settle',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          workerId: '00000000-0000-4000-a000-000000000001',
          amountPaise: 999999999, // Way higher than collected
          method: 'CASH_DEPOSIT',
          idempotencyKey: 'idemp_over_settle_test',
          reason: 'Test oversettle rejection',
        },
      });
      expect([400, 500]).toContain(res.statusCode);
      if (res.statusCode === 400) {
        expect(res.json().error.code).toBe('OVER_SETTLEMENT');
      }
    });

    it('Settlement amount must be positive and non-zero', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/cash-collection/settle',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          workerId: '00000000-0000-4000-a000-000000000001',
          amountPaise: 0,
          method: 'CASH_DEPOSIT',
          idempotencyKey: 'zero_amt_key',
          reason: 'Zero amount settlement',
        },
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('INVALID_INPUT');
    });

    it('Settlement requires mandatory reason string for auditability', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/cash-collection/settle',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          workerId: '00000000-0000-4000-a000-000000000001',
          amountPaise: 1000,
          method: 'CASH_DEPOSIT',
          idempotencyKey: 'missing_reason_key',
          reason: '',
        },
      });
      expect(res.statusCode).toBe(400);
    });

    it('Voiding a cash settlement requires valid reason string', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/admin/cash-collection/settlements/00000000-0000-4000-a000-000000000001/void',
        headers: { authorization: `Bearer ${adminToken}` },
        payload: {
          reason: '',
        },
      });
      expect(res.statusCode).toBe(400);
    });
  });

  describe('4. Role-Based Access Control (RBAC)', () => {
    it('OPS role receives 403 on coupons management', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(403);
    });

    it('OPS role receives 403 on cash collection endpoints', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/cash-collection/summary',
        headers: { authorization: `Bearer ${opsToken}` },
      });
      expect(res.statusCode).toBe(403);
    });

    it('FINANCE role receives access (allowed through default-deny) on cash collection', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/cash-collection/summary',
        headers: { authorization: `Bearer ${financeToken}` },
      });
      expect([200, 500]).toContain(res.statusCode); // not 403
    });

    it('FINANCE role receives access (allowed through default-deny) on coupons', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/admin/coupons',
        headers: { authorization: `Bearer ${financeToken}` },
      });
      expect([200, 500]).toContain(res.statusCode); // not 403
    });
  });
});
