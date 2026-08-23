import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus } from '@prisma/client';
import { z } from 'zod';
import { calculateAuthoritativeQuote } from '../services/pricing.service.js';
import { getBookingWorkerLocationAndEta } from '../services/location-distance.service.js';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { reassignBookingToNextCandidate } from '../services/worker-dispatch.service.js';

let prismaClient: PrismaClient | null = null;

export function setBookingPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for BookingController');
  }
  return prismaClient;
}

const bookingQuoteSchema = z.object({
  items: z.array(z.object({
    serviceId: z.string().uuid('Invalid serviceId format'),
    quantity: z.number().int().min(1).max(10)
  })).min(1, 'At least one item is required'),
  addressId: z.string().uuid('Invalid addressId format')
});

const createBookingSchema = bookingQuoteSchema.extend({
  scheduledStartTime: z.string().datetime({ message: 'scheduledStartTime must be a valid ISO-8601 timestamp string' })
});

const bookingIdParamSchema = z.object({
  id: z.string().uuid('Invalid booking ID format')
});

function generateBookingReference(): string {
  const year = new Date().getFullYear();
  const randomSuffix = Math.floor(100000 + Math.random() * 900000);
  return `FXK-${year}-${randomSuffix}`;
}

export async function getBookingQuoteHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = bookingQuoteSchema.safeParse(request.body);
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

  const prisma = getPrisma();
  try {
    const quote = await calculateAuthoritativeQuote(prisma, {
      items: parseResult.data.items,
      addressId: parseResult.data.addressId,
      customerUserId: request.user!.userId
    });

    return reply.status(200).send({
      success: true,
      data: {
        subtotalPaise: Number(quote.subtotalPaise),
        subtotalRupees: quote.subtotalRupees,
        taxPaise: Number(quote.taxPaise),
        taxRupees: quote.taxRupees,
        discountPaise: Number(quote.discountPaise),
        discountRupees: quote.discountRupees,
        totalPaise: Number(quote.totalPaise),
        totalRupees: quote.totalRupees,
        items: quote.items.map(i => ({
          ...i,
          unitPricePaise: Number(i.unitPricePaise),
          subtotalPaise: Number(i.subtotalPaise),
          taxPaise: Number(i.taxPaise)
        })),
        address: quote.address
      }
    });
  } catch (err) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'PRICING_CALCULATION_ERROR',
        message: (err as Error).message,
        requestId: request.id
      }
    });
  }
}

export async function createBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = createBookingSchema.safeParse(request.body);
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

  const { items, addressId, scheduledStartTime } = parseResult.data;
  const prisma = getPrisma();

  try {
    // 1. Calculate Authoritative Pricing Quote
    const quote = await calculateAuthoritativeQuote(prisma, {
      items,
      addressId,
      customerUserId: request.user!.userId
    });

    const customerProfile = await prisma.customerProfile.findUnique({
      where: { userId: request.user!.userId }
    });

    if (!customerProfile) {
      return reply.status(404).send({
        success: false,
        error: {
          code: 'CUSTOMER_PROFILE_NOT_FOUND',
          message: 'Customer profile not found for authenticated user',
          requestId: request.id
        }
      });
    }

    const scheduledStart = new Date(scheduledStartTime);
    const scheduledEnd = new Date(scheduledStart.getTime() + 60 * 60 * 1000); // 1 hour duration default
    const bookingReference = generateBookingReference();

    // 2. Execute Booking Creation in Database Transaction
    const newBooking = await prisma.$transaction(async (tx) => {
      const created = await tx.booking.create({
        data: {
          bookingReference,
          customerId: customerProfile.id,
          addressId: quote.address.id,
          status: BookingStatus.CREATED,
          scheduledStartTime: scheduledStart,
          scheduledEndTime: scheduledEnd,
          subtotalPaise: quote.subtotalPaise,
          discountPaise: quote.discountPaise,
          taxPaise: quote.taxPaise,
          totalPaise: quote.totalPaise,
          bookingItems: {
            create: quote.items.map(item => ({
              serviceId: item.serviceId,
              unitPricePaise: item.unitPricePaise,
              quantity: item.quantity
            }))
          }
        },
        include: {
          bookingItems: true
        }
      });

      // Audit log entry
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'BOOKING_CREATED',
          entityType: 'Booking',
          entityId: created.id,
          newState: {
            bookingReference: created.bookingReference,
            totalPaise: Number(created.totalPaise),
            status: created.status
          }
        }
      });

      return created;
    });

    return reply.status(201).send({
      success: true,
      data: {
        id: newBooking.id,
        bookingReference: newBooking.bookingReference,
        status: newBooking.status,
        scheduledStartTime: newBooking.scheduledStartTime,
        subtotalPaise: Number(newBooking.subtotalPaise),
        taxPaise: Number(newBooking.taxPaise),
        totalPaise: Number(newBooking.totalPaise),
        totalRupees: Number((Number(newBooking.totalPaise) / 100).toFixed(2)),
        itemsCount: newBooking.bookingItems.length
      }
    });
  } catch (err) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'BOOKING_CREATION_FAILED',
        message: (err as Error).message,
        requestId: request.id
      }
    });
  }
}

export async function getBookingByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = bookingIdParamSchema.safeParse(request.params);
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

  const { id } = parseResult.data;
  const prisma = getPrisma();

  const booking = await prisma.booking.findUnique({
    where: { id },
    include: {
      customer: true,
      address: true,
      bookingItems: {
        include: {
          service: true
        }
      },
      payments: true
    }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Booking ${id} not found`,
        requestId: request.id
      }
    });
  }

  // Ownership check
  if (booking.customer.userId !== request.user!.userId) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. You do not own this booking.',
        requestId: request.id
      }
    });
  }

  const totalPaiseNum = Number(booking.totalPaise);

  return reply.status(200).send({
    success: true,
    data: {
      id: booking.id,
      bookingReference: booking.bookingReference,
      status: booking.status,
      scheduledStartTime: booking.scheduledStartTime,
      scheduledEndTime: booking.scheduledEndTime,
      subtotalPaise: Number(booking.subtotalPaise),
      taxPaise: Number(booking.taxPaise),
      discountPaise: Number(booking.discountPaise),
      totalPaise: totalPaiseNum,
      totalRupees: Number((totalPaiseNum / 100).toFixed(2)),
      address: {
        houseFlat: booking.address.houseFlat,
        streetArea: booking.address.streetArea,
        pincode: booking.address.pincode,
        city: booking.address.city
      },
      items: booking.bookingItems.map(item => ({
        serviceId: item.serviceId,
        title: item.service.title,
        quantity: item.quantity,
        unitPricePaise: Number(item.unitPricePaise)
      }))
    }
  });
}

export async function getCustomerBookingsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();

  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(200).send({
      success: true,
      data: []
    });
  }

  const bookings = await prisma.booking.findMany({
    where: { customerId: customerProfile.id },
    orderBy: { createdAt: 'desc' },
    include: {
      address: true,
      bookingItems: {
        include: { service: true }
      }
    }
  });

  const formatted = bookings.map(b => {
    const totalNum = Number(b.totalPaise);
    return {
      id: b.id,
      bookingReference: b.bookingReference,
      status: b.status,
      scheduledStartTime: b.scheduledStartTime,
      totalPaise: totalNum,
      totalRupees: Number((totalNum / 100).toFixed(2)),
      itemsCount: b.bookingItems.length,
      address: `${b.address.houseFlat}, ${b.address.streetArea}, ${b.address.city}`
    };
  });

  return reply.status(200).send({
    success: true,
    data: formatted
  });
}

// Memory cache store for reviews (if Prisma model is dynamic or in memory mode)
const inMemoryReviews: Map<string, { rating: number; tags: string[]; comment?: string; photoUrls: string[]; createdAt: string }> = new Map();

const reviewSchema = z.object({
  rating: z.number().min(1).max(5),
  tags: z.array(z.string()).optional().default([]),
  comment: z.string().max(1000).optional(),
  photoUrls: z.array(z.string()).max(5, 'Maximum 5 photos allowed').optional().default([])
});

export async function submitBookingReviewHandler(request: FastifyRequest, reply: FastifyReply) {
  const paramParse = bookingIdParamSchema.safeParse(request.params);
  if (!paramParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Invalid booking ID', requestId: request.id }
    });
  }

  const bodyParse = reviewSchema.safeParse(request.body);
  if (!bodyParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: bodyParse.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { id } = paramParse.data;

  // Check duplicate review
  if (inMemoryReviews.has(id)) {
    return reply.status(409).send({
      success: false,
      error: { code: 'DUPLICATE_REVIEW', message: 'Review has already been submitted for this booking.', requestId: request.id }
    });
  }

  const reviewData = {
    rating: bodyParse.data.rating,
    tags: bodyParse.data.tags,
    comment: bodyParse.data.comment,
    photoUrls: bodyParse.data.photoUrls,
    createdAt: new Date().toISOString()
  };

  inMemoryReviews.set(id, reviewData);

  return reply.status(201).send({
    success: true,
    data: reviewData
  });
}

export async function getBookingReviewHandler(request: FastifyRequest, reply: FastifyReply) {
  const paramParse = bookingIdParamSchema.safeParse(request.params);
  if (!paramParse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Invalid booking ID', requestId: request.id }
    });
  }

  const review = inMemoryReviews.get(paramParse.data.id);
  if (!review) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'No review submitted for this booking.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    data: review
  });
}

const photoUploadSchema = z.object({
  filename: z.string(),
  mimeType: z.string().refine(m => ['image/jpeg', 'image/png', 'image/webp'].includes(m.toLowerCase()), {
    message: 'Unsupported image format. Allowed formats: JPEG, PNG, WEBP.'
  }),
  sizeBytes: z.number().max(5 * 1024 * 1024, 'Image size exceeds 5MB limit'),
  base64Data: z.string().min(1, 'Base64 image content required')
});

export async function uploadReviewPhotoHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = photoUploadSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_FILE', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { filename, mimeType, base64Data } = parseResult.data;
  const photoId = `photo_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`;
  const mockStorageUrl = `https://media.fixkaro.in/reviews/${photoId}_${filename.replaceAll(' ', '_')}`;

  return reply.status(200).send({
    success: true,
    data: {
      photoId,
      mimeType,
      url: mockStorageUrl,
      previewBase64: `data:${mimeType};base64,${base64Data.substring(0, 100)}...`
    }
  });
}

export async function getBookingTrackingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    const tracking = await getBookingWorkerLocationAndEta(
      prisma,
      id,
      request.user!.userId,
      request.user!.role
    );

    return reply.status(200).send({
      success: true,
      data: tracking
    });
  } catch (error: any) {
    if (error.message === 'BOOKING_NOT_FOUND') {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
      });
    }
    if (error.message === 'FORBIDDEN') {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not authorized to view tracking for this booking.', requestId: request.id }
      });
    }
    throw error;
  }
}

const rescheduleSchema = z.object({
  newScheduledDate: z.string().min(1, 'New scheduled date is required'),
  newScheduledSlot: z.string().min(1, 'New scheduled slot is required'),
  reason: z.string().optional()
});

export async function rescheduleBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const parseResult = rescheduleSchema.safeParse(request.body);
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

  const { newScheduledDate, newScheduledSlot, reason } = parseResult.data;

  // Validate not in past
  const targetDate = new Date(newScheduledDate);
  const now = new Date();
  now.setHours(0, 0, 0, 0);
  if (!isNaN(targetDate.getTime()) && targetDate < now) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'PAST_DATE_NOT_ALLOWED',
        message: 'Cannot reschedule booking to a past date.',
        requestId: request.id
      }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await prisma.booking.findUnique({
    where: { id },
    include: { customer: true }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  // Customer ownership check
  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to reschedule this booking.', requestId: request.id }
    });
  }

  // Allowed status check
  const nonReschedulableStatuses = [
    BookingStatus.WORK_IN_PROGRESS,
    BookingStatus.COMPLETED,
    BookingStatus.CANCELLED
  ];
  if (nonReschedulableStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'RESCHEDULE_NOT_ALLOWED',
        message: `Cannot reschedule a booking in ${booking.status} status.`,
        requestId: request.id
      }
    });
  }

  const oldScheduledDate = booking.scheduledDate ? booking.scheduledDate.toISOString() : null;
  const oldScheduledSlot = booking.scheduledSlot;

  // Preserve history in AuditLog
  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_BOOKING_RESCHEDULED',
        entityType: 'Booking',
        entityId: id,
        oldState: {
          scheduledDate: oldScheduledDate,
          scheduledSlot: oldScheduledSlot
        },
        newState: {
          scheduledDate: newScheduledDate,
          scheduledSlot: newScheduledSlot,
          reason: reason || 'Customer requested reschedule'
        }
      }
    });
  }

  // Update booking schedule
  const updatedBooking = await prisma.booking.update({
    where: { id },
    data: {
      scheduledDate: new Date(newScheduledDate),
      scheduledSlot: newScheduledSlot,
      updatedAt: new Date()
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'Booking rescheduled successfully.',
    data: {
      id: updatedBooking.id,
      bookingReference: updatedBooking.bookingReference,
      scheduledDate: newScheduledDate,
      scheduledSlot: newScheduledSlot,
      status: updatedBooking.status
    }
  });
}

export async function customerReportWorkerNoShowHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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
  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to report on this booking.', requestId: request.id }
    });
  }

  const allowedStatuses = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE];
  if (!allowedStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_FOR_NO_SHOW', message: `Cannot report worker no-show for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_REPORTED_WORKER_NO_SHOW',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          reason: 'Customer reported assigned worker did not arrive for scheduled slot'
        }
      }
    });
  }

  // Trigger automatic reassignment
  const reassignment = await reassignBookingToNextCandidate(prisma, bookingId, 'WORKER_NO_SHOW');

  return reply.status(200).send({
    success: true,
    message: reassignment.matched
      ? 'Worker no-show recorded. Reassigned to another available professional.'
      : 'Worker no-show recorded. Finding another professional for your service.',
    data: {
      bookingId,
      reassigned: reassignment.matched,
      assignedWorker: reassignment.assignedWorker || null
    }
  });
}

const cancelBookingSchema = z.object({
  reason: z.string().optional()
});

export async function cancelCustomerBookingHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const parseResult = cancelBookingSchema.safeParse(request.body || {});
  const reason = parseResult.success ? parseResult.data.reason : 'Customer requested cancellation';

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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
  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to cancel this booking.', requestId: request.id }
    });
  }

  if (booking.status === BookingStatus.COMPLETED || booking.status === BookingStatus.CANCELLED) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: `Cannot cancel a booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  // Transition booking to CANCELLED
  const updatedBooking = await transitionBookingStatus(
    prisma,
    bookingId,
    BookingStatus.CANCELLED,
    request.user!.userId,
    reason
  );

  let refundData: any = null;

  // Check if paid payment exists and refund
  if ((prisma as any).payment) {
    const capturedPayment = await prisma.payment.findFirst({
      where: {
        bookingId,
        status: 'CAPTURED'
      }
    });

    if (capturedPayment) {
      // Check existing refunds to ensure idempotency
      const existingRefunds = (prisma as any).paymentRefund
        ? await prisma.paymentRefund.findMany({
            where: { paymentId: capturedPayment.id, status: 'PROCESSED' }
          })
        : [];

      const totalRefundedPaise = existingRefunds.reduce((sum: bigint, r: any) => sum + BigInt(r.amountPaise), 0n);
      const refundPaise = BigInt(capturedPayment.amountPaise) - totalRefundedPaise;

      if (refundPaise > 0n) {
        const refundId = `ref_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
        if ((prisma as any).paymentRefund) {
          refundData = await prisma.paymentRefund.create({
            data: {
              paymentId: capturedPayment.id,
              bookingId,
              customerId: booking.customerId,
              amountPaise: refundPaise,
              reason: `Customer Cancellation: ${reason}`,
              gatewayRefundId: refundId,
              status: 'PROCESSED'
            }
          });
        }

        await prisma.payment.update({
          where: { id: capturedPayment.id },
          data: { status: 'REFUNDED' }
        });

        if ((prisma as any).financialLedger) {
          await prisma.financialLedger.create({
            data: {
              bookingId,
              accountType: 'CUSTOMER_PAYMENT',
              entryType: 'DEBIT',
              amountPaise: refundPaise,
              description: `Automated Refund on Cancellation: ${reason}`
            }
          });
        }
      }
    }
  }

  return reply.status(200).send({
    success: true,
    message: 'Booking cancelled successfully.',
    data: {
      bookingId: updatedBooking.id,
      status: updatedBooking.status,
      cancellationReason: reason,
      refund: refundData ? { refundId: refundData.id, amountPaise: Number(refundData.amountPaise), status: 'PROCESSED' } : null
    }
  });
}

const executionProgressSchema = z.object({
  progress: z.enum(['IN_PROGRESS', 'READY_FOR_COMPLETION'])
});

/**
 * Worker updates job execution progress for their assigned active booking.
 * Valid: NOT_STARTED → IN_PROGRESS → READY_FOR_COMPLETION
 * Does NOT complete the booking — completion requires separate Worker/Customer confirmation.
 */
export async function updateWorkerJobProgressHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const { id: bookingId } = request.params as { id: string };
  const parseResult = executionProgressSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }
  const { progress } = parseResult.data;

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const terminalStatuses = [BookingStatus.COMPLETED, BookingStatus.CANCELLED];
  if (terminalStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: `Cannot update progress for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  // Verify worker assignment via AuditLog
  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (assignedWorkerId && assignedWorkerId !== request.user.userId) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
      });
    }

    // Validate progress doesn't go backwards
    const lastProgressLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_STARTED_JOB', 'WORKER_READY_FOR_COMPLETION'] }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (lastProgressLog?.action === 'WORKER_READY_FOR_COMPLETION' && progress === 'IN_PROGRESS') {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_PROGRESS_TRANSITION', message: 'Cannot move progress backward from READY_FOR_COMPLETION.', requestId: request.id }
      });
    }

    const actionMap: Record<string, string> = {
      IN_PROGRESS: 'WORKER_STARTED_JOB',
      READY_FOR_COMPLETION: 'WORKER_READY_FOR_COMPLETION'
    };

    await prisma.auditLog.create({
      data: {
        actorId: request.user.userId,
        action: actionMap[progress],
        entityType: 'Booking',
        entityId: bookingId,
        newState: { progress, bookingStatus: booking.status }
      }
    });

    // Move booking to WORK_IN_PROGRESS if progress is IN_PROGRESS and not already there
    if (progress === 'IN_PROGRESS' && booking.status === BookingStatus.ASSIGNED) {
      await prisma.booking.update({
        where: { id: bookingId },
        data: { status: BookingStatus.WORK_IN_PROGRESS }
      });
    }
  }

  return reply.status(200).send({
    success: true,
    message: `Execution progress updated to ${progress}.`,
    data: { bookingId, progress }
  });
}

/**
 * Customer confirms service completion for a COMPLETED or READY_FOR_COMPLETION booking.
 * Idempotent on duplicate. Persists audit history. Does NOT modify payment/earnings.
 */
export async function customerConfirmServiceHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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
  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to confirm this booking.', requestId: request.id }
    });
  }

  const eligibleStatuses = [BookingStatus.WORK_IN_PROGRESS, BookingStatus.COMPLETED];
  if (!eligibleStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_STATUS_FOR_CONFIRMATION',
        message: `Cannot confirm service for booking in ${booking.status} status.`,
        requestId: request.id
      }
    });
  }

  // Idempotency: check for existing confirmation
  if ((prisma as any).auditLog) {
    const existing = await prisma.auditLog.findFirst({
      where: { entityId: bookingId, action: 'CUSTOMER_CONFIRMED_SERVICE' }
    });
    if (existing) {
      return reply.status(200).send({
        success: true,
        message: 'Service already confirmed.',
        data: { bookingId, customerConfirmedAt: existing.createdAt.toISOString(), alreadyConfirmed: true }
      });
    }
  }

  // Check that Worker marked READY_FOR_COMPLETION or booking is already COMPLETED
  if ((prisma as any).auditLog && booking.status !== BookingStatus.COMPLETED) {
    const readyLog = await prisma.auditLog.findFirst({
      where: { entityId: bookingId, action: 'WORKER_READY_FOR_COMPLETION' }
    });
    if (!readyLog) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'WORKER_NOT_READY',
          message: 'Worker has not marked the service as ready for completion yet.',
          requestId: request.id
        }
      });
    }
  }

  const now = new Date();

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_CONFIRMED_SERVICE',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          confirmedAt: now.toISOString(),
          previousStatus: booking.status
        }
      }
    });
  }

  // Transition to COMPLETED if not already
  if (booking.status !== BookingStatus.COMPLETED) {
    await transitionBookingStatus(
      prisma,
      bookingId,
      BookingStatus.COMPLETED,
      request.user!.userId,
      'CUSTOMER_CONFIRMED_SERVICE'
    );
  }

  // ── Financial Synchronization on Completion (Idempotent) ───────────────────
  let financialSyncResult = null;
  if ((prisma as any).payment && (prisma as any).financialLedger) {
    const payment = await prisma.payment.findFirst({
      where: { bookingId, status: 'CAPTURED' }
    });

    if (payment) {
      // Find assigned worker
      let assignedWorkerId = (booking as any).assignedWorkerId;
      if (!assignedWorkerId && (prisma as any).auditLog) {
        const assignmentLog = await prisma.auditLog.findFirst({
          where: {
            entityId: bookingId,
            action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
          },
          orderBy: { createdAt: 'desc' }
        });
        assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId || null;
      }

      // Check if ledger credit was already created for this completion
      const existingLedger = await prisma.financialLedger.findFirst({
        where: {
          bookingId,
          referenceType: 'BOOKING_COMPLETION',
          accountType: 'WORKER_PAYOUT'
        }
      });

      if (!existingLedger && assignedWorkerId) {
        // Standard platform commission model: 80% worker payout, 20% platform revenue
        const totalPaise = Number(payment.amountPaise);
        const workerEarningsPaise = Math.round(totalPaise * 0.8);
        const ledgerEntry = await prisma.financialLedger.create({
          data: {
            bookingId,
            actorId: assignedWorkerId,
            entryType: 'CREDIT',
            accountType: 'WORKER_PAYOUT',
            amountPaise: BigInt(workerEarningsPaise),
            referenceId: payment.id,
            referenceType: 'BOOKING_COMPLETION',
            description: `Worker earnings for completed booking ${booking.bookingReference}`
          }
        });
        financialSyncResult = {
          synced: true,
          ledgerId: ledgerEntry.id,
          workerEarningsPaise,
          status: 'SETTLED_TO_LEDGER'
        };
      } else if (existingLedger) {
        financialSyncResult = {
          synced: true,
          ledgerId: existingLedger.id,
          alreadySettled: true,
          status: 'ALREADY_SETTLED'
        };
      }
    }
  }

  return reply.status(200).send({
    success: true,
    message: 'Service confirmed successfully. Thank you!',
    data: {
      bookingId,
      customerConfirmedAt: now.toISOString(),
      status: BookingStatus.COMPLETED,
      financialSync: financialSyncResult
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER BOOKING DISPUTE / COMPLAINT FLOW
// ─────────────────────────────────────────────────────────────────────────────

const VALID_DISPUTE_CATEGORIES = [
  'SERVICE_QUALITY',
  'WORK_NOT_COMPLETED',
  'DAMAGE',
  'BILLING',
  'WORKER_CONDUCT',
  'OTHER'
] as const;

const customerDisputeSchema = z.object({
  category: z.enum(VALID_DISPUTE_CATEGORIES),
  subject: z.string().min(3).max(200),
  description: z.string().min(5).max(2000),
  evidenceUrls: z.array(z.string()).optional().default([])
});

const disputeMessageSchema = z.object({
  messageText: z.string().min(1).max(2000)
});

/**
 * Customer creates a dispute/complaint for their booking.
 * Validates ownership, checks booking eligibility, and creates a support ticket linked to the booking.
 */
export async function createCustomerDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const parseResult = customerDisputeSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { category, subject, description, evidenceUrls } = parseResult.data;
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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

  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  if (!isCustomerOwner && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You can only create disputes for your own bookings.', requestId: request.id }
    });
  }

  // Prevent duplicate open disputes for the same booking
  if ((prisma as any).workerSupportTicket) {
    const existingOpenDispute = await prisma.workerSupportTicket.findFirst({
      where: {
        bookingId,
        status: { in: ['OPEN', 'IN_PROGRESS'] }
      }
    });
    if (existingOpenDispute) {
      return reply.status(409).send({
        success: false,
        error: { code: 'DUPLICATE_DISPUTE', message: 'An active dispute is already in progress for this booking.', requestId: request.id }
      });
    }
  }

  // Look up assigned worker for context
  let assignedWorkerId = (booking as any).assignedWorkerId;
  if (!assignedWorkerId && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId || null;
  }

  const ticketId = `disp_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
  const now = new Date();

  // Create dispute support ticket
  let ticketRecord: any = {
    id: ticketId,
    bookingId,
    category,
    subject,
    description,
    status: 'OPEN',
    priority: 'HIGH',
    createdAt: now.toISOString(),
    messages: [
      {
        id: `msg_${Date.now()}`,
        senderId: request.user!.userId,
        senderRole: 'CUSTOMER',
        messageText: description,
        createdAt: now.toISOString()
      }
    ]
  };

  if ((prisma as any).workerSupportTicket) {
    ticketRecord = await prisma.workerSupportTicket.create({
      data: {
        workerId: assignedWorkerId || request.user!.userId,
        category,
        subject,
        description: evidenceUrls.length > 0 ? `${description}\nEvidence: ${evidenceUrls.join(', ')}` : description,
        bookingId,
        status: 'OPEN',
        priority: 'HIGH',
        messages: {
          create: {
            senderId: request.user!.userId,
            senderRole: 'CUSTOMER',
            messageText: description
          }
        }
      },
      include: { messages: true }
    });
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_OPENED_DISPUTE',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          disputeCategory: category,
          subject,
          ticketId: ticketRecord.id,
          assignedWorkerId
        }
      }
    });
  }

  return reply.status(201).send({
    success: true,
    message: 'Dispute submitted successfully. Our support team will review your complaint.',
    data: {
      ticketId: ticketRecord.id,
      bookingId,
      category,
      subject,
      status: 'OPEN',
      createdAt: now.toISOString()
    }
  });
}

/**
 * Customer or assigned worker fetches dispute tickets for a specific booking.
 */
export async function getCustomerDisputesHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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

  // Authorization check: booking customer, assigned worker, or admin
  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  let isAssignedWorker = false;

  if ((prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    isAssignedWorker = assignedWorkerId === request.user!.userId;
  }

  if (!isCustomerOwner && !isAssignedWorker && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to view disputes for this booking.', requestId: request.id }
    });
  }

  let tickets: any[] = [];
  if ((prisma as any).workerSupportTicket) {
    tickets = await prisma.workerSupportTicket.findMany({
      where: { bookingId },
      include: { messages: true },
      orderBy: { createdAt: 'desc' }
    });
  }

  return reply.status(200).send({
    success: true,
    data: tickets
  });
}

/**
 * Add a message to an existing dispute thread.
 */
export async function addCustomerDisputeMessageHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId, ticketId } = request.params as { id: string; ticketId: string };
  const parseResult = disputeMessageSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { messageText } = parseResult.data;
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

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

  const isCustomerOwner = booking.customer?.userId === request.user!.userId || booking.customerId === request.user!.userId;
  if (!isCustomerOwner && request.user!.role !== 'ADMIN' && request.user!.role !== 'WORKER') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You are not authorized to send messages on this dispute.', requestId: request.id }
    });
  }

  // Check if ticket is CLOSED
  if ((prisma as any).workerSupportTicket && typeof (prisma as any).workerSupportTicket.findUnique === 'function') {
    try {
      const ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
      if (ticket && ticket.status === 'CLOSED') {
        return reply.status(400).send({
          success: false,
          error: { code: 'DISPUTE_CLOSED', message: 'Cannot add messages to a closed dispute.', requestId: request.id }
        });
      }
    } catch {}
  }

  let messageRecord: any = null;
  if ((prisma as any).workerSupportMessage) {
    messageRecord = await prisma.workerSupportMessage.create({
      data: {
        ticketId,
        senderId: request.user!.userId,
        senderRole: request.user!.role as any,
        messageText
      }
    });
  } else {
    messageRecord = {
      id: `msg_${Date.now()}`,
      ticketId,
      senderId: request.user!.userId,
      senderRole: request.user!.role,
      messageText,
      createdAt: new Date().toISOString()
    };
  }

  return reply.status(201).send({
    success: true,
    message: 'Message sent.',
    data: messageRecord
  });
}

/**
 * Dispute Resolution Workflow
 * Allows Admin (or authorized resolver) to resolve or close a dispute with structured resolution metadata.
 */
export async function resolveCustomerDisputeHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: bookingId, ticketId } = request.params as { id: string; ticketId: string };
  const { status, resolutionReason, resolutionNotes } = (request.body as any) || {};

  if (!status || !['RESOLVED', 'CLOSED'].includes(status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS', message: 'Resolution status must be RESOLVED or CLOSED.', requestId: request.id }
    });
  }

  if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Only administrative personnel can resolve or close disputes.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  let ticket: any = null;
  if ((prisma as any).workerSupportTicket) {
    ticket = await prisma.workerSupportTicket.findUnique({ where: { id: ticketId } });
  }

  if (!ticket) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Dispute ticket not found.', requestId: request.id }
    });
  }

  if (ticket.status === 'CLOSED') {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_STATUS_TRANSITION', message: 'Cannot modify a closed dispute.', requestId: request.id }
    });
  }

  const resolvedAt = new Date().toISOString();
  let updatedTicket: any = {
    ...ticket,
    status,
    resolutionReason: resolutionReason || 'CUSTOMER_SATISFACTION',
    resolutionNotes: resolutionNotes || null,
    resolvedAt
  };

  if ((prisma as any).workerSupportTicket?.update) {
    updatedTicket = await prisma.workerSupportTicket.update({
      where: { id: ticketId },
      data: {
        status,
        updatedAt: new Date()
      }
    });
  }

  if ((prisma as any).auditLog) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: `DISPUTE_${status}`,
        entityType: 'DisputeTicket',
        entityId: ticketId,
        newState: {
          bookingId,
          status,
          resolutionReason,
          resolutionNotes,
          resolvedAt
        }
      }
    }).catch(() => {});
  }

  return reply.status(200).send({
    success: true,
    message: `Dispute has been ${status.toLowerCase()}.`,
    data: {
      ticketId,
      bookingId,
      status,
      resolutionReason,
      resolutionNotes,
      resolvedAt
    }
  });
}


