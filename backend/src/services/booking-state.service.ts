import { Prisma, PrismaClient, BookingStatus } from '@prisma/client';
import { isPushConfigured } from './push.service.js';
import { sendFcmNotificationToCustomer } from '../controllers/customer-profile.controller.js';

// Allowed State Transitions Map
const ALLOWED_TRANSITIONS: Record<BookingStatus, BookingStatus[]> = {
  [BookingStatus.CREATED]: [BookingStatus.PENDING_PAYMENT, BookingStatus.PAYMENT_FAILED, BookingStatus.CONFIRMED, BookingStatus.CANCELLED],
  [BookingStatus.PENDING_PAYMENT]: [BookingStatus.CONFIRMED, BookingStatus.PAYMENT_FAILED, BookingStatus.CANCELLED],
  // CONFIRMED: a late or retried capture on an expired/failed order must still confirm the booking
  [BookingStatus.PAYMENT_FAILED]: [BookingStatus.PENDING_PAYMENT, BookingStatus.CONFIRMED, BookingStatus.CANCELLED],
  [BookingStatus.CONFIRMED]: [BookingStatus.ASSIGNING_WORKER, BookingStatus.ASSIGNED, BookingStatus.CANCELLED],
  [BookingStatus.ASSIGNING_WORKER]: [BookingStatus.ASSIGNED, BookingStatus.CANCELLED],
  [BookingStatus.ASSIGNED]: [BookingStatus.WORKER_EN_ROUTE, BookingStatus.ASSIGNING_WORKER, BookingStatus.CANCELLED],
  // ASSIGNING_WORKER: the worker never turned up, so the booking goes back for another
  [BookingStatus.WORKER_EN_ROUTE]: [BookingStatus.WORK_IN_PROGRESS, BookingStatus.ASSIGNING_WORKER, BookingStatus.CANCELLED],
  [BookingStatus.WORK_IN_PROGRESS]: [BookingStatus.COMPLETED, BookingStatus.CANCELLED],
  [BookingStatus.COMPLETED]: [BookingStatus.DISPUTED],
  [BookingStatus.CANCELLED]: [], // Terminal state
  [BookingStatus.DISPUTED]: []
};

export function isValidTransition(currentStatus: BookingStatus, targetStatus: BookingStatus): boolean {
  if (currentStatus === targetStatus) return true; // Idempotent no-op
  const allowed = ALLOWED_TRANSITIONS[currentStatus] || [];
  return allowed.includes(targetStatus);
}

/**
 * DB-only transition for use inside an existing transaction. Sends no push, so no network
 * call holds the transaction open; call notifyBookingStatus after commit.
 */
export async function applyBookingTransition(
  tx: Prisma.TransactionClient,
  bookingId: string,
  targetStatus: BookingStatus,
  actorUserId?: string,
  reason?: string,
  postTransitionTx?: (tx: Prisma.TransactionClient) => Promise<void>
) {
  if (typeof tx.$executeRaw === 'function') {
    await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
  }

  const booking = await tx.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });

  if (!booking) {
    throw new Error(`Booking with ID ${bookingId} not found`);
  }

  const currentStatus = booking.status;
  if (currentStatus === targetStatus) {
    return booking; // Already in target status
  }

  if (!isValidTransition(currentStatus, targetStatus)) {
    throw new Error(`Illegal booking status transition from '${currentStatus}' to '${targetStatus}'`);
  }

  const updatedBooking = await tx.booking.update({
    where: { id: bookingId },
    data: {
      status: targetStatus,
      ...(reason ? { cancellationReason: reason } : {})
    },
    include: { customer: true }
  });

  // Create Audit Log Entry for transition
  await tx.auditLog.create({
    data: {
      actorId: actorUserId || null,
      action: 'BOOKING_STATUS_TRANSITION',
      entityType: 'Booking',
      entityId: bookingId,
      oldState: { status: currentStatus },
      newState: { status: targetStatus, reason: reason || null }
    }
  });

  // Run atomic post-transition callback inside same database transaction
  if (postTransitionTx) {
    await postTransitionTx(tx);
  }

  return updatedBooking;
}

export async function transitionBookingStatus(
  prisma: PrismaClient | Prisma.TransactionClient,
  bookingId: string,
  targetStatus: BookingStatus,
  actorUserId?: string,
  reason?: string,
  postTransitionTx?: (tx: Prisma.TransactionClient) => Promise<void>
) {
  const execute = (tx: Prisma.TransactionClient) =>
    applyBookingTransition(tx, bookingId, targetStatus, actorUserId, reason, postTransitionTx);

  // Inside a caller's transaction the push must wait for commit: that caller notifies
  if (!('$transaction' in prisma)) return execute(prisma);

  const result = await prisma.$transaction(execute);
  const notified = notifyBookingStatus(prisma, result, bookingId, targetStatus, reason);
  // A slow push provider must not hold up the request
  if (isPushConfigured()) void notified;
  else await notified;
  return result;
}

/** Best-effort customer push for a lifecycle event; never throws. */
export async function notifyBookingStatus(
  prisma: PrismaClient | Prisma.TransactionClient,
  result: { customer?: { userId: string } | null },
  bookingId: string,
  targetStatus: BookingStatus,
  reason?: string
): Promise<void> {
  // Push notification to customer on lifecycle events
  if (result.customer?.userId) {
    const customerUserId = result.customer.userId;
    const messages: Partial<Record<BookingStatus, { title: string; body: string }>> = {
      CONFIRMED: { title: 'Booking Confirmed', body: 'Your FixKaro booking has been confirmed.' },
      ASSIGNING_WORKER: { title: 'Finding your professional', body: 'We are matching a verified professional for your booking.' },
      ASSIGNED: { title: 'Professional Assigned', body: 'A verified professional has been assigned to your booking.' },
      WORKER_EN_ROUTE: { title: 'Professional En Route', body: 'Your professional is on the way to your address.' },
      WORK_IN_PROGRESS: { title: 'Service Started', body: 'Work on your booking has begun.' },
      COMPLETED: { title: 'Service Completed', body: 'Your service is complete. Please rate your experience!' },
      CANCELLED: { title: 'Booking Cancelled', body: `Your booking has been cancelled.${reason ? ` Reason: ${reason}` : ''}` }
    };

    const msg = messages[targetStatus];
    if (msg) {
      const startedAt = Date.now();
      let delivered = false;
      let errorReason: string | null = null;
      try {
        delivered = await sendFcmNotificationToCustomer(customerUserId, {
          title: msg.title,
          body: msg.body,
          data: {
            bookingId,
            status: targetStatus,
            type: 'BOOKING_LIFECYCLE'
          }
        });
        if (!delivered) errorReason = 'FCM provider is not configured or rejected delivery';
      } catch (error) {
        errorReason = error instanceof Error ? error.message : 'Unexpected FCM delivery error';
      }

      const deliveryAttemptModel = prisma.notificationDeliveryAttempt;
      if (deliveryAttemptModel && typeof deliveryAttemptModel.create === 'function') {
        try {
          await deliveryAttemptModel.create({
            data: {
              notificationId: `booking:${bookingId}:${targetStatus}`,
              channel: 'PUSH',
              recipient: customerUserId,
              provider: 'FIREBASE_FCM',
              status: delivered ? 'DELIVERED' : 'FAILED',
              latencyMs: Date.now() - startedAt,
              attemptCount: 1,
              errorReason,
            }
          });
        } catch (error) {
          console.error('Failed to persist booking notification delivery attempt', error);
        }
      }
    }
  }
}
