import { PrismaClient, BookingStatus } from '@prisma/client';

// Allowed State Transitions Map
const ALLOWED_TRANSITIONS: Record<BookingStatus, BookingStatus[]> = {
  [BookingStatus.CREATED]: [BookingStatus.PENDING_PAYMENT, BookingStatus.CANCELLED],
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
  reason?: string
) {
  return await prisma.$transaction(async (tx) => {
    const booking = await tx.booking.findUnique({
      where: { id: bookingId }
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
      }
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

    return updatedBooking;
  });
}
