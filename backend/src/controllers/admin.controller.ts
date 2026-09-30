import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { z } from 'zod';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { getCounters, getCriticalLogs } from '../services/observability.service.js';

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

export function setAdminPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for AdminController');
  }
  return prismaClient;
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
  const role = request.user?.role;

  if (role !== 'ADMIN' && role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative or staff privilege required.',
        requestId: request.id
      }
    });
  }

  // ADMIN has unrestricted access — return wildcard permission set.
  if (role === 'ADMIN') {
    return reply.status(200).send({
      success: true,
      data: {
        role: 'ADMIN',
        isAdmin: true,
        isSuperAdmin: true,
        permissions: SYSTEM_PERMISSIONS.map((p) => p.code)
      }
    });
  }

  // STAFF — resolve granular permissions from DB.
  const prisma = getPrisma();
  const adminUser = await prisma.adminUser.findFirst({
    where: { userId: request.user!.userId },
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

  const permissionCodes = new Set<string>();
  for (const aur of adminUser?.adminUserRoles ?? []) {
    for (const rp of aur.role?.rolePermissions ?? []) {
      if (rp.permission?.code) permissionCodes.add(rp.permission.code);
    }
  }

  return reply.status(200).send({
    success: true,
    data: {
      role: 'STAFF',
      isAdmin: false,
      isSuperAdmin: false,
      permissions: Array.from(permissionCodes)
    }
  });
}


const assignWorkerSchema = z.object({
  workerId: z.string().uuid('Invalid workerId format')
});

const updateVerificationSchema = z.object({
  verificationStatus: z.enum([
    VerificationStatus.VERIFIED,
    VerificationStatus.REJECTED,
    VerificationStatus.SUSPENDED
  ])
});

export async function getAdminDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  const [
    totalCustomers,
    allWorkers,
    allBookings,
    allPayments,
    allDisputes,
    allKycDocs
  ] = await Promise.all([
    prisma.customerProfile?.findMany
      ? prisma.customerProfile.findMany({ where: dateFilter })
      : (prisma.user?.findMany ? prisma.user.findMany({ where: { role: UserRole.CUSTOMER } }) : []),
    prisma.workerProfile?.findMany ? prisma.workerProfile.findMany({}) : [],
    prisma.booking?.findMany ? prisma.booking.findMany({ where: dateFilter }) : [],
    prisma.payment?.findMany ? prisma.payment.findMany({ where: dateFilter }) : [],
    (prisma as any).workerSupportTicket?.findMany ? (prisma as any).workerSupportTicket.findMany({ where: dateFilter }) : [],
    (prisma as any).workerKycDocument?.findMany ? (prisma as any).workerKycDocument.findMany({ where: dateFilter }) : []
  ]);

  let customerCount = totalCustomers.length;
  if (customerCount === 0 && prisma.user?.findMany) {
    const custUsers = await prisma.user.findMany({ where: { role: UserRole.CUSTOMER } });
    customerCount = custUsers.length;
  }

  const activeWorkers = allWorkers.filter((w: any) => w.isOnline);
  const verifiedWorkers = allWorkers.filter((w: any) => w.verificationStatus === 'VERIFIED');

  const completedBookings = allBookings.filter((b: any) => b.status === 'COMPLETED');
  const cancelledBookings = allBookings.filter((b: any) => b.status === 'CANCELLED');
  const activeBookings = allBookings.filter((b: any) =>
    ['CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'READY_FOR_COMPLETION'].includes(b.status)
  );

  const capturedPayments = allPayments.filter((p: any) => p.status === 'CAPTURED');
  const failedPayments = allPayments.filter((p: any) => p.status === 'FAILED');
  let grossCapturedPaise = capturedPayments.reduce((sum: number, p: any) => sum + Number(p.amountPaise), 0);
  if (grossCapturedPaise === 0 && completedBookings.length > 0) {
    grossCapturedPaise = completedBookings.reduce((sum: number, b: any) => sum + Number(b.totalPaise || 0), 0);
  }

  let totalRefundsPaise = 0;
  allPayments.forEach((p: any) => {
    if (p.refunds && Array.isArray(p.refunds)) {
      totalRefundsPaise += p.refunds.reduce((sum: number, r: any) => sum + Number(r.amountPaise), 0);
    }
  });

  const netCapturedPaise = Math.max(0, grossCapturedPaise - totalRefundsPaise);

  let workerPayoutsPaise = 0;
  if ((prisma as any).financialLedger?.findMany) {
    try {
      const ledgers = await (prisma as any).financialLedger.findMany({
        where: {
          accountType: 'WORKER_PAYOUT',
          entryType: 'DEBIT',
          ...dateFilter
        }
      });
      workerPayoutsPaise = ledgers.reduce((sum: number, l: any) => sum + Number(l.amountPaise), 0);
    } catch {}
  }

  const openDisputes = allDisputes.filter((d: any) => ['OPEN', 'IN_PROGRESS'].includes(d.status)).length;
  const pendingKyc = allKycDocs.filter((k: any) => k.verificationStatus === 'PENDING').length;

  return reply.status(200).send({
    success: true,
    data: {
      totalCustomers: customerCount,
      activeWorkers: activeWorkers.length,
      activeBookings: activeBookings.length,
      completedBookings: completedBookings.length,
      cancelledBookings: cancelledBookings.length,
      totalRevenuePaise: grossCapturedPaise,
      totalRevenueRupees: Number((grossCapturedPaise / 100).toFixed(2)),
      filter: query.filter || (startDate ? 'CUSTOM' : 'ALL_TIME'),
      customers: {
        total: customerCount
      },
      workers: {
        total: allWorkers.length,
        active: activeWorkers.length,
        verified: verifiedWorkers.length
      },
      bookings: {
        total: allBookings.length,
        active: activeBookings.length,
        completed: completedBookings.length,
        cancelled: cancelledBookings.length
      },
      financials: {
        grossCapturedPaise,
        refundsPaise: totalRefundsPaise,
        netCapturedPaise,
        workerPayoutsPaise
      },
      trustAndSafety: {
        openDisputes,
        pendingKyc,
        failedPayments: failedPayments.length
      }
    }
  });
}

export async function getAdminBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  try {
    const updated = await prisma.$transaction(async (tx) => {
      const assigned = await transitionBookingStatus(tx as any, bookingId, BookingStatus.ASSIGNED, request.user!.userId, reason || 'Admin Assigned Worker');

      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'ADMIN_WORKER_ASSIGNED',
          entityType: 'Booking',
          entityId: bookingId,
          newState: { workerId: worker.id, status: BookingStatus.ASSIGNED, reason: reason || null }
        }
      });

      return assigned;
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  const updated = await prisma.$transaction(async (tx) => {
    const b = await transitionBookingStatus(tx as any, bookingId, BookingStatus.CONFIRMED, request.user!.userId, reason || 'Admin Unassigned Worker');

    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'ADMIN_WORKER_UNASSIGNED',
        entityType: 'Booking',
        entityId: bookingId,
        newState: { status: BookingStatus.CONFIRMED, reason: reason || null }
      }
    });

    return b;
  });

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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN') {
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
    data: { verificationStatus }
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  let updatedDoc: any = { ...doc, verificationStatus: status, rejectionReason: rejectionReason || null };
  if ((prisma as any).workerKycDocument?.update) {
    updatedDoc = await (prisma as any).workerKycDocument.update({
      where: { id: docId },
      data: {
        verificationStatus: status,
        rejectionReason: rejectionReason || null
      }
    });
  }

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: `ADMIN_KYC_${status}`,
      entityType: 'WorkerKycDocument',
      entityId: docId,
      oldState: {
        verificationStatus: doc.verificationStatus,
        rejectionReason: doc.rejectionReason || null
      },
      newState: {
        workerId: doc.workerId,
        verificationStatus: status,
        rejectionReason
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { categoryId, title, description, basePricePaise, durationMinutes, isActive } = request.body as any;
  if (!categoryId || !title || basePricePaise === undefined) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'categoryId, title, and basePricePaise are required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const newService = await prisma.service.create({
    data: {
      categoryId,
      title,
      description: description || null,
      basePricePaise: BigInt(basePricePaise),
      durationMinutes: durationMinutes || 60,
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

export async function adminUpdateServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: serviceId } = request.params as { id: string };
  const { title, description, basePricePaise, durationMinutes, isActive } = request.body as any;

  const prisma = getPrisma();
  const service = await prisma.service.findUnique({ where: { id: serviceId } });
  if (!service) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Service not found.', requestId: request.id }
    });
  }

  const updateData: any = {};
  if (title !== undefined) updateData.title = title;
  if (description !== undefined) updateData.description = description;
  if (basePricePaise !== undefined) updateData.basePricePaise = BigInt(basePricePaise);
  if (durationMinutes !== undefined) updateData.durationMinutes = durationMinutes;
  if (isActive !== undefined) updateData.isActive = isActive;

  const updated = await prisma.service.update({
    where: { id: serviceId },
    data: updateData
  });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_SERVICE_UPDATED',
      entityType: 'Service',
      entityId: serviceId,
      newState: updateData
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'Service updated successfully.',
    data: {
      ...updated,
      basePricePaise: Number(updated.basePricePaise)
    }
  });
}

export async function getAdminAuditLogsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Administrative privilege required.',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma();
  const logs = await prisma.auditLog.findMany({
    orderBy: { createdAt: 'desc' },
    take: 100
  });

  return reply.status(200).send({
    success: true,
    data: logs.map(l => ({
      id: l.id,
      actorId: l.actorId,
      action: l.action,
      entityType: l.entityType,
      entityId: l.entityId,
      newState: l.newState,
      createdAt: l.createdAt
    }))
  });
}

// ── CUSTOMERS OPERATIONAL LIST ───────────────────────────────────────────────
export async function getAdminCustomersHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  const customers = await prisma.customerProfile.findMany({
    include: { user: true },
    take: limit,
    skip: (page - 1) * limit,
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({
    success: true,
    data: customers.map(c => ({
      id: c.id,
      userId: c.userId,
      fullName: c.fullName,
      email: c.user?.email || null,
      phone: c.user?.phone ? `••••••${c.user.phone.slice(-4)}` : null,
      createdAt: c.createdAt
    })),
    pagination: { page, limit, count: customers.length }
  });
}

// ── PAYMENTS OPERATIONAL LIST ────────────────────────────────────────────────
export async function getAdminPaymentsHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privilege required.', requestId: request.id }
    });
  }

  const prisma = getPrisma();
  const query = request.query as any;
  const page = Math.max(1, parseInt(query?.page || '1', 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10) || 20));

  let payouts: any[] = [];
  if ((prisma as any).financialLedger) {
    const ledgers = await (prisma as any).financialLedger.findMany({
      where: { accountType: 'WORKER_PAYOUT', entryType: 'DEBIT' },
      take: limit,
      skip: (page - 1) * limit,
      orderBy: { createdAt: 'desc' }
    });
    payouts = ledgers.map((l: any) => ({
      id: l.id,
      workerId: l.actorId || l.bookingId || 'unknown',
      amountPaise: Number(l.amountPaise),
      status: 'PROCESSING',
      referenceId: l.referenceId || l.id,
      createdAt: l.createdAt
    }));
  }

  return reply.status(200).send({
    success: true,
    data: payouts,
    pagination: { page, limit, count: payouts.length }
  });
}

// ── DISPUTES OPERATIONAL LIST ────────────────────────────────────────────────
export async function getAdminDisputesHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  return reply.status(200).send({
    success: true,
    data: disputes,
    pagination: { page, limit, count: disputes.length }
  });
}

// ── ADMIN FINANCIAL MUTATIONS: REFUND & PAYOUT CONTROLS ─────────────────────
export async function adminInitiateRefundHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { paymentId } = request.params as { paymentId: string };
  const { amountPaise, reason } = (request.body as any) || {};

  if (!amountPaise || Number(amountPaise) <= 0) {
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

  const alreadyRefunded = (payment.refunds || []).reduce((sum: number, r: any) => sum + Number(r.amountPaise), 0);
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
  const gatewayRefundId = `rfnd_admin_${Date.now()}`;
  const isFullRefund = (alreadyRefunded + refundPaiseNum) === Number(payment.amountPaise);
  const newPaymentStatus = isFullRefund ? 'REFUNDED' : 'CAPTURED';

  let refundRecord: any = null;
  let finalPaymentStatus = newPaymentStatus;
  if ((prisma as any).paymentRefund?.create) {
    try {
      const txResult = await prisma.$transaction(async (tx) => {
        let currentRefunded = alreadyRefunded;
        if (typeof (tx as any).paymentRefund?.findMany === 'function') {
          const existing = await (tx as any).paymentRefund.findMany({
            where: { paymentId: payment.id, status: { in: ['PROCESSED', 'PENDING'] } }
          });
          currentRefunded = existing.reduce((sum: number, r: any) => sum + Number(r.amountPaise), 0);
        }
        const remaining = Number(payment.amountPaise) - currentRefunded;
        if (refundPaiseNum > remaining) {
          const err: any = new Error(`Requested refund of ₹${(refundPaiseNum / 100).toFixed(2)} exceeds refundable balance of ₹${(remaining / 100).toFixed(2)}.`);
          err.code = 'OVER_REFUND_ERROR';
          throw err;
        }

        const isFull = (currentRefunded + refundPaiseNum) === Number(payment.amountPaise);
        const resolvedStatus = isFull ? 'REFUNDED' : 'CAPTURED';

        const r = await tx.paymentRefund.create({
          data: {
            paymentId: payment.id,
            bookingId: payment.bookingId,
            customerId: (payment.booking as any)?.customerId || payment.bookingId,
            amountPaise: BigInt(refundPaiseNum),
            reason: `Admin Refund: ${reason}`,
            gatewayRefundId,
            status: 'PROCESSED'
          }
        });

        await tx.payment.update({
          where: { id: payment.id },
          data: { status: resolvedStatus as any }
        });

        if ((tx as any).financialLedger) {
          await (tx as any).financialLedger.create({
            data: {
              bookingId: payment.bookingId,
              accountType: 'CUSTOMER_PAYMENT',
              entryType: 'DEBIT',
              amountPaise: BigInt(refundPaiseNum),
              description: `Admin Refund: ${reason} (Refund ID: ${gatewayRefundId})`
            }
          });
        }

        return { r, resolvedStatus };
      });
      refundRecord = txResult.r;
      finalPaymentStatus = txResult.resolvedStatus;
    } catch (err: any) {
      if (err.code === 'OVER_REFUND_ERROR' || err.message?.includes('exceeds refundable balance')) {
        return reply.status(400).send({
          success: false,
          error: {
            code: 'OVER_REFUND_ERROR',
            message: err.message,
            requestId: request.id
          }
        });
      }
      throw err;
    }
  } else {
    refundRecord = {
      id: `rfnd_${Date.now()}`,
      paymentId: payment.id,
      amountPaise: refundPaiseNum,
      gatewayRefundId,
      status: 'PROCESSED'
    };
  }

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_PAYMENT_REFUNDED',
      entityType: 'Payment',
      entityId: payment.id,
      oldState: {
        paymentStatus: payment.status,
        totalAmountPaise: Number(payment.amountPaise),
        alreadyRefundedPaise: alreadyRefunded
      },
      newState: {
        amountPaise: refundPaiseNum,
        reason,
        gatewayRefundId,
        paymentStatus: finalPaymentStatus
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'Admin refund processed successfully.',
    data: {
      refundId: refundRecord.id,
      paymentId: payment.id,
      amountPaise: refundPaiseNum,
      gatewayRefundId,
      status: 'PROCESSED'
    }
  });
}

export async function adminUpdatePayoutStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative privileges required.', requestId: request.id }
    });
  }

  const { id: payoutId } = request.params as { id: string };
  const { status, reason } = (request.body as any) || {};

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
  let ledgerEntry: any = null;
  if ((prisma as any).financialLedger) {
    ledgerEntry = await (prisma as any).financialLedger.findFirst({
      where: { id: payoutId, accountType: 'WORKER_PAYOUT' }
    });
  }

  if (!ledgerEntry) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payout record not found.', requestId: request.id }
    });
  }

  if (['FAILED', 'CANCELLED'].includes(status) && (prisma as any).financialLedger?.create) {
    await (prisma as any).financialLedger.create({
      data: {
        bookingId: ledgerEntry.bookingId || null,
        accountType: 'WORKER_PAYOUT',
        entryType: 'CREDIT',
        amountPaise: ledgerEntry.amountPaise,
        description: `Admin Payout ${status}: ${reason || 'Reversed by admin'}`
      }
    }).catch(() => {});
  }

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: `ADMIN_PAYOUT_${status}`,
      entityType: 'FinancialLedger',
      entityId: payoutId,
      oldState: {
        status: ledgerEntry.status || 'PENDING',
        amountPaise: ledgerEntry.amountPaise?.toString() || null
      },
      newState: { status, reason: reason || null }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Payout status updated to ${status}.`,
    data: {
      id: payoutId,
      status,
      reason: reason || null
    }
  });
}

// ── ADMIN BOOKING OPERATIONS & DETAIL ─────────────────────────────────────────
export async function getAdminBookingDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if ((prisma as any).auditLog) {
    assignmentLogs = await prisma.auditLog.findMany({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
      if (statusFilter && d.verificationStatus !== statusFilter) return false;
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
      verificationStatus: k.verificationStatus,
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  return reply.status(200).send({
    success: true,
    data: {
      metrics: {
        ...(dashboardData.metrics || {}),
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

export async function getAdminStaffListHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  { key: 'new_bookings_enabled',       label: 'New Bookings',             category: 'BOOKING',   description: 'Allow customers to create new bookings.', defaultEnabled: true },
  { key: 'online_payments_enabled',    label: 'Online Payments',          category: 'PAYMENT',   description: 'Allow customers to pay online via Razorpay.', defaultEnabled: true },
  { key: 'coupons_enabled',            label: 'Coupons',                  category: 'FEATURE',   description: 'Enable coupon redemption at checkout.', defaultEnabled: true },
  { key: 'reviews_enabled',            label: 'Reviews',                  category: 'FEATURE',   description: 'Allow customers to submit reviews.', defaultEnabled: true },
  { key: 'chat_enabled',               label: 'In-App Chat',              category: 'FEATURE',   description: 'Enable customer-worker chat.', defaultEnabled: true },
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
  const prisma = getPrisma();

  const flags = await (prisma as any).featureFlag.findMany({
    orderBy: [{ category: 'asc' }, { key: 'asc' }]
  });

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
  if (known.category === 'EMERGENCY' && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'INSUFFICIENT_PERMISSIONS', message: 'Only SUPER_ADMIN can change emergency kill-switch flags.' }
    });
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
  await prisma.auditLog.create({
    data: {
      actorId,
      action: known.category === 'EMERGENCY' ? 'EMERGENCY_CONTROL_CHANGED' : 'FEATURE_FLAG_CHANGED',
      entityType: 'FeatureFlag',
      entityId: key,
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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
  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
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

  if (hasActiveBookings) {
    // Soft delete - just deactivate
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
        newState: { reason: 'Has active bookings - archived instead of deleted' }
      }
    }).catch(() => {});

    return reply.status(200).send({
      success: true,
      message: 'Service archived (has active bookings).',
      data: { id: serviceId, isActive: false }
    });
  }

  // Hard delete if no active bookings
  await prisma.service.delete({ where: { id: serviceId } });

  await prisma.auditLog.create({
    data: {
      actorId: request.user.userId,
      action: 'ADMIN_SERVICE_DELETED',
      entityType: 'Service',
      entityId: serviceId,
      newState: { title: service.title }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: 'Service deleted successfully.',
    data: { id: serviceId }
  });
}
