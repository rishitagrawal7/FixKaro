import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('Production 4 Issues Batch 4 Verification Suite', () => {
  let app: FastifyInstance;
  let workerToken: string;
  let unassignedWorkerToken: string;
  let customerToken: string;
  let adminToken: string;

  const mockPrisma: any = {
    booking: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'booking-dispute-1') {
          return {
            id: 'booking-dispute-1',
            bookingReference: 'BK-DISPUTE-1',
            status: 'IN_PROGRESS',
            customerId: 'test-cust-user-1',
            customer: { userId: 'test-cust-user-1' }
          };
        }
        return null;
      },
      count: async ({ where }: any) => {
        if (where.assignedWorkerId === 'worker-with-history') {
          return 3;
        }
        return 0;
      }
    },
    auditLog: {
      findFirst: async ({ where }: any) => {
        if (where.entityId === 'booking-dispute-1') {
          return {
            actorId: 'assigned-worker-user-1',
            newState: { workerUserId: 'assigned-worker-user-1' }
          };
        }
        return null;
      },
      create: async () => ({ id: 'audit-log-1' })
    },
    workerSupportTicket: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'ticket-valid-1') {
          return {
            id: 'ticket-valid-1',
            bookingId: 'booking-dispute-1',
            status: 'OPEN'
          };
        }
        if (where.id === 'ticket-mismatched-booking') {
          return {
            id: 'ticket-mismatched-booking',
            bookingId: 'different-booking-999',
            status: 'OPEN'
          };
        }
        return null;
      },
      update: async ({ data }: any) => ({
        id: 'ticket-valid-1',
        bookingId: 'booking-dispute-1',
        status: data.status,
        updatedAt: new Date()
      })
    },
    workerSupportMessage: {
      create: async ({ data }: any) => ({
        id: 'msg-created-1',
        ...data,
        createdAt: new Date()
      })
    },
    workerPaymentMethod: {
      count: async () => 1,
      findFirst: async ({ where }: any) => {
        if (where.id === 'pm-owned-by-worker' && where.workerId === 'test-worker-user-1') {
          return { id: 'pm-owned-by-worker', workerId: 'test-worker-user-1', type: 'UPI' };
        }
        return null;
      }
    },
    workerPayout: {
      findMany: async () => [],
      create: async ({ data }: any) => ({
        id: 'payout-db-1',
        ...data,
        createdAt: new Date()
      })
    },
    financialLedger: {
      findMany: async () => [
        { id: 'ledger-cred-1', amountPaise: BigInt(50000) }
      ],
      create: async ({ data }: any) => ({
        id: 'ledger-entry-1',
        ...data
      })
    },
    workerReferralCode: {
      findUnique: async ({ where }: any) => {
        if (where.code === 'PROMO50') {
          return { id: 'rc-1', workerId: 'other-worker-referrer', code: 'PROMO50' };
        }
        return null;
      }
    },
    workerReferral: {
      findUnique: async () => null,
      create: async ({ data }: any) => ({
        id: 'referral-created-1',
        ...data
      })
    }
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    const env = getEnv();
    workerToken = signJwt({ userId: 'assigned-worker-user-1', role: 'WORKER' }, env.JWT_SECRET);
    unassignedWorkerToken = signJwt({ userId: 'unassigned-worker-user-2', role: 'WORKER' }, env.JWT_SECRET);
    customerToken = signJwt({ userId: 'test-cust-user-1', role: 'CUSTOMER' }, env.JWT_SECRET);
    adminToken = signJwt({ userId: 'test-admin-1', role: 'ADMIN' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  // ── ISSUE 1: addCustomerDisputeMessageHandler ───────────────────────────────
  it('Issue 1: rejects unassigned worker attempting to post into customer dispute thread with 403', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/booking-dispute-1/disputes/ticket-valid-1/messages',
      headers: { authorization: `Bearer ${unassignedWorkerToken}` },
      payload: { messageText: 'Unauthorized intrusion attempt' }
    });

    expect(res.statusCode).toBe(403);
    const body = res.json();
    expect(body.error?.code).toBe('FORBIDDEN');
  });

  it('Issue 1: allows assigned worker to post into dispute thread', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/booking-dispute-1/disputes/ticket-valid-1/messages',
      headers: { authorization: `Bearer ${workerToken}` },
      payload: { messageText: 'Legitimate update from assigned worker' }
    });

    expect(res.statusCode).toBe(201);
    expect(res.json().success).toBe(true);
  });

  // ── ISSUE 2: resolveCustomerDisputeHandler ──────────────────────────────────
  it('Issue 2: rejects dispute resolution if ticketId does not belong to bookingId with 404', async () => {
    const res = await app.inject({
      method: 'PATCH',
      url: '/api/v1/bookings/booking-dispute-1/disputes/ticket-mismatched-booking/resolve',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        status: 'RESOLVED',
        resolutionReason: 'CUSTOMER_SATISFACTION',
        resolutionNotes: 'Attempting mismatched resolution'
      }
    });

    expect(res.statusCode).toBe(404);
    const body = res.json();
    expect(body.error?.code).toBe('NOT_FOUND');
  });

  // ── ISSUE 3: requestWorkerPayoutHandler Destination IDOR ────────────────────
  it('Issue 3: rejects payout request specifying a destination not owned by worker with 404', async () => {
    const env = getEnv();
    const token = signJwt({ userId: 'test-worker-user-1', role: 'WORKER' }, env.JWT_SECRET);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/payouts/request',
      headers: { authorization: `Bearer ${token}` },
      payload: {
        amountPaise: 10000,
        payoutMethodId: 'pm-stolen-destination-999'
      }
    });

    expect(res.statusCode).toBe(404);
    const body = res.json();
    expect(body.error?.code).toBe('PAYOUT_METHOD_NOT_FOUND');
  });

  // ── ISSUE 4: applyWorkerReferralCodeHandler with Existing Job History ───────
  it('Issue 4: rejects referral code application for worker who has already performed jobs with 400', async () => {
    const env = getEnv();
    const activeWorkerToken = signJwt({ userId: 'worker-with-history', role: 'WORKER' }, env.JWT_SECRET);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/referrals/apply',
      headers: { authorization: `Bearer ${activeWorkerToken}` },
      payload: { referralCode: 'PROMO50' }
    });

    expect(res.statusCode).toBe(400);
    const body = res.json();
    expect(body.error?.code).toBe('REFERRAL_NOT_ELIGIBLE');
  });
});
