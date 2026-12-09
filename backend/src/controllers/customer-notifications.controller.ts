import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';

/** Booking steps a customer is told about. */
const TOLD_STATUSES = ['CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'PAYMENT_FAILED'];

/**
 * GET /api/v1/customer/notifications: what happened to the customer's own bookings, newest first.
 * Built from the recorded booking events, so it is the same on every device. The app words each
 * one in the customer's language and keeps read/unread on the device.
 */
export async function getCustomerNotificationsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request.server as any).prisma as PrismaClient;
  const bookings = await (prisma as any).booking.findMany({
    where: { customer: { userId: request.user!.userId } },
    select: { id: true, bookingReference: true },
    orderBy: { createdAt: 'desc' },
    take: 100
  });
  if (bookings.length === 0) return reply.status(200).send({ success: true, data: [] });
  const references = new Map<string, string>(bookings.map((b: any) => [b.id, b.bookingReference]));

  const events = await (prisma as any).auditLog.findMany({
    where: {
      entityId: { in: bookings.map((b: any) => b.id) },
      action: 'BOOKING_STATUS_TRANSITION'
    },
    orderBy: { createdAt: 'desc' },
    take: 60
  });

  // Refunds that have reached the customer's bank or card
  const refunds = await (prisma as any).paymentRefund.findMany({
    where: { bookingId: { in: bookings.map((b: any) => b.id) }, status: 'PROCESSED' },
    select: { id: true, bookingId: true, amountPaise: true, updatedAt: true }
  });

  const data = [
    ...events
      .filter((e: any) => TOLD_STATUSES.includes((e.newState as any)?.status))
      .map((e: any) => ({
        id: e.id,
        bookingId: e.entityId,
        bookingReference: references.get(e.entityId) ?? null,
        kind: (e.newState as any).status,
        amountPaise: null,
        createdAt: e.createdAt
      })),
    ...refunds.map((r: any) => ({
      id: r.id,
      bookingId: r.bookingId,
      bookingReference: references.get(r.bookingId) ?? null,
      kind: 'REFUND',
      amountPaise: Number(r.amountPaise),
      createdAt: r.updatedAt
    }))
  ].sort((a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime());

  return reply.status(200).send({ success: true, data });
}
