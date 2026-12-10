import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus, PaymentStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { getPaymentGateway } from '../services/razorpay.service.js';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { sendFcmNotificationToCustomer } from './customer-profile.controller.js';
import { checkOperationalGate } from '../services/feature-flag.service.js';
import { deterministicUuid } from '../utils/crypto.js';
import {
  logPaymentFailure,
  logPaymentSuccess,
  logWebhookFailure,
  logRefundFailure
} from '../services/observability.service.js';
import { extractIdempotencyKey, getIdempotencyRecord, saveIdempotencyRecord } from '../services/idempotency.service.js';

let prismaClient: PrismaClient | null = null;

export function setPaymentPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(request?: FastifyRequest): PrismaClient {
  if (request && (request as any).server?.prisma) {
    return (request as any).server.prisma;
  }
  if (prismaClient) {
    return prismaClient;
  }
  throw new Error('Prisma client not initialized for PaymentController');
}

const createOrderSchema = z.object({
  bookingId: z.string().uuid('Invalid bookingId format'),
  paymentMethod: z.string().optional()
});

export async function createRazorpayOrderHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = createOrderSchema.safeParse(request.body);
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

  const { bookingId } = parseResult.data;
  const prisma = getPrisma(request);
  const env = getEnv();

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  // Enforce server-authoritative operational gates (Emergency killswitches & Feature flags)
  const paymentMethod = parseResult.data.paymentMethod || (request.body as any)?.method;
  if (paymentMethod && ['COD', 'CASH_ON_DELIVERY'].includes(String(paymentMethod).toUpperCase())) {
    const codGate = await checkOperationalGate(prisma, 'COD');
    if (!codGate.allowed) {
      return reply.status(503).send({
        success: false,
        error: {
          code: codGate.code || 'COD_SUSPENDED',
          message: codGate.reason || 'Cash on delivery (COD) payments are temporarily disabled.',
          requestId: request.id
        }
      });
    }
  }

  const gateCheck = await checkOperationalGate(prisma, 'PAYMENTS');
  if (!gateCheck.allowed) {
    return reply.status(503).send({
      success: false,
      error: {
        code: gateCheck.code || 'SERVICE_UNAVAILABLE',
        message: gateCheck.reason || 'Online payments temporarily suspended',
        requestId: request.id
      }
    });
  }

  // 1. Fetch Booking and verify Customer Ownership
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true, payments: true }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Booking ${bookingId} not found`,
        requestId: request.id
      }
    });
  }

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

  // 2. Check Booking Status (Must not be CANCELLED or CONFIRMED)
  if ([BookingStatus.CANCELLED, BookingStatus.CONFIRMED].includes(booking.status as any)) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_BOOKING_STATE',
        message: `Cannot initiate payment for booking in status ${booking.status}`,
        requestId: request.id
      }
    });
  }

  // 3. Idempotency Check: Return existing active gateway order if already created
  const existingActivePayment = booking.payments.find(p => p.status === PaymentStatus.CREATED || p.status === PaymentStatus.AUTHORIZED);
  if (existingActivePayment) {
    return reply.status(200).send({
      success: true,
      data: {
        bookingId: booking.id,
        paymentId: existingActivePayment.id,
        gatewayOrderId: existingActivePayment.gatewayOrderId,
        keyId: env.RAZORPAY_KEY_ID,
        amountPaise: Number(existingActivePayment.amountPaise),
        currency: 'INR'
      }
    });
  }

  // 4. Create Order via Payment Gateway Abstraction using Server Authoritative Total Amount
  const gateway = getPaymentGateway();
  const { gatewayOrderId } = await gateway.createOrder(booking.id, booking.totalPaise, 'INR');

  // 5. Persist Payment Record & Transition Booking Status
  const newPayment = await prisma.payment.create({
    data: {
      bookingId: booking.id,
      gatewayOrderId,
      amountPaise: booking.totalPaise,
      status: PaymentStatus.CREATED
    }
  });

  await transitionBookingStatus(prisma, booking.id, BookingStatus.PENDING_PAYMENT, request.user!.userId);

  const responsePayload = {
    success: true,
    data: {
      bookingId: booking.id,
      paymentId: newPayment.id,
      gatewayOrderId,
      keyId: env.RAZORPAY_KEY_ID,
      amountPaise: Number(booking.totalPaise),
      currency: 'INR'
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/payments/razorpay/create-order', 200, responsePayload, request.user?.userId);
  }

  return reply.status(200).send(responsePayload);
}

const verifyPaymentSchema = z.object({
  razorpayOrderId: z.string().min(1, 'razorpayOrderId is required'),
  razorpayPaymentId: z.string().min(1, 'razorpayPaymentId is required'),
  razorpaySignature: z.string().min(1, 'razorpaySignature is required')
});

export async function verifyPaymentHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = verifyPaymentSchema.safeParse(request.body);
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

  const { razorpayOrderId, razorpayPaymentId, razorpaySignature } = parseResult.data;
  const prisma = getPrisma(request);
  const env = getEnv();

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  const paymentRecord = await prisma.payment.findFirst({
    where: { gatewayOrderId: razorpayOrderId },
    include: { booking: { include: { customer: true } } }
  });

  if (!paymentRecord) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'Payment record not found for this gateway order',
        requestId: request.id
      }
    });
  }

  if (paymentRecord.booking.status === BookingStatus.CANCELLED) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'BOOKING_ALREADY_CANCELLED',
        message: 'Cannot verify payment for a cancelled booking.',
        requestId: request.id
      }
    });
  }

  if (paymentRecord.booking.customer.userId !== request.user!.userId) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. You do not own this booking.',
        requestId: request.id
      }
    });
  }

  // Idempotency: If payment is already CAPTURED, return success without double-crediting
  if (paymentRecord.status === PaymentStatus.CAPTURED) {
    return reply.status(200).send({
      success: true,
      message: 'Payment already verified and captured.',
      data: {
        paymentId: paymentRecord.id,
        bookingId: paymentRecord.bookingId,
        status: PaymentStatus.CAPTURED
      }
    });
  }

  const gateway = getPaymentGateway();
  const isValid = gateway.verifyPaymentSignature(
    razorpayOrderId,
    razorpayPaymentId,
    razorpaySignature,
    env.RAZORPAY_KEY_SECRET
  );

  if (!isValid) {
    logPaymentFailure({
      entityRef: razorpayOrderId,
      correlationId: request.id,
      errorCode: 'INVALID_SIGNATURE'
    });
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_SIGNATURE',
        message: 'Cryptographic payment signature verification failed.',
        requestId: request.id
      }
    });
  }

  try {
    await prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${paymentRecord.bookingId}::uuid FOR UPDATE`;

      const liveBooking = await tx.booking.findUnique({ where: { id: paymentRecord.bookingId } });
      if (liveBooking?.status === BookingStatus.CANCELLED) {
        throw new Error('BOOKING_ALREADY_CANCELLED');
      }

      await tx.payment.update({
        where: { id: paymentRecord.id },
        data: {
          status: PaymentStatus.CAPTURED,
          gatewayPaymentId: razorpayPaymentId
        }
      });

      const ledgerId = deterministicUuid('payment_capture', paymentRecord.id);
      await tx.financialLedger.create({
        data: {
          id: ledgerId,
          bookingId: paymentRecord.bookingId,
          accountType: LedgerAccountType.CUSTOMER_PAYMENT,
          entryType: LedgerEntryType.CREDIT,
          amountPaise: paymentRecord.amountPaise,
          description: `Verified Payment Captured via Razorpay (Order: ${razorpayOrderId}, Payment: ${razorpayPaymentId})`
        }
      });
      await transitionBookingStatus(
        tx,
        paymentRecord.bookingId,
        BookingStatus.CONFIRMED,
        request.user!.userId,
        'Razorpay Verified Payment'
      );
    });
  } catch (txErr: any) {
    if (txErr.message === 'BOOKING_ALREADY_CANCELLED') {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'BOOKING_ALREADY_CANCELLED',
          message: 'Cannot verify payment for a cancelled booking.',
          requestId: request.id
        }
      });
    }
    throw txErr;
  }

  logPaymentSuccess({
    entityRef: paymentRecord.id,
    correlationId: request.id
  });

  sendFcmNotificationToCustomer(paymentRecord.booking.customer.userId, {
    title: 'Booking Confirmed',
    body: 'Your payment was successful and your booking is confirmed!',
    data: {
      bookingId: paymentRecord.bookingId,
      status: 'CONFIRMED',
      type: 'BOOKING_CONFIRMED'
    }
  }).catch(() => {});

  const verifyPayload = {
    success: true,
    message: 'Payment verified and captured successfully.',
    data: {
      paymentId: paymentRecord.id,
      bookingId: paymentRecord.bookingId,
      status: PaymentStatus.CAPTURED
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/payments/razorpay/verify', 200, verifyPayload, request.user?.userId);
  }

  return reply.status(200).send(verifyPayload);
}

export async function retryPaymentOrderHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = createOrderSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { bookingId } = parseResult.data;
  const prisma = getPrisma(request);
  const env = getEnv();

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true, payments: true }
  });

  if (!booking || booking.customer.userId !== request.user!.userId) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }

  if ([BookingStatus.CANCELLED, BookingStatus.CONFIRMED].includes(booking.status as any)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_BOOKING_STATE', message: 'Cannot retry payment for completed or cancelled booking.', requestId: request.id }
    });
  }

  const activePayment = booking.payments.find(p => p.status === PaymentStatus.CREATED || p.status === PaymentStatus.AUTHORIZED);
  if (activePayment) {
    return reply.status(200).send({
      success: true,
      data: {
        bookingId: booking.id,
        paymentId: activePayment.id,
        gatewayOrderId: activePayment.gatewayOrderId,
        keyId: env.RAZORPAY_KEY_ID,
        amountPaise: Number(activePayment.amountPaise),
        currency: 'INR'
      }
    });
  }

  // Create fresh gateway order for retry
  const gateway = getPaymentGateway();
  const { gatewayOrderId } = await gateway.createOrder(booking.id, booking.totalPaise, 'INR');

  const newPayment = await prisma.payment.create({
    data: {
      bookingId: booking.id,
      gatewayOrderId,
      amountPaise: booking.totalPaise,
      status: PaymentStatus.CREATED
    }
  });

  const responsePayload = {
    success: true,
    data: {
      bookingId: booking.id,
      paymentId: newPayment.id,
      gatewayOrderId,
      keyId: env.RAZORPAY_KEY_ID,
      amountPaise: Number(booking.totalPaise),
      currency: 'INR'
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/payments/razorpay/create-order', 200, responsePayload, request.user?.userId);
  }

  return reply.status(200).send(responsePayload);
}

const refundSchema = z.object({
  bookingId: z.string().uuid('Invalid bookingId format'),
  amountPaise: z.number().positive('Refund amount must be positive').optional(),
  reason: z.string().optional()
});

export async function processRefundHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = refundSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { bookingId, amountPaise, reason } = parseResult.data;
  const prisma = getPrisma(request);

  const idempotencyKey = extractIdempotencyKey(request);
  if (idempotencyKey) {
    const cached = await getIdempotencyRecord(prisma, idempotencyKey);
    if (cached) {
      return reply.status(cached.statusCode).send(JSON.parse(cached.responseBody));
    }
  }

  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true, payments: { where: { status: PaymentStatus.CAPTURED } } }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found', requestId: request.id }
    });
  }

  if (booking.customer.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }

  const capturedPayment = booking.payments[0];
  if (!capturedPayment || !capturedPayment.gatewayPaymentId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'NO_CAPTURED_PAYMENT', message: 'No captured payment found for this booking.', requestId: request.id }
    });
  }

  let pendingRefundRecord: any;
  try {
    pendingRefundRecord = await prisma.$transaction(async (tx) => {
      const activeRefunds = await tx.paymentRefund.findMany({
        where: {
          paymentId: capturedPayment.id,
          status: { in: ['PROCESSED', 'PENDING'] }
        }
      });

      const totalReservedRefundedPaise = activeRefunds.reduce((sum, r) => sum + r.amountPaise, 0n);
      const calculatedRefundPaise = amountPaise ? BigInt(amountPaise) : (capturedPayment.amountPaise - totalReservedRefundedPaise);

      if (calculatedRefundPaise <= 0n || (totalReservedRefundedPaise + calculatedRefundPaise) > capturedPayment.amountPaise) {
        throw new Error('INSUFFICIENT_REFUND_BALANCE');
      }

      const refund = await tx.paymentRefund.create({
        data: {
          paymentId: capturedPayment.id,
          bookingId: booking.id,
          customerId: booking.customerId,
          amountPaise: calculatedRefundPaise,
          reason: reason || 'Customer Requested Refund',
          status: 'PENDING'
        }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user?.userId,
          action: 'PAYMENT_REFUND_PENDING',
          entityType: 'PaymentRefund',
          entityId: refund.id,
          newState: { paymentId: capturedPayment.id, bookingId: booking.id, amountPaise: Number(refund.amountPaise), reason: reason || null }
        }
      });
      return refund;
    });
  } catch (err: any) {
    if (err.message === 'INSUFFICIENT_REFUND_BALANCE') {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_REFUND_AMOUNT', message: 'Refund amount exceeds captured amount available or a refund is already pending.', requestId: request.id }
      });
    }
    const uniqueTarget = err.meta?.target;
    const isPendingRefundConflict = err.code === 'P2002' && (
      uniqueTarget === 'payment_id' ||
      (Array.isArray(uniqueTarget) && uniqueTarget.includes('payment_id')) ||
      (typeof uniqueTarget === 'string' && uniqueTarget.includes('payment_refunds_one_pending_per_payment'))
    );
    if (isPendingRefundConflict) {
      return reply.status(409).send({
        success: false,
        error: {
          code: 'CONCURRENT_REFUND_IN_PROGRESS',
          message: 'A refund operation for this payment is already in progress.',
          requestId: request.id
        }
      });
    }
    throw err;
  }

  const refundPaise = pendingRefundRecord.amountPaise;

  let gatewayRefundId: string;
  try {
    const gateway = getPaymentGateway();
    const gwRes = await gateway.createRefund(capturedPayment.gatewayPaymentId, refundPaise, reason);
    gatewayRefundId = gwRes.gatewayRefundId;
  } catch (gwErr: unknown) {
    const failureReason = gwErr instanceof Error ? gwErr.message : 'Payment gateway refund failed';
    logRefundFailure({
      entityRef: capturedPayment.id,
      correlationId: request.id,
      errorCode: 'GATEWAY_ERROR'
    });
    await prisma.$transaction(async (tx) => {
      const failedRefund = await tx.paymentRefund.update({
        where: { id: pendingRefundRecord.id },
        data: { status: 'FAILED', failureReason }
      });
      await tx.auditLog.create({
        data: {
          actorId: request.user?.userId,
          action: 'PAYMENT_REFUND_FAILED',
          entityType: 'PaymentRefund',
          entityId: failedRefund.id,
          newState: {
            paymentId: capturedPayment.id,
            bookingId: booking.id,
            status: failedRefund.status,
            reason: failureReason
          }
        }
      });
    });
    return reply.status(502).send({
      success: false,
      error: { code: 'GATEWAY_ERROR', message: failureReason, requestId: request.id }
    });
  }

  const refundRecord = await prisma.$transaction(async (tx) => {
    const allProcessedRefunds = await tx.paymentRefund.findMany({
      where: { paymentId: capturedPayment.id, status: 'PROCESSED' }
    });
    const alreadyProcessedPaise = allProcessedRefunds.reduce((sum, r) => sum + r.amountPaise, 0n);
    const isFullRefund = (alreadyProcessedPaise + refundPaise) >= capturedPayment.amountPaise;
    const newPaymentStatus = isFullRefund ? PaymentStatus.REFUNDED : PaymentStatus.CAPTURED;

    const finalized = await tx.paymentRefund.update({
      where: { id: pendingRefundRecord.id },
      data: {
        status: 'PROCESSED',
        gatewayRefundId
      }
    });

    await tx.payment.update({
      where: { id: capturedPayment.id },
      data: { status: newPaymentStatus }
    });

    const ledgerId = deterministicUuid('refund', gatewayRefundId);
    await tx.financialLedger.create({
      data: {
        id: ledgerId,
        bookingId: booking.id,
        accountType: LedgerAccountType.CUSTOMER_PAYMENT,
        entryType: LedgerEntryType.DEBIT,
        amountPaise: refundPaise,
        description: `Refund Processed via Razorpay (Refund ID: ${gatewayRefundId})`
      }
    });
    await tx.auditLog.create({
      data: {
        actorId: request.user?.userId,
        action: 'PAYMENT_REFUND_PROCESSED',
        entityType: 'PaymentRefund',
        entityId: finalized.id,
        newState: {
          paymentId: capturedPayment.id,
          bookingId: booking.id,
          amountPaise: Number(refundPaise),
          gatewayRefundId,
          paymentStatus: newPaymentStatus
        }
      }
    });

    return finalized;
  });

  const refundPayload = {
    success: true,
    message: 'Refund processed successfully.',
    data: {
      refundId: refundRecord.id,
      amountPaise: Number(refundRecord.amountPaise),
      gatewayRefundId,
      status: 'PROCESSED'
    }
  };

  if (idempotencyKey) {
    await saveIdempotencyRecord(prisma, idempotencyKey, '/api/v1/payments/refund', 200, refundPayload, request.user?.userId);
  }

  return reply.status(200).send(refundPayload);
}

export async function getPaymentHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(200).send({ success: true, data: [] });
  }

  const bookings = await prisma.booking.findMany({
    where: { customerId: customerProfile.id },
    include: {
      payments: {
        include: { refunds: true },
        orderBy: { createdAt: 'desc' }
      }
    },
    orderBy: { createdAt: 'desc' }
  });

  const history = bookings.flatMap(b => b.payments.map(p => ({
    paymentId: p.id,
    bookingId: b.id,
    bookingReference: b.bookingReference,
    gateway: p.gateway,
    gatewayOrderId: p.gatewayOrderId,
    gatewayPaymentId: p.gatewayPaymentId,
    amountPaise: Number(p.amountPaise),
    status: p.status,
    createdAt: p.createdAt,
    refunds: p.refunds.map(r => ({
      refundId: r.id,
      amountPaise: Number(r.amountPaise),
      reason: r.reason,
      status: r.status,
      createdAt: r.createdAt
    }))
  })));

  return reply.status(200).send({ success: true, data: history });
}

export async function razorpayWebhookHandler(request: FastifyRequest, reply: FastifyReply) {
  const signature = request.headers['x-razorpay-signature'] as string;
  const rawBody = (request as any).rawBody || JSON.stringify(request.body);
  const env = getEnv();

  if (!signature) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'MISSING_SIGNATURE',
        message: 'X-Razorpay-Signature header is missing',
        requestId: request.id
      }
    });
  }

  const payload = (request.body as any) || {};
  const eventType = payload.event || 'unknown';
  const eventId = (request.headers['x-razorpay-event-id'] as string) || payload.event_id || `${payload.payload?.payment?.entity?.id || 'unknown'}_${eventType}`;

  // 1. Verify HMAC SHA-256 Signature using Raw Request Body
  const gateway = getPaymentGateway();
  const isValidSignature = gateway.verifyWebhookSignature(rawBody, signature, env.RAZORPAY_WEBHOOK_SECRET || env.RAZORPAY_KEY_SECRET);

  if (!isValidSignature) {
    logWebhookFailure({
      entityRef: eventId,
      correlationId: request.id,
      errorCode: 'INVALID_SIGNATURE'
    });
    request.log.warn({ requestId: request.id }, 'Invalid Razorpay webhook signature attempt rejected');
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_SIGNATURE',
        message: 'Invalid webhook signature',
        requestId: request.id
      }
    });
  }

  const prisma = getPrisma(request);

  // ── REPLAY PROTECTION & IDEMPOTENCY (TASK 2) ───────────────────────────
  // If this gateway event has already been recorded and processed, return 200 immediately
  // without repeating payment state transitions or financial ledger mutations.
  if ((prisma as any)?.webhookEventLog?.findUnique) {
    try {
      const existingEvent = await (prisma as any).webhookEventLog.findUnique({
        where: {
          gateway_eventId: {
            gateway: 'RAZORPAY',
            eventId
          }
        }
      });

      if (existingEvent) {
        request.log.info({ eventId, eventType }, 'Webhook already processed (idempotent replay detected). Skipping execution.');
        return reply.status(200).send({
          success: true,
          message: 'Webhook already processed. Replay ignored.',
          data: { eventId, status: existingEvent.status, replayed: true }
        });
      }

      // Atomic log insertion to prevent concurrent double-deliveries
      await (prisma as any).webhookEventLog.create({
        data: {
          gateway: 'RAZORPAY',
          eventId,
          eventType,
          payload: typeof payload === 'object' ? payload : {},
          status: 'PROCESSING'
        }
      });
    } catch (err: any) {
      // Unique constraint violation P2002 means another concurrent thread grabbed this event
      if (err.code === 'P2002' || err.message?.includes('unique constraint')) {
        request.log.info({ eventId }, 'Concurrent webhook arrival caught by unique constraint. Handled idempotently.');
        return reply.status(200).send({
          success: true,
          message: 'Concurrent webhook already accepted.',
          data: { eventId, replayed: true }
        });
      }
    }
  }

  // Extract Razorpay payment entity or order entity
  const paymentEntity = payload.payload?.payment?.entity;
  const gatewayOrderId = paymentEntity?.order_id || payload.payload?.order?.entity?.id;
  const gatewayPaymentId = paymentEntity?.id;

  if (!gatewayOrderId && !gatewayPaymentId) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_PAYLOAD',
        message: 'Missing gateway order or payment ID in webhook payload',
        requestId: request.id
      }
    });
  }

  // Find payment record by gatewayOrderId
  const paymentRecord = await prisma.payment.findFirst({
    where: {
      OR: [
        { gatewayOrderId: gatewayOrderId || undefined },
        { gatewayPaymentId: gatewayPaymentId || undefined }
      ]
    },
    include: { booking: true }
  });

  if (!paymentRecord) {
    request.log.warn({ gatewayOrderId, gatewayPaymentId }, 'Payment record not found for webhook event');
    return reply.status(200).send({
      success: true,
      data: { message: 'Webhook received but payment record not found in system' }
    });
  }

  // Record and process the event in one transaction so a retry cannot be
  // acknowledged after recording an event but before applying its effects.
  try {
    let shouldConfirmBooking = false;
    await prisma.$transaction(async (tx) => {
      await tx.paymentEvent.create({
        data: {
          paymentId: paymentRecord.id,
          eventType,
          payload,
          idempotencyKey: eventId
        }
      });

      if (['payment.captured', 'order.paid'].includes(eventType)) {
        const capturedAmount = paymentEntity?.amount != null ? BigInt(paymentEntity.amount) : null;
        if (capturedAmount != null && capturedAmount !== BigInt(paymentRecord.amountPaise)) {
          request.log.error({
            expected: paymentRecord.amountPaise.toString(),
            received: capturedAmount.toString(),
            paymentId: paymentRecord.id
          }, 'Payment amount mismatch detected in webhook');
          throw new Error('AMOUNT_MISMATCH');
        }

        const paymentUpdate = {
          status: PaymentStatus.CAPTURED,
          gatewayPaymentId: gatewayPaymentId || paymentRecord.gatewayPaymentId
        };
        let updatedCount = 0;
        if (typeof (tx.payment as any).updateMany === 'function') {
          const updated = await (tx.payment as any).updateMany({
            where: {
              id: paymentRecord.id,
              status: { not: PaymentStatus.CAPTURED }
            },
            data: paymentUpdate
          });
          updatedCount = updated.count;
        } else if (paymentRecord.status !== PaymentStatus.CAPTURED) {
          await tx.payment.update({
            where: { id: paymentRecord.id },
            data: paymentUpdate
          });
          updatedCount = 1;
        }

        if (updatedCount > 0) {
          const ledgerId = deterministicUuid('payment_capture', paymentRecord.id);
          await tx.financialLedger.create({
            data: {
              id: ledgerId,
              bookingId: paymentRecord.bookingId,
              accountType: LedgerAccountType.CUSTOMER_PAYMENT,
              entryType: LedgerEntryType.CREDIT,
              amountPaise: paymentRecord.amountPaise,
              description: `Customer Payment Captured via ${paymentRecord.gateway} (Order: ${paymentRecord.gatewayOrderId})`
            }
          });
          shouldConfirmBooking = true;
        }
      } else if (eventType === 'payment.failed') {
        await tx.payment.update({
          where: { id: paymentRecord.id },
          data: { status: PaymentStatus.FAILED }
        });
      } else if (['payment.refunded', 'refund.processed'].includes(eventType)) {
        await tx.payment.update({
          where: { id: paymentRecord.id },
          data: { status: PaymentStatus.REFUNDED }
        });
        const refundEntity = payload.payload?.refund?.entity;
        const refundAmountPaise = refundEntity?.amount != null ? BigInt(refundEntity.amount) : paymentRecord.amountPaise;
        const gwRefundId = refundEntity?.id || `ref_${eventId}`;

        if ((tx as any).paymentRefund?.upsert) {
          let refundCustomerId = paymentRecord.booking?.customerId;
          if (!refundCustomerId && paymentRecord.bookingId && typeof (tx as any).booking?.findUnique === 'function') {
            const bk = await (tx as any).booking.findUnique({
              where: { id: paymentRecord.bookingId },
              select: { customerId: true }
            });
            refundCustomerId = bk?.customerId;
          }
          if (refundCustomerId) {
            await (tx as any).paymentRefund.upsert({
              where: { gatewayRefundId: gwRefundId },
              update: { status: 'PROCESSED' },
              create: {
                paymentId: paymentRecord.id,
                bookingId: paymentRecord.bookingId,
                customerId: refundCustomerId,
                amountPaise: refundAmountPaise,
                gatewayRefundId: gwRefundId,
                status: 'PROCESSED',
                reason: 'Gateway Webhook Refund Event'
              }
            });
          } else {
            request.log.warn({ paymentId: paymentRecord.id, bookingId: paymentRecord.bookingId }, 'Skipping paymentRefund upsert in webhook: customerId not found');
          }
        }
      }
    });

    if (shouldConfirmBooking) {
      await transitionBookingStatus(prisma, paymentRecord.bookingId, BookingStatus.CONFIRMED, undefined, 'Razorpay Payment Captured');
    } else if (eventType === 'payment.failed') {
      const booking = paymentRecord.booking
        ?? await prisma.booking.findUnique({ where: { id: paymentRecord.bookingId } });
      if (booking?.status !== BookingStatus.CONFIRMED) {
        await transitionBookingStatus(prisma, paymentRecord.bookingId, BookingStatus.PAYMENT_FAILED, undefined, 'Razorpay Payment Failed');
      }
    }
  } catch (err: any) {
    if (err.message === 'AMOUNT_MISMATCH') {
      logWebhookFailure({
        entityRef: eventId,
        correlationId: request.id,
        errorCode: 'AMOUNT_MISMATCH'
      });
      return reply.status(400).send({
        success: false,
        error: {
          code: 'AMOUNT_MISMATCH',
          message: 'Captured payment amount does not match recorded booking total',
          requestId: request.id
        }
      });
    }

    // Unique constraint violation (P2002) means this event was already processed! Return 200 OK safely.
    if (err.code === 'P2002' || err.message?.includes('Unique constraint')) {
      request.log.info({ eventId }, 'Duplicate webhook event safely ignored (Idempotent response)');
      return reply.status(200).send({
        success: true,
        data: { message: 'Event already processed' }
      });
    }
    logWebhookFailure({
      entityRef: eventId,
      correlationId: request.id,
      errorCode: 'WEBHOOK_TRANSACTION_FAILED'
    });
    throw err;
  }

  return reply.status(200).send({
    success: true,
    data: {
      received: true,
      eventId
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER PAYMENT RECEIPTS & INVOICES
// ─────────────────────────────────────────────────────────────────────────────

export async function generatePaymentReceiptHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: paymentId } = request.params as { id: string };
  const prisma = getPrisma(request);

  const payment = await prisma.payment.findUnique({
    where: { id: paymentId },
    include: {
      booking: { include: { customer: true } },
      refunds: true,
      receipt: true
    }
  });

  if (!payment) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payment not found.', requestId: request.id }
    });
  }

  if (payment.booking.customer.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. You do not own this receipt.', requestId: request.id }
    });
  }

  if (payment.status !== PaymentStatus.CAPTURED && payment.status !== PaymentStatus.REFUNDED) {
    return reply.status(400).send({
      success: false,
      error: { code: 'UNPAID_PAYMENT', message: 'Receipts can only be generated for captured or refunded payments.', requestId: request.id }
    });
  }

  const receiptNumber = `INV-FXK-${Date.now().toString().substring(3)}-${Math.floor(Math.random() * 1000)}`;
  const totalRefunded = payment.refunds.reduce((sum, r) => sum + Number(r.amountPaise), 0);
  const refundSummary = payment.refunds.length > 0 ? `Total Refunded: ₹${(totalRefunded / 100).toFixed(2)} across ${payment.refunds.length} refund(s)` : null;

  let isNew = false;
  let receiptRecord = payment.receipt;
  if (!receiptRecord) {
    isNew = true;
    receiptRecord = await prisma.paymentReceipt.create({
      data: {
        receiptNumber,
        paymentId: payment.id,
        bookingId: payment.bookingId,
        customerId: payment.booking.customerId,
        amountPaise: payment.amountPaise,
        currency: 'INR',
        paymentStatus: payment.status,
        paymentDate: payment.updatedAt,
        refundSummary
      }
    });
  }

  const booking = payment.booking;
  const totalPaidPaise = Math.max(0, Number(payment.amountPaise) - totalRefunded);

  return reply.status(isNew ? 201 : 200).send({
    success: true,
    data: {
      ...receiptRecord,
      amountPaise: Number(receiptRecord.amountPaise),
      bookingReference: booking.bookingReference,
      paymentMethod: (payment as any).method || 'RAZORPAY_ONLINE',
      baseAmountPaise: Number(booking.subtotalPaise || payment.amountPaise),
      discountPaise: Number(booking.discountPaise || 0),
      taxPaise: Number(booking.taxPaise || 0),
      capturedAmountPaise: Number(payment.amountPaise),
      refundAmountPaise: totalRefunded,
      finalPaidAmountPaise: totalPaidPaise,
      paymentStatus: payment.status,
      paymentDate: receiptRecord.paymentDate || payment.updatedAt
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER SAVED PAYMENT METHODS
// ─────────────────────────────────────────────────────────────────────────────

export async function getSavedPaymentMethodsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(200).send({ success: true, data: [] });
  }

  const methods = await prisma.customerPaymentMethod.findMany({
    where: { customerId: customerProfile.id },
    orderBy: { createdAt: 'desc' }
  });

  return reply.status(200).send({ success: true, data: methods });
}

export async function addSavedPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  const { methodType, maskedDetails, providerToken, isDefault } = request.body as {
    methodType: string;
    maskedDetails: string;
    providerToken?: string;
    isDefault?: boolean;
  };

  if (!methodType || !maskedDetails) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'methodType and maskedDetails are required.', requestId: request.id }
    });
  }

  // Security check: NEVER store raw sensitive payment information
  const rawCheck = /^\d{13,19}$/;
  if (rawCheck.test(maskedDetails.replace(/\s+/g, ''))) {
    return reply.status(400).send({
      success: false,
      error: { code: 'SECURITY_VIOLATION', message: 'Raw payment credentials cannot be stored.', requestId: request.id }
    });
  }

  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Customer profile not found.', requestId: request.id }
    });
  }

  if (isDefault) {
    await prisma.customerPaymentMethod.updateMany({
      where: { customerId: customerProfile.id },
      data: { isDefault: false }
    });
  }

  const method = await prisma.customerPaymentMethod.create({
    data: {
      customerId: customerProfile.id,
      provider: 'RAZORPAY',
      methodType,
      maskedDetails,
      providerToken: providerToken || null,
      isDefault: isDefault || false
    }
  });

  return reply.status(201).send({ success: true, message: 'Saved payment method added.', data: method });
}

export async function setDefaultSavedPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Customer profile not found.', requestId: request.id }
    });
  }

  const existing = await prisma.customerPaymentMethod.findUnique({ where: { id } });
  if (!existing || existing.customerId !== customerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }

  await prisma.$transaction([
    prisma.customerPaymentMethod.updateMany({
      where: { customerId: customerProfile.id },
      data: { isDefault: false }
    }),
    prisma.customerPaymentMethod.update({
      where: { id },
      data: { isDefault: true }
    })
  ]);

  return reply.status(200).send({ success: true, message: 'Default payment method updated.' });
}

export async function deleteSavedPaymentMethodHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId }
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Customer profile not found.', requestId: request.id }
    });
  }

  const existing = await prisma.customerPaymentMethod.findUnique({ where: { id } });
  if (!existing || existing.customerId !== customerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied.', requestId: request.id }
    });
  }

  await prisma.customerPaymentMethod.delete({ where: { id } });
  return reply.status(200).send({ success: true, message: 'Saved payment method removed.' });
}

// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT RECONCILIATION & SETTLEMENT RECORDS
// ─────────────────────────────────────────────────────────────────────────────

export async function reconcilePaymentHandler(request: FastifyRequest, reply: FastifyReply) {
  const { paymentId } = request.body as { paymentId: string };
  if (!paymentId) {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'paymentId is required.', requestId: request.id }
    });
  }

  const prisma = getPrisma(request);
  const payment = await prisma.payment.findUnique({
    where: { id: paymentId },
    include: {
      booking: { include: { customer: true } },
      refunds: { where: { status: 'PROCESSED' } }
    }
  });

  if (!payment) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payment not found for reconciliation.', requestId: request.id }
    });
  }

  const isAdminRequest = request.user!.role === 'ADMIN' || request.user!.role === 'STAFF';
  if (!isAdminRequest) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Access denied. Administrative role required for reconciliation.', requestId: request.id }
    });
  }

  const expectedAmountPaise = payment.booking.totalPaise;
  const capturedAmountPaise = payment.status === PaymentStatus.CAPTURED || payment.status === PaymentStatus.REFUNDED ? payment.amountPaise : 0n;
  const refundedAmountPaise = payment.refunds.reduce((sum, r) => sum + r.amountPaise, 0n);
  const netAmountPaise = capturedAmountPaise - refundedAmountPaise;

  let status = 'MATCHED';
  let discrepancyReason: string | null = null;

  if (!payment.gatewayPaymentId && payment.status === PaymentStatus.CAPTURED) {
    status = 'DISCREPANCY';
    discrepancyReason = 'Missing gateway payment reference for captured payment.';
  } else if (capturedAmountPaise > 0n && capturedAmountPaise !== expectedAmountPaise) {
    status = 'DISCREPANCY';
    discrepancyReason = `Amount mismatch: expected ₹${(Number(expectedAmountPaise)/100).toFixed(2)}, captured ₹${(Number(capturedAmountPaise)/100).toFixed(2)}`;
  } else if (refundedAmountPaise > capturedAmountPaise) {
    status = 'DISCREPANCY';
    discrepancyReason = 'Refund amount exceeds captured amount.';
  }

  const recon = await prisma.paymentReconciliation.upsert({
    where: { paymentId: payment.id },
    update: {
      gatewayOrderId: payment.gatewayOrderId,
      gatewayPaymentId: payment.gatewayPaymentId || null,
      expectedAmountPaise,
      capturedAmountPaise,
      refundedAmountPaise,
      netAmountPaise,
      status,
      discrepancyReason,
      lastCheckedAt: new Date()
    },
    create: {
      paymentId: payment.id,
      gatewayOrderId: payment.gatewayOrderId,
      gatewayPaymentId: payment.gatewayPaymentId || null,
      expectedAmountPaise,
      capturedAmountPaise,
      refundedAmountPaise,
      netAmountPaise,
      status,
      discrepancyReason
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'Payment reconciliation processed.',
    data: {
      ...recon,
      expectedAmountPaise: Number(recon.expectedAmountPaise),
      capturedAmountPaise: Number(recon.capturedAmountPaise),
      refundedAmountPaise: Number(recon.refundedAmountPaise),
      netAmountPaise: Number(recon.netAmountPaise)
    }
  });
}
