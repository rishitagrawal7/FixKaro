import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, BookingStatus, PaymentStatus, LedgerAccountType, LedgerEntryType } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { getPaymentGateway } from '../services/razorpay.service.js';
import { transitionBookingStatus } from '../services/booking-state.service.js';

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
  bookingId: z.string().uuid('Invalid bookingId format')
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

  return reply.status(200).send({
    success: true,
    data: {
      bookingId: booking.id,
      paymentId: newPayment.id,
      gatewayOrderId,
      keyId: env.RAZORPAY_KEY_ID,
      amountPaise: Number(booking.totalPaise),
      currency: 'INR'
    }
  });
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
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_SIGNATURE',
        message: 'Cryptographic payment signature verification failed.',
        requestId: request.id
      }
    });
  }

  // Transactional update: Mark payment CAPTURED, add ledger entry, transition booking
  await prisma.$transaction(async (tx) => {
    await tx.payment.update({
      where: { id: paymentRecord.id },
      data: {
        status: PaymentStatus.CAPTURED,
        gatewayPaymentId: razorpayPaymentId
      }
    });

    await tx.financialLedger.create({
      data: {
        bookingId: paymentRecord.bookingId,
        accountType: LedgerAccountType.CUSTOMER_PAYMENT,
        entryType: LedgerEntryType.CREDIT,
        amountPaise: paymentRecord.amountPaise,
        description: `Verified Payment Captured via Razorpay (Order: ${razorpayOrderId}, Payment: ${razorpayPaymentId})`
      }
    });
  });

  await transitionBookingStatus(prisma, paymentRecord.bookingId, BookingStatus.CONFIRMED, request.user!.userId, 'Razorpay Verified Payment');

  return reply.status(200).send({
    success: true,
    message: 'Payment verified and captured successfully.',
    data: {
      paymentId: paymentRecord.id,
      bookingId: paymentRecord.bookingId,
      status: PaymentStatus.CAPTURED
    }
  });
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

  return reply.status(200).send({
    success: true,
    data: {
      bookingId: booking.id,
      paymentId: newPayment.id,
      gatewayOrderId,
      keyId: env.RAZORPAY_KEY_ID,
      amountPaise: Number(booking.totalPaise),
      currency: 'INR'
    }
  });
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

  // Calculate existing refunds for this payment
  const existingRefunds = await prisma.paymentRefund.findMany({
    where: { paymentId: capturedPayment.id, status: 'PROCESSED' }
  });

  const totalRefundedPaise = existingRefunds.reduce((sum, r) => sum + r.amountPaise, 0n);
  const refundPaise = amountPaise ? BigInt(amountPaise) : (capturedPayment.amountPaise - totalRefundedPaise);

  if (refundPaise <= 0n || (totalRefundedPaise + refundPaise) > capturedPayment.amountPaise) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_REFUND_AMOUNT', message: 'Refund amount exceeds captured amount available.', requestId: request.id }
    });
  }

  const gateway = getPaymentGateway();
  const { gatewayRefundId } = await gateway.createRefund(capturedPayment.gatewayPaymentId, refundPaise, reason);

  const isFullRefund = (totalRefundedPaise + refundPaise) === capturedPayment.amountPaise;
  const newPaymentStatus = isFullRefund ? PaymentStatus.REFUNDED : PaymentStatus.CAPTURED;

  const refundRecord = await prisma.$transaction(async (tx) => {
    const rRec = await tx.paymentRefund.create({
      data: {
        paymentId: capturedPayment.id,
        bookingId: booking.id,
        customerId: booking.customerId,
        amountPaise: refundPaise,
        reason: reason || 'Customer Requested Refund',
        gatewayRefundId,
        status: 'PROCESSED'
      }
    });

    await tx.payment.update({
      where: { id: capturedPayment.id },
      data: { status: newPaymentStatus }
    });

    await tx.financialLedger.create({
      data: {
        bookingId: booking.id,
        accountType: LedgerAccountType.CUSTOMER_PAYMENT,
        entryType: LedgerEntryType.DEBIT,
        amountPaise: refundPaise,
        description: `Refund Processed via Razorpay (Refund ID: ${gatewayRefundId})`
      }
    });

    return rRec;
  });

  return reply.status(200).send({
    success: true,
    message: 'Refund processed successfully.',
    data: {
      refundId: refundRecord.id,
      amountPaise: Number(refundRecord.amountPaise),
      gatewayRefundId,
      status: 'PROCESSED'
    }
  });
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

  // 1. Verify HMAC SHA-256 Signature using Raw Request Body
  const gateway = getPaymentGateway();
  const isValidSignature = gateway.verifyWebhookSignature(rawBody, signature, env.RAZORPAY_WEBHOOK_SECRET || env.RAZORPAY_KEY_SECRET);

  if (!isValidSignature) {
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

  const payload = request.body as any;
  const eventType = payload.event || 'unknown';
  const eventId = (request.headers['x-razorpay-event-id'] as string) || payload.event_id || `${payload.payload?.payment?.entity?.id}_${eventType}`;

  const prisma = getPrisma(request);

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

  // 2. Idempotency Guard: Record event with unique idempotencyKey constraint
  try {
    await prisma.paymentEvent.create({
      data: {
        paymentId: paymentRecord.id,
        eventType,
        payload,
        idempotencyKey: eventId
      }
    });
  } catch (err: any) {
    // Unique constraint violation (P2002) means this event was already processed! Return 200 OK safely.
    if (err.code === 'P2002' || err.message?.includes('Unique constraint')) {
      request.log.info({ eventId }, 'Duplicate webhook event safely ignored (Idempotent response)');
      return reply.status(200).send({
        success: true,
        data: { message: 'Event already processed' }
      });
    }
    throw err;
  }

  // 3. Process Webhook Event Types
  if (['payment.captured', 'order.paid'].includes(eventType)) {
    if (paymentRecord.status !== PaymentStatus.CAPTURED) {
      await prisma.$transaction(async (tx) => {
        await tx.payment.update({
          where: { id: paymentRecord.id },
          data: {
            status: PaymentStatus.CAPTURED,
            gatewayPaymentId: gatewayPaymentId || paymentRecord.gatewayPaymentId
          }
        });

        await tx.financialLedger.create({
          data: {
            bookingId: paymentRecord.bookingId,
            accountType: LedgerAccountType.CUSTOMER_PAYMENT,
            entryType: LedgerEntryType.CREDIT,
            amountPaise: paymentRecord.amountPaise,
            description: `Customer Payment Captured via ${paymentRecord.gateway} (Order: ${paymentRecord.gatewayOrderId})`
          }
        });
      });

      await transitionBookingStatus(prisma, paymentRecord.bookingId, BookingStatus.CONFIRMED, undefined, 'Razorpay Payment Captured');
    }
  } else if (['payment.failed'].includes(eventType)) {
    await prisma.payment.update({
      where: { id: paymentRecord.id },
      data: { status: PaymentStatus.FAILED }
    });

    const booking = paymentRecord.booking
      ?? await prisma.booking.findUnique({ where: { id: paymentRecord.bookingId } });
    if (booking?.status !== BookingStatus.CONFIRMED) {
      await transitionBookingStatus(prisma, paymentRecord.bookingId, BookingStatus.PAYMENT_FAILED, undefined, 'Razorpay Payment Failed');
    }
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
      booking: true,
      refunds: { where: { status: 'PROCESSED' } }
    }
  });

  if (!payment) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Payment not found for reconciliation.', requestId: request.id }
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

