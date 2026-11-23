import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { extractIdempotencyKey, getIdempotencyRecord, saveIdempotencyRecord } from '../services/idempotency.service.js';

let prismaClient: PrismaClient | null = null;

export function setWarrantyPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) throw new Error('Prisma client not initialized for WarrantyController');
  return prismaClient;
}

const WARRANTY_DAYS = 30;

export async function getWarrantyEligibilityHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = getPrisma() as any;

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  const customerUserId = request.user?.userId;
  if (booking.customer?.userId !== customerUserId && request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to check warranty for this booking.', requestId: request.id }
    });
  }

  if (booking.status !== 'COMPLETED') {
    return reply.status(400).send({
      success: false,
      data: { isEligible: false, reason: 'Warranty is only applicable to completed bookings.' }
    });
  }

  const completedAt = booking.updatedAt;
  const warrantyExpiresAt = new Date(completedAt.getTime() + WARRANTY_DAYS * 24 * 60 * 60 * 1000);
  const now = new Date();

  if (now > warrantyExpiresAt) {
    return reply.status(400).send({
      success: false,
      data: { isEligible: false, reason: `${WARRANTY_DAYS}-day warranty period has expired.`, completedAt, warrantyExpiresAt }
    });
  }

  const activeClaim = await prisma.warrantyClaim.findFirst({
    where: { bookingId, status: { in: ['SUBMITTED', 'IN_REVIEW', 'APPROVED', 'ASSIGNED', 'REWORK_IN_PROGRESS'] } }
  });

  if (activeClaim) {
    return reply.status(400).send({
      success: false,
      data: { isEligible: false, reason: 'An active warranty/rework claim already exists for this booking.', activeClaimId: activeClaim.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      isEligible: true,
      bookingId,
      completedAt,
      warrantyExpiresAt,
      daysRemaining: Math.ceil((warrantyExpiresAt.getTime() - now.getTime()) / (1000 * 60 * 60 * 24)),
    }
  });
}

export async function createWarrantyClaimHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const body = (request.body as any) || {};
  const { bookingId, issueCategory, description, evidenceUrls } = body;

  if (!bookingId || !issueCategory || !description) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'bookingId, issueCategory, and description are required.', requestId: request.id }
    });
  }

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  const customerUserId = request.user?.userId;
  if (booking.customer?.userId !== customerUserId && request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You can only submit warranty claims for your own bookings.', requestId: request.id }
    });
  }

  if (booking.status !== 'COMPLETED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'NOT_COMPLETED', message: 'Warranty claims can only be created for completed bookings.', requestId: request.id }
    });
  }

  const completedAt = booking.updatedAt;
  const warrantyExpiresAt = new Date(completedAt.getTime() + WARRANTY_DAYS * 24 * 60 * 60 * 1000);

  if (new Date() > warrantyExpiresAt) {
    return reply.status(400).send({
      success: false,
      error: { code: 'WARRANTY_EXPIRED', message: 'Warranty coverage period has expired.', requestId: request.id }
    });
  }

  const existingClaim = await prisma.warrantyClaim.findFirst({
    where: { bookingId, status: { in: ['SUBMITTED', 'IN_REVIEW', 'APPROVED', 'ASSIGNED', 'REWORK_IN_PROGRESS'] } }
  });

  if (existingClaim) {
    return reply.status(400).send({
      success: false,
      error: { code: 'DUPLICATE_CLAIM', message: 'An active warranty claim already exists for this booking.', requestId: request.id }
    });
  }

  const claim = await prisma.warrantyClaim.create({
    data: {
      bookingId,
      customerId: booking.customerId,
      issueCategory,
      description,
      evidenceUrls: Array.isArray(evidenceUrls) ? evidenceUrls.join(',') : (evidenceUrls || null),
      originalCompletedAt: completedAt,
      warrantyExpiresAt,
      status: 'SUBMITTED',
      ...(idempotencyKey ? { idempotencyKey } : {}),
    }
  });

  const responsePayload = { success: true, message: 'Warranty rework request submitted successfully.', data: claim };
  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/customer/warranty-claims', 201, responsePayload, request.user?.userId);
  }
  return reply.status(201).send(responsePayload);
}

export async function getCustomerWarrantyClaimsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;

  const customerProfile = await prisma.customerProfile.findUnique({ where: { userId: request.user!.userId } });
  if (!customerProfile) return reply.status(200).send({ success: true, data: [] });

  const claims = await prisma.warrantyClaim.findMany({
    where: { customerId: customerProfile.id },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({ success: true, data: claims });
}

export async function getAdminWarrantyClaimsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { status } = request.query as { status?: string };

  const where: any = {};
  if (status) where.status = status;

  const claims = await prisma.warrantyClaim.findMany({ where, orderBy: { createdAt: 'desc' } });
  return reply.status(200).send({ success: true, data: claims });
}

export async function updateAdminWarrantyClaimStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma() as any;
  const { status, workerId, resolutionNotes } = (request.body as any) || {};

  if (!status) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'status is required.', requestId: request.id }
    });
  }

  const claim = await prisma.warrantyClaim.findUnique({ where: { id } });
  if (!claim) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Warranty claim not found.', requestId: request.id }
    });
  }

  const data: any = { status };
  if (workerId) data.workerId = workerId;
  if (resolutionNotes) data.resolutionNotes = resolutionNotes;

  const updated = await prisma.warrantyClaim.update({ where: { id }, data });
  return reply.status(200).send({ success: true, data: updated });
}

export async function workerCompleteWarrantyReworkHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER' && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const { id } = request.params as { id: string };
  const prisma = getPrisma() as any;
  const { resolutionNotes } = (request.body as any) || {};

  const claim = await prisma.warrantyClaim.findUnique({ where: { id } });
  if (!claim) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Warranty claim not found.', requestId: request.id }
    });
  }

  let assignedWorkerId = claim.workerId || claim.assignedWorkerId;
  if (!assignedWorkerId && prisma.auditLog) {
    const log = await prisma.auditLog.findFirst({
      where: {
        entityId: id,
        action: { in: ['WORKER_ASSIGNED_WARRANTY', 'ADMIN_ASSIGNED_WARRANTY_REWORK', 'WORKER_ACCEPTED_JOB'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = log?.actorId || (log?.newState as any)?.workerUserId;
  }

  if (request.user?.role === 'WORKER' && (!assignedWorkerId || assignedWorkerId !== request.user.userId)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this warranty rework job.', requestId: request.id }
    });
  }

  const updated = await prisma.warrantyClaim.update({
    where: { id },
    data: { status: 'COMPLETED', resolutionNotes: resolutionNotes || 'Rework completed by assigned specialist' }
  });

  return reply.status(200).send({ success: true, message: 'Warranty rework completed successfully.', data: updated });
}
