import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Batch 3 Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let customerToken: string;
  let otherCustomerToken: string;

  const mockPrisma: any = {
    booking: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'booking-cust-1') {
          return {
            id: 'booking-cust-1',
            bookingReference: 'BK-CUST-1',
            status: 'CONFIRMED',
            customer: { userId: 'test-cust-user-1' },
            customerId: 'cust-prof-1'
          };
        }
        if (where.id === 'booking-en-route') {
          return {
            id: 'booking-en-route',
            bookingReference: 'BK-EN-ROUTE',
            status: 'WORKER_EN_ROUTE',
            customer: { userId: 'test-cust-user-1' },
            customerId: 'cust-prof-1'
          };
        }
        if (where.id === 'booking-unassigned') {
          return {
            id: 'booking-unassigned',
            bookingReference: 'BK-UNASSIGNED',
            status: 'ASSIGNED',
            customer: { userId: 'test-cust-user-1' },
            customerId: 'cust-prof-1'
          };
        }
        return null;
      },
      update: async () => ({})
    },
    auditLog: {
      findFirst: async () => null,
      findMany: async () => [],
      create: async () => ({})
    },
    $transaction: async (cb: any) => cb(mockPrisma)
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    const env = getEnv();
    workerToken = signJwt({ userId: 'test-worker-user-1', role: 'WORKER' }, env.JWT_SECRET);
    customerToken = signJwt({ userId: 'test-cust-user-1', role: 'CUSTOMER' }, env.JWT_SECRET);
    otherCustomerToken = signJwt({ userId: 'test-cust-user-other', role: 'CUSTOMER' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  describe('Task #1: getBookingRescheduleHistoryHandler IDOR Protection', () => {
    it('returns 404 for non-existent booking', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/bookings/00000000-0000-0000-0000-000000000000/reschedule-history',
        headers: { authorization: `Bearer ${customerToken}` }
      });
      expect(res.statusCode).toBe(404);
    });

    it('returns 403 when requesting reschedule history for another customer booking', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/bookings/booking-cust-1/reschedule-history',
        headers: { authorization: `Bearer ${otherCustomerToken}` }
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('returns 200 for the legitimate booking owner', async () => {
      const res = await app.inject({
        method: 'GET',
        url: '/api/v1/bookings/booking-cust-1/reschedule-history',
        headers: { authorization: `Bearer ${customerToken}` }
      });
      expect(res.statusCode).toBe(200);
      expect(Array.isArray(res.json().data)).toBe(true);
    });
  });

  describe('Task #2: rescheduleBookingHandler Status Guard', () => {
    it('rejects rescheduling when worker is already en route', async () => {
      const futureDate = new Date();
      futureDate.setDate(futureDate.getDate() + 3);
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/bookings/booking-en-route/reschedule',
        headers: { authorization: `Bearer ${customerToken}` },
        payload: {
          newScheduledDate: futureDate.toISOString().split('T')[0],
          newScheduledSlot: '02:00 PM - 04:00 PM'
        }
      });
      expect(res.statusCode).toBe(400);
      expect(res.json().error.code).toBe('RESCHEDULE_NOT_ALLOWED');
      expect(res.json().error.message).toContain('already on the way');
    });
  });

  describe('Task #3: updateWorkerJobProgressHandler Unassigned Worker Check', () => {
    it('rejects worker trying to progress unassigned booking', async () => {
      const res = await app.inject({
        method: 'PATCH',
        url: '/api/v1/bookings/booking-unassigned/progress',
        headers: { authorization: `Bearer ${workerToken}` },
        payload: { progress: 'IN_PROGRESS' }
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });

  describe('Task #4: workerJobArrivalHandler & workerReportCustomerNoShowHandler Unassigned Checks', () => {
    it('rejects worker marking arrival on unassigned booking', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/jobs/booking-unassigned/arrive',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });

    it('rejects worker reporting customer no-show on unassigned booking', async () => {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/worker/jobs/booking-unassigned/no-show',
        headers: { authorization: `Bearer ${workerToken}` }
      });
      expect(res.statusCode).toBe(403);
      expect(res.json().error.code).toBe('FORBIDDEN');
    });
  });
});
