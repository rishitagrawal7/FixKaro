import { randomBytes } from 'node:crypto';
import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

const sosSchema = z.object({
  bookingId: z.string().uuid().optional(),
  latitude: z.number().min(-90).max(90).optional(),
  longitude: z.number().min(-180).max(180).optional()
});

/** Raises an alert with the FixKaro safety team. Pressing again while it is open returns the same alert. */
export async function customerSosHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request.server as any).prisma as PrismaClient;
  const parsed = sosSchema.safeParse(request.body ?? {});
  if (!parsed.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Invalid emergency details.', requestId: request.id }
    });
  }
  const { bookingId, latitude, longitude } = parsed.data;
  const customer = await prisma.customerProfile.findUnique({ where: { userId: request.user!.userId } });
  const booking = bookingId ? await prisma.booking.findUnique({ where: { id: bookingId } }) : null;
  if (!customer || (bookingId && booking?.customerId !== customer.id)) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'This is not your booking.', requestId: request.id }
    });
  }

  const open = await prisma.customerSosIncident.findFirst({
    where: { customerId: customer.id, bookingId: bookingId ?? null, status: { in: ['ACTIVE', 'ACKNOWLEDGED', 'DISPATCHED_RESPONDER'] } }
  });
  const incident = open ?? await prisma.customerSosIncident.create({
    data: {
      incidentId: `SOS-${randomBytes(5).toString('hex').toUpperCase()}`,
      bookingId: bookingId ?? null,
      customerId: customer.id,
      customerName: customer.fullName,
      workerId: booking?.workerId ?? null,
      escalationLevel: 'CRITICAL_SOS',
      latitude,
      longitude
    }
  });
  if (!open) {
    await prisma.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CUSTOMER_SOS_RAISED',
        entityType: 'CustomerSosIncident',
        entityId: incident.id,
        newState: { bookingId: bookingId ?? null }
      }
    });
    request.log.error({ incidentId: incident.incidentId, bookingId }, 'Customer raised an SOS');
  }
  return reply.status(open ? 200 : 201).send({
    success: true,
    data: { incidentId: incident.incidentId, status: incident.status }
  });
}
