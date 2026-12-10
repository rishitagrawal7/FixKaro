import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Batch 6 Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let otherWorkerToken: string;
  let customerToken: string;

  const mockPrisma: any = {
    booking: {
      findUnique: async ({ where }: any) => {
        if (where?.id === 'bk-assigned-worker-1') {
          return {
            id: 'bk-assigned-worker-1',
            bookingReference: 'BK-ASS-1',
            status: 'ASSIGNED',
            assignedWorkerId: 'test-worker-user-1',
          workerId: 'prof-1',
            workerId: 'prof-1',
            customer: { userId: 'test-cust-user-1' }
          };
        }
        if (where?.id === 'bk-assigned-other-worker') {
          return {
            id: 'bk-assigned-other-worker',
            bookingReference: 'BK-OTHER-1',
            status: 'ASSIGNED',
            assignedWorkerId: 'worker-busy-1',
            workerId: 'prof-busy-1',
            customer: { userId: 'test-cust-user-1' }
          };
        }
        if (where?.id === 'bk-draft-customer') {
          return {
            id: 'bk-draft-customer',
            bookingReference: 'BK-DRAFT-1',
            status: 'PENDING_PAYMENT',
            customer: { userId: 'test-cust-user-1' }
          };
        }
        return null;
      },
      findMany: async () => [
        {
          id: 'bk-active-arrived-1',
          bookingReference: 'BK-ARRIVED-1',
          status: 'WORKER_ARRIVED',
          assignedWorkerId: 'test-worker-user-1',
          workerId: 'prof-1',
          totalPaise: 49900,
          address: { houseFlat: '101', streetArea: 'Main St', city: 'Mumbai', pincode: '400001' },
          bookingItems: []
        }
      ],
      update: async ({ data }: any) => ({
        id: 'bk-assigned-worker-1',
        status: data.status || 'CANCELLED'
      })
    },
    workerProfile: {
      findUnique: async () => ({ id: 'prof-1', userId: 'test-worker-user-1' })
    },
    auditLog: {
      findFirst: async () => null,
      create: async () => ({ id: 'audit-1' })
    },
    workerSupportTicket: {
      findFirst: async () => null,
      create: async () => ({ id: 'ticket-1' })
    },
    $transaction: async (cb: any) => cb(mockPrisma)
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    const env = getEnv();
    workerToken = signJwt({ userId: 'test-worker-user-1', role: 'WORKER' }, env.JWT_SECRET);
    otherWorkerToken = signJwt({ userId: 'worker-busy-1', role: 'WORKER' }, env.JWT_SECRET);
    customerToken = signJwt({ userId: 'test-cust-user-1', role: 'CUSTOMER' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── ISSUE 1: cancelWorkerJobHandler Assignment IDOR Protection ─────────────
  it('Issue 1: rejects worker attempting to cancel another worker job with 403', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/bk-assigned-other-worker/cancel',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Unauthorized cancellation attempt' }
    });

    expect(res.statusCode).toBe(403);
    const body = res.json();
    expect(body.error?.code).toBe('FORBIDDEN');
  });

  it('Issue 1: allows assigned worker to cancel their assigned job with 200', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/jobs/bk-assigned-worker-1/cancel',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { reason: 'Flat tyre on way to job' }
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().success).toBe(true);
  });

  // ── ISSUE 2: getWorkerJobDetailsHandler Assignment IDOR Protection ──────────
  it('Issue 2: rejects worker attempting to view details of job assigned to someone else with 403', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/bk-assigned-other-worker',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(403);
    const body = res.json();
    expect(body.error?.code).toBe('FORBIDDEN');
  });

  // ── ISSUE 3: getActiveJobHandler WORKER_ARRIVED State Support ───────────────
  it('Issue 3: returns active job when in WORKER_ARRIVED status', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/worker/jobs/active',
      headers: { authorization: `Bearer ${workerToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data?.id).toBe('bk-active-arrived-1');
    expect(body.data?.status).toBe('WORKER_ARRIVED');
  });

  // ── ISSUE 4: createCustomerDisputeHandler Status Eligibility Guard ──────────
  it('Issue 4: rejects dispute creation on unpaid/pending_payment booking with 400', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/bk-draft-customer/dispute',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        category: 'SERVICE_QUALITY',
        subject: 'Cannot dispute before booking is confirmed or service begins',
        description: 'Trying to open dispute on pending payment booking'
      }
    });

    expect(res.statusCode).toBe(400);
    const body = res.json();
    expect(body.error?.code).toBe('INELIGIBLE_BOOKING_STATUS');
  });
});
