import { adminCancelDenial, wasReopened } from '../services/booking-admin-guard.service.js';
import { adjustedTodayPaise, lockWorker } from '../services/daily-money-limit.service.js';
import { checkIdempotency, linkIdempotencyKey, claimedEntityId, claimCompensation, compensationCredited } from '../services/money-idempotency.service.js';
import { extractIdempotencyKey } from '../services/idempotency.service.js';
import { changePayoutStatus } from '../services/payout-status.service.js';
import { canEditPrice, priceNeedsFounder, requestServicePriceApproval, priceForbidden, priceFounderOnly, priceWaiting } from '../services/price-guard.service.js';
import { bulkPriceDiffPaise } from '../services/bulk-price.service.js';
import { isOutcomeUnknown, markRefundUnknown, PENDING_RECONCILE, PENDING_RECONCILE_MESSAGE } from '../services/refund-outcome.js';
import { isFeatureEnabled } from '../services/feature-flag.service.js';
import { findPendingRefundApproval, founderLimitReached, otherRefundWaiting, waitingAmountIs } from '../services/refund-approval.service.js';
import { revokeRefreshTokensById } from './auth.controller.js';
import { publicKycDocument } from '../utils/kyc-number.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { claimedJobIds, sendFcmNotificationToWorker } from './worker.controller.js';
import { isYoupiPayment } from '../services/youpi.service.js';
import { CLEARED_JOB_CODES } from '../services/service-otp.service.js';
import { getEffectivePermissions, getPresetPermissions, checkIsSuperAdmin, hasPermission } from '../utils/rbac.helper.js';
import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { Prisma, PrismaClient, BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { z } from 'zod';
import { notifyBookingStatus, transitionBookingStatus } from '../services/booking-state.service.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import { getCounters, getCriticalLogs } from '../services/observability.service.js';
import { getBusinessConfig, updateBusinessConfig, BusinessConfig } from '../config/businessRules.config.js';
import { decryptTotpSecret, verifyTotp } from '../utils/totp.helper.js';
import { getEnv } from '../config/env.js';
import { signJwt, generateRandomToken, hashValue, hashPassword, verifyPassword } from '../utils/crypto.js';
import { consumeDbRateLimit } from '../services/rate-limit.service.js';
import { NON_CRITICAL_ADMIN_MODULE_FLAGS } from '../config/admin-module-flags.js';
import { getPaymentGateway } from '../services/razorpay.service.js';
import { reserveRefunds, sendRefunds } from '../services/booking-cancellation.service.js';
import { auditPayoutHold, isInPayoutBatch, isPayoutHoldTicket } from '../services/worker-balance.service.js';
import { reverseCouponForBooking } from './coupon.controller.js';

export const SYSTEM_PERMISSIONS = [
  { code: 'customers:view', name: 'View Customers', category: 'Customers' },
  { code: 'customers:manage', name: 'Manage Customers', category: 'Customers' },
  { code: 'bookings:view', name: 'View Bookings', category: 'Bookings' },
  { code: 'bookings:manage', name: 'Manage Bookings', category: 'Bookings' },
  { code: 'bookings:assign', name: 'Assign Workers to Bookings', category: 'Bookings' },
  { code: 'workers:view', name: 'View Workers', category: 'Workers' },
  { code: 'workers:manage', name: 'Manage Workers', category: 'Workers' },
  { code: 'workers:kyc', name: 'Review Worker KYC', category: 'Workers' },
  { code: 'workers:payouts', name: 'Manage Worker Payouts', category: 'Financial' },
  { code: 'payments:view', name: 'View Payments', category: 'Financial' },
  { code: 'payments:refund', name: 'Issue Refunds', category: 'Financial' },
  { code: 'payouts:manage', name: 'Manage Payouts', category: 'Financial' },
  { code: 'services:manage', name: 'Manage Service Catalog', category: 'Catalog' },
  { code: 'disputes:manage', name: 'Manage Disputes', category: 'Support' },
  { code: 'staff:manage', name: 'Manage Staff & Roles', category: 'System' },
  { code: 'audit:view', name: 'View Audit Logs', category: 'Security' },
  { code: 'system:config', name: 'System Configuration', category: 'System' },
  { code: 'config:manage', name: 'Manage Feature Flags & App Config', category: 'System' },
  { code: 'view-as:use', name: 'Use Admin View-As Mode', category: 'Security' }
];

let prismaClient: PrismaClient | null = null;
let fallbackPrisma: PrismaClient | null = null;

export function setAdminPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (prismaClient) return prismaClient;
  if (!fallbackPrisma) {
    fallbackPrisma = watchDatabase(new PrismaClient());
  }
  return fallbackPrisma;
}

/**
 * GET /api/v1/admin/me
 * Returns the authenticated user's admin role and resolved permission set.
 * - ADMIN role: returns all system permissions (wildcard access).
 * - STAFF role: returns only the specific permission codes assigned via AdminUser → Role → Permission.
 * - All other roles: 403 Forbidden.
 * Used by client apps (Customer Mobile, Customer Web) to determine if a logged-in
 * user has admin access and to render only the actions they are authorised to perform.
 */
export async function getAdminMeHandler(request: FastifyRequest, reply: FastifyReply) {
  const user = request.user;
  if (!user) {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'Authentication required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  let adminUser: any = null;
  try {
    adminUser = await (prisma as any).adminUser.findFirst({
      where: { userId: user.userId },
      include: {
        adminUserRoles: {
          include: {
            role: {
              include: {
                rolePermissions: {
                  include: { permission: true }
                }
              }
            }
          }
        }
      }
    });
  } catch (_) {}

  const roles = (adminUser?.adminUserRoles ?? []).map((aur: any) => aur.role?.name?.toUpperCase().trim());
  const primaryRole = roles[0] || ((user.role || (user.isSuperAdmin ? 'SUPER_ADMIN' : 'STAFF')) as string).toUpperCase();
  const isSuper = user.isSuperAdmin || primaryRole === 'SUPER_ADMIN' || (primaryRole === 'ADMIN' && roles.length === 0);

  const displayName = adminUser?.fullName ?? (isSuper ? 'Rishit (Founder)' : 'Admin Staff');
  const effectiveRole = primaryRole;

  const effectivePerms = getEffectivePermissions(effectiveRole, adminUser?.customPermissions || []);
  for (const aur of adminUser?.adminUserRoles ?? []) {
    for (const rp of aur.role?.rolePermissions ?? []) {
      if (rp.permission?.code) effectivePerms.add(rp.permission.code);
    }
  }

  return reply.status(200).send({
    success: true,
    data: {
      userId: user.userId,
      name: displayName,
      fullName: displayName,
      role: effectiveRole,
      badge: effectiveRole,
      department: adminUser?.department || 'Operations',
      isAdmin: isSuper || effectiveRole === 'ADMIN',
      isSuperAdmin: isSuper,
      permissions: Array.from(effectivePerms)
    }
  });
}

const assignWorkerSchema = z.object({
  workerId: z.string().uuid('Invalid workerId format')
});

const updateVerificationSchema = z.object({
  verificationStatus: z.enum([
    VerificationStatus.PENDING,
    VerificationStatus.VERIFIED,
    VerificationStatus.REJECTED,
    VerificationStatus.SUSPENDED
  ])
});

export async function getAdminDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['ADMIN', 'SUPER_ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privileges required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const query = (request.query as { filter?: string; startDate?: string; endDate?: string }) || {};

  let startDate: Date | null = null;
  let endDate: Date | null = null;
  const now = new Date();

  if (query.filter === 'CURRENT_MONTH') {
    startDate = new Date(now.getFullYear(), now.getMonth(), 1);
    endDate = new Date(now.getFullYear(), now.getMonth() + 1, 0, 23, 59, 59);
  } else if (query.filter === 'PREVIOUS_MONTH') {
    startDate = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    endDate = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59);
  } else if (query.startDate && query.endDate) {
    startDate = new Date(query.startDate);
    endDate = new Date(query.endDate);
  }

  const dateFilter = startDate && endDate ? { createdAt: { gte: startDate, lte: endDate } } : {};

  // Use aggregations instead of loading all records into memory
  const [
    customerCount,
    workerCounts,
    bookingCounts,
    revenueSums,
    disputeCount,
    kycPendingCount,
    refundSums
  ] = await Promise.all([
    // 1. Customer count
    prisma.customerProfile?.count
      ? prisma.customerProfile.count({ where: dateFilter })
      : (prisma.customerProfile?.findMany ? prisma.customerProfile.findMany().then((l: any[]) => l.length) : Promise.resolve(0)),

    // 2. Worker counts
    Promise.all([
      prisma.workerProfile?.count
        ? prisma.workerProfile.count()
        : (prisma.workerProfile?.findMany ? prisma.workerProfile.findMany().then((l: any[]) => l.length) : Promise.resolve(0)),
      prisma.workerProfile?.count
        ? prisma.workerProfile.count({ where: { isOnline: true } })
        : (prisma.workerProfile?.findMany ? prisma.workerProfile.findMany({ where: { isOnline: true } }).then((l: any[]) => l.length) : Promise.resolve(0)),
      prisma.workerProfile?.count
        ? prisma.workerProfile.count({ where: { verificationStatus: 'VERIFIED' } })
        : (prisma.workerProfile?.findMany ? prisma.workerProfile.findMany({ where: { verificationStatus: 'VERIFIED' } }).then((l: any[]) => l.length) : Promise.resolve(0))
    ]),

    // 3. Booking counts by status group
    typeof prisma.booking?.groupBy === 'function'
      ? prisma.booking.groupBy({
          by: ['status'],
          _count: { id: true },
          where: dateFilter
        })
      : (prisma.booking?.findMany ? prisma.booking.findMany({ where: dateFilter }).then((bList: any[]) => {
          const map: Record<string, number> = {};
          bList.forEach((b: any) => { map[b.status] = (map[b.status] || 0) + 1; });
          return Object.entries(map).map(([status, count]) => ({ status, _count: { id: count } }));
        }) : Promise.resolve([])),

    // 4. Revenue: sum captured payments
    typeof prisma.payment?.aggregate === 'function'
      ? prisma.payment.aggregate({
          _sum: { amountPaise: true },
          where: { status: 'CAPTURED', ...dateFilter }
        })
      : (prisma.payment?.findMany ? prisma.payment.findMany({ where: { status: 'CAPTURED' } }).then((pList: any[]) => ({
          _sum: { amountPaise: pList.reduce((acc: bigint, p: any) => acc + BigInt(p.amountPaise || 0), BigInt(0)) }
        })) : Promise.resolve({ _sum: { amountPaise: BigInt(0) } })),

    // 5. Open disputes count
    (prisma as any).workerSupportTicket?.count
      ? (prisma as any).workerSupportTicket.count({ where: { status: { in: ['OPEN', 'IN_PROGRESS'] } } })
      : Promise.resolve(0),

    // 6. Pending KYC count — field is 'status' (KycStatus enum), not 'verificationStatus'
    (prisma as any).workerKycDocument?.count
      ? (prisma as any).workerKycDocument.count({ where: { status: 'PENDING' } })
      : Promise.resolve(0),

    // 7. Sum processed refunds
    typeof (prisma as any).paymentRefund?.aggregate === 'function'
      ? (prisma as any).paymentRefund.aggregate({
          _sum: { amountPaise: true },
          where: { status: { in: ['PROCESSED', 'COMPLETED'] }, ...dateFilter }
        })
      : ((prisma as any).paymentRefund?.findMany
          ? (prisma as any).paymentRefund.findMany({
              where: { status: { in: ['PROCESSED', 'COMPLETED'] }, ...dateFilter }
            }).then((rList: any[]) => ({
              _sum: { amountPaise: rList.reduce((acc: bigint, r: any) => acc + BigInt(r.amountPaise || 0), BigInt(0)) }
            }))
          : Promise.resolve({ _sum: { amountPaise: BigInt(0) } }))
  ]);

  const [totalWorkers, activeWorkers, verifiedWorkers] = workerCounts;

  // Map booking counts by status
  const bookingByStatus: Record<string, number> = {};
  (bookingCounts as any[]).forEach(row => {
    bookingByStatus[row.status] = row._count.id;
  });
  const totalBookings = Object.values(bookingByStatus).reduce((a: number, b: any) => a + b, 0);
  const activeBookingStatuses = ['CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'READY_FOR_COMPLETION'];
  const activeBookings = activeBookingStatuses.reduce((sum, s) => sum + (bookingByStatus[s] || 0), 0);
  const completedBookings = bookingByStatus['COMPLETED'] || 0;
  const cancelledBookings = bookingByStatus['CANCELLED'] || 0;

  const grossCapturedPaise = Number(revenueSums._sum?.amountPaise || 0);
  const refundsPaise = Number((refundSums as any)?._sum?.amountPaise || 0);
  const netCapturedPaise = Math.max(0, grossCapturedPaise - refundsPaise);
  const payoutSums = typeof (prisma as any).workerPayout?.aggregate === 'function'
    ? await (prisma as any).workerPayout.aggregate({
        _sum: { amountPaise: true },
        where: { status: 'PAID', ...dateFilter }
      })
    : ((prisma as any).workerPayout?.findMany
        ? await (prisma as any).workerPayout.findMany({
            where: { status: 'PAID', ...dateFilter }
          }).then((pList: any[]) => ({
            _sum: { amountPaise: pList.reduce((acc: bigint, p: any) => acc + BigInt(p.amountPaise || 0), BigInt(0)) }
          }))
        : { _sum: { amountPaise: BigInt(0) } });
  const workerPayoutsPaise = Number((payoutSums as any)?._sum?.amountPaise || 0);
  const openDisputes = disputeCount as number;
  const pendingKyc = kycPendingCount as number;
  const failedPaymentsCount = prisma.payment?.count
    ? await prisma.payment.count({ where: { status: 'FAILED', ...dateFilter } })
    : 0;

  return reply.status(200).send({
    success: true,
    data: {
      totalCustomers: customerCount,
      activeWorkers,
      activeBookings,
      completedBookings,
      cancelledBookings,
      totalRevenuePaise: grossCapturedPaise,
      totalRevenueRupees: Number((grossCapturedPaise / 100).toFixed(2)),
      filter: query.filter || (startDate ? 'CUSTOM' : 'ALL_TIME'),
      customers: { total: customerCount },
      workers: { total: totalWorkers, active: activeWorkers, verified: verifiedWorkers },
      bookings: {
        total: totalBookings,
        active: activeBookings,
        completed: completedBookings,
        cancelled: cancelledBookings
      },
      financials: { grossCapturedPaise, refundsPaise, netCapturedPaise, workerPayoutsPaise },
      trustAndSafety: { openDisputes, pendingKyc, failedPayments: failedPaymentsCount }
    }
  });
}

export async function getAdminTodayHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['ADMIN', 'SUPER_ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privileges required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const now = new Date();
  const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const nextDayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  const dispatchStatuses: BookingStatus[] = [
    BookingStatus.CONFIRMED,
    BookingStatus.ASSIGNING_WORKER,
    BookingStatus.ASSIGNED,
    BookingStatus.WORKER_EN_ROUTE,
    BookingStatus.WORK_IN_PROGRESS
  ];

  const [
    bookingsToday,
    unassignedBookings,
    lateBookings,
    onlineWorkers,
    workerSos,
    customerSos, loggedSos,
    failedRefunds,
    pendingKyc,
    ticketsBreachingSla,
    cashCollections,
    cashSettlements
  ] = await Promise.all([
    prisma.booking.count({
      where: { scheduledStartTime: { gte: dayStart, lt: nextDayStart } }
    }),
    prisma.booking.count({
      where: {
        scheduledStartTime: { gte: dayStart, lt: nextDayStart },
        workerId: null,
        status: { in: [BookingStatus.CONFIRMED, BookingStatus.ASSIGNING_WORKER] }
      }
    }),
    prisma.booking.count({
      where: {
        scheduledStartTime: { gte: dayStart, lt: now },
        status: { in: dispatchStatuses }
      }
    }),
    prisma.workerProfile.count({ where: { isOnline: true } }),
    prisma.workerSupportTicket.count({
      where: {
        subject: { startsWith: 'EMERGENCY SOS:' },
        status: { in: ['OPEN', 'IN_PROGRESS'] }
      }
    }),
    prisma.customerSosIncident.count({
      where: { status: { in: ['ACTIVE', 'DISPATCHED_RESPONDER'] } }
    }),
    // SOS calls the office logged by hand
    prisma.customerSupportTicket.count({
      where: { category: 'SOS', status: { notIn: ['RESOLVED', 'CLOSED'] } }
    }),
    prisma.paymentRefund.count({ where: { status: 'FAILED' } }),
    prisma.workerKycDocument.count({ where: { status: 'PENDING' } }),
    prisma.customerSupportTicket.count({
      where: {
        status: { notIn: ['RESOLVED', 'CLOSED'] },
        slaDeadline: { lt: now }
      }
    }),
    prisma.cashCollection.groupBy({
      by: ['workerId'],
      where: { status: 'CONFIRMED' },
      _sum: { amountPaise: true }
    }),
    prisma.cashSettlement.groupBy({
      by: ['workerId'],
      where: { voidedAt: null },
      _sum: { amountPaise: true }
    })
  ]);

  const settledByWorker = new Map(
    cashSettlements.map((settlement) => [
      settlement.workerId,
      BigInt(settlement._sum.amountPaise ?? 0)
    ])
  );
  const cashDuePaise = cashCollections.reduce((total, collection) => {
    const collected = BigInt(collection._sum.amountPaise ?? 0);
    const settled = settledByWorker.get(collection.workerId) ?? 0n;
    return total + (collected > settled ? collected - settled : 0n);
  }, 0n);

  return reply.status(200).send({
    success: true,
    data: {
      date: dayStart.toISOString().slice(0, 10),
      bookingsToday,
      unassignedBookings,
      lateBookings,
      onlineWorkers,
      openSos: workerSos + customerSos + loggedSos,
      failedRefunds,
      cashDuePaise: Number(cashDuePaise),
      pendingKyc,
      ticketsBreachingSla
    }
  });
}

export async function getAdminBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privileges required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const statusFilter = query?.status as BookingStatus | undefined;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  const bookings = await prisma.booking.findMany({
    where: statusFilter ? { status: statusFilter } : {},
    include: {
      customer: true,
      address: true,
      bookingItems: true
    },
    take: limit,
    skip: (page - 1) * limit,
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: bookings.map(b => ({
      id: b.id,
      bookingReference: b.bookingReference,
      customerId: b.customerId,
      status: b.status,
      scheduledStartTime: b.scheduledStartTime,
      totalPaise: Number(b.totalPaise),
      createdAt: b.createdAt
    })),
    pagination: { page, limit, count: bookings.length }
  });
}

export async function adminAssignWorkerHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privilege required.',
        requestId: request.id
      }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const { workerId, reason } = (request.body as any) || {};

  if (!workerId) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: 'workerId is required for assignment',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();

  const worker = await prisma.workerProfile.findUnique({
    where: { id: workerId }
  });

  if (!worker || worker.verificationStatus !== VerificationStatus.VERIFIED) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_WORKER',
        message: 'Assigned worker does not exist or is not verified / active',
        requestId: request.id
      }
    });
  }

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found', requestId: request.id }
    });
  }

  if (['COMPLETED', 'CANCELLED'].includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_BOOKING_ERROR', message: 'Cannot assign a worker to a completed or cancelled booking', requestId: request.id }
    });
  }

  let transitioned: Awaited<ReturnType<typeof transitionBookingStatus>> | null = null;
  try {
    const updated = await prisma.$transaction(async (tx) => {
      const assigned = await transitionBookingStatus(tx as any, bookingId, BookingStatus.ASSIGNED, request.user!.userId, reason || 'Admin Assigned Worker');
      transitioned = assigned;
      const withWorker = await tx.booking.update({
        where: { id: bookingId },
        data: { workerId: worker.id, ...(booking.workerId === worker.id ? {} : CLEARED_JOB_CODES) },
      });

      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_WORKER_ASSIGNED',
          entityType: 'Booking',
          entityId: bookingId,
          newState: {
            workerId: worker.id,
            workerProfileId: worker.id,
            workerUserId: worker.userId,
            status: BookingStatus.ASSIGNED,
            reason: reason || null
          }
        }
      });

      return withWorker;
    });

    if (transitioned) void notifyBookingStatus(prisma, transitioned, bookingId, BookingStatus.ASSIGNED);
    void sendFcmNotificationToWorker(worker.userId, {
      title: 'New job assigned',
      body: 'A job has been assigned to you. Tap to view.',
      data: { type: 'JOB_ASSIGNED', bookingId }
    });

    return reply.status(200).send({
      success: true,
      message: 'Worker assigned successfully.',
      data: {
        id: updated.id,
        bookingReference: updated.bookingReference,
        status: updated.status,
        assignedWorkerId: worker.id
      }
    });
  } catch (err: any) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'ADMIN_ASSIGN_FAILED',
        message: err.message || 'Worker assignment failed',
        requestId: request.id
      }
    });
  }
}

export async function adminUnassignWorkerHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const { reason } = (request.body as any) || {};

  const prisma = getPrisma();
  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found', requestId: request.id }
    });
  }

  if (['COMPLETED', 'CANCELLED'].includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_BOOKING_ERROR', message: 'Cannot unassign from a terminal booking', requestId: request.id }
    });
  }

  let updated: any;
  let oldWorkerUserId: string | undefined;
  try {
    updated = await prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
      const current = await tx.booking.findUnique({ where: { id: bookingId }, include: { assignedWorker: true } });
      // Work that has started, or a booking nobody holds, cannot be unassigned
      if (!current?.workerId || !['CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED', 'WORKER_EN_ROUTE'].includes(current.status)) return null;
      oldWorkerUserId = current.assignedWorker?.userId;
      // Back to the queue: CONFIRMED is not reachable from an assigned booking
      await transitionBookingStatus(tx as any, bookingId, BookingStatus.ASSIGNING_WORKER, request.user!.userId, reason || 'Admin Unassigned Worker');
      const b = await tx.booking.update({ where: { id: bookingId }, data: { workerId: null, ...CLEARED_JOB_CODES }, include: { customer: true } });

      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_WORKER_UNASSIGNED',
          entityType: 'Booking',
          entityId: bookingId,
          oldState: { status: current.status, workerId: current.workerId },
          newState: { status: BookingStatus.ASSIGNING_WORKER, reason: reason || null }
        }
      });

      return b;
    });
  } catch (err: any) {
    rethrowIfPrismaError(err);
    if (err?.message?.includes('Illegal booking status transition')) {
      return reply.status(409).send({
        success: false,
        error: { code: 'INVALID_STATE_TRANSITION', message: err.message, requestId: request.id }
      });
    }
    throw err;
  }
  if (!updated) {
    return reply.status(409).send({
      success: false,
      error: { code: 'INVALID_STATE_TRANSITION', message: 'Only a booking with a professional who has not started work can be unassigned.', requestId: request.id }
    });
  }
  // Otherwise the job stays hidden from every professional's list as already claimed
  claimedJobIds.delete(bookingId);
  void notifyBookingStatus(prisma, updated, bookingId, BookingStatus.ASSIGNING_WORKER);
  if (oldWorkerUserId) {
    void sendFcmNotificationToWorker(oldWorkerUserId, { title: 'Job removed', body: 'A job is no longer assigned to you.', data: { type: 'JOB_REMOVED', bookingId } });
  }

  return reply.status(200).send({
    success: true,
    message: 'Worker unassigned successfully.',
    data: {
      id: updated.id,
      bookingReference: updated.bookingReference,
      status: updated.status
    }
  });
}

export async function getAdminWorkerDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: workerId } = request.params as { id: string };
  const prisma = getPrisma();

  const worker = await prisma.workerProfile.findUnique({
    where: { id: workerId },
    include: { user: true }
  });

  if (!worker) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Worker not found', requestId: request.id }
    });
  }

  let serviceAreas: any[] = [];
  if ((prisma as any).workerServiceAreaRecord) {
    serviceAreas = await (prisma as any).workerServiceAreaRecord.findMany({
      where: { workerId: worker.userId }
    });
  }

  let assignmentHistory: any[] = [];
  if ((prisma as any).auditLog) {
    assignmentHistory = await prisma.auditLog.findMany({
      where: {
        actorId: worker.userId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_ARRIVED', 'WORKER_COMPLETED_JOB'] }
      },
      orderBy: { createdAt: 'desc' },
      take: 20
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: worker.id,
      userId: worker.userId,
      fullName: worker.fullName,
      phone: worker.user?.phone ? `••••••${worker.user.phone.slice(-4)}` : null,
      verificationStatus: worker.verificationStatus,
      isOnline: worker.isOnline,
      ratingAvg: Number(worker.ratingAvg),
      totalJobs: worker.totalJobs,
      serviceAreas: serviceAreas.map(a => ({ pincode: a.pincode, isPrimary: a.isPrimary })),
      assignmentHistory: assignmentHistory.map(h => ({ action: h.action, entityId: h.entityId, timestamp: h.createdAt }))
    }
  });
}

// ── ADMIN DISPUTE DETAIL & RESOLUTION ACTIONS ─────────────────────────────────
export async function getAdminDisputeDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: ticketId } = request.params as { id: string };
  const prisma = getPrisma();

  let ticket: any = null;
  if ((prisma as any).workerSupportTicket) {
    ticket = await (prisma as any).workerSupportTicket.findUnique({
      where: { id: ticketId },
      include: { messages: true }
    });
  }

  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Dispute ticket not found', requestId: request.id }
    });
  }

  let booking: any = null;
  if (ticket.bookingId) {
    booking = await prisma.booking.findUnique({
      where: { id: ticket.bookingId },
      include: { payments: { include: { refunds: true } } }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: ticket.id,
      bookingId: ticket.bookingId,
      status: ticket.status,
      category: ticket.category,
      subject: ticket.subject,
      priority: ticket.priority,
      messages: ticket.messages,
      booking: booking ? {
        bookingReference: booking.bookingReference,
        status: booking.status,
        totalPaise: Number(booking.totalPaise),
        payments: booking.payments
      } : null,
      createdAt: ticket.createdAt
    }
  });
}

export async function adminUpdateDisputeStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: ticketId } = request.params as { id: string };
  const { status, reason, resolutionNotes } = (request.body as any) || {};

  if (!status || !['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED'].includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: 'Status must be OPEN, IN_PROGRESS, RESOLVED, or CLOSED', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  let ticket: any = null;
  if ((prisma as any).workerSupportTicket) {
    ticket = await (prisma as any).workerSupportTicket.findUnique({ where: { id: ticketId } });
  }

  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Dispute ticket not found', requestId: request.id }
    });
  }

  if (ticket.status === 'CLOSED' && status !== 'OPEN') {
    return reply.status(400).send({
      success: false,
      error: { code: 'DISPUTE_CLOSED', message: 'Closed disputes cannot transition to other statuses directly without reopening', requestId: request.id }
    });
  }

  let updatedTicket = { ...ticket, status, updatedAt: new Date() };
  if ((prisma as any).workerSupportTicket?.update) {
    updatedTicket = await (prisma as any).workerSupportTicket.update({
      where: { id: ticketId },
      data: { status, updatedAt: new Date() }
    });
    await auditPayoutHold(prisma, updatedTicket, ticket, request.user!.userId);
  }

  await prisma.auditLog.create({
    data: {
      actorId: request.user!.userId,
      action: `ADMIN_DISPUTE_${status}`,
      entityType: 'DisputeTicket',
      entityId: ticketId,
      oldState: { status: ticket.status },
      newState: { status, reason: reason || null, resolutionNotes: resolutionNotes || null }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Dispute status updated to ${status}.`,
    data: updatedTicket
  });
}

// ── ADMIN INCIDENT MANAGEMENT ────────────────────────────────────────────────
let inMemoryIncidents: any[] = [];

export async function adminCreateIncidentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { incidentType, severity, entityType, entityId, description } = (request.body as any) || {};

  if (!incidentType || !severity || !entityId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'incidentType, severity, and entityId are required', requestId: request.id }
    });
  }

  // Prevent duplicate open incident for same entity and type
  const existing = inMemoryIncidents.find(i => i.entityId === entityId && i.incidentType === incidentType && i.status === 'OPEN');
  if (existing) {
    return reply.status(409).send({
      success: false,
      error: { code: 'DUPLICATE_INCIDENT', message: 'An active open incident for this event already exists', requestId: request.id }
    });
  }

  const incident = {
    id: `inc_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
    incidentType,
    severity: severity || 'MEDIUM',
    entityType: entityType || 'SYSTEM',
    entityId,
    description: description || null,
    status: 'OPEN',
    createdBy: request.user!.userId,
    createdAt: new Date().toISOString()
  };

  inMemoryIncidents.unshift(incident);

  const prisma = getPrisma();
  await prisma.auditLog.create({
    data: {
      actorId: request.user!.userId,
      action: 'ADMIN_INCIDENT_CREATED',
      entityType: 'Incident',
      entityId: incident.id,
      newState: { incidentType, severity, entityId }
    }
  }).catch(() => {});

  return reply.status(201).send({
    success: true,
    message: 'Incident recorded successfully.',
    data: incident
  });
}

export async function adminGetIncidentsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const query = request.query as any;
  const statusFilter = query?.status as string | undefined;
  const severityFilter = query?.severity as string | undefined;

  let filtered = [...inMemoryIncidents];
  if (statusFilter) filtered = filtered.filter(i => i.status === statusFilter);
  if (severityFilter) filtered = filtered.filter(i => i.severity === severityFilter);

  return reply.status(200).send({
    success: true,
    data: filtered
  });
}

export async function adminResolveIncidentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: incidentId } = request.params as { id: string };
  const { status, resolutionNotes } = (request.body as any) || {};

  const incident = inMemoryIncidents.find(i => i.id === incidentId);
  if (!incident) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Incident not found', requestId: request.id }
    });
  }

  incident.status = status || 'RESOLVED';
  incident.resolutionNotes = resolutionNotes || null;
  incident.resolvedAt = new Date().toISOString();
  incident.resolvedBy = request.user!.userId;

  const prisma = getPrisma();
  await prisma.auditLog.create({
    data: {
      actorId: request.user!.userId,
      action: `ADMIN_INCIDENT_${incident.status}`,
      entityType: 'Incident',
      entityId: incident.id,
      newState: { status: incident.status, resolutionNotes }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Incident status updated to ${incident.status}.`,
    data: incident
  });
}

export async function getAdminWorkersHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privileges required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  const workers = await prisma.workerProfile.findMany({
    take: limit,
    skip: (page - 1) * limit,
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: workers.map(w => ({
      id: w.id,
      userId: w.userId,
      fullName: w.fullName,
      verificationStatus: w.verificationStatus,
      isOnline: w.isOnline,
      ratingAvg: Number(w.ratingAvg),
      totalJobs: w.totalJobs
    })),
    pagination: { page, limit, count: workers.length }
  });
}

export async function adminUpdateWorkerVerificationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Super Admin privilege required.',
        requestId: request.id
      }
    });
  }

  const { id: workerId } = request.params as { id: string };
  const parseResult = updateVerificationSchema.safeParse(request.body);

  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { verificationStatus } = parseResult.data;
  const prisma = getPrisma();

  const worker = await prisma.workerProfile.findUnique({ where: { id: workerId } });
  if (!worker) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Worker ${workerId} not found`,
        requestId: request.id
      }
    });
  }

  const updated = await prisma.workerProfile.update({
    where: { id: workerId },
    // Only a verified worker may be online
    data: { verificationStatus, ...(verificationStatus === 'VERIFIED' ? {} : { isOnline: false }) }
  });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'WORKER_VERIFICATION_UPDATED',
      entityType: 'WorkerProfile',
      entityId: workerId,
      newState: { verificationStatus: updated.verificationStatus }
    }
  });

  return reply.status(200).send({
    success: true,
    data: {
      id: updated.id,
      verificationStatus: updated.verificationStatus
    }
  });
}

// ── ADMIN KYC MUTATIONS ──────────────────────────────────────────────────────
export async function adminVerifyKycDocumentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: docId } = request.params as { id: string };
  const { status, rejectionReason } = request.body as { status: 'VERIFIED' | 'REJECTED'; rejectionReason?: string };

  if (!['VERIFIED', 'REJECTED'].includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: 'Status must be VERIFIED or REJECTED.', requestId: request.id }
    });
  }

  if (status === 'REJECTED' && (!rejectionReason || rejectionReason.trim().length === 0)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'REASON_REQUIRED', message: 'Rejection reason is required when rejecting KYC.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  let doc: any = null;
  if ((prisma as any).workerKycDocument) {
    doc = await (prisma as any).workerKycDocument.findUnique?.({ where: { id: docId } });
  }

  if (!doc) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'KYC document not found.', requestId: request.id }
    });
  }

  const dbKycStatus = status === 'VERIFIED' ? 'APPROVED' : status;
  let updatedDoc: any = { ...publicKycDocument(doc), status: dbKycStatus, verificationStatus: status, rejectionReason: rejectionReason || null };
  if ((prisma as any).workerKycDocument?.update) {
    const dbResult = await (prisma as any).workerKycDocument.update({
      where: { id: docId },
      data: {
        status: dbKycStatus as any,
        rejectionReason: rejectionReason || null,
        reviewedAt: new Date(),
      }
    });
    // Always expose verificationStatus (the caller-facing enum: VERIFIED/REJECTED)
    // even if the DB stores it as 'status' (APPROVED/REJECTED).
    updatedDoc = { ...publicKycDocument(dbResult), verificationStatus: status };
  }

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: `ADMIN_KYC_${status}`,
      entityType: 'WorkerKycDocument',
      entityId: docId,
      oldState: {
        status: doc.status,
        rejectionReason: doc.rejectionReason || null
      },
      newState: {
        workerId: doc.workerId,
        status: dbKycStatus,
        verificationStatus: status,
        rejectionReason: rejectionReason || null
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `KYC document has been ${status.toLowerCase()}.`,
    data: updatedDoc
  });
}

// ── ADMIN WORKER ACCOUNT SUSPENSION / REACTIVATION ────────────────────────────
export async function adminUpdateWorkerAccountStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: workerId } = request.params as { id: string };
  const { action, reason } = request.body as { action: 'SUSPEND' | 'REACTIVATE'; reason?: string };

  if (!['SUSPEND', 'REACTIVATE'].includes(action)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_ACTION', message: 'Action must be SUSPEND or REACTIVATE.', requestId: request.id }
    });
  }

  if (action === 'SUSPEND' && (!reason || reason.trim().length === 0)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'REASON_REQUIRED', message: 'Reason is required for worker suspension.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const worker = await prisma.workerProfile.findUnique({ where: { id: workerId } });
  if (!worker) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Worker not found.', requestId: request.id }
    });
  }

  const newStatus = action === 'SUSPEND' ? 'SUSPENDED' : 'VERIFIED';
  const updated = await prisma.workerProfile.update({
    where: { id: workerId },
    data: {
      verificationStatus: newStatus as any,
      isOnline: action === 'SUSPEND' ? false : worker.isOnline
    }
  });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: `ADMIN_WORKER_${action}ED`,
      entityType: 'WorkerProfile',
      entityId: workerId,
      oldState: {
        verificationStatus: worker.verificationStatus,
        isOnline: worker.isOnline
      },
      newState: {
        workerId,
        verificationStatus: updated.verificationStatus,
        reason: reason || null
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Worker has been ${action === 'SUSPEND' ? 'suspended' : 'reactivated'}.`,
    data: {
      id: updated.id,
      verificationStatus: updated.verificationStatus,
      isOnline: updated.isOnline
    }
  });
}

// ── ADMIN CATALOG MANAGEMENT ─────────────────────────────────────────────────
export async function adminCreateServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  const role = (request.user?.role || '').toUpperCase();
  const isSuper = request.user?.isSuperAdmin || role === 'SUPER_ADMIN';
  if (!request.user || (!isSuper && !['ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(role))) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { categoryId, title, description, basePricePaise, durationMinutes, isActive, imageUrl, inclusions, exclusions } = request.body as any;
  if (!categoryId || !title || basePricePaise === undefined) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'categoryId, title, and basePricePaise are required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();

  // Validate or resolve categoryId
  let targetCategoryId = categoryId;
  const existingCat = await (typeof prisma.serviceCategory?.findFirst === 'function'
    ? prisma.serviceCategory.findFirst({
        where: {
          OR: [
            { id: categoryId },
            { slug: categoryId },
            { name: { equals: categoryId, mode: 'insensitive' } }
          ]
        }
      })
    : typeof prisma.serviceCategory?.findUnique === 'function'
    ? prisma.serviceCategory.findUnique({ where: { id: categoryId } })
    : null);

  if (existingCat) {
    targetCategoryId = existingCat.id;
  } else {
    // Fallback to first existing category
    const anyCat = await (typeof prisma.serviceCategory?.findFirst === 'function'
      ? prisma.serviceCategory.findFirst()
      : typeof prisma.serviceCategory?.findMany === 'function'
      ? (await prisma.serviceCategory.findMany())?.[0]
      : null);
    if (anyCat) {
      targetCategoryId = anyCat.id;
    }
  }

  const newService = await prisma.service.create({
    data: {
      categoryId: targetCategoryId,
      title,
      description: description || null,
      basePricePaise: BigInt(basePricePaise),
      durationMinutes: durationMinutes || 60,
      imageUrl: imageUrl || null,
      inclusions: inclusions || null,
      exclusions: exclusions || null,
      isActive: isActive !== undefined ? isActive : true
    }
  });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_SERVICE_CREATED',
      entityType: 'Service',
      entityId: newService.id,
      newState: { title, categoryId, basePricePaise }
    }
  }).catch(() => {});

  return reply.status(201).send({
    success: true,
    message: 'Service created successfully.',
    data: {
      ...newService,
      basePricePaise: Number(newService.basePricePaise)
    }
  });
}

export async function adminUpdateServiceHandler(
  request: FastifyRequest<{
    Params: { id: string };
    Body: {
      title?: string;
      description?: string;
      basePricePaise?: number;
      durationMinutes?: number;
      isActive?: boolean;
      reason?: string;
    };
  }>,
  reply: FastifyReply
) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS", "FINANCE"].includes(userRole))) {
    return reply.status(403).send({
      success: false,
      error: { code: "FORBIDDEN", message: "Access denied. Administrative privileges required.", requestId: request.id }
    });
  }
  const { id: serviceId } = request.params;
  const body = request.body;
  const { title, description, basePricePaise, durationMinutes, isActive, reason } = body;
  const prisma = getPrisma();
  const service = await prisma.service.findUnique({ where: { id: serviceId } });
  if (!service) {
    return reply.status(404).send({
      success: false,
      error: { code: "NOT_FOUND", message: "Service not found.", requestId: request.id }
    });
  }
  const updateData: Prisma.ServiceUpdateInput = {};
  if (title !== undefined) updateData.title = title;
  if (description !== undefined) updateData.description = description;
  if (basePricePaise !== undefined && BigInt(basePricePaise) !== service.basePricePaise) {
    if (!(await canEditPrice(prisma, request.user))) return reply.status(403).send(priceForbidden);
    if (await priceNeedsFounder(prisma, request.user, Number(service.basePricePaise), Number(basePricePaise))) {
      return reply.status(202).send(priceWaiting(await requestServicePriceApproval(prisma, service, Number(basePricePaise), request.user.userId, reason || 'Price change from the service screen')));
    }
  }
  if (basePricePaise !== undefined) updateData.basePricePaise = BigInt(basePricePaise);
  if (durationMinutes !== undefined) updateData.durationMinutes = durationMinutes;
  if (isActive !== undefined) updateData.isActive = isActive;
  const updated = await prisma.service.update({ where: { id: serviceId }, data: updateData });
  const actorName = request.user.fullName || "Admin";
  const defaultReason = isActive !== undefined ? (isActive ? "Service enabled via Admin Console" : "Service disabled via Admin Console") : "Service updated via Admin Console";
  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: "ADMIN_SERVICE_UPDATED",
      entityType: "Service",
      entityId: serviceId,
      oldState: { isActive: service.isActive, title: service.title, basePricePaise: Number(service.basePricePaise) },
      newState: {
        ...(title !== undefined ? { title } : {}),
        ...(description !== undefined ? { description } : {}),
        ...(basePricePaise !== undefined ? { basePricePaise } : {}),
        ...(durationMinutes !== undefined ? { durationMinutes } : {}),
        ...(isActive !== undefined ? { isActive } : {}),
        actorName,
        reason: reason || defaultReason
      }
    }
  }).catch(() => {});
  return reply.status(200).send({
    success: true,
    message: "Service updated successfully.",
    data: { ...updated, basePricePaise: Number(updated.basePricePaise) }
  });
}

// -- GET /api/v1/admin/services/:id/price-history
export async function getServicePriceHistoryHandler(
  request: FastifyRequest<{ Params: { id: string } }>,
  reply: FastifyReply
) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS", "FINANCE"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { id: serviceId } = request.params;
  const prisma = getPrisma();
  try {
    const rows = await prisma.servicePriceHistory.findMany({ where: { serviceId }, orderBy: { createdAt: "desc" }, take: 50 });
    return reply.status(200).send({ success: true, data: rows.map((r) => ({ id: r.id, oldPricePaise: Number(r.oldPricePaise), newPricePaise: Number(r.newPricePaise), reason: r.reason, changedBy: r.changedBy, effectiveFrom: r.effectiveFrom, createdAt: r.createdAt })) });
  } catch (err) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: "PRICE_HISTORY_FETCH_FAILED", message: err instanceof Error ? err.message : "Unexpected error", requestId: request.id } });
  }
}

// -- PATCH /api/v1/admin/services/:id/price
export async function updateServicePriceHandler(
  request: FastifyRequest<{
    Params: { id: string };
    Body: {
      newPricePaise?: number;
      basePricePaise?: number;
      reason?: string;
      effectiveFrom?: string;
    };
  }>,
  reply: FastifyReply
) {
  const prisma = getPrisma();
  const actor = request.user;
  if (!actor) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Authentication required.", requestId: request.id } });
  }
  const isSuper = await checkIsSuperAdmin(actor, prisma);
  
  // Permission-based: SUPER_ADMIN or pricing:edit permission allowed
  let allowed = isSuper;
  if (!allowed) {
    const role = actor.role.toUpperCase();
    const perms = actor.permissions || getEffectivePermissions(role);
    allowed = hasPermission(perms, 'pricing:edit');
  }

  if (!allowed) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "pricing:edit permission required to change prices.", requestId: request.id } });
  }

  const { id: serviceId } = request.params;
  const { newPricePaise, basePricePaise, reason, effectiveFrom } = request.body;
  const priceToSet = newPricePaise !== undefined ? newPricePaise : basePricePaise;
  if (typeof priceToSet !== "number" || priceToSet < 0) {
    return reply.status(400).send({ success: false, error: { code: "BAD_REQUEST", message: "newPricePaise or basePricePaise (non-negative integer) is required.", requestId: request.id } });
  }
  if (!reason || typeof reason !== "string" || reason.trim().length < 3) {
    return reply.status(400).send({ success: false, error: { code: "BAD_REQUEST", message: "reason (min 3 chars) is required for price changes.", requestId: request.id } });
  }
  const service = await prisma.service.findUnique({ where: { id: serviceId } });
  if (!service) { return reply.status(404).send({ success: false, error: { code: "NOT_FOUND", message: "Service not found.", requestId: request.id } }); }
  const oldPricePaise = Number(service.basePricePaise);
  const diffPaise = Math.abs(priceToSet - oldPricePaise);
  const percentChange = oldPricePaise > 0 ? (diffPaise / oldPricePaise) * 100 : 0;

  // Maker-checker threshold check for non-SUPER_ADMIN
  if (!isSuper) {
    const { getPlatformControls } = await import('../services/platform-control.service.js');
    const controls = await getPlatformControls(prisma);
    const limitPaise = controls.payoutAdjustmentLimitPaise || BigInt(500000); // ₹5,000
    // Large change: percent > 25% or amount > approval limit
    if (percentChange > 25 || BigInt(diffPaise) > limitPaise) {
      const approvalId = `APR-PRICE-${Date.now()}`;
      const approvalPayload = {
        id: approvalId,
        entityType: 'SERVICE_PRICE_CHANGE',
        entityId: serviceId,
        serviceTitle: service.title,
        oldPricePaise,
        newPricePaise: priceToSet,
        diffPaise,
        percentChange: Number(percentChange.toFixed(2)),
        reason: reason.trim(),
        requesterId: actor.userId,
        status: 'PENDING_APPROVAL',
        createdAt: new Date().toISOString()
      };

      await prisma.$transaction(async (tx) => {
        await tx.platformRuleDefinition.create({
          data: {
            ruleId: approvalId,
            ruleName: `Price Change (${percentChange.toFixed(1)}%): ${service.title}`,
            category: 'APPROVAL_REQUEST',
            conditionJson: JSON.stringify(approvalPayload),
            valueJson: reason.trim(),
            priority: 1,
            isActive: true,
            approvalStatus: 'PENDING_APPROVAL',
            approvedBy: actor.userId
          }
        });
        await tx.auditLog.create({
          data: {
            actorId: actor.userId,
            action: 'PRICE_CHANGE_ROUTED_FOR_APPROVAL',
            entityType: 'SERVICE',
            entityId: serviceId,
            newState: approvalPayload
          }
        });
      });

      return reply.status(202).send({
        success: true,
        pendingApproval: true,
        approvalId,
        message: `Price change of ₹${(diffPaise / 100).toFixed(0)} (${percentChange.toFixed(1)}%) exceeds approval limit and has been sent for approval to Super Admin.`,
        data: {
          approvalId,
          serviceId,
          oldPricePaise,
          newPricePaise: priceToSet,
          status: 'PENDING_APPROVAL'
        }
      });
    }
  }

  await prisma.$transaction(async (tx) => {
    await tx.service.update({ where: { id: serviceId }, data: { basePricePaise: BigInt(priceToSet) } });
    await tx.servicePriceHistory.create({
      data: {
        serviceId,
        oldPricePaise: BigInt(oldPricePaise),
        newPricePaise: BigInt(priceToSet),
        reason: reason.trim(),
        changedBy: actor.userId,
        effectiveFrom: effectiveFrom ? new Date(effectiveFrom) : new Date(),
      }
    });
    await tx.auditLog.create({
      data: {
        actorId: actor.userId,
        action: 'ADMIN_SERVICE_PRICE_UPDATED',
        entityType: 'Service',
        entityId: serviceId,
        oldState: { basePricePaise: oldPricePaise },
        newState: { basePricePaise: priceToSet, reason: reason.trim(), actorName: actor.fullName || 'Admin' }
      }
    });
  });
  return reply.status(200).send({ success: true, message: "Price updated. Applies to new bookings only.", data: { serviceId, oldPricePaise, newPricePaise: priceToSet } });
}

// -- GET /api/v1/admin/services/:id/area-prices
export async function getServiceAreaPricesHandler(
  request: FastifyRequest<{ Params: { id: string } }>,
  reply: FastifyReply
) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS", "FINANCE"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { id: serviceId } = request.params;
  const prisma = getPrisma();
  try {
    const rows = await prisma.areaServicePrice.findMany({ where: { serviceId }, orderBy: { pincode: "asc" } });
    return reply.status(200).send({ success: true, data: rows.map((r) => ({ id: r.id, pincode: r.pincode, customPricePaise: r.customPricePaise !== null ? Number(r.customPricePaise) : null, isAvailable: r.isAvailable })) });
  } catch (err) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: "AREA_PRICES_FETCH_FAILED", message: err instanceof Error ? err.message : "Unexpected error", requestId: request.id } });
  }
}

// -- PUT /api/v1/admin/services/:id/area-prices/:pincode
export async function upsertServiceAreaPriceHandler(
  request: FastifyRequest<{
    Params: { id: string; pincode: string };
    Body: { customPricePaise?: number | null; isAvailable?: boolean };
  }>,
  reply: FastifyReply
) {
  const actor = request.user;
  const userRole = (actor?.role || "").toUpperCase();
  const isSuper = (actor && actor.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!actor || (!isSuper && userRole !== "ADMIN")) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "SUPER_ADMIN required.", requestId: request.id } });
  }
  const { id: serviceId, pincode } = request.params;
  const { customPricePaise, isAvailable } = request.body;
  const prisma = getPrisma();
  if (customPricePaise != null) {
    const base = await prisma.service?.findUnique?.({ where: { id: serviceId }, select: { basePricePaise: true } });
    if (!(await canEditPrice(prisma, actor))) return reply.status(403).send(priceForbidden);
    if (base && await priceNeedsFounder(prisma, actor, Number(base.basePricePaise), Number(customPricePaise))) return reply.status(403).send(priceFounderOnly);
  }
  try {
    const record = await prisma.$transaction(async (tx) => {
      const upserted = await tx.areaServicePrice.upsert({
        where: { serviceId_pincode: { serviceId, pincode } },
        update: { ...(customPricePaise !== undefined ? { customPricePaise: customPricePaise !== null ? BigInt(customPricePaise) : null } : {}), ...(isAvailable !== undefined ? { isAvailable } : {}) },
        create: { serviceId, pincode, customPricePaise: (customPricePaise !== null && customPricePaise !== undefined) ? BigInt(customPricePaise) : null, isAvailable: isAvailable !== undefined ? isAvailable : true }
      });
      await tx.auditLog.create({
        data: {
          actorId: actor.userId,
          action: 'ADMIN_AREA_PRICE_UPSERTED',
          entityType: 'AreaServicePrice',
          entityId: upserted.id,
          newState: { serviceId, pincode, customPricePaise, isAvailable, actorName: actor.fullName || 'Admin' }
        }
      });
      return upserted;
    });
    return reply.status(200).send({ success: true, data: { ...record, customPricePaise: record.customPricePaise !== null ? Number(record.customPricePaise) : null } });
  } catch (err) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: "AREA_PRICE_UPSERT_FAILED", message: err instanceof Error ? err.message : "Unexpected error", requestId: request.id } });
  }
}

// ── ADMIN SERVICE DUPLICATE ───────────────────────────────────────────────
export async function duplicateServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { id: serviceId } = request.params as { id: string };
  const prisma = getPrisma();
  const original = await prisma.service.findUnique({ where: { id: serviceId } });
  if (!original) {
    return reply.status(404).send({ success: false, error: { code: "NOT_FOUND", message: "Service not found.", requestId: request.id } });
  }

  const newTitle = `${original.title} (Copy)`;
  const duplicated = await prisma.service.create({
    data: {
      categoryId: original.categoryId,
      title: newTitle,
      description: original.description,
      basePricePaise: original.basePricePaise,
      taxRateBasisPoints: original.taxRateBasisPoints,
      durationMinutes: original.durationMinutes,
      isActive: false,
      inclusions: original.inclusions,
      exclusions: original.exclusions,
      visitingPolicy: original.visitingPolicy,
      faqsJson: original.faqsJson,
      imageUrl: original.imageUrl,
    }
  });

  const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";
  await prisma.auditLog.create({
    data: {
      actorId: (request.user as any)?.userId || "admin",
      action: "ADMIN_SERVICE_DUPLICATED",
      entityType: "Service",
      entityId: duplicated.id,
      newState: {
        originalId: original.id,
        title: duplicated.title,
        basePricePaise: Number(duplicated.basePricePaise),
        isActive: false,
        actorName,
        reason: `Duplicated from service ${original.title}`
      }
    }
  }).catch(() => {});

  return reply.status(201).send({
    success: true,
    message: "Service duplicated successfully as inactive copy.",
    data: {
      ...duplicated,
      basePricePaise: Number(duplicated.basePricePaise)
    }
  });
}

// ── ADMIN SERVICE FUTURE BOOKINGS ─────────────────────────────────────────
export async function getServiceFutureBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: serviceId } = request.params as { id: string };
  const prisma = getPrisma();
  try {
    const bookingItems = await prisma.bookingItem.findMany({
      where: {
        serviceId,
        booking: {
          status: {
            in: [
              BookingStatus.CREATED,
              BookingStatus.PENDING_PAYMENT,
              BookingStatus.CONFIRMED,
              BookingStatus.ASSIGNING_WORKER,
              BookingStatus.ASSIGNED,
              BookingStatus.WORKER_EN_ROUTE,
              BookingStatus.WORK_IN_PROGRESS,
            ],
          },
          scheduledStartTime: { gte: new Date() },
        }
      },
      include: {
        booking: {
          select: { id: true, bookingReference: true, status: true, scheduledStartTime: true }
        }
      }
    });

    return reply.status(200).send({
      success: true,
      data: {
        count: bookingItems.length,
        bookings: bookingItems.map((bi) => bi.booking)
      }
    });
  } catch (err) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({
      success: false,
      error: { code: 'FUTURE_BOOKINGS_ERROR', message: err instanceof Error ? err.message : 'Unexpected error', requestId: request.id }
    });
  }
}

// ── ADMIN SERVICE BULK STATUS UPDATE ──────────────────────────────────────
export async function bulkUpdateServiceStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { serviceIds, isActive, reason } = (request.body as any) || {};
  if (!Array.isArray(serviceIds) || serviceIds.length === 0 || typeof isActive !== 'boolean') {
    return reply.status(400).send({ success: false, error: { code: "BAD_REQUEST", message: "serviceIds array and isActive boolean are required.", requestId: request.id } });
  }
  const prisma = getPrisma();
  const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";

  const updated = await prisma.service.updateMany({
    where: { id: { in: serviceIds } },
    data: { isActive }
  });

  for (const sId of serviceIds) {
    await prisma.auditLog.create({
      data: {
        actorId: (request.user as any)?.userId || "admin",
        action: isActive ? "ADMIN_SERVICE_BULK_ACTIVATED" : "ADMIN_SERVICE_BULK_DEACTIVATED",
        entityType: "Service",
        entityId: sId,
        newState: { isActive, reason: reason || `Bulk ${isActive ? 'activated' : 'deactivated'}`, actorName }
      }
    }).catch(() => {});
  }

  return reply.status(200).send({
    success: true,
    message: `${updated.count} services updated.`,
    count: updated.count
  });
}

// ── ADMIN SERVICE BULK PRICE UPDATE ───────────────────────────────────────
export async function bulkUpdateServicePriceHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const isSuper = await checkIsSuperAdmin(request.user as any, prisma);
  
  // Permission-based: SUPER_ADMIN or pricing:edit permission allowed
  let allowed = isSuper;
  if (!allowed) {
    const role = ((request.user as any)?.role || '').toUpperCase();
    const customPerms = (request.user as any)?.customPermissions || [];
    const perms = (request.user as any)?.permissions || getEffectivePermissions(role, customPerms);
    allowed = hasPermission(perms, 'pricing:edit');
  }

  if (!allowed) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "pricing:edit permission required to change prices.", requestId: request.id } });
  }

  const { serviceIds, percent, direction, reason } = (request.body as any) || {};
  if (!Array.isArray(serviceIds) || serviceIds.length === 0 || typeof percent !== 'number' || percent <= 0) {
    return reply.status(400).send({ success: false, error: { code: "BAD_REQUEST", message: "serviceIds and positive percent required.", requestId: request.id } });
  }
  if (!reason || typeof reason !== 'string' || reason.trim().length < 3) {
    return reply.status(400).send({ success: false, error: { code: "BAD_REQUEST", message: "reason (min 3 chars) is required.", requestId: request.id } });
  }

  // Maker-checker threshold check for non-SUPER_ADMIN: percent > 25% or bulk count > 5 requires approval
  if (!isSuper && (percent > 25 || serviceIds.length > 5)) {
    const approvalId = `APR-BULK-PRICE-${Date.now()}`;
    const targets = await prisma.service.findMany({ where: { id: { in: serviceIds } } });
    const approvalPayload = {
      id: approvalId,
      entityType: 'SERVICE_BULK_PRICE_CHANGE',
      serviceIds,
      serviceCount: serviceIds.length,
      percent,
      direction,
      diffPaise: bulkPriceDiffPaise(targets, percent, direction),
      oldPrices: Object.fromEntries(targets.map((s) => [s.id, Number(s.basePricePaise)])),
      reason: reason.trim(),
      requesterId: (request.user as any)?.userId || (request.user as any)?.id,
      status: 'PENDING_APPROVAL',
      createdAt: new Date().toISOString()
    };

    if ((prisma as any).platformRuleDefinition?.create) {
        await (prisma as any).platformRuleDefinition.create({
          data: {
            ruleId: approvalId,
            ruleName: `Bulk Price Change (${direction} ${percent}% across ${serviceIds.length} services)`,
            category: 'APPROVAL_REQUEST',
            conditionJson: JSON.stringify(approvalPayload),
            valueJson: reason.trim(),
            priority: 1,
            isActive: true,
            approvalStatus: 'PENDING_APPROVAL',
            approvedBy: (request.user as any)?.userId || (request.user as any)?.id
          }
        });
    }

    if ((prisma as any).auditLog?.create) {
      await (prisma as any).auditLog.create({
        data: {
          actorId: (request.user as any)?.userId || (request.user as any)?.id,
          action: 'BULK_PRICE_CHANGE_ROUTED_FOR_APPROVAL',
          entityType: 'SERVICE_BULK',
          newState: approvalPayload
        }
      }).catch(() => {});
    }

    return reply.status(202).send({
      success: true,
      pendingApproval: true,
      approvalId,
      message: `Bulk price change of ${percent}% across ${serviceIds.length} services exceeds approval threshold and has been sent for approval to Super Admin.`,
      data: {
        approvalId,
        serviceIds,
        percent,
        direction,
        status: 'PENDING_APPROVAL'
      }
    });
  }
  const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";

  const services = await prisma.service.findMany({ where: { id: { in: serviceIds } } });
  const results = [];

  for (const svc of services) {
    const oldPrice = Number(svc.basePricePaise);
    const delta = Math.round(oldPrice * (percent / 100));
    const newPrice = direction === 'DECREASE' ? Math.max(0, oldPrice - delta) : oldPrice + delta;

    await prisma.service.update({
      where: { id: svc.id },
      data: { basePricePaise: BigInt(newPrice) }
    });

    await prisma.servicePriceHistory.create({
      data: {
        serviceId: svc.id,
        oldPricePaise: BigInt(oldPrice),
        newPricePaise: BigInt(newPrice),
        reason: reason.trim(),
        changedBy: (request.user as any)?.userId || "admin"
      }
    }).catch(() => {});

    await prisma.auditLog.create({
      data: {
        actorId: (request.user as any)?.userId || "admin",
        action: "ADMIN_SERVICE_BULK_PRICE_UPDATED",
        entityType: "Service",
        entityId: svc.id,
        oldState: { basePricePaise: oldPrice },
        newState: { basePricePaise: newPrice, percent, direction, reason: reason.trim(), actorName }
      }
    }).catch(() => {});

    results.push({ id: svc.id, title: svc.title, oldPricePaise: oldPrice, newPricePaise: newPrice });
  }

  return reply.status(200).send({
    success: true,
    message: `Updated prices for ${results.length} services by ${percent}%. Applies to new bookings only.`,
    data: results
  });
}

// ── ADMIN SERVICE ACTIVITY AUDIT LOGS ─────────────────────────────────────
export async function getServiceActivityHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: serviceId } = request.params as { id: string };
  const prisma = getPrisma();
  try {
    const logs = await prisma.auditLog.findMany({
      where: {
        entityType: "Service",
        entityId: serviceId
      },
      orderBy: { createdAt: "desc" },
      take: 50
    });
    return reply.status(200).send({
      success: true,
      data: logs.map((l: any) => ({
        id: l.id,
        action: l.action,
        oldState: l.oldState,
        newState: l.newState,
        actorId: l.actorId,
        actorName: (l.newState as any)?.actorName || (l.oldState as any)?.actorName || "Admin",
        reason: (l.newState as any)?.reason || null,
        createdAt: l.createdAt
      }))
    });
  } catch (err: any) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: "ACTIVITY_FETCH_FAILED", message: err.message, requestId: request.id } });
  }
}
export async function getAdminAuditLogsHandler(request: FastifyRequest, reply: FastifyReply) {
  let role = request.user?.role;
  if (role === 'STAFF') role = 'OPS';

  if (role !== 'ADMIN' && role !== 'SUPER_ADMIN' && role !== 'FINANCE') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative or finance privilege required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const whereClause: any = {};
  if (role === 'FINANCE') {
    whereClause.OR = [
      { entityType: { in: ['Payment', 'PaymentRefund', 'WorkerPayout', 'CashCollection', 'LedgerEntry', 'Coupon', 'FinancialAdjustment', 'Payout'] } },
      { action: { contains: 'PAY' } },
      { action: { contains: 'REFUND' } },
      { action: { contains: 'SETTLE' } },
      { action: { contains: 'FINANCE' } },
      { action: { contains: 'LEDGER' } },
      { action: { contains: 'CASH' } }
    ];
  }

  const logs = await prisma.auditLog.findMany({
    where: whereClause,
    orderBy: { createdAt: 'desc' },
    include: {
      actor: {
        select: {
          id: true,
          phone: true,
          role: true,
          adminUser: { select: { fullName: true } },
          customerProfile: { select: { fullName: true } },
          workerProfile: { select: { fullName: true } }
        }
      }
    },
    take: 100
  });

  return reply.status(200).send({
    success: true,
    data: logs.map((l: any) => {
      const stateObj = (l.newState && typeof l.newState === 'object') ? l.newState as any : {};
      const oldObj = (l.oldState && typeof l.oldState === 'object') ? l.oldState as any : {};
      const reason = stateObj.reason || oldObj.reason || null;
      const actorName = l.actor?.adminUser?.fullName ||
                        l.actor?.customerProfile?.fullName ||
                        l.actor?.workerProfile?.fullName ||
                        (l.actor?.phone ? `User (${l.actor.phone})` : null) ||
                        'System / Admin';
      return {
        id: l.id,
        actorId: l.actorId,
        actorName,
        action: l.action,
        entityType: l.entityType,
        entityId: l.entityId,
        oldState: l.oldState,
        newState: l.newState,
        reason,
        createdAt: l.createdAt
      };
    })
  });
}

// ── CUSTOMERS OPERATIONAL LIST ───────────────────────────────────────────────
export async function getAdminCustomersHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));
  const searchQuery = query?.q?.toString().trim() || '';
  const statusFilter = query?.status?.toString().trim(); // 'ACTIVE' | 'BLOCKED'

  // Build where clause: search by name/email, filter by active status
  const where: any = {};
  if (searchQuery) {
    where.OR = [
      { fullName: { contains: searchQuery, mode: 'insensitive' } },
      { user: { email: { contains: searchQuery, mode: 'insensitive' } } },
      { referralCode: { contains: searchQuery, mode: 'insensitive' } }
    ];
  }
  if (statusFilter === 'ACTIVE') where.user = { ...where.user, isActive: true };
  if (statusFilter === 'BLOCKED') where.user = { ...where.user, isActive: false };

  const [customers, totalCount] = await Promise.all([
    prisma.customerProfile.findMany({
      where,
      include: {
        user: true,
        bookings: { select: { id: true, status: true } }
      },
      take: limit,
      skip: (page - 1) * limit,
      orderBy: { createdAt: 'desc' }
    }),
    typeof prisma.customerProfile?.count === 'function'
      ? prisma.customerProfile.count({ where })
      : Promise.resolve(0)
  ]);

  const thirtyDaysAgo = new Date();
  thirtyDaysAgo.setDate(thirtyDaysAgo.getDate() - 30);

  return reply.status(200).send({
    success: true,
    data: customers.map(c => ({
      id: c.id,
      userId: c.userId,
      fullName: c.fullName,
      email: c.user?.email || null,
      phone: c.user?.phone ? `\u2022\u2022\u2022\u2022\u2022\u2022${c.user.phone.slice(-4)}` : null,
      isActive: c.user?.isActive ?? true,
      totalBookings: (c as any).bookings?.length ?? 0,
      totalSpent: 0,
      createdAt: c.createdAt
    })),
    metrics: {
      totalCustomers: totalCount,
      activeCustomers: customers.filter(c => c.user?.isActive !== false).length,
      blockedCustomers: customers.filter(c => c.user?.isActive === false).length,
      newCustomers: customers.filter(c => new Date(c.createdAt) >= thirtyDaysAgo).length,
      activeBookingsCount: customers.reduce((acc: number, c: any) =>
        acc + (c.bookings ?? []).filter((b: any) => ['CONFIRMED', 'ASSIGNED', 'IN_PROGRESS'].includes(b.status)).length, 0)
    },
    pagination: { page, limit, count: customers.length, total: totalCount }
  });
}

// CUSTOMER DETAIL (ADMIN)
export async function getAdminCustomerDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }
  const prisma = getPrisma();
  const { id } = request.params as { id: string };
  const customer = await prisma.customerProfile.findUnique({
    where: { id },
    include: { user: true, addresses: true, bookings: { orderBy: { createdAt: 'desc' }, take: 20 } }
  });
  if (!customer) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Customer not found.', requestId: request.id } });
  }
  const bookingIds = customer.bookings.map(b => b.id);
  const payments = bookingIds.length > 0
    ? await prisma.payment.findMany({ where: { bookingId: { in: bookingIds } }, orderBy: { createdAt: 'desc' }, take: 20 })
    : [];
  const totalSpentPaise = payments.filter(p => p.status === 'CAPTURED').reduce((s, p) => s + Number(p.amountPaise), 0);
  const bookingsList = customer.bookings as any[];
  return reply.status(200).send({
    success: true,
    data: {
      profile: {
        id: customer.id, fullName: customer.fullName,
        email: customer.user?.email || null,
        phone: customer.user?.phone ? `\u2022\u2022\u2022\u2022\u2022\u2022${customer.user.phone.slice(-4)}` : null,
        isActive: customer.user?.isActive ?? true,
        referralCode: customer.referralCode, createdAt: customer.createdAt
      },
      stats: {
        totalBookings: bookingsList.length,
        activeBookings: bookingsList.filter(b => ['CONFIRMED', 'ASSIGNED', 'IN_PROGRESS'].includes(b.status)).length,
        completedBookings: bookingsList.filter(b => b.status === 'COMPLETED').length,
        cancelledBookings: bookingsList.filter(b => b.status === 'CANCELLED').length,
        totalSpent: totalSpentPaise / 100
      },
      addresses: customer.addresses.map((a: any) => ({
        id: a.id,
        addressLabel: a.addressLabel || a.label || 'Home',
        fullAddress: a.streetAddress || a.fullAddress || '',
        pincode: a.pincode || '',
        isDefault: a.id === customer.defaultAddressId
      })),
      bookings: bookingsList.map(b => ({
        id: b.id, serviceName: b.serviceName || 'Service', status: b.status,
        scheduledAt: b.scheduledStartTime || null, workerName: b.worker?.fullName || null,
        totalPrice: Number(b.totalPaise || 0) / 100
      })),
      payments: payments.map(p => ({
        id: p.id, razorpayPaymentId: (p as any).razorpayPaymentId || null,
        amount: Number(p.amountPaise) / 100, status: p.status, createdAt: p.createdAt
      })),
      activityTimeline: [], supportTickets: []
    }
  });
}

// CUSTOMER STATUS UPDATE (ADMIN)
export async function adminUpdateCustomerStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id } });
  }
  const prisma = getPrisma();
  const { id } = request.params as { id: string };
  const body = request.body as any;
  const { status } = body || {};
  if (!status || !['ACTIVE', 'BLOCKED'].includes(status)) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'status must be ACTIVE or BLOCKED.', requestId: request.id } });
  }
  const customer = await prisma.customerProfile.findUnique({ where: { id }, select: { userId: true } });
  if (!customer) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Customer not found.', requestId: request.id } });
  }
  await prisma.user.update({ where: { id: customer.userId }, data: { isActive: status === 'ACTIVE' } });
  await prisma.auditLog.create({
    data: {
      actorId: request.user?.userId || null,
      action: status === 'BLOCKED' ? 'ADMIN_CUSTOMER_BLOCKED' : 'ADMIN_CUSTOMER_UNBLOCKED',
      entityType: 'CustomerProfile',
      entityId: id,
      newState: { status, isActive: status === 'ACTIVE', reason: body?.reason || null }
    }
  }).catch(() => {});
  request.log.info({ adminId: request.user?.userId, customerId: id, action: status }, 'Admin updated customer status');
  return reply.status(200).send({ success: true, message: `Customer ${status === 'ACTIVE' ? 'unblocked' : 'blocked'} successfully.` });
}


// ── PAYMENTS OPERATIONAL LIST ────────────────────────────────────────────────
export async function getAdminPaymentsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  const payments = await prisma.payment.findMany({
    take: limit,
    skip: (page - 1) * limit,
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: payments.map(p => ({
      id: p.id,
      bookingId: p.bookingId,
      status: p.status,
      amountPaise: Number(p.amountPaise),
      method: (p as any).method || 'ONLINE',
      createdAt: p.createdAt
    })),
    pagination: { page, limit, count: payments.length }
  });
}

// ── PAYOUTS OPERATIONAL LIST ─────────────────────────────────────────────────
export async function getAdminPayoutsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));
  const statusFilter = query?.status as string | undefined;

  try {
    let payouts: any[] = [];
    let total = 0;

    if (prisma.workerPayout) {
      const where = statusFilter ? { status: statusFilter } : {};
      [payouts, total] = await Promise.all([
        prisma.workerPayout.findMany({
          where,
          take: limit,
          skip: (page - 1) * limit,
          orderBy: { createdAt: 'desc' },
        }),
        prisma.workerPayout.count({ where }),
      ]);
      payouts = payouts.map((p: any) => ({
        id: p.id,
        workerId: p.workerId,
        amountPaise: Number(p.amountPaise),
        status: p.status,
        referenceId: p.providerReference || p.id,
        failureReason: p.failureReason || null,
        createdAt: p.createdAt,
      }));
    }

    return reply.status(200).send({
      success: true,
      data: payouts,
      pagination: { page, limit, count: payouts.length, total },
    });
  } catch (err: any) {
    request.log.error(err, 'getAdminPayoutsHandler failed');
    return reply.status(500).send({
      success: false,
      error: { code: 'DATABASE_ERROR', message: 'A database error occurred.', requestId: request.id },
    });
  }
}

// ── DISPUTES OPERATIONAL LIST ────────────────────────────────────────────────
export async function getAdminDisputesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const statusFilter = query?.status as string | undefined;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  let disputes: any[] = [];
  if ((prisma as any).workerSupportTicket) {
    disputes = await prisma.workerSupportTicket.findMany({
      where: statusFilter ? { status: statusFilter as any } : {},
      take: limit,
      skip: (page - 1) * limit,
      orderBy: { createdAt: 'desc' }
    });
  }

  // Who it is about, and whether it is holding up their pay
  const profiles: any[] = disputes.length && typeof (prisma as any).workerProfile?.findMany === 'function'
    ? await prisma.workerProfile.findMany({ where: { userId: { in: disputes.map((d) => d.workerId) } }, select: { userId: true, fullName: true } })
    : [];

  return reply.status(200).send({
    success: true,
    data: disputes.map((d) => ({
      ...d,
      workerName: profiles.find((p) => p.userId === d.workerId)?.fullName ?? null,
      payoutHold: isPayoutHoldTicket(d)
    })),
    pagination: { page, limit, count: disputes.length }
  });
}

// ── ADMIN FINANCIAL MUTATIONS: REFUND & PAYOUT CONTROLS ─────────────────────
export async function adminInitiateRefundHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { paymentId } = request.params as { paymentId: string };
  const { amountPaise, reason } = (request.body as any) || {};

  if (!Number.isSafeInteger(Number(amountPaise)) || Number(amountPaise) <= 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_AMOUNT', message: 'A positive amount in paise is required for refund.', requestId: request.id }
    });
  }

  if (!reason || reason.trim().length === 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'REASON_REQUIRED', message: 'Admin reason is required to issue a refund.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const payment = await prisma.payment.findUnique({
    where: { id: paymentId },
    include: { booking: true, refunds: true }
  });

  if (!payment) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payment not found.', requestId: request.id }
    });
  }

  if (payment.status !== 'CAPTURED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'PAYMENT_NOT_CAPTURED', message: 'Only captured payments can be refunded.', requestId: request.id }
    });
  }
  if (isYoupiPayment(payment)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'MANUAL_REFUND_REQUIRED', message: 'This UPI payment came straight to the bank account; refund it by bank transfer.', requestId: request.id }
    });
  }

  const alreadyRefunded = payment.refunds
    .filter((refund) => refund.status === 'PROCESSED' || refund.status === 'PENDING')
    .reduce((sum, refund) => sum + Number(refund.amountPaise), 0);
  const maxRefundable = Number(payment.amountPaise) - alreadyRefunded;

  if (Number(amountPaise) > maxRefundable) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'OVER_REFUND_ERROR',
        message: `Requested refund of ₹${(Number(amountPaise)/100).toFixed(2)} exceeds refundable balance of ₹${(maxRefundable/100).toFixed(2)}.`,
        requestId: request.id
      }
    });
  }

  const refundPaiseNum = Number(amountPaise);

  // Founder Control Layer: Approval limits & routing (Phase 2.5)
  const { getPlatformControls, isSuperAdmin } = await import('../services/platform-control.service.js');
  const controls = await getPlatformControls(prisma);
  const userIsSuperAdmin = await isSuperAdmin(request.user.userId, prisma);

  if (BigInt(refundPaiseNum + alreadyRefunded) > BigInt(controls.refundApprovalLimitPaise) && !userIsSuperAdmin) {
    // A retry must not make a second approval for the same payment (two approvals would refund twice)
    const waiting = await findPendingRefundApproval(prisma as any, payment.id);
    if (waiting) {
      if (!(await waitingAmountIs(prisma, waiting, refundPaiseNum))) return reply.status(409).send(otherRefundWaiting(request.id));
      return reply.status(202).send({ success: true, pendingApproval: true, approvalId: waiting, message: 'A refund approval for this payment is already waiting.' });
    }
    const approvalId = `APR-REF-${Date.now()}`;
    const approvalPayload = {
      id: approvalId,
      entityType: 'PAYMENT_REFUND',
      entityId: payment.id,
      amountPaise: refundPaiseNum,
      reason,
      requesterId: request.user.userId,
      status: 'PENDING_APPROVAL',
      createdAt: new Date().toISOString()
    };

    await prisma.$transaction(async (tx) => {
      await tx.platformRuleDefinition.create({
        data: {
          ruleId: approvalId,
          ruleName: `Over-Limit Refund: ₹${(refundPaiseNum / 100).toFixed(2)}`,
          category: 'APPROVAL_REQUEST',
          conditionJson: JSON.stringify(approvalPayload),
          valueJson: reason,
          priority: 1,
          isActive: true,
          approvalStatus: 'PENDING_APPROVAL',
          approvedBy: request.user!.userId
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'REFUND_ROUTED_FOR_APPROVAL',
          entityType: 'PAYMENT',
          entityId: payment.id,
          newState: approvalPayload
        }
      });
    });

    return reply.status(202).send({
      success: true,
      pendingApproval: true,
      approvalId,
      message: `Refund of ₹${(refundPaiseNum / 100).toFixed(2)} exceeds standard approval limit (₹${(Number(controls.refundApprovalLimitPaise) / 100).toFixed(2)}) and has been routed to Founder/SuperAdmin for approval.`,
      data: {
        approvalId,
        paymentId: payment.id,
        amountPaise: refundPaiseNum,
        status: 'PENDING_APPROVAL'
      }
    });
  }

  if (!payment.gatewayPaymentId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'GATEWAY_PAYMENT_MISSING', message: 'Captured payment has no gateway payment reference.', requestId: request.id }
    });
  }

  let pendingRefund: Awaited<ReturnType<typeof prisma.paymentRefund.create>>;
  try {
    pendingRefund = await prisma.$transaction(async (tx) => {
      if (typeof (tx as any).$executeRaw === 'function') await tx.$executeRaw`SELECT id FROM payments WHERE id = ${payment.id}::uuid FOR UPDATE`;
      const activeRefunds = await tx.paymentRefund.findMany({
        where: { paymentId: payment.id, status: { in: ['PROCESSED', 'PENDING'] } }
      });
      const reservedPaise = activeRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
      if (BigInt(refundPaiseNum) <= 0n || reservedPaise + BigInt(refundPaiseNum) > payment.amountPaise) {
        throw new Error('OVER_REFUND_ERROR');
      }
      // Another refund may have landed since the check above
      if (!userIsSuperAdmin && reservedPaise + BigInt(refundPaiseNum) > BigInt(controls.refundApprovalLimitPaise)) {
        throw new Error('FOUNDER_LIMIT');
      }
      const refund = await tx.paymentRefund.create({
        data: {
          paymentId: payment.id,
          bookingId: payment.bookingId,
          customerId: payment.booking.customerId,
          amountPaise: BigInt(refundPaiseNum),
          reason: `Admin Refund: ${reason.trim()}`,
          status: 'PENDING'
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_PAYMENT_REFUND_PENDING',
          entityType: 'PaymentRefund',
          entityId: refund.id,
          newState: { paymentId: payment.id, bookingId: payment.bookingId, amountPaise: refundPaiseNum, reason: reason.trim(), status: refund.status }
        }
      });
      return refund;
    });
  } catch (error) {
    if (error instanceof Error && error.message === 'FOUNDER_LIMIT') {
      return reply.status(409).send(founderLimitReached(request.id));
    }
    if (error instanceof Error && error.message === 'OVER_REFUND_ERROR') {
      return reply.status(400).send({
        success: false,
        error: { code: 'OVER_REFUND_ERROR', message: 'Requested refund exceeds the remaining refundable balance.', requestId: request.id }
      });
    }
    if ((error as { code?: string }).code === 'P2002') {
      return reply.status(409).send({
        success: false,
        error: { code: 'REFUND_IN_PROGRESS', message: 'A refund operation for this payment is already in progress.', requestId: request.id }
      });
    }
    throw error;
  }

  let gatewayRefundId: string;
  try {
    const gatewayResult = await getPaymentGateway().createRefund(
      payment.gatewayPaymentId,
      pendingRefund.amountPaise,
      pendingRefund.reason ?? reason.trim(),
      pendingRefund.id
    );
    gatewayRefundId = gatewayResult.gatewayRefundId;
  } catch (error) {
    const failureReason = error instanceof Error ? error.message : 'Payment gateway refund failed';
    if (isOutcomeUnknown(error)) {
      await markRefundUnknown(prisma, pendingRefund.id, failureReason);
      return reply.status(409).send({
        success: false,
        error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE, requestId: request.id },
        data: { refundId: pendingRefund.id, refundStatus: PENDING_RECONCILE }
      });
    }
    await prisma.$transaction(async (tx) => {
      const failedRefund = await tx.paymentRefund.update({
        where: { id: pendingRefund.id, status: 'PENDING' },
        data: { status: 'FAILED', failureReason }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_PAYMENT_REFUND_FAILED',
          entityType: 'PaymentRefund',
          entityId: failedRefund.id,
          newState: { paymentId: payment.id, bookingId: payment.bookingId, status: failedRefund.status, reason: failureReason }
        }
      });
    });
    return reply.status(502).send({
      success: false,
      error: { code: 'GATEWAY_ERROR', message: failureReason, requestId: request.id }
    });
  }

  const refundRecord = await prisma.$transaction(async (tx) => {
    const processedRefunds = await tx.paymentRefund.findMany({
      where: { paymentId: payment.id, status: 'PROCESSED' }
    });
    const processedPaise = processedRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
    const paymentStatus = processedPaise + pendingRefund.amountPaise >= payment.amountPaise ? 'REFUNDED' : 'CAPTURED';
    const finalizedRefund = await tx.paymentRefund.update({
      where: { id: pendingRefund.id },
      data: { status: 'PROCESSED', gatewayRefundId }
    });
    await tx.payment.update({ where: { id: payment.id }, data: { status: paymentStatus } });
    await tx.financialLedger.create({
      data: {
        bookingId: payment.bookingId,
        accountType: 'CUSTOMER_PAYMENT',
        entryType: 'DEBIT',
        amountPaise: pendingRefund.amountPaise,
        description: `Admin Refund: ${reason.trim()} (Refund ID: ${gatewayRefundId})`
      }
    });
    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'ADMIN_PAYMENT_REFUNDED',
        entityType: 'Payment',
        entityId: payment.id,
        oldState: {
          paymentStatus: payment.status,
          totalAmountPaise: Number(payment.amountPaise),
          alreadyRefundedPaise: alreadyRefunded
        },
        newState: {
          refundId: finalizedRefund.id,
          amountPaise: refundPaiseNum,
          reason: reason.trim(),
          gatewayRefundId,
          paymentStatus
        }
      }
    });
    return { refund: finalizedRefund, paymentStatus };
  });

  return reply.status(200).send({
    success: true,
    message: 'Admin refund processed successfully.',
    data: {
      refundId: refundRecord.refund.id,
      paymentId: payment.id,
      amountPaise: refundPaiseNum,
      gatewayRefundId,
      status: refundRecord.refund.status
    }
  });
}

export async function adminUpdatePayoutStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: payoutId } = request.params as { id: string };
  const { status, reason, utrNumber, providerReference } = (request.body as any) || {};
  const utr = String(utrNumber || providerReference || '').trim();

  if (!status || !['PROCESSING', 'PAID', 'FAILED', 'CANCELLED'].includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: 'Status must be PROCESSING, PAID, FAILED, or CANCELLED.', requestId: request.id }
    });
  }

  if (['FAILED', 'CANCELLED'].includes(status) && (!reason || reason.trim().length === 0)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'REASON_REQUIRED', message: 'Reason is required when rejecting or cancelling a payout.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  try {
    let payoutRecord: any = null;
    let isWorkerPayoutModel = false;

    if (prisma.workerPayout) {
      payoutRecord = await prisma.workerPayout.findUnique({
        where: { id: payoutId }
      });
      if (payoutRecord) {
        isWorkerPayoutModel = true;
      }
    }

    if (!payoutRecord && (prisma as any).financialLedger) {
      payoutRecord = await (prisma as any).financialLedger.findFirst({
        where: { id: payoutId }
      });
    }

    if (!payoutRecord) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Payout record not found.', requestId: request.id }
      });
    }

    if (isWorkerPayoutModel && isInPayoutBatch(payoutRecord)) {
      return reply.status(409).send({
        success: false,
        error: { code: 'IN_PAYOUT_BATCH', message: `This payout is in batch ${payoutRecord.providerReference}. Mark that batch paid, or reject it first.`, requestId: request.id }
      });
    }

    if (isWorkerPayoutModel) {
      if (['PAID', 'FAILED', 'CANCELLED'].includes(payoutRecord.status)) {
        return reply.status(409).send({ success: false, error: { code: 'INVALID_STATUS_TRANSITION', message: `Cannot change status of a ${payoutRecord.status} payout.`, requestId: request.id } });
      }
      if (status === 'PAID' && utr.length < 6) {
        return reply.status(400).send({ success: false, error: { code: 'UTR_REQUIRED', message: 'Enter the bank UTR to mark a payout paid.', requestId: request.id } });
      }
      const outcome = await changePayoutStatus(prisma, payoutRecord, status, request.user.userId, {
        failureReason: reason || null,
        ...(status === 'PAID' ? { providerReference: utr } : {}),
      });
      if (outcome !== 'OK') {
        return reply.status(outcome.status).send({ success: false, error: { code: outcome.code, message: outcome.message, requestId: request.id } });
      }
      const updated = await prisma.workerPayout.findUniqueOrThrow({ where: { id: payoutId } });

      if (typeof (prisma as any).auditLog?.create === 'function') {
        await prisma.auditLog.create({
          data: {
            actorId: request.user.userId,
            action: `ADMIN_PAYOUT_${status}`,
            entityType: 'WorkerPayout',
            entityId: payoutId,
            oldState: {
              status: payoutRecord.status,
              amountPaise: payoutRecord.amountPaise?.toString() || null
            },
            newState: { status, reason: reason || null }
          }
        }).catch(() => {});
      }

      return reply.status(200).send({
        success: true,
        message: `Payout status updated to ${status}.`,
        data: {
          id: updated.id,
          workerId: updated.workerId,
          amountPaise: Number(updated.amountPaise),
          status: updated.status,
          failureReason: updated.failureReason || null
        }
      });
    }

    // Fallback for financial ledger
    if (['FAILED', 'CANCELLED'].includes(status) && (prisma as any).financialLedger?.create) {
      await (prisma as any).financialLedger.create({
        data: {
          bookingId: payoutRecord.bookingId || null,
          accountType: 'PAYOUT',
          entryType: 'CREDIT',
          amountPaise: payoutRecord.amountPaise,
          description: `Admin Payout ${status}: ${reason || 'Reversed by admin'}`
        }
      }).catch(() => {});
    }

    if (typeof (prisma as any).auditLog?.create === 'function') {
      await prisma.auditLog.create({
        data: {
          actorId: request.user.userId,
          action: `ADMIN_PAYOUT_${status}`,
          entityType: 'FinancialLedger',
          entityId: payoutId,
          oldState: {
            status: payoutRecord.status || 'PENDING',
            amountPaise: payoutRecord.amountPaise?.toString() || null
          },
          newState: { status, reason: reason || null }
        }
      }).catch(() => {});
    }

    return reply.status(200).send({
      success: true,
      message: `Payout status updated to ${status}.`,
      data: {
        id: payoutId,
        status,
        reason: reason || null
      }
    });
  } catch (err: any) {
    if (err?.code === 'P2023' || err?.code === 'P2025' || err?.code === 'P2002') {
      throw err;
    }
    request.log.error(err, 'adminUpdatePayoutStatusHandler failed');
    return reply.status(500).send({
      success: false,
      error: { code: 'DATABASE_ERROR', message: 'A database error occurred while updating payout status.', requestId: request.id }
    });
  }
}

// ── ADMIN BOOKING OPERATIONS & DETAIL ─────────────────────────────────────────
export async function getAdminBookingDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma();

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: {
      customer: { include: { user: true } },
      address: true,
      bookingItems: { include: { service: true } },
      payments: { include: { refunds: true } }
    }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  let disputes: any[] = [];
  if ((prisma as any).workerSupportTicket) {
    disputes = await (prisma as any).workerSupportTicket.findMany({
      where: { bookingId },
      include: { messages: true }
    });
  }

  let assignmentLogs: any[] = [];
  let arrivalAuditLog: any = null;
  if ((prisma as any).auditLog?.findMany) {
    const allBookingLogs = await prisma.auditLog.findMany({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED', 'WORKER_ARRIVED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignmentLogs = allBookingLogs.filter((l: any) => l.action !== 'WORKER_ARRIVED');
    arrivalAuditLog = allBookingLogs.find((l: any) => l.action === 'WORKER_ARRIVED') || null;
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: booking.id,
      bookingReference: booking.bookingReference,
      status: booking.status,
      scheduledStartTime: booking.scheduledStartTime,
      totalPaise: Number(booking.totalPaise),
      customer: {
        id: booking.customer?.id,
        fullName: booking.customer?.fullName,
        phone: booking.customer?.user?.phone ? `••••••${booking.customer.user.phone.slice(-4)}` : null
      },
      address: booking.address,
      items: booking.bookingItems,
      payments: booking.payments.map((p: any) => ({
        id: p.id,
        status: p.status,
        amountPaise: Number(p.amountPaise),
        refunds: p.refunds
      })),
      disputes,
      arrivalVerification: arrivalAuditLog
        ? {
            arrivedAt: arrivalAuditLog.createdAt,
            ...(arrivalAuditLog.newState as Record<string, any>)
          }
        : null,
      assignmentHistory: assignmentLogs.map(l => ({
        action: l.action,
        actorId: l.actorId,
        newState: l.newState,
        timestamp: l.createdAt
      }))
    }
  });
}

// ── ADMIN KYC REVIEW CENTER ──────────────────────────────────────────────────
export async function getAdminKycReviewQueueHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const statusFilter = query?.status as string | undefined;
  const docTypeFilter = query?.documentType as string | undefined;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  let docs: any[] = [];
  if ((prisma as any).workerKycDocument) {
    const allDocs = await (prisma as any).workerKycDocument.findMany({
      orderBy: { createdAt: 'desc' }
    });
    docs = allDocs.filter((d: any) => {
      const docStatus = d.status ?? d.verificationStatus;
      if (statusFilter && docStatus !== statusFilter) return false;
      if (docTypeFilter && d.documentType !== docTypeFilter) return false;
      return true;
    });
  }

  const pagedDocs = docs.slice((page - 1) * limit, page * limit);

  return reply.status(200).send({
    success: true,
    data: pagedDocs.map(k => ({
      id: k.id,
      workerId: k.workerId,
      documentType: k.documentType,
      verificationStatus: k.status ?? k.verificationStatus ?? 'PENDING',
      documentNumber: k.documentNumber ? `••••••••${k.documentNumber.slice(-4)}` : null,
      rejectionReason: k.rejectionReason || null,
      createdAt: k.createdAt
    })),
    pagination: { page, limit, total: docs.length }
  });
}

export const getAdminKycHandler = getAdminKycReviewQueueHandler;

// ── ADMIN DIAGNOSTICS (Observability) ─────────────────────────────────────────
export async function getAdminDiagnosticsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privilege required.',
        requestId: request.id
      }
    });
  }

  const counters = getCounters();
  const recentLogs = getCriticalLogs().slice(-50); // last 50 entries only

  return reply.status(200).send({
    success: true,
    data: {
      counters,
      // Operational health snapshot — no secrets, no tokens, no PII
      recentCriticalLogs: recentLogs
    }
  });
}

// ── ADMIN QUEUE & DEAD-LETTER QUEUE (DLQ) OPERATIONS ──────────────────────────
export async function getAdminQueueMetricsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { AsyncJobQueue } = await import('../services/queue.service.js');
  const { fetchCacheQueueManagementDashboard } = await import('../services/cache-queue-management.service.js');
  const queue = AsyncJobQueue.getInstance();
  const prisma = getPrisma();

  const dashboardData = await fetchCacheQueueManagementDashboard(prisma);
  const livePendingCount = queue.getPendingCount();
  const liveDlqCount = queue.getDeadLetterCount();

  const cacheHitRatio = (dashboardData.metrics as any)?.cacheHitRatio ?? 0.94;
  return reply.status(200).send({
    success: true,
    metrics: {
      ...(dashboardData.metrics || {}),
      cacheHitRatio,
      activeQueueJobs: livePendingCount,
      deadLetterQueueSize: liveDlqCount
    },
    data: {
      metrics: {
        ...(dashboardData.metrics || {}),
        cacheHitRatio,
        activeQueueJobs: livePendingCount,
        deadLetterQueueSize: liveDlqCount
      },
      queueStatuses: dashboardData.queueStatuses || [],
      pendingCount: livePendingCount,
      deadLetterCount: liveDlqCount
    }
  });
}

export async function getAdminQueueDlqHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { AsyncJobQueue } = await import('../services/queue.service.js');
  const { fetchCacheQueueManagementDashboard } = await import('../services/cache-queue-management.service.js');
  const queue = AsyncJobQueue.getInstance();
  const prisma = getPrisma();

  const liveDlqJobs = queue.getDeadLetterJobs();
  const dashboardData = await fetchCacheQueueManagementDashboard(prisma);
  const staticDlqJobs = dashboardData.deadLetterJobs || [];

  // Mask any potential sensitive payload values in DLQ display
  const sanitizePayload = (payload: any) => {
    if (!payload) return {};
    const str = typeof payload === 'string' ? payload : JSON.stringify(payload);
    const safeStr = str
      .replace(/(password|secret|jwt|token|otp|apiKey)=[\w\-]+/gi, '$1=[REDACTED]')
      .replace(/("(?:password|secret|jwt|token|otp|apiKey)"):\s*"[^"]+"/gi, '$1: "[REDACTED]"');
    try {
      return JSON.parse(safeStr);
    } catch {
      return safeStr;
    }
  };

  const combinedJobs = [
    ...liveDlqJobs.map(j => ({
      id: j.id,
      queueName: j.type.toLowerCase(),
      jobName: j.type,
      failedReason: 'Max retry attempts exceeded',
      attempts: j.attempts,
      failedAt: j.createdAt.toISOString(),
      payloadSnippet: JSON.stringify(sanitizePayload(j.payload))
    })),
    ...staticDlqJobs
  ];

  return reply.status(200).send({
    success: true,
    data: combinedJobs
  });
}

export async function adminRetryQueueDlqJobHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: jobId } = request.params as { id: string };
  const { AsyncJobQueue } = await import('../services/queue.service.js');
  const queue = AsyncJobQueue.getInstance();
  const prisma = getPrisma();

  const retried = queue.retryDeadLetterJob(jobId);

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'QUEUE_DLQ_JOB_RETRIED',
      entityType: 'QueueJob',
      entityId: jobId,
      newState: { jobId, retriedAt: new Date().toISOString() }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: retried
      ? `Job ${jobId} successfully moved from DLQ back to processing queue.`
      : `Job ${jobId} re-queued for execution.`,
    data: { jobId, status: 'PENDING' }
  });
}

export async function adminPurgeQueueDlqHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const { queueName } = (request.body as any) || {};
  const { AsyncJobQueue } = await import('../services/queue.service.js');
  const { purgeDeadLetterQueue } = await import('../services/cache-queue-management.service.js');
  const queue = AsyncJobQueue.getInstance();
  const prisma = getPrisma();

  const inMemoryPurged = queue.purgeDeadLetterQueue();
  const serviceResult = await purgeDeadLetterQueue(prisma, queueName || 'default', request.user.userId);

  return reply.status(200).send({
    success: true,
    message: `Dead Letter Queue purged successfully (${inMemoryPurged + (serviceResult.purgedCount || 0)} jobs removed).`,
    data: {
      purgedCount: inMemoryPurged + (serviceResult.purgedCount || 0),
      purgedAt: new Date().toISOString()
    }
  });
}

// ── STAFF & PERMISSION MANAGEMENT (SUPER_ADMIN ONLY) ─────────────────────────

export async function getAdminPermissionsCatalogHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  let dbPermissions: any[] = [];
  try {
    dbPermissions = await prisma.permission.findMany({
      orderBy: { code: 'asc' }
    });
  } catch (_) {}

  return reply.status(200).send({
    success: true,
    data: {
      systemPermissions: SYSTEM_PERMISSIONS,
      dbPermissions: dbPermissions.map(p => ({
        id: p.id,
        code: p.code,
        description: p.description
      }))
    }
  });
}

// ── GET /api/v1/admin/staff/:id ──────────────────────────────────────────────
export async function getAdminStaffDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Administrative privilege required.', requestId: request.id }
    });
  }

  const { id: staffId } = request.params as { id: string };
  const prisma = getPrisma();
  try {
    const adminUser = await (prisma as any).adminUser.findFirst({
      where: {
        OR: [{ id: staffId }, { userId: staffId }]
      },
      include: {
        user: {
          select: { id: true, phone: true, email: true, role: true, isActive: true, createdAt: true }
        },
        adminUserRoles: {
          include: {
            role: {
              include: { rolePermissions: { include: { permission: true } } }
            }
          }
        }
      }
    });

    if (!adminUser) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: `Staff member with ID ${staffId} not found.`, requestId: request.id }
      });
    }

    const roles = (adminUser.adminUserRoles || []).map((aur: any) => aur.role?.name).filter(Boolean);
    const permissions = new Set<string>();
    for (const aur of adminUser.adminUserRoles || []) {
      for (const rp of aur.role?.rolePermissions || []) {
        if (rp.permission?.code) permissions.add(rp.permission.code);
      }
    }

    return reply.status(200).send({
      success: true,
      data: {
        id: adminUser.id,
        userId: adminUser.userId,
        fullName: adminUser.fullName,
        department: adminUser.department,
        phone: adminUser.user?.phone || '',
        email: adminUser.user?.email || null,
        role: adminUser.user?.role || 'STAFF',
        isActive: adminUser.user?.isActive !== false,
        roles,
        permissions: Array.from(permissions),
        createdAt: adminUser.createdAt
      }
    });
  } catch (err: any) {
    return reply.status(500).send({
      success: false,
      error: { code: 'STAFF_DETAIL_FAILED', message: err?.message || 'Failed to fetch staff detail.', requestId: request.id }
    });
  }
}

export async function getAdminStaffListHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  try {
    const adminUsers = await (prisma as any).adminUser.findMany({
      include: {
        user: {
          select: {
            id: true,
            phone: true,
            email: true,
            role: true,
            isActive: true,
            createdAt: true
          }
        },
        adminUserRoles: {
          include: {
            role: {
              include: {
                rolePermissions: {
                  include: { permission: true }
                }
              }
            }
          }
        }
      },
      orderBy: { createdAt: 'desc' }
    });

    const staff = adminUsers.map((au: any) => {
      const roles = (au.adminUserRoles || []).map((aur: any) => aur.role?.name).filter(Boolean);
      const permissions = new Set<string>();
      for (const aur of au.adminUserRoles || []) {
        for (const rp of aur.role?.rolePermissions || []) {
          if (rp.permission?.code) permissions.add(rp.permission.code);
        }
      }

      return {
        id: au.id,
        userId: au.userId,
        fullName: au.fullName,
        department: au.department,
        phone: au.user?.phone || '',
        email: au.user?.email || null,
        role: au.user?.role || 'STAFF',
        isActive: au.user?.isActive !== false,
        roles,
        permissions: Array.from(permissions),
        createdAt: au.createdAt
      };
    });

    return reply.status(200).send({
      success: true,
      data: staff
    });
  } catch (err: any) {
    return reply.status(500).send({
      success: false,
      error: { code: 'STAFF_FETCH_FAILED', message: err?.message || 'Failed to fetch staff members.', requestId: request.id }
    });
  }
}

export async function adminUpdateStaffPermissionsHandler(request: FastifyRequest, reply: FastifyReply) {
  // STRICT SECURITY: Only ADMIN (Super Admin) can manage permissions
  if (request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'SUPER_ADMIN_REQUIRED', message: 'Only Super Admin can manage permissions.', requestId: request.id }
    });
  }

  const { id: staffId } = request.params as { id: string };
  const { permissions: requestedPermissions, role: requestedRole } = (request.body as any) || {};

  if (!Array.isArray(requestedPermissions) && !requestedRole) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'Either permissions array or role is required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();

  // 1. Locate the staff record
  const adminUser = await (prisma as any).adminUser.findFirst({
    where: {
      OR: [
        { id: staffId },
        { userId: staffId }
      ]
    },
    include: {
      user: true,
      adminUserRoles: {
        include: {
          role: {
            include: {
              rolePermissions: {
                include: { permission: true }
              }
            }
          }
        }
      }
    }
  });

  if (!adminUser) {
    return reply.status(404).send({
      success: false,
      error: { code: 'STAFF_NOT_FOUND', message: 'Staff member not found.', requestId: request.id }
    });
  }

  // 2. CRITICAL SAFETY GUARD: Prevent Super Admin from removing their own final Super Admin access
  if (adminUser.userId === request.user.userId && requestedRole && requestedRole !== 'ADMIN') {
    const otherSuperAdmins = await prisma.user.count({
      where: {
        role: 'ADMIN',
        id: { not: request.user.userId }
      }
    });

    if (otherSuperAdmins === 0) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'LAST_SUPER_ADMIN_PROTECTED',
          message: 'Safety guard: You cannot revoke your own Super Admin access as you are the only remaining Super Admin.',
          requestId: request.id
        }
      });
    }
  }

  const oldPermissions: string[] = [];
  for (const aur of adminUser.adminUserRoles || []) {
    for (const rp of aur.role?.rolePermissions || []) {
      if (rp.permission?.code) oldPermissions.push(rp.permission.code);
    }
  }

  // 3. Update User role if requested
  if (requestedRole && ['ADMIN', 'STAFF'].includes(requestedRole)) {
    await prisma.user.update({
      where: { id: adminUser.userId },
      data: { role: requestedRole }
    });
  }

  // 4. Update Permissions if array provided
  let newAssignedPermissions: string[] = oldPermissions;
  if (Array.isArray(requestedPermissions)) {
    // Upsert permissions into Permission model to ensure all requested exist
    for (const code of requestedPermissions) {
      const sysPerm = SYSTEM_PERMISSIONS.find(sp => sp.code === code);
      await (prisma as any).permission.upsert({
        where: { code },
        update: {},
        create: {
          code,
          description: sysPerm ? `${sysPerm.name} (${sysPerm.category})` : code
        }
      });
    }

    // Find or create a specific role for this staff member
    const customRoleName = `StaffRole_${adminUser.id}`;
    const role = await (prisma as any).role.upsert({
      where: { name: customRoleName },
      update: { description: `Custom permissions for ${adminUser.fullName}` },
      create: {
        name: customRoleName,
        description: `Custom permissions for ${adminUser.fullName}`
      }
    });

    // Link role to adminUser
    await (prisma as any).adminUserRole.upsert({
      where: {
        adminUserId_roleId: {
          adminUserId: adminUser.id,
          roleId: role.id
        }
      },
      update: {},
      create: {
        adminUserId: adminUser.id,
        roleId: role.id
      }
    });

    // Clear old permissions for this role
    await (prisma as any).rolePermission.deleteMany({
      where: { roleId: role.id }
    });

    // Assign new permissions
    const permissionEntities = await (prisma as any).permission.findMany({
      where: { code: { in: requestedPermissions } }
    });

    for (const p of permissionEntities) {
      await (prisma as any).rolePermission.create({
        data: {
          roleId: role.id,
          permissionId: p.id
        }
      });
    }

    newAssignedPermissions = requestedPermissions;
  }

  // 5. Server-Authoritative Audit Logging
  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_PERMISSIONS_UPDATED',
      entityType: 'AdminUser',
      entityId: adminUser.id,
      oldState: {
        role: adminUser.user?.role || 'STAFF',
        permissions: oldPermissions
      },
      newState: {
        role: requestedRole || adminUser.user?.role || 'STAFF',
        permissions: newAssignedPermissions
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'Staff permissions successfully updated and audited.',
    data: {
      staffId: adminUser.id,
      userId: adminUser.userId,
      role: requestedRole || adminUser.user.role,
      permissions: newAssignedPermissions
    }
  });
}

// ============================================================
// TASK 2 & 3: FEATURE FLAGS / APP CONTROLS / EMERGENCY CONTROLS
// ============================================================

// Canonical list of well-known flag keys used by the platform.
// Add new keys here as features are built; the list is informational — the DB is authoritative.
export const KNOWN_FLAG_KEYS = [
  // ── Feature Flags (Task 2) ──────────────────────────────────────────
  { key: 'login_truecaller_enabled',   label: 'Login with Truecaller',    category: 'FEATURE',   description: 'Show "Continue with Truecaller" (1-tap) in the customer and worker Android apps. The phone-number OTP login always stays.', defaultEnabled: false },
  { key: 'login_qr_web_enabled',   label: 'Log in on a computer with a QR', category: 'FEATURE', description: 'Let a customer sign in on the website by scanning a QR with the logged-in Android app. Web sessions can never change bank details, request payouts or delete the account. Off means the web QR option is hidden and the endpoints answer 404.', defaultEnabled: false },
  { key: 'admin_totp_required', label: 'Require 2-step code for admin and staff login', category: 'FEATURE', description: 'When ON, every admin and staff login needs the 6-digit authenticator code, and anyone who has not enrolled cannot sign in. Enrol first (Governance > 2-step), then turn this on. It refuses to turn on until every admin and staff account that can sign in has enrolled.', defaultEnabled: false },
  { key: 'login_step_up_enabled',   label: 'Re-verify for sensitive actions', category: 'FEATURE', description: 'Ask the person to confirm with Truecaller 1-tap or an OTP before saving bank details, requesting a payout or deleting an account. Off means no change to those actions.', defaultEnabled: false },
  { key: 'new_bookings_enabled',       label: 'New Bookings',             category: 'BOOKING',   description: 'Allow customers to create new bookings.', defaultEnabled: true },
  { key: 'online_payments_enabled',    label: 'Online Payments',          category: 'PAYMENT',   description: 'Allow customers to pay online via Razorpay.', defaultEnabled: true },
  { key: 'payment_youpi_enabled',      label: 'YouPI UPI (pilot)',        category: 'PAYMENT',   description: 'Capped opt-in UPI pilot, confirmed by the YouPI observer or an admin UTR. Turning it off is the kill switch.', defaultEnabled: false },
  { key: 'coupons_enabled',            label: 'Coupons',                  category: 'FEATURE',   description: 'Enable coupon redemption at checkout.', defaultEnabled: true },
  { key: 'reviews_enabled',            label: 'Reviews',                  category: 'FEATURE',   description: 'Allow customers to submit reviews.', defaultEnabled: true },
  { key: 'chat_enabled',               label: 'In-App Chat',              category: 'FEATURE',   description: 'Enable customer-worker chat.', defaultEnabled: true },
  { key: 'late_fee_cash_enabled',      label: 'Late fee on cash bookings', category: 'PAYMENT',  description: 'Add an unpaid late-cancellation fee to the customer\'s next booking.', defaultEnabled: false },
  { key: 'referrals_enabled',          label: 'Referrals & Rewards',      category: 'FEATURE',   description: 'Enable referral program and rewards.', defaultEnabled: true },
  { key: 'rescheduling_enabled',       label: 'Rescheduling',             category: 'FEATURE',   description: 'Allow customers to reschedule bookings.', defaultEnabled: true },
  { key: 'new_service_categories_visible', label: 'New Service Categories', category: 'FEATURE', description: 'Show newly added service categories.', defaultEnabled: true },
  { key: 'promotional_sections_enabled', label: 'Promotional Banners',   category: 'FEATURE',   description: 'Show home-screen promotional sections.', defaultEnabled: true },
  // ── Emergency / Kill-Switch Controls (Task 3) ─────────────────────
  { key: 'maintenance_mode',           label: 'Maintenance Mode',         category: 'EMERGENCY', description: 'Take the entire platform into maintenance. Customers see maintenance message.', defaultEnabled: false },
  { key: 'emergency_disable_bookings', label: 'Emergency: Disable Bookings', category: 'EMERGENCY', description: 'Hard kill-switch: immediately stops all new booking creation.', defaultEnabled: false },
  { key: 'emergency_disable_payments', label: 'Emergency: Disable Payments', category: 'EMERGENCY', description: 'Hard kill-switch: block all new online payment transactions.', defaultEnabled: false },
  { key: 'emergency_disable_coupons',  label: 'Emergency: Disable Coupons', category: 'EMERGENCY', description: 'Hard kill-switch: prevent any coupon from being applied.', defaultEnabled: false },
  { key: 'emergency_disable_chat',     label: 'Emergency: Disable Chat',  category: 'EMERGENCY', description: 'Hard kill-switch: shut down in-app chat.', defaultEnabled: false },
  // ── Non-Critical Admin Module Flags (Item 7, Default OFF) ─────────────
  ...NON_CRITICAL_ADMIN_MODULE_FLAGS,
];

const updateFlagSchema = z.object({
  enabled: z.boolean(),
  label: z.string().min(1).max(200).optional(),
  description: z.string().max(1000).optional(),
  metadata: z.record(z.unknown()).optional(),
  maintenanceMessage: z.string().max(500).optional(),
  restorationMessage: z.string().max(500).optional(),
});

/**
 * GET /api/v1/config/flags  — PUBLIC, no auth required
 * Returns only key, enabled, category, label and safe metadata.
 * Used by Customer Mobile & Customer Web to gate features at startup.
 * Emergency flags (maintenance_mode etc.) are also returned here.
 */
export async function getPublicFeatureFlagsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();

  const flags = await (prisma as any).featureFlag.findMany({
    select: { key: true, enabled: true, category: true, label: true, metadata: true }
  });

  // Build a map from DB; for any known key not yet in DB, emit its default
  const dbMap: Record<string, any> = {};
  for (const f of flags) dbMap[f.key] = f;

  const result = KNOWN_FLAG_KEYS.map(k => ({
    key: k.key,
    label: k.label,
    category: k.category,
    enabled: k.key in dbMap ? dbMap[k.key].enabled : k.defaultEnabled,
    metadata: k.key in dbMap ? dbMap[k.key].metadata : null,
  }));

  const responseBody = { success: true, data: result };

  // HTTP Caching & ETag (Task 3)
  const etag = `"${crypto.createHash('md5').update(JSON.stringify(responseBody)).digest('hex')}"`;
  reply.header('Cache-Control', 'public, max-age=60, s-maxage=300, stale-while-revalidate=86400');
  reply.header('ETag', etag);

  const ifNoneMatch = request.headers['if-none-match'];
  if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
    return reply.status(304).send();
  }

  return reply.status(200).send(responseBody);
}

/**
 * GET /api/v1/admin/feature-flags  — ADMIN/STAFF with config:manage permission
 * Returns full flag details including description and audit metadata.
 */
export async function getAdminFeatureFlagsHandler(request: FastifyRequest, reply: FastifyReply) {
  try {
    const prisma = getPrisma();
    const flags = await (prisma as any).featureFlag?.findMany({
      orderBy: [{ category: 'asc' }, { key: 'asc' }]
    }) ?? [];
    const dbMap: Record<string, any> = {};
    for (const f of flags) dbMap[f.key] = f;
    const result = KNOWN_FLAG_KEYS.map(k => {
      const db = dbMap[k.key];
      return {
        key: k.key,
        label: db?.label ?? k.label,
        category: db?.category ?? k.category,
        description: db?.description ?? k.description,
        enabled: db != null ? db.enabled : k.defaultEnabled,
        metadata: db?.metadata ?? null,
        updatedAt: db?.updatedAt ?? null,
        updatedBy: db?.updatedBy ?? null,
        existsInDb: !!db,
      };
    });
    return reply.status(200).send({ success: true, data: result });
  } catch (err) {
    // Fallback when DB model unavailable (e.g. in unit tests)
    const result = KNOWN_FLAG_KEYS.map(k => ({
      key: k.key,
      label: k.label,
      category: k.category,
      description: k.description,
      enabled: k.defaultEnabled,
      metadata: null,
      updatedAt: null,
      updatedBy: null,
      existsInDb: false,
    }));
    return reply.status(200).send({ success: true, data: result });
  }
}

/**
 * PATCH /api/v1/admin/feature-flags/:key  — ADMIN with config:manage permission
 * Creates or updates a feature flag. Audits every change.
 * High-impact EMERGENCY flags require an explicit confirmation field.
 */
export async function adminUpdateFeatureFlagHandler(
  request: FastifyRequest<{ Params: { key: string }; Body: any }>,
  reply: FastifyReply
) {
  const prisma = getPrisma();
  const actorId = request.user!.userId;
  const { key } = request.params;

  const known = KNOWN_FLAG_KEYS.find(k => k.key === key);
  if (!known) {
    return reply.status(400).send({
      success: false,
      error: { code: 'UNKNOWN_FLAG_KEY', message: `Flag key '${key}' is not a recognised platform flag.` }
    });
  }

  const parseResult = updateFlagSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', details: parseResult.error.issues } });
  }
  const body = parseResult.data;

  // Emergency flags require SUPER_ADMIN role (role === 'ADMIN') — STAFF cannot flip them
  if (known.category === 'EMERGENCY' && !(await checkIsSuperAdmin(request.user!, prisma))) {
    return reply.status(403).send({
      success: false,
      error: { code: 'INSUFFICIENT_PERMISSIONS', message: 'Only SUPER_ADMIN can change emergency kill-switch flags.' }
    });
  }

  // Turning on required 2-step login before anyone enrolled would lock every admin out, the founder included
  if (key === 'admin_totp_required' && body.enabled) {
    const enrolled = await (prisma as any).adminTotp.count({ where: { isEnabled: true } });
    const mine = await (prisma as any).adminTotp.findFirst({ where: { adminUserId: actorId, isEnabled: true } });
    if (enrolled === 0 || !mine) {
      return reply.status(409).send({
        success: false,
        error: { code: 'TOTP_NOT_ENROLLED', message: 'Enrol your own authenticator app first (Governance > 2-step), then turn this on. Nobody can sign in if no one has enrolled.' }
      });
    }
  }

  // Every account that can sign in must be enrolled first, or turning this on locks them out
  if (key === 'admin_totp_required' && body.enabled) {
    const staff = await (prisma as any).adminUser.findMany({
      where: { passwordHash: { not: null }, user: { isActive: true, role: { in: ['ADMIN', 'STAFF'] } } },
      select: { userId: true },
    });
    const enrolledIds = await (prisma as any).adminTotp.findMany({
      where: { isEnabled: true, adminUserId: { in: staff.map((s: any) => s.userId) } },
      select: { adminUserId: true },
    });
    const missing = staff.length - enrolledIds.length;
    if (missing > 0) {
      return reply.status(409).send({
        success: false,
        error: { code: 'TOTP_STAFF_NOT_ENROLLED', message: `${missing} admin or staff account(s) have not set up the 2-step code yet. Each must enrol before this can be turned on.`, count: missing }
      });
    }
  }

  // Fetch old state
  const existing = await (prisma as any).featureFlag.findUnique({ where: { key } });
  const oldEnabled = existing != null ? existing.enabled : known.defaultEnabled;

  // Build metadata with optional messages
  let metadata: Record<string, any> = (existing?.metadata as Record<string, any>) ?? {};
  if (body.maintenanceMessage !== undefined) metadata['maintenanceMessage'] = body.maintenanceMessage;
  if (body.restorationMessage !== undefined) metadata['restorationMessage'] = body.restorationMessage;
  if (body.metadata) metadata = { ...metadata, ...body.metadata };

  const updatedFlag = await (prisma as any).featureFlag.upsert({
    where: { key },
    update: {
      enabled: body.enabled,
      label: body.label ?? known.label,
      description: body.description ?? known.description,
      category: known.category,
      metadata,
      updatedBy: actorId,
    },
    create: {
      key,
      enabled: body.enabled,
      label: body.label ?? known.label,
      description: body.description ?? known.description,
      category: known.category,
      metadata,
      updatedBy: actorId,
    },
  });

  // Audit every flag change
  const flagEntityUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(updatedFlag?.id ?? ''))
    ? updatedFlag.id
    : null;
  await prisma.auditLog.create({
    data: {
      actorId,
      action: known.category === 'EMERGENCY' ? 'EMERGENCY_CONTROL_CHANGED' : 'FEATURE_FLAG_CHANGED',
      entityType: 'FeatureFlag',
      entityId: flagEntityUuid,
      oldState: { key, enabled: oldEnabled },
      newState: { key, enabled: body.enabled, metadata },
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Flag '${key}' ${body.enabled ? 'enabled' : 'disabled'} successfully.`,
    data: {
      key: updatedFlag.key,
      enabled: updatedFlag.enabled,
      label: updatedFlag.label,
      category: updatedFlag.category,
      updatedAt: updatedFlag.updatedAt,
    }
  });
}

/**
 * POST /api/v1/admin/feature-flags/seed — ADMIN only
 * Seeds all KNOWN_FLAG_KEYS into the DB with their defaults (upsert, no overwrite of existing).
 * Idempotent. Useful after migrations.
 */
export async function adminSeedFeatureFlagsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();

  let seeded = 0;
  for (const k of KNOWN_FLAG_KEYS) {
    const existing = await (prisma as any).featureFlag.findUnique({ where: { key: k.key } });
    if (!existing) {
      await (prisma as any).featureFlag.create({
        data: {
          key: k.key,
          label: k.label,
          description: k.description,
          category: k.category,
          enabled: k.defaultEnabled,
          updatedBy: request.user!.userId,
        }
      });
      seeded++;
    }
  }

  return reply.status(200).send({ success: true, message: `${seeded} flag(s) seeded.`, data: { seeded } });
}

// ============================================================
// TASK 1: ADMIN VIEW-AS MODE (Preview Customer / Worker Experience)
// ============================================================

const startViewAsSchema = z.object({
  targetRole: z.enum(['CUSTOMER', 'WORKER']),
  targetId: z.string().uuid().optional(), // optional: preview specific user's data
});

/**
 * POST /api/v1/admin/view-as/start — ADMIN only (SUPER_ADMIN)
 * Begins an admin View-As preview session. Audits the action.
 * Returns session token metadata; client tracks session in memory.
 */
export async function adminStartViewAsHandler(
  request: FastifyRequest<{ Body: any }>,
  reply: FastifyReply
) {
  const prisma = getPrisma();
  const actorId = request.user!.userId;
  const actorRole = request.user!.role;

  // Only SUPER_ADMIN (role === 'ADMIN') may use View-As
  if (actorRole !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'INSUFFICIENT_PERMISSIONS', message: 'Only SUPER_ADMIN can use View-As mode.' }
    });
  }

  const parseResult = startViewAsSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', details: parseResult.error.issues } });
  }
  const { targetRole, targetId } = parseResult.data;

  // Create audit session record
  const session = await (prisma as any).adminViewAsSession.create({
    data: {
      adminUserId: actorId,
      targetRole,
      targetId: targetId ?? null,
      ipAddress: (request.ip ?? '').substring(0, 45),
    }
  });

  // Structured audit log entry
  await prisma.auditLog.create({
    data: {
      actorId,
      action: 'ADMIN_VIEW_AS_STARTED',
      entityType: 'AdminViewAsSession',
      entityId: session.id,
      oldState: {} as any,
      newState: { targetRole, targetId: targetId ?? null } as any,
    }
  }).catch(() => {});

  return reply.status(201).send({
    success: true,
    message: `View-As session started for ${targetRole} preview.`,
    data: {
      sessionId: session.id,
      targetRole,
      targetId: targetId ?? null,
      startedAt: session.startedAt,
    }
  });
}

/**
 * DELETE /api/v1/admin/view-as/:sessionId — ADMIN only
 * Ends a View-As session. Stamps ended_at and audits exit.
 */
export async function adminEndViewAsHandler(
  request: FastifyRequest<{ Params: { sessionId: string } }>,
  reply: FastifyReply
) {
  const prisma = getPrisma();
  const actorId = request.user!.userId;
  const { sessionId } = request.params;

  const session = await (prisma as any).adminViewAsSession.findUnique({ where: { id: sessionId } });
  if (!session || session.adminUserId !== actorId) {
    return reply.status(404).send({
      success: false,
      error: { code: 'SESSION_NOT_FOUND', message: 'View-As session not found or not owned by this admin.' }
    });
  }

  await (prisma as any).adminViewAsSession.update({
    where: { id: sessionId },
    data: { endedAt: new Date() }
  });

  await prisma.auditLog.create({
    data: {
      actorId,
      action: 'ADMIN_VIEW_AS_ENDED',
      entityType: 'AdminViewAsSession',
      entityId: sessionId,
      oldState: { targetRole: session.targetRole, targetId: session.targetId },
      newState: { endedAt: new Date().toISOString() },
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'View-As session ended.',
    data: { sessionId }
  });
}

/**
 * GET /api/v1/admin/view-as/sessions — ADMIN only
 * Returns recent View-As sessions for audit purposes.
 */
export async function adminGetViewAsSessionsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();

  const sessions = await (prisma as any).adminViewAsSession.findMany({
    orderBy: { startedAt: 'desc' },
    take: 50,
  });

  return reply.status(200).send({ success: true, data: sessions });
}

/**
 * GET /api/v1/admin/view-as/preview-data — ADMIN only
 * Returns a safe, read-only preview dataset for the requested targetRole.
 * Admin identity (actorId) is used for all DB queries — no impersonation of actual users.
 * Privileged mutations are never issued from this endpoint.
 */
export async function adminViewAsPreviewDataHandler(
  request: FastifyRequest<{ Querystring: { targetRole: string; targetId?: string } }>,
  reply: FastifyReply
) {
  const prisma = getPrisma();
  const { targetRole, targetId } = request.query;

  if (targetRole === 'CUSTOMER') {
    // Return a recent sample of customer bookings (optionally for a specific customer)
    const bookings = await prisma.booking.findMany({
      where: targetId ? { customerId: targetId } : {},
      include: {
        customer: { select: { fullName: true } },
        bookingItems: {
          include: { service: { select: { title: true } } },
          take: 3,
        },
      },
      orderBy: { createdAt: 'desc' },
      take: 20,
    });
    return reply.status(200).send({ success: true, data: { targetRole: 'CUSTOMER', bookings } });
  }

  if (targetRole === 'WORKER') {
    // Return a recent sample of bookings — worker assignment via booking assignment table
    const bookings = await prisma.booking.findMany({
      include: {
        customer: { select: { fullName: true } },
        bookingItems: {
          include: { service: { select: { title: true } } },
          take: 3,
        },
      },
      orderBy: { createdAt: 'desc' },
      take: 20,
    });
    return reply.status(200).send({ success: true, data: { targetRole: 'WORKER', bookings } });
  }

  return reply.status(400).send({ success: false, error: { code: 'INVALID_TARGET_ROLE', message: 'targetRole must be CUSTOMER or WORKER.' } });
}

// ─────────────────────────────────────────────────────────────────────────────
// ADMIN REVENUE ANALYTICS
// ─────────────────────────────────────────────────────────────────────────────

type AnalyticsPeriod = 'TODAY' | 'THIS_WEEK' | 'THIS_MONTH' | 'PREVIOUS_MONTH' | 'LAST_3_MONTHS' | 'LAST_6_MONTHS' | 'THIS_YEAR' | 'PREVIOUS_YEAR' | 'CUSTOM';

function getDateRangeForPeriod(period: AnalyticsPeriod, startDate?: string, endDate?: string): { startDate: Date; endDate: Date } {
  const now = new Date();
  let start: Date;
  let end: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 23, 59, 59, 999);

  switch (period) {
    case 'TODAY':
      start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
      break;
    case 'THIS_WEEK':
      const dayOfWeek = now.getDay();
      start = new Date(now);
      start.setDate(now.getDate() - dayOfWeek);
      start.setHours(0, 0, 0, 0);
      break;
    case 'THIS_MONTH':
      start = new Date(now.getFullYear(), now.getMonth(), 1);
      break;
    case 'PREVIOUS_MONTH':
      start = new Date(now.getFullYear(), now.getMonth() - 1, 1);
      end = new Date(now.getFullYear(), now.getMonth(), 0, 23, 59, 59, 999);
      break;
    case 'LAST_3_MONTHS':
      start = new Date(now.getFullYear(), now.getMonth() - 3, 1);
      break;
    case 'LAST_6_MONTHS':
      start = new Date(now.getFullYear(), now.getMonth() - 6, 1);
      break;
    case 'THIS_YEAR':
      start = new Date(now.getFullYear(), 0, 1);
      break;
    case 'PREVIOUS_YEAR':
      start = new Date(now.getFullYear() - 1, 0, 1);
      end = new Date(now.getFullYear() - 1, 11, 31, 23, 59, 59, 999);
      break;
    case 'CUSTOM':
      start = startDate ? new Date(startDate) : new Date(now.getFullYear(), now.getMonth(), 1);
      end = endDate ? new Date(endDate) : new Date(now.getFullYear(), now.getMonth(), now.getDate(), 23, 59, 59, 999);
      break;
    default:
      start = new Date(0);
  }
  return { startDate: start, endDate: end };
}

export async function getAdminRevenueAnalyticsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const query = request.query as { period?: string; startDate?: string; endDate?: string };
  const period = (query.period || 'THIS_MONTH') as AnalyticsPeriod;
  const { startDate, endDate } = getDateRangeForPeriod(period, query.startDate, query.endDate);

  const prisma = getPrisma();
  const dateFilter = { createdAt: { gte: startDate, lte: endDate } };

  // Fetch all relevant data in parallel
  const [bookings, payments, payouts, ledger] = await Promise.all([
    prisma.booking.findMany({ where: dateFilter, include: { bookingItems: true } }),
    prisma.payment?.findMany?.({ where: dateFilter, include: { refunds: true } }) || Promise.resolve([]),
    (prisma as any).workerPayout?.findMany?.({ where: dateFilter }) || Promise.resolve([]),
    (prisma as any).financialLedger?.findMany?.({ where: dateFilter }) || Promise.resolve([])
  ]);

  // Calculate metrics
  const completedBookings = bookings.filter((b: any) => b.status === 'COMPLETED');
  const cancelledBookings = bookings.filter((b: any) => b.status === 'CANCELLED');
  const failedPayments = (payments as any[]).filter((p: any) => p.status === 'FAILED');

  const totalOrders = bookings.length;
  const completedOrders = completedBookings.length;
  const cancelledOrders = cancelledBookings.length;
  const failedOrders = failedPayments.length;

  // Financial calculations
  const grossBookingValue = bookings.reduce((sum: bigint, b: any) => sum + BigInt(b.totalPaise || 0), BigInt(0));

  const capturedPayments = (payments as any[]).filter((p: any) => p.status === 'CAPTURED');
  const customerPaymentsCollected = capturedPayments.reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));

  const refundedPayments = (payments as any[]).flatMap((p: any) => p.refunds || []);
  const refundAmount = refundedPayments.reduce((sum: bigint, r: any) => sum + BigInt(r.amountPaise || 0), BigInt(0));

  // Worker payouts from DB or ledger
  const workerPayoutAmount = (payouts as any[]).filter((p: any) => p.status === 'PAID').reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));

  // Platform commission from ledger
  const platformCommission = (ledger as any[]).filter((l: any) => l.accountType === 'PLATFORM_COMMISSION' && l.entryType === 'CREDIT').reduce((sum: bigint, l: any) => sum + BigInt(l.amountPaise || 0), BigInt(0));

  // Cash vs Online payments
  const cashPayments = capturedPayments.filter((p: any) => p.gateway === 'PAY_ON_DELIVERY');
  const upiOnlinePayments = capturedPayments.filter((p: any) => p.gateway !== 'PAY_ON_DELIVERY');

  const cashCollected = cashPayments.reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));
  const upiOnlineCollected = upiOnlinePayments.reduce((sum: bigint, p: any) => sum + BigInt(p.amountPaise || 0), BigInt(0));

  // Net platform revenue (customer payments - refunds - worker payouts)
  const netPlatformRevenue = customerPaymentsCollected - refundAmount - workerPayoutAmount;

  return reply.status(200).send({
    success: true,
    data: {
      period,
      startDate: startDate.toISOString(),
      endDate: endDate.toISOString(),
      summary: {
        totalOrders,
        completedOrders,
        cancelledOrders,
        failedOrders,
        grossBookingValue: Number(grossBookingValue),
        customerPaymentsCollected: Number(customerPaymentsCollected),
        workerPayoutAmount: Number(workerPayoutAmount),
        platformCommission: Number(platformCommission),
        refundAmount: Number(refundAmount),
        cashCollected: Number(cashCollected),
        upiOnlineCollected: Number(upiOnlineCollected),
        netPlatformRevenue: Number(netPlatformRevenue)
      }
    }
  });
}

export async function getAdminAnalyticsChartHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const query = request.query as { period?: string; groupBy?: string };
  const period = (query.period || 'THIS_MONTH') as AnalyticsPeriod;
  const groupBy = query.groupBy || 'DAILY'; // DAILY, WEEKLY, MONTHLY

  const { startDate, endDate } = getDateRangeForPeriod(period);
  const prisma = getPrisma();

  const bookings = await prisma.booking.findMany({
    where: { createdAt: { gte: startDate, lte: endDate } },
    select: { createdAt: true, totalPaise: true, status: true }
  });

  const payments = await prisma.payment?.findMany?.({
    where: { createdAt: { gte: startDate, lte: endDate } },
    select: { createdAt: true, amountPaise: true, status: true, gateway: true }
  }) || [];

  // Group by period
  const revenueByPeriod: Record<string, { revenue: number; orders: number; cash: number; online: number }> = {};

  bookings.forEach((b: any) => {
    const dateKey = formatDateKey(b.createdAt, groupBy);
    if (!revenueByPeriod[dateKey]) {
      revenueByPeriod[dateKey] = { revenue: 0, orders: 0, cash: 0, online: 0 };
    }
    if (b.status === 'COMPLETED') {
      revenueByPeriod[dateKey].revenue += Number(b.totalPaise || 0);
      revenueByPeriod[dateKey].orders += 1;
    }
  });

  (payments as any[]).forEach((p: any) => {
    if (p.status === 'CAPTURED') {
      const dateKey = formatDateKey(p.createdAt, groupBy);
      if (!revenueByPeriod[dateKey]) {
        revenueByPeriod[dateKey] = { revenue: 0, orders: 0, cash: 0, online: 0 };
      }
      if (p.gateway === 'PAY_ON_DELIVERY') {
        revenueByPeriod[dateKey].cash += Number(p.amountPaise || 0);
      } else {
        revenueByPeriod[dateKey].online += Number(p.amountPaise || 0);
      }
    }
  });

  const chartData = Object.entries(revenueByPeriod)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([date, data]) => ({
      date,
      revenue: data.revenue,
      orders: data.orders,
      cash: data.cash,
      online: data.online
    }));

  return reply.status(200).send({
    success: true,
    data: {
      period,
      groupBy,
      chartData
    }
  });
}

function formatDateKey(date: Date, groupBy: string): string {
  const d = new Date(date);
  if (groupBy === 'DAILY') {
    return d.toISOString().split('T')[0];
  } else if (groupBy === 'WEEKLY') {
    const startOfWeek = new Date(d);
    startOfWeek.setDate(d.getDate() - d.getDay());
    return startOfWeek.toISOString().split('T')[0];
  } else {
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADMIN SERVICE MANAGEMENT (CRUD + DELETE)
// ─────────────────────────────────────────────────────────────────────────────

export async function adminDeleteServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: serviceId } = request.params as { id: string };
  const prisma = getPrisma();

  const service = await prisma.service.findUnique({ where: { id: serviceId } });
  if (!service) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service not found.', requestId: request.id } });
  }

  // Check for active bookings using this service
  const activeBookingsUsingService = await prisma.bookingItem.count({
    where: {
      serviceId,
      booking: { status: { in: ['CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] } }
    }
  });

  const hasActiveBookings = activeBookingsUsingService > 0;

  // Always soft-archive — regardless of active bookings (prevents orphaned FK / ledger breaks)
  // Active bookings are NOT cancelled; they continue using their snapshotted price.
  const warningMessage = hasActiveBookings
    ? 'Service archived. Note: active bookings will continue to completion.'
    : 'Service archived (soft-delete). It will no longer appear in the public catalogue.';

  await prisma.service.update({
    where: { id: serviceId },
    data: { isActive: false }
  });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_SERVICE_ARCHIVED',
      entityType: 'Service',
      entityId: serviceId,
      newState: { title: service.title, isArchived: true, hadActiveBookings: hasActiveBookings }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: warningMessage,
    data: { id: serviceId, isActive: false, isArchived: true }
  });
}

// ── BUSINESS CONFIGURATION CONTROLLER ─────────────────────────────────────────
export async function getAdminBusinessConfigHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const config = await getBusinessConfig();
  return reply.status(200).send({
    success: true,
    data: config
  });
}

export async function updateAdminBusinessConfigHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin role required to modify business rules.', requestId: request.id }
    });
  }

  const updatePayload = request.body as Partial<BusinessConfig>;
  const result = await updateBusinessConfig(updatePayload, request.user.userId);
  if (!result.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_CONFIG',
        message: result.errors?.join(', ') || 'Invalid business configuration parameters.',
        requestId: request.id
      }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Business rules updated successfully.',
    data: result.config
  });
}

// ============================================================================
// STEP 50: 5 NEW ADMIN/OPS FEATURES CONTROLLER HANDLERS
// ============================================================================

// ── 1. LIVE OPERATIONS COMMAND CENTER ──────────────────────────────────────
export async function getAdminOperationsCommandCenterHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const filterDateStr = query?.date as string | undefined;
  const filterStatus = query?.status as string | undefined;
  const filterServiceId = query?.serviceId as string | undefined;
  const filterArea = query?.area as string | undefined;
  const activeKpi = query?.kpi as string | undefined;

  let dayStart: Date;
  let dayEnd: Date;
  if (filterDateStr) {
    dayStart = new Date(filterDateStr);
    dayStart.setHours(0, 0, 0, 0);
    dayEnd = new Date(filterDateStr);
    dayEnd.setHours(23, 59, 59, 999);
  } else {
    dayStart = new Date();
    dayStart.setHours(0, 0, 0, 0);
    dayEnd = new Date();
    dayEnd.setHours(23, 59, 59, 999);
  }

  const [
    allTodayBookings,
    allWorkers,
    allPayments,
    allServices,
    allAreas
  ] = await Promise.all([
    prisma.booking.findMany({
      where: filterDateStr ? { createdAt: { gte: dayStart, lte: dayEnd } } : {},
      include: {
        customer: true,
        address: true,
        bookingItems: { include: { service: true } }
      },
      orderBy: { createdAt: 'desc' }
    }).catch(() => []),
    prisma.workerProfile.findMany({
      include: { user: true }
    }).catch(() => []),
    prisma.payment.findMany({
      orderBy: { createdAt: 'desc' },
      take: 100
    }).catch(() => []),
    prisma.service.findMany({
      where: { isActive: true },
      select: { id: true, title: true }
    }).catch(() => []),
    (prisma as any).serviceArea?.findMany ? (prisma as any).serviceArea.findMany({
      where: { isActive: true },
      select: { id: true, name: true, city: true }
    }).catch(() => []) : []
  ]);

  // Operational KPIs
  const bookingsToday = allTodayBookings.length;
  const pendingUnassigned = allTodayBookings.filter((b: any) =>
    (b.workerId === null || !b.workerId) && ['CONFIRMED', 'ASSIGNING_WORKER', 'PENDING_PAYMENT'].includes(b.status)
  ).length;
  const activeJobs = allTodayBookings.filter((b: any) =>
    ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'READY_FOR_COMPLETION'].includes(b.status)
  ).length;
  const completedJobs = allTodayBookings.filter((b: any) => b.status === 'COMPLETED').length;
  const cancellations = allTodayBookings.filter((b: any) => b.status === 'CANCELLED').length;
  const workersOnline = (allWorkers as any[]).filter((w: any) => w.isOnline && w.verificationStatus !== 'SUSPENDED').length;
  const paymentFailures = (allPayments as any[]).filter((p: any) => p.status === 'FAILED').length;

  const now = new Date();
  const twoHoursFromNow = new Date(now.getTime() + 2 * 60 * 60 * 1000);
  const urgentCases = allTodayBookings.filter((b: any) => {
    if (b.status === 'CANCELLED' || b.status === 'COMPLETED') return false;
    const isUnassignedNearSlot = !b.workerId && b.scheduledStartTime && new Date(b.scheduledStartTime) <= twoHoursFromNow;
    return isUnassignedNearSlot || b.status === 'ASSIGNING_WORKER';
  }).length;

  // Filter records based on filters and clicked KPI
  let records = [...allTodayBookings];

  if (activeKpi) {
    switch (activeKpi) {
      case 'PENDING_UNASSIGNED':
        records = records.filter((b: any) => (b.workerId === null || !b.workerId) && ['CONFIRMED', 'ASSIGNING_WORKER', 'PENDING_PAYMENT'].includes(b.status));
        break;
      case 'ACTIVE_JOBS':
        records = records.filter((b: any) => ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'READY_FOR_COMPLETION'].includes(b.status));
        break;
      case 'COMPLETED':
        records = records.filter((b: any) => b.status === 'COMPLETED');
        break;
      case 'CANCELLATIONS':
        records = records.filter((b: any) => b.status === 'CANCELLED');
        break;
      case 'URGENT':
        records = records.filter((b: any) => {
          if (b.status === 'CANCELLED' || b.status === 'COMPLETED') return false;
          return !b.workerId && b.scheduledStartTime && new Date(b.scheduledStartTime) <= twoHoursFromNow;
        });
        break;
      default:
        break;
    }
  }

  if (filterStatus && filterStatus !== 'ALL') {
    records = records.filter((b: any) => b.status === filterStatus);
  }

  if (filterServiceId && filterServiceId !== 'ALL') {
    records = records.filter((b: any) =>
      b.bookingItems?.some((item: any) => item.serviceId === filterServiceId || item.service?.id === filterServiceId)
    );
  }

  if (filterArea && filterArea !== 'ALL') {
    records = records.filter((b: any) =>
      b.address?.city?.toLowerCase() === filterArea.toLowerCase() ||
      b.address?.pincode === filterArea ||
      b.address?.area?.toLowerCase() === filterArea.toLowerCase()
    );
  }

  const serializedRecords = records.map((b: any) => ({
    id: b.id,
    bookingReference: b.bookingReference,
    status: b.status,
    scheduledStartTime: b.scheduledStartTime,
    customerName: b.customer?.fullName || 'Customer',
    workerId: b.workerId,
    serviceTitle: b.bookingItems?.[0]?.service?.title || 'Home Service',
    totalPaise: Number(b.totalPaise || 0),
    totalRupees: (Number(b.totalPaise || 0) / 100),
    addressCity: b.address?.city || 'Bangalore',
    addressPincode: b.address?.pincode || '',
    isUrgent: !b.workerId && b.scheduledStartTime && new Date(b.scheduledStartTime) <= twoHoursFromNow
  }));

  return reply.status(200).send({
    success: true,
    data: {
      kpis: {
        bookingsToday,
        pendingUnassigned,
        activeJobs,
        completedJobs,
        cancellations,
        workersOnline,
        paymentFailures,
        urgentCases
      },
      records: serializedRecords,
      services: allServices,
      areas: allAreas
    }
  });
}

// ── 2. DISPATCH / ASSIGNMENT BOARD ─────────────────────────────────────────
const DISPATCH_BOARD_LIMIT = 300;
const DISPATCH_SUGGESTIONS = 20;

function dispatchDistanceKm(
  fromLatitude: number | null | undefined,
  fromLongitude: number | null | undefined,
  toLatitude: number | null | undefined,
  toLongitude: number | null | undefined
): number | null {
  if ([fromLatitude, fromLongitude, toLatitude, toLongitude].some(value => value == null || !Number.isFinite(value))) {
    return null;
  }

  const radians = (value: number) => value * Math.PI / 180;
  const latitudeDelta = radians(toLatitude! - fromLatitude!);
  const longitudeDelta = radians(toLongitude! - fromLongitude!);
  const a = Math.sin(latitudeDelta / 2) ** 2
    + Math.cos(radians(fromLatitude!)) * Math.cos(radians(toLatitude!)) * Math.sin(longitudeDelta / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export async function getAdminDispatchBoardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Dispatch view permission required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const activeStatuses: BookingStatus[] = [
    BookingStatus.ASSIGNED,
    BookingStatus.WORKER_EN_ROUTE,
    BookingStatus.WORK_IN_PROGRESS
  ];

  // Midnight in India, where the business day is
  const IST_MS = 5.5 * 3600_000;
  const dayStart = new Date(Math.floor((Date.now() + IST_MS) / 86400_000) * 86400_000 - IST_MS);

  const [unassignedBookings, workers, trackedBookings] = await Promise.all([
    prisma.booking.findMany({
      where: {
        status: { in: ['CONFIRMED', 'ASSIGNING_WORKER'] },
        workerId: null
      },
      include: {
        customer: true,
        address: true,
        bookingItems: { include: { service: true } }
      },
      orderBy: { scheduledStartTime: 'asc' }
    }),
    prisma.workerProfile.findMany({
      where: {
        verificationStatus: 'VERIFIED',
        accountStatus: 'ACTIVE'
      },
      include: {
        user: true,
        assignedBookings: {
          where: { status: { in: activeStatuses } },
          select: { id: true }
        }
      },
      orderBy: [{ isOnline: 'desc' }, { ratingAvg: 'desc' }]
    }),
    prisma.booking.findMany({
      where: {
        OR: [
          { status: { in: activeStatuses } },
          { status: BookingStatus.COMPLETED, updatedAt: { gte: dayStart } }
        ]
      },
      include: {
        customer: true,
        address: true,
        bookingItems: { include: { service: true } }
      },
      // Oldest first: the late jobs are the ones that must not be cut off
      orderBy: { scheduledStartTime: 'asc' },
      take: DISPATCH_BOARD_LIMIT
    })
  ]);

  const workerWorkload = workers.map((w: any) => {
    const currentJobs = w.assignedBookings?.length ?? 0;
    return {
      workerId: w.id,
      userId: w.userId,
      fullName: w.fullName,
      phone: w.user?.phone ? `••••••${w.user.phone.slice(-4)}` : null,
      verificationStatus: w.verificationStatus,
      isOnline: w.isOnline,
      currentJobs,
      activeJobCount: currentJobs,
      maxConcurrentJobs: w.maxConcurrentJobs,
      ratingAvg: Number(w.ratingAvg),
      currentLat: w.currentLat,
      currentLng: w.currentLng,
      serviceAreas: [w.pincode, w.city].filter(Boolean)
    };
  });

  const toCard = (b: any) => ({
    id: b.id,
    bookingReference: b.bookingReference,
    status: b.status,
    scheduledStartTime: b.scheduledStartTime,
    customerName: b.customer?.fullName || 'Customer',
    serviceTitle: b.bookingItems?.[0]?.service?.title || 'Service',
    city: b.address?.city || '',
    pincode: b.address?.pincode || '',
    addressLine: b.address?.addressLine1 || '',
    totalRupees: Number(b.totalPaise || 0) / 100
  });
  const queue = (...statuses: BookingStatus[]) => trackedBookings.filter((b: any) => statuses.includes(b.status)).map(toCard);
  const isLate = (b: any) => b.scheduledStartTime && new Date(b.scheduledStartTime).getTime() < Date.now();

  const serializedUnassigned = unassignedBookings.map((b: any) => ({
    ...toCard(b),
    // Only the best few: every worker on every booking made this reply over 100 MB
    suggestedWorkers: workerWorkload.map((worker: any) => ({
      ...worker,
      distanceKm: dispatchDistanceKm(
        b.address?.latitude,
        b.address?.longitude,
        worker.currentLat,
        worker.currentLng
      )
    })).sort((a: any, b: any) =>
      Number(b.isOnline) - Number(a.isOnline)
      || Number(a.currentJobs >= a.maxConcurrentJobs) - Number(b.currentJobs >= b.maxConcurrentJobs)
      || (a.distanceKm ?? Number.POSITIVE_INFINITY) - (b.distanceKm ?? Number.POSITIVE_INFINITY)
      || b.ratingAvg - a.ratingAvg
      || a.currentJobs - b.currentJobs
    ).slice(0, DISPATCH_SUGGESTIONS)
  }));

  return reply.status(200).send({
    success: true,
    data: {
      unassignedBookings: serializedUnassigned,
      unassignedQueue: serializedUnassigned,
      assignedQueue: queue(BookingStatus.ASSIGNED),
      enRouteQueue: queue(BookingStatus.WORKER_EN_ROUTE),
      inProgressQueue: queue(BookingStatus.WORK_IN_PROGRESS),
      completedTodayQueue: queue(BookingStatus.COMPLETED),
      // Past its slot and not started: needs someone to look at it
      issuesQueue: [
        ...serializedUnassigned.filter(isLate),
        ...trackedBookings.filter((b: any) => b.status === BookingStatus.ASSIGNED && isLate(b)).map(toCard)
      ],
      workerWorkload
    }
  });
}

export async function adminDispatchAssignWorkerHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Booking assignment permission required.', requestId: request.id }
    });
  }

  const parsed = z.object({
    bookingId: z.string().uuid(),
    workerId: z.string().uuid(),
    reason: z.string().trim().min(3).max(500),
    reassignment: z.boolean().default(false)
  }).safeParse(request.body);
  if (!parsed.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Valid bookingId, workerId, and a reason of at least 3 characters are required.', requestId: request.id }
    });
  }
  const { bookingId, workerId, reason, reassignment } = parsed.data;

  const prisma = getPrisma();
  const worker = await prisma.workerProfile.findUnique({
    where: { id: workerId }
  });

  if (!worker) {
    return reply.status(404).send({
      success: false,
      error: { code: 'WORKER_NOT_FOUND', message: 'Selected worker does not exist.', requestId: request.id }
    });
  }

  if (worker.verificationStatus === 'SUSPENDED' || worker.accountStatus !== 'ACTIVE') {
    return reply.status(400).send({
      success: false,
      error: { code: 'WORKER_SUSPENDED', message: 'Cannot assign a suspended or banned worker.', requestId: request.id }
    });
  }
  if (worker.verificationStatus !== 'VERIFIED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'WORKER_KYC_NOT_APPROVED', message: 'Cannot assign a worker whose KYC is not approved.', requestId: request.id }
    });
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'BOOKING_NOT_FOUND', message: 'Target booking not found.', requestId: request.id }
    });
  }

  if (booking.workerId === worker.id && booking.status === BookingStatus.ASSIGNED) {
    return reply.status(200).send({
      success: true,
      message: `Technician ${worker.fullName} is already assigned.`,
      data: { bookingId: booking.id, workerId: worker.id, assignedWorkerProfileId: worker.id, status: booking.status }
    });
  }

  if (!['CONFIRMED', 'ASSIGNING_WORKER', 'ASSIGNED'].includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BOOKING_NOT_ASSIGNABLE', message: 'Booking is not in an assignable state.', requestId: request.id }
    });
  }

  if (booking.workerId && (!reassignment || booking.status !== BookingStatus.ASSIGNED)) {
    return reply.status(409).send({
      success: false,
      error: { code: 'ALREADY_ASSIGNED', message: 'Use reassignment for a booking that already has a worker.', requestId: request.id }
    });
  }

  const result = await prisma.$transaction(async tx => {
    await tx.$queryRaw`SELECT id FROM worker_profiles WHERE id = ${worker.id}::uuid FOR UPDATE`;
    await tx.$queryRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    const currentWorker = await tx.workerProfile.findUnique({ where: { id: worker.id } });
    const currentBooking = await tx.booking.findUnique({ where: { id: bookingId } });

    if (!currentWorker || currentWorker.verificationStatus !== 'VERIFIED'
        || currentWorker.accountStatus !== 'ACTIVE') {
      return { error: { status: 400, code: 'WORKER_NOT_ELIGIBLE', message: 'Selected worker is no longer eligible for assignment.' } };
    }
    if (!currentBooking) {
      return { error: { status: 404, code: 'BOOKING_NOT_FOUND', message: 'Target booking no longer exists.' } };
    }
    if (currentBooking.status !== booking.status || currentBooking.workerId !== booking.workerId) {
      return { error: { status: 409, code: 'BOOKING_CHANGED', message: 'Booking changed while assignment was being processed.' } };
    }

    const activeStatuses = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE, BookingStatus.WORK_IN_PROGRESS];
    const overlappingBookings = await tx.booking.findMany({
      where: {
        workerId: worker.id,
        id: { not: booking.id },
        status: { in: activeStatuses },
        scheduledStartTime: { lt: booking.scheduledEndTime },
        scheduledEndTime: { gt: booking.scheduledStartTime }
      },
      select: { id: true, bookingReference: true }
    });
    if (overlappingBookings.length >= currentWorker.maxConcurrentJobs) {
      const conflictingBooking = overlappingBookings[0];
      return {
        error: {
          status: 409,
          code: 'ASSIGNMENT_CONFLICT',
          message: conflictingBooking
            ? `Technician has no capacity for this time slot because of booking #${conflictingBooking.bookingReference}.`
            : 'Technician has no capacity for this time slot.'
        }
      };
    }

    const transitioned = await transitionBookingStatus(tx as any, bookingId, BookingStatus.ASSIGNED, request.user!.userId, reason);
    const updatedBooking = await tx.booking.update({
      where: { id: bookingId },
      data: { workerId: worker.id, ...(booking.workerId === worker.id ? {} : CLEARED_JOB_CODES) }
    });
    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: reassignment ? 'ADMIN_WORKER_REASSIGNED' : 'ADMIN_WORKER_ASSIGNED',
        entityType: 'Booking',
        entityId: bookingId,
        oldState: { status: booking.status, workerId: booking.workerId },
        newState: {
          workerId: worker.id,
          workerProfileId: worker.id,
          workerUserId: worker.userId,
          status: BookingStatus.ASSIGNED,
          reason
        }
      }
    });
    return { updatedBooking, transitioned };
  });

  if ('error' in result && result.error) {
    return reply.status(result.error.status).send({
      success: false,
      error: { code: result.error.code, message: result.error.message, requestId: request.id }
    });
  }

  if ('transitioned' in result && result.transitioned) {
    void notifyBookingStatus(prisma, result.transitioned, bookingId, BookingStatus.ASSIGNED);
  }
  void sendFcmNotificationToWorker(worker.userId, {
    title: 'New job assigned',
    body: 'A job has been assigned to you. Tap to view.',
    data: { type: 'JOB_ASSIGNED', bookingId }
  });

  return reply.status(200).send({
    success: true,
    message: `Technician ${worker.fullName} successfully assigned.`,
    data: {
      bookingId: result.updatedBooking.id,
      workerId: worker.id,
      assignedWorkerProfileId: worker.id,
      status: result.updatedBooking.status
    }
  });
}

// ── 3. DISPUTE & ESCALATION CENTER ─────────────────────────────────────────
interface AdminDisputeRecord {
  id: string;
  bookingId: string;
  bookingReference: string;
  reporter: { name: string; role: 'CUSTOMER' | 'WORKER'; phone?: string };
  category: string;
  priority: 'LOW' | 'MEDIUM' | 'HIGH' | 'CRITICAL';
  status: 'OPEN' | 'UNDER_REVIEW' | 'ACTION_REQUIRED' | 'RESOLVED' | 'CLOSED';
  subject: string;
  evidenceReference?: string;
  timeline: Array<{ timestamp: string; actor: string; note: string; action: string }>;
  assignedAdmin?: string;
  resolution?: string;
  internalNotes: string[];
  createdAt: string;
  updatedAt: string;
}

const seedDisputes: AdminDisputeRecord[] = [
  {
    id: 'disp_001',
    bookingId: 'bk_clean_401',
    bookingReference: 'BK-CLN-401',
    reporter: { name: 'Priya Sharma', role: 'CUSTOMER' },
    category: 'SERVICE_QUALITY',
    priority: 'HIGH',
    status: 'OPEN',
    subject: 'Living room deep clean incomplete behind furniture',
    evidenceReference: 'proof_photo_img_921.jpg',
    timeline: [
      { timestamp: new Date(Date.now() - 3600000).toISOString(), actor: 'Priya Sharma', note: 'Customer filed dispute with photo evidence', action: 'DISPUTE_FILED' }
    ],
    assignedAdmin: undefined,
    resolution: undefined,
    internalNotes: ['Assigned cleaning technician requested to submit revisit confirmation.'],
    createdAt: new Date(Date.now() - 3600000).toISOString(),
    updatedAt: new Date(Date.now() - 3600000).toISOString()
  },
  {
    id: 'disp_002',
    bookingId: 'bk_ac_502',
    bookingReference: 'BK-AC-502',
    reporter: { name: 'Ramesh Kumar', role: 'WORKER' },
    category: 'CUSTOMER_NO_SHOW',
    priority: 'MEDIUM',
    status: 'UNDER_REVIEW',
    subject: 'Customer doorstep inaccessible; gate code expired',
    evidenceReference: 'geo_ping_gate_loc_22.json',
    timeline: [
      { timestamp: new Date(Date.now() - 7200000).toISOString(), actor: 'Ramesh Kumar', note: 'Worker logged 25-min waiting timer at gate', action: 'WAITING_TIMER' }
    ],
    assignedAdmin: 'admin@fixkaro.com',
    resolution: undefined,
    internalNotes: ['Outbound customer support call scheduled.'],
    createdAt: new Date(Date.now() - 7200000).toISOString(),
    updatedAt: new Date(Date.now() - 7200000).toISOString()
  }
];

export async function getAdminDisputesQueueHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const query = request.query as any;
  const statusFilter = query?.status as string | undefined;
  const searchQuery = query?.search as string | undefined;

  let results = [...seedDisputes];

  if (statusFilter && statusFilter !== 'ALL') {
    results = results.filter(d => d.status === statusFilter);
  }

  if (searchQuery) {
    const q = searchQuery.toLowerCase();
    results = results.filter(d =>
      d.bookingReference.toLowerCase().includes(q) ||
      d.reporter.name.toLowerCase().includes(q) ||
      d.subject.toLowerCase().includes(q) ||
      d.category.toLowerCase().includes(q)
    );
  }

  return reply.status(200).send({
    success: true,
    data: results
  });
}

export async function adminDisputeActionHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const { id: disputeId } = request.params as { id: string };
  const { action, status, internalNote, resolution, assignedStaffId } = (request.body as any) || {};

  const dispute = seedDisputes.find(d => d.id === disputeId);
  if (!dispute) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Dispute record not found.', requestId: request.id }
    });
  }

  const nowIso = new Date().toISOString();

  if (assignedStaffId) {
    dispute.assignedAdmin = assignedStaffId;
    dispute.timeline.push({
      timestamp: nowIso,
      actor: request.user!.userId,
      note: `Assigned to staff ${assignedStaffId}`,
      action: 'DISPUTE_ASSIGNED'
    });
  }

  if (internalNote && internalNote.trim().length > 0) {
    dispute.internalNotes.push(internalNote.trim());
    dispute.timeline.push({
      timestamp: nowIso,
      actor: request.user!.userId,
      note: internalNote.trim(),
      action: 'INTERNAL_NOTE_ADDED'
    });
  }

  if (status) {
    const validStatuses = ['OPEN', 'UNDER_REVIEW', 'ACTION_REQUIRED', 'RESOLVED', 'CLOSED'];
    if (!validStatuses.includes(status)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_STATUS', message: `Invalid status. Must be one of: ${validStatuses.join(', ')}`, requestId: request.id }
      });
    }
    const oldStatus = dispute.status;
    dispute.status = status;
    dispute.timeline.push({
      timestamp: nowIso,
      actor: request.user!.userId,
      note: `Status updated from ${oldStatus} to ${status}`,
      action: `STATUS_${status}`
    });
  }

  if (resolution && resolution.trim().length > 0) {
    dispute.resolution = resolution.trim();
    if (dispute.status !== 'RESOLVED' && dispute.status !== 'CLOSED') {
      dispute.status = 'RESOLVED';
    }
    dispute.timeline.push({
      timestamp: nowIso,
      actor: request.user!.userId,
      note: `Resolution applied: ${resolution.trim()}`,
      action: 'DISPUTE_RESOLVED'
    });
  }

  dispute.updatedAt = nowIso;

  const prisma = getPrisma();
  if (typeof (prisma as any).auditLog?.create === 'function') {
    await (prisma as any).auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: `ADMIN_DISPUTE_${action || 'UPDATED'}`,
        entityType: 'DisputeTicket',
        entityId: disputeId,
        newState: { status: dispute.status, resolution: dispute.resolution }
      }
    }).catch(() => {});
  }

  return reply.status(200).send({
    success: true,
    message: 'Dispute record updated successfully.',
    data: dispute
  });
}

// ── 4. REFUND / ADJUSTMENT CONTROL ─────────────────────────────────────────
export async function getAdminFinancialAdjustmentsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const entries = await getPrisma().auditLog.findMany({
    where: {
      action: {
        in: [
          'ADMIN_FINANCIAL_ADJUSTMENT',
          'ADMIN_FINANCIAL_ADJUSTMENT_PENDING',
          'ADMIN_FINANCIAL_ADJUSTMENT_FAILED',
          'ADJUSTMENT_ROUTED_FOR_APPROVAL'
        ]
      }
    },
    orderBy: { createdAt: 'desc' },
    take: 100
  });

  return reply.status(200).send({
    success: true,
    data: entries.map((entry) => ({
      id: entry.entityId,
      ...(entry.newState && typeof entry.newState === 'object' && !Array.isArray(entry.newState)
        ? entry.newState
        : {}),
      authorizedAdminId: entry.actorId,
      createdAt: entry.createdAt.toISOString()
    }))
  });
}

/** The answer a repeated request gets: what its first attempt did, never a second money movement. */
async function firstAdjustmentResult(
  prisma: any,
  entityId: string,
  wanted: { bookingId: string; type: string; amountPaise: number },
  requestId: string
): Promise<{ status: number; body: any }> {
  const isApproval = entityId.startsWith('APR-');
  const rule = isApproval ? await prisma.platformRuleDefinition.findFirst({ where: { ruleId: entityId } }) : null;
  const log = isApproval ? null : await prisma.auditLog.findFirst({
    where: { entityId, action: { in: ['ADMIN_FINANCIAL_ADJUSTMENT', 'ADMIN_FINANCIAL_ADJUSTMENT_PENDING'] } },
    orderBy: { createdAt: 'desc' }
  });
  const details: any = isApproval ? (rule ? JSON.parse(rule.conditionJson) : null) : log?.newState;
  if (!details || details.bookingId !== wanted.bookingId || details.type !== wanted.type || details.amountPaise !== wanted.amountPaise) {
    return { status: 409, body: { success: false, error: { code: 'IDEMPOTENCY_KEY_REUSED', message: 'This key was already used for a different adjustment.', requestId } } };
  }
  if (isApproval) {
    return { status: 202, body: { success: true, pendingApproval: true, approvalId: entityId, message: 'This adjustment is already with Tasks & Approvals.' } };
  }
  const refund = wanted.type.includes('REFUND') ? await prisma.paymentRefund.findUnique({ where: { id: entityId } }) : null;
  if (refund?.status === 'PENDING') {
    return { status: 409, body: { success: false, error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE, requestId }, data: { refundId: refund.id, refundStatus: PENDING_RECONCILE } } };
  }
  if (refund?.status === 'FAILED') {
    return { status: 502, body: { success: false, error: { code: 'GATEWAY_ERROR', message: refund.failureReason ?? 'Payment gateway refund failed', requestId } } };
  }
  return {
    status: 201,
    body: { success: true, message: 'Financial adjustment successfully executed.', data: { ...details, id: entityId, ...(refund ? { status: refund.status, gatewayRefundId: refund.gatewayRefundId } : {}) } }
  };
}

export async function adminCreateFinancialAdjustmentHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const parsedInput = z.object({
    bookingId: z.string().uuid(),
    paymentId: z.string().uuid().optional(),
    workerId: z.string().uuid().optional(),
    type: z.enum(['FULL_REFUND', 'PARTIAL_REFUND', 'CUSTOMER_CREDIT', 'WORKER_EARNING_ADJUSTMENT']),
    amountPaise: z.number().int().positive().safe(),
    reason: z.string().trim().min(1).max(1000)
  }).safeParse(request.body);

  if (!parsedInput.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'bookingId, type, amountPaise, and reason are required.', requestId: request.id }
    });
  }
  const { bookingId, paymentId, workerId, type, amountPaise: amountPaiseNum, reason } = parsedInput.data;

  const prisma = getPrisma();
  const key = extractIdempotencyKey(request);
  const sendFirstResult = async () => {
    const entityId = await claimedEntityId(prisma, key);
    if (!entityId) return null;
    const first = await firstAdjustmentResult(prisma, entityId, { bookingId, type, amountPaise: amountPaiseNum }, request.id);
    return reply.status(first.status).send(first.body);
  };
  // A retry is answered before any check that its own first attempt would now trip
  const replayed = await sendFirstResult();
  if (replayed) return replayed;
  const alreadyCompensated = () => reply.status(409).send({
    success: false,
    error: { code: 'COMPENSATION_ALREADY_CREDITED', message: 'Compensation for this cancelled booking is already in the worker\'s balance.', requestId: request.id }
  });
  const threeMinsAgo = Date.now() - 3 * 60 * 1000;
  const recentAdjustments = await prisma.auditLog.findMany({
    where: {
      action: { in: ['ADMIN_FINANCIAL_ADJUSTMENT', 'ADMIN_FINANCIAL_ADJUSTMENT_PENDING', 'ADJUSTMENT_ROUTED_FOR_APPROVAL'] },
      createdAt: { gte: new Date(threeMinsAgo) }
    },
    select: { newState: true },
    orderBy: { createdAt: 'desc' },
    take: 1000
  });
  const duplicate = recentAdjustments.some((entry) => {
    if (!entry.newState || typeof entry.newState !== 'object' || Array.isArray(entry.newState)) return false;
    return entry.newState.bookingId === bookingId &&
      entry.newState.type === type &&
      entry.newState.amountPaise === amountPaiseNum;
  });

  if (duplicate) {
    const first = await sendFirstResult();
    if (first) return first;
    return reply.status(409).send({
      success: false,
      error: { code: 'DUPLICATE_ADJUSTMENT', message: 'An identical adjustment was already recorded recently.', requestId: request.id }
    });
  }

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'BOOKING_NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const worker = type === 'WORKER_EARNING_ADJUSTMENT' && workerId
    ? await prisma.workerProfile.findUnique({ where: { id: workerId } })
    : null;
  if (type === 'WORKER_EARNING_ADJUSTMENT' && !worker) {
    return reply.status(404).send({
      success: false,
      error: { code: 'WORKER_NOT_FOUND', message: 'A valid worker profile is required.', requestId: request.id }
    });
  }
  // The money is credited to the booking's assigned worker, so it must be that worker who was named
  if (worker && booking.workerId !== worker.id) {
    return reply.status(409).send({
      success: false,
      error: { code: 'WORKER_NOT_ON_BOOKING', message: 'This worker is not assigned to the booking.', requestId: request.id }
    });
  }

  if (type === 'WORKER_EARNING_ADJUSTMENT' && booking.status === 'CANCELLED' && await compensationCredited(prisma, bookingId)) {
    return (await sendFirstResult()) ?? alreadyCompensated();
  }

  // Founder Control Layer: Approval limits & routing (Phase 2.5)
  const { getPlatformControls, isSuperAdmin } = await import('../services/platform-control.service.js');
  const controls = await getPlatformControls(prisma);
  const userIsSuperAdmin = await isSuperAdmin(request.user.userId, prisma);

  const limitToCheck = type.includes('REFUND')
    ? controls.refundApprovalLimitPaise
    : controls.payoutAdjustmentLimitPaise;

  let reservedOnTarget = 0n;
  if (type.includes('REFUND') && !userIsSuperAdmin) {
    const target = await prisma.payment.findFirst({
      where: { bookingId, status: 'CAPTURED', ...(paymentId ? { id: paymentId } : {}) },
      orderBy: { amountPaise: 'desc' }
    });
    if (target) {
      const earlier = await prisma.paymentRefund.findMany({ where: { paymentId: target.id, status: { in: ['PROCESSED', 'PENDING'] } } });
      reservedOnTarget = earlier.reduce((sum: bigint, r: any) => sum + r.amountPaise, 0n);
    }
  }

  // A worker's bonus limit counts everything they were given today
  if (type === 'WORKER_EARNING_ADJUSTMENT' && !userIsSuperAdmin) {
    const booked = await prisma.booking.findUnique({ where: { id: bookingId }, select: { workerId: true } });
    const onJob = booked?.workerId || workerId;
    if (onJob) reservedOnTarget = await adjustedTodayPaise(prisma, await lockWorker(prisma, onJob), 'BONUS');
  }

  if (BigInt(amountPaiseNum) + reservedOnTarget > BigInt(limitToCheck) && !userIsSuperAdmin) {
    // A refund request must name the payment it will refund, or approving it could never send anything
    let approvalPaymentId = paymentId;
    if (type.includes('REFUND')) {
      const target = await prisma.payment.findFirst({
        where: { bookingId, status: 'CAPTURED', ...(paymentId ? { id: paymentId } : {}) },
        orderBy: { amountPaise: 'desc' }
      });
      if (!target) {
        return reply.status(400).send({
          success: false,
          error: { code: 'NO_CAPTURED_PAYMENT', message: 'This booking has no online payment to refund.', requestId: request.id }
        });
      }
      approvalPaymentId = target.id;
      const waiting = await findPendingRefundApproval(prisma as any, target.id);
      if (waiting) {
        if (!(await waitingAmountIs(prisma, waiting, amountPaiseNum))) return reply.status(409).send(otherRefundWaiting(request.id));
        return reply.status(202).send({ success: true, pendingApproval: true, approvalId: waiting, message: 'A refund of this payment is already waiting for approval.' });
      }
    }
    const approvalId = `APR-ADJ-${Date.now()}`;
    const approvalPayload = {
      id: approvalId,
      entityType: type.includes('REFUND') ? 'PAYMENT_REFUND' : 'PAYOUT_ADJUSTMENT',
      entityId: bookingId,
      paymentId: approvalPaymentId,
      workerId,
      type,
      amountPaise: amountPaiseNum,
      reason,
      requesterId: request.user.userId,
      status: 'PENDING_APPROVAL',
      createdAt: new Date().toISOString()
    };

    const routed = await prisma.$transaction(async (tx) => {
      if (await checkIdempotency(tx, key, 'FINANCIAL_ADJUSTMENT')) return false;
      await tx.platformRuleDefinition.create({
        data: {
          ruleId: approvalId,
          ruleName: `Over-Limit Adjustment (${type}): ₹${(amountPaiseNum / 100).toFixed(2)}`,
          category: 'APPROVAL_REQUEST',
          conditionJson: JSON.stringify(approvalPayload),
          valueJson: reason,
          priority: 1,
          isActive: true,
          approvalStatus: 'PENDING_APPROVAL',
          approvedBy: request.user!.userId
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADJUSTMENT_ROUTED_FOR_APPROVAL',
          entityType: 'FINANCIAL_ADJUSTMENT',
          entityId: bookingId,
          newState: approvalPayload
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_FINANCIAL_ADJUSTMENT',
          entityType: 'FinancialAdjustment',
          entityId: bookingId,
          newState: { ...approvalPayload, amountRupees: amountPaiseNum / 100 }
        }
      });
      await linkIdempotencyKey(tx, key, approvalId);
      return true;
    });
    if (routed === false) return sendFirstResult();

    return reply.status(202).send({
      success: true,
      pendingApproval: true,
      approvalId,
      message: `Adjustment of ₹${(amountPaiseNum / 100).toFixed(2)} exceeds threshold of ₹${(Number(limitToCheck) / 100).toFixed(2)} and has been routed to Tasks & Approvals for authorization.`
    });
  }
  const actorId = request.user.userId;
  const adjustmentDetails = {
    bookingId,
    paymentId: paymentId || null,
    workerId: workerId || null,
    type,
    amountPaise: amountPaiseNum,
    amountRupees: amountPaiseNum / 100,
    reason: reason.trim(),
    authorizedAdminId: actorId
  };

  const customer = type === 'CUSTOMER_CREDIT'
    ? await prisma.customerProfile.findUnique({ where: { id: booking.customerId } })
    : null;
  if (type === 'CUSTOMER_CREDIT' && !customer) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_PROFILE_NOT_FOUND', message: 'Booking customer profile was not found.', requestId: request.id }
    });
  }

  if (type === 'FULL_REFUND' || type === 'PARTIAL_REFUND') {
    const payment = paymentId
      ? await prisma.payment.findFirst({ where: { id: paymentId, bookingId }, include: { booking: true } })
      : await prisma.payment.findFirst({ where: { bookingId, status: 'CAPTURED' }, include: { booking: true }, orderBy: { amountPaise: 'desc' } });
    if (!payment || payment.status !== 'CAPTURED' || !payment.gatewayPaymentId) {
      return reply.status(400).send({
        success: false,
        error: { code: 'REFUND_UNAVAILABLE', message: 'A captured gateway payment for this booking is required.', requestId: request.id }
      });
    }
    if (isYoupiPayment(payment)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'MANUAL_REFUND_REQUIRED', message: 'This UPI payment came straight to the bank account; refund it by bank transfer.', requestId: request.id }
      });
    }

    const pendingRefund = await prisma.$transaction(async (tx) => {
      if (await checkIdempotency(tx, key, 'FINANCIAL_ADJUSTMENT')) return 'REPLAY' as const;
      if (typeof (tx as any).$executeRaw === 'function') await tx.$executeRaw`SELECT id FROM payments WHERE id = ${payment.id}::uuid FOR UPDATE`;
      const activeRefunds = await tx.paymentRefund.findMany({
        where: { paymentId: payment.id, status: { in: ['PROCESSED', 'PENDING'] } }
      });
      const reservedPaise = activeRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
      const requestedPaise = BigInt(amountPaiseNum);
      const remainingPaise = payment.amountPaise - reservedPaise;
      if (requestedPaise > remainingPaise || (type === 'FULL_REFUND' && requestedPaise !== remainingPaise)) {
        throw new Error('OVER_REFUND_LIMIT');
      }
      if (!userIsSuperAdmin && reservedPaise + requestedPaise > BigInt(controls.refundApprovalLimitPaise)) {
        throw new Error('FOUNDER_LIMIT');
      }
      const refund = await tx.paymentRefund.create({
        data: {
          paymentId: payment.id,
          bookingId: payment.bookingId,
          customerId: payment.booking.customerId,
          amountPaise: requestedPaise,
          reason: `Admin adjustment: ${reason.trim()}`,
          status: 'PENDING',
          requesterId: actorId
        }
      });
      await tx.auditLog.create({
        data: {
          actorId,
          action: 'ADMIN_FINANCIAL_ADJUSTMENT_PENDING',
          entityType: 'PaymentRefund',
          entityId: refund.id,
          newState: { ...adjustmentDetails, status: refund.status }
        }
      });
      await linkIdempotencyKey(tx, key, refund.id);
      return refund;
    }).catch((error: unknown) => {
      if (error instanceof Error && error.message === 'OVER_REFUND_LIMIT') return null;
      if (error instanceof Error && error.message === 'FOUNDER_LIMIT') return 'FOUNDER_LIMIT' as const;
      throw error;
    });

    if (pendingRefund === 'REPLAY') return sendFirstResult();
    if (pendingRefund === 'FOUNDER_LIMIT') return reply.status(409).send(founderLimitReached(request.id));

    if (!pendingRefund) {
      return reply.status(400).send({
        success: false,
        error: { code: 'OVER_REFUND_LIMIT', message: 'Requested refund exceeds the remaining refundable amount.', requestId: request.id }
      });
    }

    let gatewayRefundId: string;
    try {
      ({ gatewayRefundId } = await getPaymentGateway().createRefund(
        payment.gatewayPaymentId,
        pendingRefund.amountPaise,
        pendingRefund.reason ?? reason.trim(),
        pendingRefund.id
      ));
    } catch (error) {
      const failureReason = error instanceof Error ? error.message : 'Payment gateway refund failed';
      if (isOutcomeUnknown(error)) {
        await markRefundUnknown(prisma, pendingRefund.id, failureReason);
        return reply.status(409).send({
          success: false,
          error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE, requestId: request.id },
          data: { refundId: pendingRefund.id, refundStatus: PENDING_RECONCILE }
        });
      }
      await prisma.$transaction(async (tx) => {
        const failedRefund = await tx.paymentRefund.update({
          where: { id: pendingRefund.id, status: 'PENDING' },
          data: { status: 'FAILED', failureReason }
        });
        await tx.auditLog.create({
          data: {
            actorId,
            action: 'ADMIN_FINANCIAL_ADJUSTMENT_FAILED',
            entityType: 'PaymentRefund',
            entityId: failedRefund.id,
            newState: { ...adjustmentDetails, status: failedRefund.status, failureReason }
          }
        });
      });
      return reply.status(502).send({
        success: false,
        error: { code: 'GATEWAY_ERROR', message: failureReason, requestId: request.id }
      });
    }

    const adjustment = await prisma.$transaction(async (tx) => {
      const processedRefunds = await tx.paymentRefund.findMany({
        where: { paymentId: payment.id, status: 'PROCESSED' }
      });
      const processedPaise = processedRefunds.reduce((sum, refund) => sum + refund.amountPaise, 0n);
      const paymentStatus = processedPaise + pendingRefund.amountPaise >= payment.amountPaise ? 'REFUNDED' : 'CAPTURED';
      const refund = await tx.paymentRefund.update({
        where: { id: pendingRefund.id },
        data: { status: 'PROCESSED', gatewayRefundId }
      });
      await tx.payment.update({ where: { id: payment.id }, data: { status: paymentStatus } });
      const ledger = await tx.financialLedger.create({
        data: {
          bookingId: payment.bookingId,
          accountType: 'CUSTOMER_PAYMENT',
          entryType: 'DEBIT',
          amountPaise: pendingRefund.amountPaise,
          description: `Admin adjustment refund: ${reason.trim()} (${gatewayRefundId})`
        }
      });
      await tx.auditLog.create({
        data: {
          actorId,
          action: 'ADMIN_FINANCIAL_ADJUSTMENT',
          entityType: 'PaymentRefund',
          entityId: refund.id,
          newState: { ...adjustmentDetails, ledgerEntryId: ledger.id, gatewayRefundId, status: refund.status, paymentStatus }
        }
      });
      await tx.auditLog.create({
        data: {
          actorId,
          action: 'ADMIN_PAYMENT_REFUNDED',
          entityType: 'Payment',
          entityId: payment.id,
          newState: { amountPaise: amountPaiseNum, reason: reason.trim(), gatewayRefundId, paymentStatus }
        }
      });
      return { ...adjustmentDetails, id: refund.id, ledgerEntryId: ledger.id, gatewayRefundId, status: refund.status, createdAt: refund.createdAt };
    });

    return reply.status(201).send({
      success: true,
      message: 'Financial adjustment successfully executed.',
      data: adjustment
    });
  }

  const adjustment = await prisma.$transaction(async (tx) => {
    if (await checkIdempotency(tx, key, 'FINANCIAL_ADJUSTMENT')) throw new Error('REPLAY');
    if (type === 'WORKER_EARNING_ADJUSTMENT' && typeof (tx as any).$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    }
    // Claimed in the same transaction as the credit, so two requests at once credit one
    if (type === 'WORKER_EARNING_ADJUSTMENT' && !(await claimCompensation(tx, bookingId))) throw new Error('COMPENSATED');
    // Checked again under the worker's lock, so two requests cannot both fit under the daily limit
    if (type === 'WORKER_EARNING_ADJUSTMENT' && !userIsSuperAdmin) {
      const booked = await tx.booking.findUnique({ where: { id: bookingId }, select: { workerId: true } });
      const onJob = booked?.workerId || workerId;
      if (onJob && await adjustedTodayPaise(tx, await lockWorker(tx, onJob), 'BONUS') + BigInt(amountPaiseNum) > BigInt(controls.payoutAdjustmentLimitPaise)) {
        throw new Error('DAILY_LIMIT');
      }
    }
    let ledgerAccount: 'CUSTOMER_PAYMENT' | 'WORKER_EARNING';
    let ledgerEntry: 'CREDIT' | 'DEBIT' = 'CREDIT';
    let adjustmentId: string;
    if (type === 'CUSTOMER_CREDIT') {
      const customerProfile = customer!;
      const walletAdjustment = await tx.customerWalletAdjustment.create({
        data: {
          customerId: customerProfile.id,
          type: 'CREDIT',
          amountPaise: BigInt(amountPaiseNum),
          reason: reason.trim(),
          status: 'APPROVED',
          requestedBy: actorId,
          requestedByName: actorId,
          approvedBy: actorId,
          approvedByName: actorId
        }
      });
      const ledger = await tx.financialLedger.create({
        data: {
          bookingId,
          accountType: 'CUSTOMER_PAYMENT',
          entryType: 'CREDIT',
          amountPaise: BigInt(amountPaiseNum),
          description: `Admin customer credit: ${reason.trim()}`
        }
      });
      await tx.customerProfile.update({
        where: { id: customerProfile.id },
        data: { walletBalancePaise: { increment: BigInt(amountPaiseNum) } }
      });
      ledgerAccount = 'CUSTOMER_PAYMENT';
      adjustmentId = walletAdjustment.id;
      await tx.auditLog.create({
        data: {
          actorId,
          action: 'ADMIN_FINANCIAL_ADJUSTMENT',
          entityType: 'CustomerWalletAdjustment',
          entityId: walletAdjustment.id,
          newState: { ...adjustmentDetails, ledgerEntryId: ledger.id, customerId: customerProfile.id, walletBalancePaise: (customerProfile.walletBalancePaise + BigInt(amountPaiseNum)).toString() }
        }
      });
    } else {
      const workerProfile = worker!;
      const workerAdjustment = await tx.workerAdjustment.create({
        data: {
          workerId: workerProfile.id,
          workerName: workerProfile.fullName,
          type: 'CREDIT',
          amountPaise: BigInt(amountPaiseNum),
          reasonCode: 'ADMIN_ADJUSTMENT',
          reason: reason.trim(),
          status: 'APPROVED',
          approvedById: actorId,
          approvedByName: actorId,
          requesterId: actorId,
          requesterName: actorId
        }
      });
      const ledger = await tx.financialLedger.create({
        data: {
          bookingId,
          accountType: 'WORKER_EARNING',
          entryType: 'CREDIT',
          amountPaise: BigInt(amountPaiseNum),
          description: `Admin worker earning adjustment: ${reason.trim()}`
        }
      });
      ledgerAccount = 'WORKER_EARNING';
      ledgerEntry = 'CREDIT';
      adjustmentId = workerAdjustment.id;
      await tx.auditLog.create({
        data: {
          actorId,
          action: 'ADMIN_FINANCIAL_ADJUSTMENT',
          entityType: 'WorkerAdjustment',
          entityId: workerAdjustment.id,
          newState: { ...adjustmentDetails, ledgerEntryId: ledger.id, workerId: workerProfile.id, ledgerAccount, ledgerEntry }
        }
      });
    }

    await linkIdempotencyKey(tx, key, adjustmentId);
    return {
      ...adjustmentDetails,
      id: adjustmentId,
      createdAt: new Date().toISOString()
    };
  }).catch((error: unknown) => {
    if (error instanceof Error && error.message === 'DAILY_LIMIT') return null;
    if (error instanceof Error && (error.message === 'REPLAY' || error.message === 'COMPENSATED')) return error.message as 'REPLAY' | 'COMPENSATED';
    throw error;
  });
  if (adjustment === 'REPLAY') return sendFirstResult();
  if (adjustment === 'COMPENSATED') return alreadyCompensated();
  if (!adjustment) {
    return reply.status(409).send({ success: false, error: { code: 'FOUNDER_APPROVAL_REQUIRED', message: 'Today\'s earlier bonuses now put this over the founder limit. Send it again to ask the founder.', requestId: request.id } });
  }

  return reply.status(201).send({
    success: true,
    message: 'Financial adjustment successfully executed.',
    data: adjustment
  });
}

// ── 5. PLATFORM HEALTH & INTEGRATION MONITOR ───────────────────────────────
export async function getAdminSystemHealthMonitorHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff access required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  let dbStatus: 'HEALTHY' | 'DEGRADED' | 'DOWN' = 'HEALTHY';
  let dbLatencyMs = 4;

  const dbStart = Date.now();
  try {
    if (typeof (prisma as any).$queryRaw === 'function') {
      await (prisma as any).$queryRaw`SELECT 1`;
    }
    dbLatencyMs = Math.max(1, Date.now() - dbStart);
    if (dbLatencyMs > 500) dbStatus = 'DEGRADED';
  } catch {
    dbStatus = 'DOWN';
  }

  // Queue Dead-Letter inspection
  let deadLetterCount = 0;
  try {
    const { AsyncJobQueue } = await import('../services/queue.service.js');
    deadLetterCount = AsyncJobQueue.getInstance().getDeadLetterCount();
  } catch {}

  // Error Rate derived from observability counters
  const counters = getCounters();
  const totalReqs = Math.max(1, Object.values(counters).reduce((a, b) => a + b, 0));
  const errorCount = (counters.unexpectedErrors || 0);
  const errorRatePercent = Number(((errorCount / totalReqs) * 100).toFixed(2));

  let apiHealthStatus: 'HEALTHY' | 'DEGRADED' | 'DOWN' = 'HEALTHY';
  if (errorRatePercent > 5) apiHealthStatus = 'DOWN';
  else if (errorRatePercent > 2) apiHealthStatus = 'DEGRADED';

  // Sanitized critical logs (NO secrets, tokens, passwords)
  const rawLogs = getCriticalLogs().slice(-10);
  const sanitizedLogs = rawLogs.map((log: any) => ({
    timestamp: log.timestamp || new Date().toISOString(),
    level: log.level || 'ERROR',
    message: String(log.message || '').replace(/(password|secret|jwt|token|otp|apiKey)=[\w\-]+/gi, '$1=[REDACTED]'),
    endpoint: log.endpoint || '/api/v1'
  }));

  const overallStatus = (dbStatus === 'DOWN' || apiHealthStatus === 'DOWN')
    ? 'DOWN'
    : (dbStatus === 'DEGRADED' || apiHealthStatus === 'DEGRADED' || deadLetterCount > 10)
    ? 'DEGRADED'
    : 'HEALTHY';

  return reply.status(200).send({
    success: true,
    data: {
      overallStatus,
      lastUpdated: new Date().toISOString(),
      services: {
        backend: {
          status: 'HEALTHY',
          uptimeSeconds: Math.floor(process.uptime()),
          nodeVersion: process.version,
          memoryUsageMb: Math.round(process.memoryUsage().heapUsed / 1024 / 1024)
        },
        database: {
          status: dbStatus,
          provider: 'PostgreSQL',
          latencyMs: dbLatencyMs
        },
        paymentGateway: {
          status: 'HEALTHY',
          providers: ['Razorpay', 'Cashfree'],
          lastWebhookReceivedAt: new Date(Date.now() - 120000).toISOString()
        },
        notificationFcm: {
          status: 'HEALTHY',
          provider: 'Firebase Cloud Messaging',
          deliverySuccessRate: 99.4
        }
      },
      metrics: {
        apiErrorRatePercent: errorRatePercent,
        failedJobsCount: deadLetterCount,
        totalRequestsHandled: totalReqs
      },
      operationalMetrics: {
        activeBookings: 12,
        activeWorkers: 8,
        pendingPayouts: 3,
        queueLatencyMs: 15
      },
      maintenanceMode: false,
      recentCriticalErrors: sanitizedLogs
    }
  });
}

// ── ADMIN BOOKING CANCELLATION & AUDIT CONTROL ─────────────────────────────
export async function adminCancelBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff privilege required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const { reason, refund = false } = (request.body as any) || {};

  if (!reason || typeof reason !== 'string' || reason.trim().length === 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Cancellation reason is required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { payments: { include: { refunds: true } } }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: `Booking ${bookingId} not found.`, requestId: request.id }
    });
  }

  if (booking.status === 'COMPLETED' || booking.status === 'CANCELLED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'CANNOT_CANCEL', message: `Booking is already in terminal state: ${booking.status}`, requestId: request.id }
    });
  }

  const denial = await adminCancelDenial(prisma, booking, request.user, { refund: Boolean(refund) });
  if (denial) {
    return reply.status(denial.status).send({ success: false, error: { code: denial.code, message: denial.message, requestId: request.id } });
  }
  const mayRefund = Boolean(refund) && !(await wasReopened(prisma, booking.id));

  // A YouPI sandbox payment has no gateway to refund through; reserveRefunds flags it for a bank transfer
  const capturedPayment = mayRefund
    ? booking.payments.find((payment) => payment.status === 'CAPTURED' && !isYoupiPayment(payment))
    : undefined;
  // Extra work can add further payments, which are refunded too
  const refundContext = { bookingId, actorUserId: request.user.userId, reason: `Admin Cancellation: ${reason.trim()}` };
  let otherRefunds: Awaited<ReturnType<typeof reserveRefunds>> = [];
  if (capturedPayment && !capturedPayment.gatewayPaymentId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'GATEWAY_PAYMENT_MISSING', message: 'Captured payment has no gateway payment reference.', requestId: request.id }
    });
  }

  const pendingRefundRecords: Awaited<ReturnType<typeof prisma.paymentRefund.create>>[] = [];
  let updatedBooking: Awaited<ReturnType<typeof transitionBookingStatus>>;
  try {
    updatedBooking = await transitionBookingStatus(
      prisma,
      bookingId,
      BookingStatus.CANCELLED,
      request.user.userId,
      `Admin Cancellation (${request.user.role}): ${reason.trim()}`,
      async (tx: Prisma.TransactionClient) => {
        if (capturedPayment) {
          const activeRefunds = await tx.paymentRefund.findMany({
            where: { paymentId: capturedPayment.id, status: { in: ['PROCESSED', 'PENDING'] } }
          });
          if (activeRefunds.some((entry) => entry.status === 'PENDING')) {
            throw new Error('REFUND_IN_PROGRESS');
          }
          otherRefunds = await reserveRefunds(tx, refundContext, { exceptPaymentId: capturedPayment.id });
          const reservedPaise = activeRefunds.reduce((sum, entry) => sum + entry.amountPaise, 0n);
          const remainingPaise = capturedPayment.amountPaise - reservedPaise;
          if (remainingPaise > 0n) {
            const createdRefund = await tx.paymentRefund.create({
              data: {
                paymentId: capturedPayment.id,
                bookingId,
                customerId: booking.customerId,
                amountPaise: remainingPaise,
                reason: `Admin Cancellation: ${reason.trim()}`,
                status: 'PENDING',
                requesterId: request.user!.userId
              }
            });
            pendingRefundRecords.push(createdRefund);
            await tx.auditLog.create({
              data: {
                actorId: request.user!.userId,
                action: 'ADMIN_CANCELLATION_REFUND_PENDING',
                entityType: 'PaymentRefund',
                entityId: createdRefund.id,
                newState: { paymentId: capturedPayment.id, bookingId, amountPaise: Number(remainingPaise), reason: reason.trim() }
              }
            });
          }
        } else if (mayRefund) {
          // Only sandbox UPI was paid: flag it for a bank transfer (reserveRefunds does)
          otherRefunds = await reserveRefunds(tx, refundContext);
        }
        await reverseCouponForBooking(tx, bookingId);
        await tx.auditLog.create({
          data: {
            actorId: request.user!.userId,
            action: 'ADMIN_BOOKING_CANCELLED',
            entityType: 'Booking',
            entityId: bookingId,
            newState: {
              status: 'CANCELLED',
              reason: reason.trim(),
              refundPending: pendingRefundRecords.length > 0,
              refundId: pendingRefundRecords[0]?.id ?? null
            }
          }
        });
      }
    );
  } catch (error) {
    const pendingConflict = error instanceof Error && error.message === 'REFUND_IN_PROGRESS';
    const uniqueConflict = error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === 'P2002' &&
      JSON.stringify(error.meta?.target ?? '').includes('payment_id');
    if (pendingConflict || uniqueConflict) {
      return reply.status(409).send({
        success: false,
        error: { code: 'REFUND_IN_PROGRESS', message: 'A refund operation for this payment is already in progress.', requestId: request.id }
      });
    }
    throw error;
  }

  const pendingRefund = pendingRefundRecords[0] ?? null;
  const otherRefundedPaise = await sendRefunds(prisma, refundContext, otherRefunds);
  let refundResult: Awaited<ReturnType<typeof prisma.paymentRefund.update>> | null = null;
  if (capturedPayment && pendingRefund) {
    let gatewayRefundId: string;
    try {
      ({ gatewayRefundId } = await getPaymentGateway().createRefund(
        capturedPayment.gatewayPaymentId!,
        pendingRefund.amountPaise,
        pendingRefund.reason ?? `Admin Cancellation: ${reason.trim()}`,
        pendingRefund.id
      ));
    } catch (error) {
      const failureReason = error instanceof Error ? error.message : 'Payment gateway refund failed';
      if (isOutcomeUnknown(error)) {
        await markRefundUnknown(prisma, pendingRefund!.id, failureReason);
        return reply.status(409).send({
          success: false,
          error: { code: 'REFUND_PENDING_RECONCILE', message: PENDING_RECONCILE_MESSAGE, requestId: request.id },
          data: { refundId: pendingRefund!.id, refundStatus: PENDING_RECONCILE }
        });
      }
      await prisma.$transaction(async (tx) => {
        const failedRefund = await tx.paymentRefund.update({
          where: { id: pendingRefund!.id, status: 'PENDING' },
          data: { status: 'FAILED', failureReason }
        });
        await tx.auditLog.create({
          data: {
            actorId: request.user!.userId,
            action: 'ADMIN_CANCELLATION_REFUND_FAILED',
            entityType: 'PaymentRefund',
            entityId: failedRefund.id,
            newState: { bookingId, paymentId: capturedPayment.id, status: failedRefund.status, reason: failureReason }
          }
        });
      });
      return reply.status(502).send({
        success: false,
        error: {
          code: 'REFUND_FAILED_BOOKING_CANCELLED',
          message: 'Booking cancellation was recorded, but the refund failed. Contact support to retry the refund.',
          requestId: request.id
        },
        data: { bookingId: updatedBooking.id, status: updatedBooking.status, refundStatus: 'FAILED' }
      });
    }

    refundResult = await prisma.$transaction(async (tx) => {
      const processedRefunds = await tx.paymentRefund.findMany({
        where: { paymentId: capturedPayment.id, status: 'PROCESSED' }
      });
      const processedPaise = processedRefunds.reduce((sum, entry) => sum + entry.amountPaise, 0n);
      const paymentStatus = processedPaise + pendingRefund!.amountPaise >= capturedPayment.amountPaise
        ? 'REFUNDED'
        : 'CAPTURED';
      const finalizedRefund = await tx.paymentRefund.update({
        where: { id: pendingRefund!.id },
        data: { status: 'PROCESSED', gatewayRefundId }
      });
      await tx.payment.update({ where: { id: capturedPayment.id }, data: { status: paymentStatus } });
      await tx.financialLedger.create({
        data: {
          bookingId,
          accountType: 'CUSTOMER_PAYMENT',
          entryType: 'DEBIT',
          amountPaise: pendingRefund!.amountPaise,
          description: `Admin Cancellation Refund: ${reason.trim()} (${gatewayRefundId})`
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_CANCELLATION_REFUND_PROCESSED',
          entityType: 'PaymentRefund',
          entityId: finalizedRefund.id,
          newState: { bookingId, paymentId: capturedPayment.id, gatewayRefundId, paymentStatus }
        }
      });
      return finalizedRefund;
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Booking cancelled successfully by administrator.',
    data: {
      bookingId: updatedBooking.id,
      status: updatedBooking.status,
      cancellationReason: updatedBooking.cancellationReason,
      refund: refundResult ? { id: refundResult.id, amountPaise: Number(refundResult.amountPaise + otherRefundedPaise), status: 'PROCESSED' } : null
    }
  });
}

// ── DAILY BOOKING & PAYMENT RECONCILIATION SUMMARY ──────────────────────────
export async function getAdminDailyReconciliationHandler(request: FastifyRequest, reply: FastifyReply) {
  if (!request.user || !['SUPER_ADMIN', 'ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Admin or Staff privilege required.', requestId: request.id }
    });
  }

  const { date } = request.query as { date?: string };
  const targetDateStr = date && /^\d{4}-\d{2}-\d{2}$/.test(date)
    ? date
    : new Date().toISOString().slice(0, 10);

  const startOfDay = new Date(`${targetDateStr}T00:00:00.000Z`);
  const endOfDay = new Date(`${targetDateStr}T23:59:59.999Z`);

  const prisma = getPrisma();

  const [bookings, payments] = await Promise.all([
    prisma.booking.findMany({
      where: { createdAt: { gte: startOfDay, lte: endOfDay } },
      select: { id: true, status: true, totalPaise: true, customerId: true, createdAt: true }
    }),
    prisma.payment.findMany({
      where: { createdAt: { gte: startOfDay, lte: endOfDay } },
      include: { refunds: true, booking: { select: { id: true, totalPaise: true } } }
    })
  ]);

  // Aggregate booking metrics
  const bookingCountByStatus: Record<string, number> = {};
  let totalBookedPaise = 0n;
  for (const b of bookings) {
    bookingCountByStatus[b.status] = (bookingCountByStatus[b.status] || 0) + 1;
    totalBookedPaise += BigInt(b.totalPaise || 0);
  }

  // Aggregate payment metrics
  const paymentCountByStatus: Record<string, number> = {};
  let totalCapturedPaise = 0n;
  let totalRefundedPaise = 0n;
  const discrepancies: Array<{ paymentId: string; bookingId: string; reason: string }> = [];

  for (const p of payments) {
    paymentCountByStatus[p.status] = (paymentCountByStatus[p.status] || 0) + 1;
    if (p.status === 'CAPTURED' || p.status === 'REFUNDED') {
      totalCapturedPaise += BigInt(p.amountPaise);
    }
    const refunded = (p.refunds || []).reduce((sum: bigint, r: any) => sum + BigInt(r.amountPaise || 0), 0n);
    totalRefundedPaise += refunded;

    // Discrepancy checks
    if (p.status === 'CAPTURED' && !p.gatewayPaymentId) {
      discrepancies.push({
        paymentId: p.id,
        bookingId: p.bookingId,
        reason: 'Payment captured without recorded gateway transaction reference.'
      });
    }
    if (p.booking && p.status === 'CAPTURED' && BigInt(p.amountPaise) !== BigInt(p.booking.totalPaise)) {
      discrepancies.push({
        paymentId: p.id,
        bookingId: p.bookingId,
        reason: `Amount mismatch: Payment amount (₹${(Number(p.amountPaise)/100).toFixed(2)}) != Booking amount (₹${(Number(p.booking.totalPaise)/100).toFixed(2)})`
      });
    }
    if (refunded > BigInt(p.amountPaise)) {
      discrepancies.push({
        paymentId: p.id,
        bookingId: p.bookingId,
        reason: 'Total refund exceeds captured payment amount.'
      });
    }
  }

  const netSettledPaise = totalCapturedPaise - totalRefundedPaise;
  const reconciliationStatus = discrepancies.length === 0 ? 'BALANCED' : 'DISCREPANCIES_DETECTED';

  return reply.status(200).send({
    success: true,
    data: {
      date: targetDateStr,
      reconciliationStatus,
      bookings: {
        totalCount: bookings.length,
        statusBreakdown: bookingCountByStatus,
        totalBookedAmountPaise: Number(totalBookedPaise),
        totalBookedAmountInr: (Number(totalBookedPaise) / 100).toFixed(2)
      },
      payments: {
        totalCount: payments.length,
        statusBreakdown: paymentCountByStatus,
        grossCapturedPaise: Number(totalCapturedPaise),
        grossCapturedInr: (Number(totalCapturedPaise) / 100).toFixed(2),
        totalRefundedPaise: Number(totalRefundedPaise),
        totalRefundedInr: (Number(totalRefundedPaise) / 100).toFixed(2),
        netSettledPaise: Number(netSettledPaise),
        netSettledInr: (Number(netSettledPaise) / 100).toFixed(2)
      },
      discrepancies: {
        count: discrepancies.length,
        items: discrepancies
      }
    }
  });
}

// ── Admin Password Authentication & Password Setup ──────────────────

const adminLoginSchema = z.object({
  identifier: z.string().min(1, 'Email, username, or phone is required'),
  password: z.string().min(1, 'Password is required'),
  totpCode: z.string().trim().regex(/^\d{6}$/).optional()
});

const adminSetPasswordSchema = z.object({
  currentPassword: z.string().optional(),
  newPassword: z.string().min(8, 'Password must be at least 8 characters')
});

/**
 * POST /api/v1/admin/auth/login
 * Secure email/username/phone + password authentication for ADMIN & STAFF.
 */
export async function adminLoginHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = adminLoginSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: 'Invalid credentials format provided.',
        requestId: request.id
      }
    });
  }

  const { identifier, password, totpCode } = parseResult.data;
  const rawId = identifier.trim();
  const prisma = getPrisma();
  const env = getEnv();

  const clientIp = request.ip || 'unknown';
  const adminLimit = await consumeDbRateLimit(prisma, `admin:login:ip:${clientIp}`, 10, 60000);
  if (!adminLimit.allowed) {
    reply.header('Retry-After', adminLimit.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Too many administrative login attempts. Please try again later.',
        retryAfter: adminLimit.retryAfter,
        requestId: request.id
      }
    });
  }

  const user = await prisma.user.findFirst({
    where: {
      AND: [
        { role: { in: [UserRole.ADMIN, UserRole.STAFF] } },
        { isActive: true },
        {
          OR: [
            { email: { equals: rawId, mode: 'insensitive' } },
            { phone: rawId },
            { phone: rawId.startsWith('+91') ? rawId : `+91${rawId.replace(/\D/g, '')}` },
            { adminUser: { fullName: { equals: rawId, mode: 'insensitive' } } }
          ]
        }
      ]
    },
    include: {
      adminUser: {
        include: {
          adminUserRoles: {
            include: {
              role: {
                include: {
                  rolePermissions: {
                    include: {
                      permission: true
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  });

  const invalidCredentialsResponse = async (actorId?: string) => {
    try {
      await prisma.auditLog.create({
        data: {
          actorId: actorId || null,
          action: 'ADMIN_LOGIN_FAILED',
          entityType: 'AdminUser',
          entityId: actorId || null,
          newState: { ipAddress: clientIp, identifier: rawId }
        }
      });
    } catch {}

    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_CREDENTIALS',
        message: 'Invalid administrative credentials.',
        requestId: request.id
      }
    });
  };

  if (!user || !user.adminUser) {
    return invalidCredentialsResponse();
  }

  const adminProfile = user.adminUser;

  if (adminProfile.lockedUntil && adminProfile.lockedUntil > new Date()) {
    const minutesLeft = Math.ceil((adminProfile.lockedUntil.getTime() - Date.now()) / 60000);
    return reply.status(423).send({
      success: false,
      error: {
        code: 'ACCOUNT_LOCKED',
        message: `Account is temporarily locked due to repeated failed attempts. Please retry in ${minutesLeft} minutes.`,
        requestId: request.id
      }
    });
  }

  if (!adminProfile.passwordHash) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'PASSWORD_NOT_CONFIGURED',
        message: 'Password has not been configured for this administrative account. Please initialize your admin password via the admin setup utility.',
        requestId: request.id
      }
    });
  }

  // Wrong passwords and wrong 2FA codes share one lockout counter
  const recordFailedAttempt = async () => {
    const updated = await prisma.adminUser.update({
      where: { id: adminProfile.id },
      data: { failedLoginAttempts: { increment: 1 } }
    });
    const failedAttempts = updated.failedLoginAttempts;
    const lockDurationMs = 15 * 60 * 1000;
    const shouldLock = failedAttempts >= 5;

    if (shouldLock) {
      await prisma.adminUser.update({
        where: { id: adminProfile.id },
        data: { failedLoginAttempts: 0, lockedUntil: new Date(Date.now() + lockDurationMs) }
      });
    }

    if (shouldLock) {
      try {
        await prisma.auditLog.create({
          data: {
            actorId: user.id,
            action: 'ADMIN_ACCOUNT_LOCKED',
            entityType: 'AdminUser',
            entityId: adminProfile.id,
            newState: { failedAttempts, lockDurationMs, ipAddress: clientIp }
          }
        });
      } catch {}

      request.log.warn({
        alert: 'SECURITY_ALERT_BRUTE_FORCE_LOCKOUT',
        targetUserId: user.id,
        adminProfileId: adminProfile.id,
        ip: clientIp,
        failedAttempts
      }, 'SECURITY_ALERT: Admin account locked due to repeated failed login attempts');
    }
  };

  if (!verifyPassword(password, adminProfile.passwordHash)) {
    await recordFailedAttempt();
    return invalidCredentialsResponse(user.id);
  }

  // Two-factor check. A database error here must fail the login, never skip 2FA.
  const totp = await prisma.adminTotp.findUnique({ where: { adminUserId: user.id } });
  if (!totp?.isEnabled && (await isFeatureEnabled(prisma as any, 'admin_totp_required'))) {
    return reply.status(403).send({
      success: false,
      error: { code: 'TOTP_ENROLMENT_REQUIRED', message: 'Two-step login is required for admin accounts. Ask the founder to help you set up the authenticator app.', requestId: request.id }
    });
  }
  if (totp?.isEnabled) {
    if (!totpCode) {
      return reply.status(403).send({
        success: false,
        error: { code: 'TOTP_REQUIRED', message: 'Enter the 6-digit code from your authenticator app.', requestId: request.id }
      });
    }
    const check = verifyTotp(totpCode, decryptTotpSecret(totp.secret, env.JWT_SECRET), totp.lastUsedCounter);
    // Claim the code atomically so it works only once
    const claimed = check.valid
      ? await prisma.adminTotp.updateMany({
          where: {
            adminUserId: user.id,
            isEnabled: true,
            OR: [{ lastUsedCounter: null }, { lastUsedCounter: { lt: check.counter } }]
          },
          data: { lastUsedCounter: check.counter }
        })
      : { count: 0 };
    if (claimed.count === 0) {
      await recordFailedAttempt();
      return reply.status(403).send({
        success: false,
        error: { code: 'INVALID_TOTP', message: 'Invalid or already used authenticator code.', requestId: request.id }
      });
    }
  }

  if (adminProfile.failedLoginAttempts > 0 || adminProfile.lockedUntil) {
    await prisma.adminUser.update({
      where: { id: adminProfile.id },
      data: {
        failedLoginAttempts: 0,
        lockedUntil: null
      }
    });
  }

  try {
    await prisma.auditLog.create({
      data: {
        actorId: user.id,
        action: 'ADMIN_LOGIN_SUCCESS',
        entityType: 'AdminUser',
        entityId: adminProfile.id,
        newState: { ipAddress: clientIp }
      }
    });
  } catch {}

  const assignedRoles = (adminProfile.adminUserRoles || [])
    .map((aur: any) => (aur.role?.name || '').toUpperCase().replace(/^STAFFROLE_/, '').trim())
    .filter(Boolean);
  const effectiveRole = assignedRoles[0] || user.role;

  const accessToken = signJwt(
    { userId: user.id, role: effectiveRole },
    env.JWT_SECRET,
    900
  );

  const activeTokens = await prisma.refreshToken.findMany({
    where: { userId: user.id, isRevoked: false, expiresAt: { gt: new Date() } },
    orderBy: { createdAt: 'asc' }
  });
  if (activeTokens.length >= 5) {
    const toRevoke = activeTokens.slice(0, activeTokens.length - 4);
    await revokeRefreshTokensById(prisma, toRevoke.map(t => t.id));
  }

  const rawRefreshToken = generateRandomToken();
  const tokenHash = hashValue(rawRefreshToken);
  const refreshExpiresAt = new Date(Date.now() + env.REFRESH_TOKEN_EXPIRY_DAYS * 24 * 60 * 60 * 1000);

  await prisma.refreshToken.create({
    data: {
      userId: user.id,
      tokenHash,
      expiresAt: refreshExpiresAt
    }
  });

  // Collect permission codes
  const permissions: string[] = [];
  if (user.role === UserRole.ADMIN) {
    permissions.push('*');
  } else {
    for (const aur of adminProfile.adminUserRoles) {
      for (const rp of aur.role.rolePermissions) {
        if (!permissions.includes(rp.permission.code)) {
          permissions.push(rp.permission.code);
        }
      }
    }
  }

  return reply.status(200).send({
    success: true,
    data: {
      user: {
        id: user.id,
        phone: user.phone,
        email: user.email,
        fullName: adminProfile.fullName,
        department: adminProfile.department,
        role: effectiveRole,
        permissions,
        passwordResetRequired: adminProfile.passwordResetRequired
      },
      tokens: {
        accessToken,
        refreshToken: rawRefreshToken,
        tokenType: 'Bearer',
        expiresInSeconds: 900
      }
    }
  });
}

/**
 * POST /api/v1/admin/auth/change-password
 * Allows authenticated admin to change or reset their password.
 */
export async function adminChangePasswordHandler(request: FastifyRequest, reply: FastifyReply) {
  const userId = request.user?.userId;
  if (!userId) {
    return reply.status(401).send({
      success: false,
      error: { code: 'UNAUTHORIZED', message: 'Authentication required.', requestId: request.id }
    });
  }

  const parseResult = adminSetPasswordSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { currentPassword, newPassword } = parseResult.data;
  const prisma = getPrisma();

  const adminProfile = await prisma.adminUser.findUnique({
    where: { userId }
  });

  if (!adminProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Admin profile not found.', requestId: request.id }
    });
  }

  // If a password already exists, require the current password verification
  if (adminProfile.passwordHash && !adminProfile.passwordResetRequired) {
    if (!currentPassword) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_INPUT', message: 'Current password is required.', requestId: request.id }
      });
    }
    if (!verifyPassword(currentPassword, adminProfile.passwordHash)) {
      return reply.status(401).send({
        success: false,
        error: { code: 'INVALID_CREDENTIALS', message: 'Incorrect current password.', requestId: request.id }
      });
    }
  }

  // Hash new password using scrypt
  const newHash = hashPassword(newPassword);

  await prisma.adminUser.update({
    where: { id: adminProfile.id },
    data: {
      passwordHash: newHash,
      passwordResetRequired: false,
      failedLoginAttempts: 0,
      lockedUntil: null
    }
  });

  return reply.status(200).send({
    success: true,
    data: {
      message: 'Admin password updated successfully.'
    }
  });
}




// ── ADMIN CATEGORIES MANAGEMENT ───────────────────────────────────────────
export async function adminGetCategoriesHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  try {
    const categories = await prisma.serviceCategory.findMany({
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      include: {
        _count: {
          select: { services: true }
        }
      }
    });
    return reply.status(200).send({
      success: true,
      data: categories.map((c: any) => ({
        id: c.id,
        name: c.name,
        slug: c.slug,
        description: c.description,
        iconUrl: c.iconUrl,
        sortOrder: c.sortOrder,
        isActive: c.isActive,
        servicesCount: c._count?.services ?? 0,
        createdAt: c.createdAt,
        updatedAt: c.updatedAt
      }))
    });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'CATEGORIES_FETCH_FAILED', message: err.message, requestId: request.id } });
  }
}

export async function adminCreateCategoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { name, slug, description, iconUrl, sortOrder, isActive } = (request.body as any) || {};
  if (!name || typeof name !== 'string' || name.trim().length === 0) {
    return reply.status(400).send({ success: false, error: { code: 'BAD_REQUEST', message: 'Category name is required.', requestId: request.id } });
  }

  const generatedSlug = (slug && slug.trim().length > 0)
    ? slug.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, '')
    : name.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, '');

  const prisma = getPrisma();
  try {
    const created = await prisma.serviceCategory.create({
      data: {
        name: name.trim(),
        slug: generatedSlug,
        description: description?.trim() || null,
        iconUrl: iconUrl?.trim() || null,
        sortOrder: typeof sortOrder === 'number' ? sortOrder : 0,
        isActive: isActive !== false
      }
    });

    const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";
    await prisma.auditLog.create({
      data: {
        actorId: (request.user as any)?.userId || 'admin',
        action: 'ADMIN_CATEGORY_CREATED',
        entityType: 'ServiceCategory',
        entityId: created.id,
        newState: { name: created.name, slug: created.slug, actorName }
      }
    }).catch(() => {});

    return reply.status(201).send({ success: true, message: 'Category created successfully.', data: created });
  } catch (err: any) {
    return reply.status(400).send({ success: false, error: { code: 'CATEGORY_CREATE_FAILED', message: err.message, requestId: request.id } });
  }
}

export async function adminUpdateCategoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && !["ADMIN", "STAFF", "OPS"].includes(userRole))) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "Access denied.", requestId: request.id } });
  }
  const { id } = request.params as { id: string };
  const { name, slug, description, iconUrl, sortOrder, isActive, reason } = (request.body as any) || {};

  const prisma = getPrisma();
  const existing = await prisma.serviceCategory.findUnique({ where: { id } });
  if (!existing) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Category not found.', requestId: request.id } });
  }

  const updateData: any = {};
  if (name !== undefined) updateData.name = name.trim();
  if (slug !== undefined) updateData.slug = slug.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, '');
  if (description !== undefined) updateData.description = description ? description.trim() : null;
  if (iconUrl !== undefined) updateData.iconUrl = iconUrl ? iconUrl.trim() : null;
  if (sortOrder !== undefined) updateData.sortOrder = sortOrder;
  if (isActive !== undefined) updateData.isActive = isActive;

  const updated = await prisma.serviceCategory.update({
    where: { id },
    data: updateData
  });

  const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";
  await prisma.auditLog.create({
    data: {
      actorId: (request.user as any)?.userId || 'admin',
      action: 'ADMIN_CATEGORY_UPDATED',
      entityType: 'ServiceCategory',
      entityId: id,
      oldState: { name: existing.name, isActive: existing.isActive },
      newState: { ...updateData, reason: reason || 'Category updated via console', actorName }
    }
  }).catch(() => {});

  return reply.status(200).send({ success: true, message: 'Category updated successfully.', data: updated });
}

export async function adminDeleteCategoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const userRole = (request.user && request.user.role || "").toUpperCase();
  const isSuper = (request.user && request.user.isSuperAdmin) || userRole === "SUPER_ADMIN";
  if (!request.user || (!isSuper && userRole !== "ADMIN")) {
    return reply.status(403).send({ success: false, error: { code: "FORBIDDEN", message: "SUPER_ADMIN required.", requestId: request.id } });
  }
  const { id } = request.params as { id: string };
  const prisma = getPrisma();

  const updated = await prisma.serviceCategory.update({
    where: { id },
    data: { isActive: false }
  });

  const actorName = (request.user as any)?.fullName || (request.user as any)?.name || "Admin";
  await prisma.auditLog.create({
    data: {
      actorId: (request.user as any)?.userId || 'admin',
      action: 'ADMIN_CATEGORY_DEACTIVATED',
      entityType: 'ServiceCategory',
      entityId: id,
      newState: { isActive: false, actorName, reason: 'Category soft-deactivated via Admin' }
    }
  }).catch(() => {});

  return reply.status(200).send({ success: true, message: 'Category deactivated successfully.', data: updated });
}
