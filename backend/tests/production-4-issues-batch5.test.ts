import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Batch 5 Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let otherWorkerToken: string;
  let customerToken: string;

  const mockPrisma: any = {
    booking: {
      count: async ({ where }: any) => {
        if (where?.assignedWorker?.userId === 'worker-busy-1' || where?.workerId === 'wp-busy-1') {
          return 2;
        }
        return 0;
      },
      findUnique: async ({ where }: any) => {
        if (where?.id === 'bk-assigned-to-other') {
          return {
            id: 'bk-assigned-to-other',
            assignedWorkerId: 'other-worker-999'
          };
        }
        return null;
      }
    },
    // No complaint, claim or alert is open for these accounts
    supportDispute: { count: async () => 0 },
    warrantyClaim: { count: async () => 0 },
    customerSosIncident: { count: async () => 0 },
    customerSupportTicket: { count: async () => 0 },
    workerDeletionRequest: {
      findFirst: async ({ where }: any) => {
        if (where?.workerId === 'worker-with-pending-del') {
          return { id: 'req-pending-1', workerId: 'worker-with-pending-del', status: 'PENDING' };
        }
        return null;
      },
      create: async ({ data }: any) => ({
        id: 'req-del-created',
        ...data,
        requestedAt: new Date()
      })
    },
    user: {
      findUnique: async ({ where }: any) => {
        if (where?.id === 'worker-busy-1') {
          return { id: 'worker-busy-1', phone: '+919876500001', email: null, workerProfile: { id: 'wp-busy-1' }, customerProfile: null };
        }
        if (where?.id === 'test-cust-user-1') {
          return {
            id: 'test-cust-user-1',
            email: 'original@example.com',
            phone: '+919876543210',
            createdAt: new Date(),
            customerProfile: { fullName: 'Customer One' }
          };
        }
        return null;
      },
      findFirst: async ({ where }: any) => {
        const targetEmail = where?.email?.equals;
        if (targetEmail === 'taken@example.com') {
          return { id: 'other-user-id', email: 'taken@example.com' };
        }
        return null;
      },
      update: async ({ data }: any) => ({ id: 'updated-user', ...data })
    },
    auditLog: {
      findFirst: async () => null,
      create: async () => ({ id: 'audit-log-1' })
    },
    workerSupportTicket: {
      count: async () => 0,
      create: async ({ data }: any) => ({
        id: 'ticket-created-1',
        ...data,
        createdAt: new Date()
      })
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

  // ── ISSUE 1: addCustomerDisputeMessageHandler ───────────────────────────────
  it('Issue 1: rejects account deletion request if worker has active jobs with 400', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deletion-request',
      headers: { authorization: `Bearer ${otherWorkerToken}` },
      payload: { reason: 'Moving abroad' }
    });

    expect(res.statusCode).toBe(400);
    const body = res.json();
    expect(body.error?.code).toBe('ACTIVE_JOBS_EXIST');
  });

  // There is no pending queue any more: deletion happens at once (tests/account_erasure_real_db.test.ts)

  it('Issue 2: detects email collision regardless of whitespace or casing with 409', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { email: '  TAKEN@EXAMPLE.COM  ' }
    });

    expect(res.statusCode).toBe(409);
    const body = res.json();
    expect(body.error?.code).toBe('EMAIL_ALREADY_EXISTS');
  });

  it('Issue 3: rejects support ticket if referenced bookingId is not assigned to worker with 403', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        category: 'JOB_ISSUE',
        subject: 'Issue on foreign job',
        description: 'Trying to open ticket for someone elses booking',
        bookingId: 'bk-assigned-to-other'
      }
    });

    expect(res.statusCode).toBe(403);
    const body = res.json();
    expect(body.error?.code).toBe('FORBIDDEN');
  });

  it('Issue 3: rejects support ticket if referenced bookingId does not exist with 404', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/support/tickets',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: {
        category: 'JOB_ISSUE',
        subject: 'Issue on non-existent booking',
        description: 'Referencing ghost booking id',
        bookingId: 'bk-nonexistent-999'
      }
    });

    expect(res.statusCode).toBe(404);
    const body = res.json();
    expect(body.error?.code).toBe('BOOKING_NOT_FOUND');
  });

  it('Issue 4: rejects worker account deactivation if active jobs exist with 400', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/account/deactivate',
      headers: { authorization: `Bearer ${otherWorkerToken}` }
    });

    expect(res.statusCode).toBe(400);
    const body = res.json();
    expect(body.error?.code).toBe('ACTIVE_JOBS_EXIST');
  });
});
