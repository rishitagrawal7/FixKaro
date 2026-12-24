import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('FixKaro Master 25 Production Issues Verification Suite', () => {
  let app: FastifyInstance;
  let customerToken1: string;
  let customerToken2: string;
  let workerToken1: string;
  let workerToken2: string;
  let adminToken: string;

  const env = getEnv();

  const mockPrisma: any = {
    user: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'cust-user-1') {
          return {
            id: 'cust-user-1',
            phone: '+919876543210',
            role: 'CUSTOMER',
            customerProfile: { id: 'cust-prof-1', userId: 'cust-user-1', referralCode: 'FKCUST1', email: 'cust1@example.com' }
          };
        }
        return null;
      }
    },
    customerProfile: {
      findUnique: async ({ where }: any) => {
        if (where.userId === 'cust-user-1') {
          return { id: 'cust-prof-1', userId: 'cust-user-1', referralCode: 'FKCUST1', email: 'cust1@example.com' };
        }
        if (where.userId === 'cust-user-2') {
          return { id: 'cust-prof-2', userId: 'cust-user-2', referralCode: 'FKCUST2', email: 'cust2@example.com' };
        }
        if (where.id === 'cust-prof-1') {
          return { id: 'cust-prof-1', userId: 'cust-user-1', referralCode: 'FKCUST1', email: 'cust1@example.com' };
        }
        if (where.referralCode === 'FKCUST1') {
          return { id: 'cust-prof-1', userId: 'cust-user-1', referralCode: 'FKCUST1' };
        }
        return null;
      },
      findFirst: async () => null,
      update: async ({ data }: any) => ({ id: 'cust-prof-1', ...data }),
      delete: async () => ({ id: 'cust-prof-1' })
    },
    workerProfile: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'wp-arrived') return { id: 'wp-arrived', userId: 'worker-user-1' };
        if (where.userId === 'worker-user-1') {
          return { id: 'worker-prof-1', userId: 'worker-user-1', ratingAvg: 4.5 };
        }
        if (where.userId === 'worker-user-2') {
          return { id: 'worker-prof-2', userId: 'worker-user-2', ratingAvg: 4.0 };
        }
        return null;
      },
      findFirst: async () => null,
      updateMany: async () => ({ count: 1 }),
      create: async ({ data }: any) => ({ id: 'worker-prof-new', ...data })
    },
    serviceArea: { findUnique: async () => ({ pincode: '110001', isServiceable: true, isActive: true }) },
    service: {
      findUnique: async () => ({ id: '550e8400-e29b-41d4-a716-446655440000', title: 'AC Service', basePricePaise: 50000n, taxRateBasisPoints: 1800, isActive: true, durationMinutes: 60 }),
      findMany: async () => [
        { id: '550e8400-e29b-41d4-a716-446655440000', name: 'AC Service', basePriceRupees: 500, durationMinutes: 60 }
      ]
    },
    booking: {
      findUnique: async ({ where }: any) => {
        if (where.id === 'bk-cust1-completed' || where.id === '550e8400-e29b-41d4-a716-446655440010') {
          return {
            id: where.id,
            bookingReference: 'BK-101',
            status: 'COMPLETED',
            customerId: 'cust-prof-1',
            customer: { userId: 'cust-user-1' },
            address: { label: 'HOME' }
          };
        }
        if (where.id === 'bk-cust1-in-progress' || where.id === '550e8400-e29b-41d4-a716-446655440011') {
          return {
            id: where.id,
            bookingReference: 'BK-102',
            status: 'WORK_IN_PROGRESS',
            customerId: 'cust-prof-1',
            customer: { userId: 'cust-user-1' }
          };
        }
        if (where.id === 'bk-cust1-worker-arrived' || where.id === '550e8400-e29b-41d4-a716-446655440012') {
          return {
            id: where.id,
            bookingReference: 'BK-103',
            status: 'ASSIGNED',
            workerId: 'wp-arrived',
            customerId: 'cust-prof-1',
            customer: { userId: 'cust-user-1' }
          };
        }
        return null;
      },
      findMany: async () => [],
      count: async ({ where }: any) => {
        if (where.customerId === 'cust-prof-1') {
          return 1;
        }
        return 0;
      },
      update: async ({ data }: any) => ({ id: 'bk-cust1-completed', ...data })
    },
    warrantyClaim: {
      count: async () => 0,
      findUnique: async ({ where }: any) => {
        if (where.id === 'wc-1' || where.id === '550e8400-e29b-41d4-a716-446655440020') {
          return {
            id: where.id,
            bookingId: 'bk-cust1-completed',
            booking: { id: 'bk-cust1-completed', customer: { userId: 'cust-user-1' } },
            customerId: 'cust-prof-1',
            status: 'ASSIGNED'
          };
        }
        return null;
      },
      findFirst: async () => null,
      findMany: async () => [],
      create: async ({ data }: any) => ({ id: 'wc-created-1', ...data }),
      update: async ({ data }: any) => ({ id: 'wc-1', ...data })
    },
    auditLog: {
      findFirst: async ({ where }: any) => {
        if (where.entityId === '550e8400-e29b-41d4-a716-446655440012') {
          return where.action === 'WORKER_ARRIVED' ? { actorId: 'worker-user-1', createdAt: new Date() } : null;
        }
        if (where.entityId === 'bk-cust1-completed' || where.entityId === 'wc-1' || where.entityId === '550e8400-e29b-41d4-a716-446655440020' || where.entityId === '550e8400-e29b-41d4-a716-446655440010') {
          return { actorId: 'worker-user-1', newState: { workerUserId: 'worker-user-1' } };
        }
        return null;
      },
      findMany: async () => [],
      create: async () => ({ id: 'audit-log-1' })
    },
    address: {
      findMany: async () => [],
      findUnique: async ({ where }: any) => {
        if (where.id === '550e8400-e29b-41d4-a716-446655440001') {
          return { id: '550e8400-e29b-41d4-a716-446655440001', customerId: 'cust-prof-1', customer: { userId: 'cust-user-1' }, city: 'Delhi', pincode: '110001' };
        }
        return null;
      },
      count: async () => 0,
      create: async ({ data }: any) => ({ id: 'addr-1', ...data }),
      updateMany: async () => ({ count: 1 })
    },
    refreshToken: {
      findFirst: async () => null,
      updateMany: async () => ({ count: 1 })
    },
    // No complaint, claim or alert is open for these accounts
    workerSupportTicket: { count: async () => 0 },
    supportDispute: { count: async () => 0 },
    customerSosIncident: { count: async () => 0 },
    customerSupportTicket: { count: async () => 0 },
    deviceFcmToken: {
      deleteMany: async () => ({ count: 1 }),
      upsert: async () => ({})
    },
    referral: {
      create: async ({ data }: any) => ({ id: 'ref-created-1', ...data })
    },
    coupon: {
      findUnique: async ({ where }: any) => {
        if (where.code === 'WELCOME10') {
          return { code: 'WELCOME10', discountPercent: 10, isActive: true, expiresAt: new Date(Date.now() + 86400000) };
        }
        return null;
      }
    },
    $transaction: async (cb: any) => {
      if (typeof cb === 'function') {
        return cb(mockPrisma);
      }
      return cb;
    }
  };

  beforeAll(async () => {
    app = buildApp(mockPrisma);
    await app.ready();

    customerToken1 = signJwt({ userId: 'cust-user-1', role: 'CUSTOMER' }, env.JWT_SECRET);
    customerToken2 = signJwt({ userId: 'cust-user-2', role: 'CUSTOMER' }, env.JWT_SECRET);
    workerToken1 = signJwt({ userId: 'worker-user-1', role: 'WORKER' }, env.JWT_SECRET);
    workerToken2 = signJwt({ userId: 'worker-user-2', role: 'WORKER' }, env.JWT_SECRET);
    adminToken = signJwt({ userId: 'admin-user-1', role: 'ADMIN' }, env.JWT_SECRET);
  });

  afterAll(async () => {
    await app.close();
  });

  // Issue 1: Warranty Claim Customer Ownership (IDOR)
  it('Issue 1: prevents customer 2 from claiming warranty on customer 1 booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/customer/warranty-claims',
      headers: { authorization: `Bearer ${customerToken2}` },
      payload: { bookingId: 'bk-cust1-completed', issueCategory: 'QUALITY_ISSUE', description: 'Issue rework needed' }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error?.code).toBe('FORBIDDEN');
  });

  // Issue 2: Admin Warranty RBAC
  it('Issue 2: rejects non-admin accessing admin warranty claims queue', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/warranty-claims',
      headers: { authorization: `Bearer ${customerToken1}` }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 3: Worker Warranty Rework RBAC & Assignment
  it('Issue 3: rejects unassigned worker attempting to complete rework on warranty claim', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/warranty-jobs/550e8400-e29b-41d4-a716-446655440020/complete',
      headers: { authorization: `Bearer ${workerToken2}` },
      payload: { resolutionNotes: 'Completed by wrong worker' }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error?.code).toBe('FORBIDDEN');
  });

  // Issue 4: Inventory Admin RBAC
  it('Issue 4: rejects worker accessing admin inventory dashboard', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/inventory/dashboard',
      headers: { authorization: `Bearer ${workerToken1}` }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 5: Attendance Admin RBAC
  it('Issue 5: rejects customer accessing admin attendance shifts', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/attendance/shifts',
      headers: { authorization: `Bearer ${customerToken1}` }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 6: Worker Attendance Check-In RBAC
  it('Issue 6: rejects customer attempting worker attendance check-in', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/attendance/check-in',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: { latitude: 28.6139, longitude: 77.2090 }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 7: Service Areas Admin RBAC
  it('Issue 7: rejects worker modifying service cities', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/service-cities',
      headers: { authorization: `Bearer ${workerToken1}` },
      payload: { name: 'Bengaluru', state: 'Karnataka' }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 9: Address Customer Role Guard
  it('Issue 9: rejects worker accessing customer address list', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/addresses',
      headers: { authorization: `Bearer ${workerToken1}` }
    });
    expect(res.statusCode).toBe(403);
  });

  // Issue 14: Worker Emergency SOS IDOR Guard
  it('Issue 14: rejects worker triggering SOS for booking not assigned to them', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/worker/sos',
      headers: { authorization: `Bearer ${workerToken2}` },
      payload: { bookingId: 'bk-cust1-completed', reason: 'EMERGENCY' }
    });
    expect(res.statusCode).toBe(403);
    expect(res.json().error?.code).toBe('FORBIDDEN');
  });

  // Issue 15: Booking Cancellation Guard
  it('Issue 15: rejects customer cancelling booking while work is in progress', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/550e8400-e29b-41d4-a716-446655440011/cancel',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: { reason: 'Changed mind' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('CANCELLATION_NOT_ALLOWED');
  });

  it('Issue 15b: rejects customer cancelling booking after worker has arrived on-site', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/550e8400-e29b-41d4-a716-446655440012/cancel',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: { reason: 'Changed mind' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('CANCELLATION_NOT_ALLOWED');
  });

  // Issue 16: Booking Reschedule Guard
  it('Issue 16: rejects customer rescheduling booking after worker has arrived on-site', async () => {
    const tomorrow = new Date(Date.now() + 86400000).toISOString();
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/550e8400-e29b-41d4-a716-446655440012/reschedule',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: { newScheduledDate: tomorrow, reason: 'Emergency' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('RESCHEDULE_NOT_ALLOWED');
  });

  // Issue 18: Referral Self-Referral Prevention
  it('Issue 18: rejects customer applying their own referral code', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/referrals/apply',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: { code: 'FKCUST1' }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('SELF_REFERRAL');
  });

  // Issue 20: Invalid Coupon Code Rejection
  it('Issue 20: rejects invalid coupon codes with explicit 400 error', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: {
        items: [{ serviceId: '550e8400-e29b-41d4-a716-446655440000', quantity: 1 }],
        addressId: '550e8400-e29b-41d4-a716-446655440001',
        couponCode: 'NONEXISTENT_CODE'
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error).toMatchObject({ code: 'COUPON_NOT_FOUND' });
  });

  // Issue 23: FCM Device Token Eviction on Logout
  it('Issue 23: evicts the FCM device token from the database on logout', async () => {
    const evicted: any[] = [];
    const original = mockPrisma.deviceFcmToken.deleteMany;
    mockPrisma.deviceFcmToken.deleteMany = async (args: any) => { evicted.push(args.where); return { count: 1 }; };
    try {
      const res = await app.inject({
        method: 'POST',
        url: '/api/v1/auth/logout',
        headers: { authorization: `Bearer ${customerToken1}` },
        payload: {}
      });
      expect(res.statusCode).toBe(200);
      expect(evicted).toContainEqual({ userId: 'cust-user-1' });
    } finally {
      mockPrisma.deviceFcmToken.deleteMany = original;
    }
  });

  // Issue 24: Customer Account Deletion Guard
  it('Issue 24: blocks customer account deletion when active non-terminal bookings exist', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: '/api/v1/profile',
      headers: { authorization: `Bearer ${customerToken1}` }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('ACTIVE_BOOKINGS_EXIST');
  });

  // Issue 25: Review Tag Sanitization & Array Bounding
  it('Issue 25: rejects reviews with excessive tags (>10 tags)', async () => {
    const excessiveTags = Array.from({ length: 15 }, (_, i) => `tag-${i}`);
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/550e8400-e29b-41d4-a716-446655440010/review',
      headers: { authorization: `Bearer ${customerToken1}` },
      payload: {
        rating: 5,
        tags: excessiveTags
      }
    });
    expect(res.statusCode).toBe(400);
    expect(res.json().error?.code).toBe('INVALID_INPUT');
  });
});
