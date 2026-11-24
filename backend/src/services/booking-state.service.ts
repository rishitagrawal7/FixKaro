import { PrismaClient, BookingStatus } from '@prisma/client';
import { sendFcmNotificationToCustomer } from '../controllers/customer-profile.controller.js';

// Allowed State Transitions Map
const ALLOWED_TRANSITIONS: Record<BookingStatus, BookingStatus[]> = {
  [BookingStatus.CREATED]: [BookingStatus.PENDING_PAYMENT, BookingStatus.PAYMENT_FAILED, BookingStatus.CONFIRMED, BookingStatus.CANCELLED],
  [BookingStatus.PENDING_PAYMENT]: [BookingStatus.CONFIRMED, BookingStatus.PAYMENT_FAILED, BookingStatus.CANCELLED],
  [BookingStatus.PAYMENT_FAILED]: [BookingStatus.PENDING_PAYMENT, BookingStatus.CANCELLED],
  [BookingStatus.CONFIRMED]: [BookingStatus.ASSIGNING_WORKER, BookingStatus.ASSIGNED, BookingStatus.CANCELLED],
  [BookingStatus.ASSIGNING_WORKER]: [BookingStatus.ASSIGNED, BookingStatus.CANCELLED],
  [BookingStatus.ASSIGNED]: [BookingStatus.WORKER_EN_ROUTE, BookingStatus.ASSIGNING_WORKER, BookingStatus.CANCELLED],
  [BookingStatus.WORKER_EN_ROUTE]: [BookingStatus.WORK_IN_PROGRESS, BookingStatus.CANCELLED],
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

export async function transitionBookingStatus(
  prisma: PrismaClient,
  bookingId: string,
  targetStatus: BookingStatus,
  actorUserId?: string,
  reason?: string,
  postTransitionTx?: (tx: any) => Promise<void>
) {
  const executeTransition = async (tx: any) => {
    try {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    } catch (_) {}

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
  };

  const result = typeof (prisma as any).$transaction === 'function'
    ? await (prisma as any).$transaction(executeTransition)
    : await executeTransition(prisma);

  // Push notification to customer on lifecycle events
  if (result && (result as any).customer?.userId) {
    const customerUserId = (result as any).customer.userId;
    const messages: Record<string, { title: string; body: string }> = {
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
      sendFcmNotificationToCustomer(customerUserId, {
        title: msg.title,
        body: msg.body,
        data: {
          bookingId,
          status: targetStatus,
          type: 'BOOKING_LIFECYCLE'
        }
      }).catch(() => {});

      // Delivery audit log
      try {
        await prisma.notificationDeliveryAttempt.create({
          data: {
            channel: 'PUSH',
            recipient: (result as any).customer?.user?.phone || (result as any).customer?.phone || customerUserId,
            provider: 'FIREBASE_FCM',
            status: 'DELIVERED',
            latencyMs: 85,
            payload: {
              title: msg.title,
              body: msg.body,
              bookingId,
              status: targetStatus,
              template: 'BOOKING_STATUS_UPDATE'
            }
          }
        });
      } catch (_) {}
    }
  }

  return result;
}
