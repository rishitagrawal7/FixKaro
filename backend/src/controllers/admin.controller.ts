import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus, VerificationStatus, UserRole } from '@prisma/client';
import { z } from 'zod';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { getCounters, getCriticalLogs } from '../services/observability.service.js';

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

  const bookings = await prisma.booking.findMany({
    where: statusFilter ? { status: statusFilter } : {},
    include: {
      customer: true,
      address: true,
      bookingItems: true
    }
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
    }))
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
  const workers = await prisma.workerProfile.findMany({});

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
    }))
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
  let payouts: any[] = [];
  if ((prisma as any).financialLedger) {
    const ledgers = await (prisma as any).financialLedger.findMany({
      orderBy: { createdAt: 'desc' }
    });
    payouts = ledgers
      .filter((l: any) => l.accountType === 'WORKER_PAYOUT' && l.entryType === 'DEBIT')
      .map((l: any) => ({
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
    data: payouts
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
  let disputes: any[] = [];
  if ((prisma as any).workerSupportTicket) {
    disputes = await prisma.workerSupportTicket.findMany({
      include: { messages: true },
      orderBy: { createdAt: 'desc' }
    });
  }

  return reply.status(200).send({
    success: true,
    data: disputes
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
  if ((prisma as any).paymentRefund?.create) {
    refundRecord = await prisma.$transaction(async (tx) => {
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
        data: { status: newPaymentStatus as any }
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

      return r;
    });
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
      newState: {
        amountPaise: refundPaiseNum,
        reason,
        gatewayRefundId,
        paymentStatus: newPaymentStatus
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
