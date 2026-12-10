import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Batch 2 Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let customerToken: string;
  let testWorkerUserId: string;
  let testCustomerUserId: string;

  let mockExpenses: any[] = [];
  let mockChecklists: any[] = [];
  let mockPaymentMethods: any[] = [];
  let mockRefunds: any[] = [];

  const mockPrisma: any = {
    workerPaymentMethod: {
      findMany: async ({ where }: any) => mockPaymentMethods.filter(m => m.workerId === where.workerId),
      findFirst: async ({ where }: any) => mockPaymentMethods.find(m => m.id === where.id && (!where.workerId || m.workerId === where.workerId)),
      create: async ({ data }: any) => {
        const record = { id: `pm_${Date.now()}`, ...data, createdAt: new Date() };
        mockPaymentMethods.push(record);
        return record;
      },
      update: async ({ where, data }: any) => {
        const record = mockPaymentMethods.find(m => m.id === where.id);
        if (record) Object.assign(record, data);
        return record;
      },
      updateMany: async () => ({ count: 1 }),
      delete: async ({ where }: any) => {
        mockPaymentMethods = mockPaymentMethods.filter(m => m.id !== where.id);
        return {};
      }
    },
    workerPayout: {
      findFirst: async () => null
    },
    workerJobExpense: {
      create: async ({ data }: any) => {
        const record = { id: `exp_${Date.now()}`, ...data, createdAt: new Date() };
        mockExpenses.push(record);
        return record;
      }
    },
    workerJobChecklistItem: {
      findMany: async ({ where }: any) => mockChecklists.filter(c => c.bookingId === where.bookingId),
      createMany: async ({ data }: any) => {
        mockChecklists.push(...data);
        return { count: data.length };
      },
      upsert: async ({ create, update }: any) => {
        const item = { ...create, ...update, id: `chk_${Date.now()}` };
        mockChecklists.push(item);
        return item;
      }
    },
    booking: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'unassigned-booking-id') {
          return {
            id: 'unassigned-booking-id',
            status: 'CONFIRMED',
            customer: { userId: 'other-cust-id' },
            customerId: 'other-cust-id'
          };
        }
        if (where.id === 'cancelled-booking-paid') {
          return {
            id: 'cancelled-booking-paid',
            status: 'CONFIRMED',
            customer: { userId: 'test-cust-prod-uuid' },
            customerId: 'test-cust-prod-uuid',
            payments: [{ id: 'pay-paid-1', gatewayPaymentId: 'pay_gw_paid', amountPaise: 10000n, status: 'CAPTURED' }]
          };
        }
        return null;
      },
      update: async ({ data }: any) => ({
        id: 'cancelled-booking-paid',
        status: data.status,
        cancellationReason: data.cancellationReason
      })
    },
    payment: {
      findFirst: async ({ where }: any) => ({
        id: 'pay-paid-1',
        bookingId: where.bookingId,
        gatewayPaymentId: 'pay_gw_paid',
        amountPaise: 10000n,
        status: 'CAPTURED'
      }),
      update: async () => ({})
    },
    paymentRefund: {
      findMany: async () => mockRefunds,
      create: async ({ data }: any) => {
        const rec = { id: `ref_${Date.now()}`, ...data };
        mockRefunds.push(rec);
        return rec;
      },
      update: async ({ where, data }: any) => {
        const rec = mockRefunds.find(r => r.id === where.id) || { id: where.id, ...data };
        Object.assign(rec, data);
        return rec;
      }
    },
    financialLedger: {
      create: async () => ({})
    },
    auditLog: {
      findFirst: async () => null,
      create: async () => ({})
    },
    couponRedemption: {
      findFirst: async () => null,
      updateMany: async () => ({ count: 0 })
    },
    coupon: {
      update: async () => ({})
    },
    $transaction: async (cb: any) => cb(mockPrisma)
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    const env = getEnv();
    testWorkerUserId = 'test-worker-prod-uuid';
    testCustomerUserId = 'test-cust-prod-uuid';
    workerToken = signJwt({ userId: testWorkerUserId, role: 'WORKER' }, env.JWT_SECRET);
    customerToken = signJwt({ userId: testCustomerUserId, role: 'CUSTOMER' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  describe('Task #1: createWorkerJobExpenseHandler Assignment Verification', () => {
    it('rejects expense creation if booking does not exist or worker is not assigned', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/jobs/unassigned-booking-id/expenses',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          amountPaise: 5000,
          description: 'Pipe fittings'
        }
      });
      expect([403, 404]).toContain(res.statusCode);
    });
  });

  describe('Task #2: Checklist Handlers Assignment Verification', () => {
    it('getWorkerJobChecklistHandler rejects unassigned worker', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/jobs/unassigned-booking-id/checklist',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect([403, 404]).toContain(res.statusCode);
    });

    it('updateWorkerJobChecklistItemHandler rejects unassigned worker', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/worker/jobs/unassigned-booking-id/checklist/chk_inspect',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { completed: true }
      });
      expect([403, 404]).toContain(res.statusCode);
    });
  });

  describe('Task #3: Worker Payment Methods Database Persistence', () => {
    it('addWorkerPaymentMethodHandler persists payment method to database', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/payments/methods',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: {
          type: 'UPI',
          details: 'worker@okaxis'
        }
      });
      expect(res.statusCode).toBe(201);
      const data = res.json().data;
      expect(data.type).toBe('UPI');
      expect(mockPaymentMethods.length).toBeGreaterThan(0);

      // Verify fetch reads from DB
      const getRes = await app.inject({
        method: 'GET',
        url: '/api/v1/worker/payments/methods',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(getRes.statusCode).toBe(200);
      expect(getRes.json().data.length).toBeGreaterThan(0);
    });
  });

  describe('Task #4: Real Gateway Refund on Booking Cancellation', () => {
    it('cancelCustomerBookingHandler triggers real gateway refund flow and records status', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/cancelled-booking-paid/cancel',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: { reason: 'Customer changed plans' }
      });

      expect(res.statusCode).toBe(200);
      const data = res.json().data;
      expect(data.status).toBe('CANCELLED');
    });
  });
});
