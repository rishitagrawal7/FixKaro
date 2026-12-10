import { describe, it, expect, vi, beforeEach } from 'vitest';
import { BookingStatus } from '@prisma/client';
import { isValidTransition, transitionBookingStatus } from '../src/services/booking-state.service.js';
import { reassignBookingToNextCandidate } from '../src/services/worker-dispatch.service.js';

describe('Worker Dispatch and Status Transitions', () => {
  it('validates legal and illegal status transitions', () => {
    expect(isValidTransition(BookingStatus.CREATED, BookingStatus.PENDING_PAYMENT)).toBe(true);
    expect(isValidTransition(BookingStatus.CREATED, BookingStatus.PAYMENT_FAILED)).toBe(true);
    expect(isValidTransition(BookingStatus.PENDING_PAYMENT, BookingStatus.PAYMENT_FAILED)).toBe(true);
    expect(isValidTransition(BookingStatus.CONFIRMED, BookingStatus.ASSIGNING_WORKER)).toBe(true);
    expect(isValidTransition(BookingStatus.ASSIGNING_WORKER, BookingStatus.ASSIGNED)).toBe(true);
    expect(isValidTransition(BookingStatus.ASSIGNED, BookingStatus.ASSIGNING_WORKER)).toBe(true);
    expect(isValidTransition(BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE)).toBe(true);
    expect(isValidTransition(BookingStatus.CANCELLED, BookingStatus.CONFIRMED)).toBe(false);
    expect(isValidTransition(BookingStatus.COMPLETED, BookingStatus.ASSIGNED)).toBe(false);
  });

  it('transitionBookingStatus updates state and logs audit record', async () => {
    let auditCreated = false;
    let statusUpdated = false;

    const mockTx = {
      booking: {
        findUnique: async () => ({
          id: 'b-1',
          status: BookingStatus.ASSIGNED,
          customer: { userId: 'usr-cust-1' }
        }),
        update: async ({ data }: any) => {
          statusUpdated = true;
          return { id: 'b-1', status: data.status, customer: { userId: 'usr-cust-1' } };
        }
      },
      auditLog: {
        create: async () => {
          auditCreated = true;
          return { id: 'audit-1' };
        }
      }
    };

    const mockPrisma: any = {
      $transaction: async (fn: any) => fn(mockTx)
    };

    const updated = await transitionBookingStatus(
      mockPrisma,
      'b-1',
      BookingStatus.ASSIGNING_WORKER,
      'usr-worker-1',
      'WORKER_DECLINED_JOB'
    );

    expect(statusUpdated).toBe(true);
    expect(auditCreated).toBe(true);
    expect(updated.status).toBe(BookingStatus.ASSIGNING_WORKER);
  });

  it('reassignBookingToNextCandidate returns NO_ELIGIBLE_WORKERS_REMAINING when exhausted', async () => {
    const mockPrisma: any = {
      booking: {
        findUnique: async () => ({
          id: 'b-no-pro',
          bookingReference: 'BK-NO-PRO-1',
          status: BookingStatus.ASSIGNING_WORKER,
          address: { city: 'Delhi', pincode: '110001', latitude: 28.6139, longitude: 77.2090 },
          bookingItems: [],
          customerId: 'cust-1'
        })
      },
      workerProfile: {
        findMany: async () => []
      },
      customerProfile: {
        findUnique: async () => ({ id: 'cust-1', userId: 'usr-cust-1' })
      },
      auditLog: {
        findMany: async () => [],
        create: async () => ({ id: 'a-1' })
      },
      $transaction: async (fn: any) => fn({
        booking: {
          findUnique: async () => ({ id: 'b-no-pro', status: BookingStatus.ASSIGNING_WORKER, customer: { userId: 'usr-cust-1' } }),
          update: async ({ data }: any) => ({ id: 'b-no-pro', status: data.status, customer: { userId: 'usr-cust-1' } })
        },
        auditLog: {
          create: async () => ({ id: 'a-1' })
        }
      })
    };

    const res = await reassignBookingToNextCandidate(mockPrisma, 'b-no-pro', 'TIMEOUT');
    expect(res.success).toBe(true);
    expect(res.matched).toBe(false);
    expect(res.reason).toBe('NO_ELIGIBLE_WORKERS_REMAINING');
  });
});
