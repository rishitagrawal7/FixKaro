import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { sendPushToUser } from '../services/push.service.js';
import { createBookingHandler, createBookingSchema } from './booking.controller.js';

export const HOLD_PENDING = 'PENDING_APP_CONFIRM';
export const HOLD_TTL_MINUTES = 15;
export const MAX_PENDING_HOLDS = 3;
/** A confirmation that started but never finished (the server stopped) is waiting again after this long. */
export const STALE_CONFIRMING_MS = 2 * 60_000;

let prismaClient: PrismaClient | null = null;
export function setWebBookingHoldPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const getPrisma = (): PrismaClient => {
  if (!prismaClient) throw new Error('Prisma client not initialized for WebBookingHoldController');
  return prismaClient;
};

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

async function audit(prisma: PrismaClient, request: FastifyRequest, action: string, holdId: string) {
  await prisma.auditLog.create({
    data: {
      actorId: request.user!.userId, action, entityType: 'WebBookingHold', entityId: holdId,
      ipAddress: (request.ip || '').slice(0, 45) || null
    }
  }).catch(() => undefined);
}

/**
 * Runs before booking creation. An app session goes straight on. A browser session never creates a
 * booking: the request is checked, kept for the phone app to confirm, and answered with 202.
 * (A browser signed in by a relayed QR therefore cannot send a professional to the victim's door.)
 */
export async function holdWebBooking(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.clientKind !== 'web') return;
  const prisma = getPrisma();
  const parsed = createBookingSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', parsed.error.errors.map((e) => e.message).join(', '), request.id);
  const userId = request.user.userId;
  const data = parsed.data;

  const address = await prisma.address.findFirst({ where: { id: data.addressId, customer: { userId } } });
  if (!address) return fail(reply, 404, 'ADDRESS_NOT_FOUND', 'Choose one of your saved addresses.', request.id);
  const services = await prisma.service.findMany({ where: { id: { in: data.items.map((i) => i.serviceId) } }, select: { id: true, title: true } });
  if (services.length !== new Set(data.items.map((i) => i.serviceId)).size) {
    return fail(reply, 400, 'INVALID_INPUT', 'One of the services is not available.', request.id);
  }
  const waiting = await prisma.webBookingHold.count({ where: { userId, status: HOLD_PENDING, expiresAt: { gt: new Date() } } });
  if (waiting >= MAX_PENDING_HOLDS) {
    return fail(reply, 429, 'TOO_MANY_PENDING', 'Confirm or reject the bookings already waiting in your FixKaro app first.', request.id);
  }

  const hold = await prisma.webBookingHold.create({
    data: {
      userId,
      payload: data as object,
      summary: {
        services: data.items.map((i) => ({ title: services.find((s) => s.id === i.serviceId)!.title, quantity: i.quantity })),
        address: [address.houseFlat, address.streetArea, address.city, address.pincode].filter(Boolean).join(', '),
        scheduledStartTime: data.scheduledStartTime,
        paymentMethod: data.paymentMethod ?? null,
        isExpress: data.isExpress ?? false,
        couponCode: data.couponCode ?? null,
        notes: data.notes ?? null
      },
      expiresAt: new Date(Date.now() + HOLD_TTL_MINUTES * 60_000)
    }
  });
  await audit(prisma, request, 'WEB_BOOKING_HELD', hold.id);
  void sendPushToUser(prisma, userId, {
    title: 'Confirm your booking',
    body: 'A booking was requested from a computer. Open FixKaro to confirm it. If this was not you, reject it.',
    data: { type: 'WEB_BOOKING_CONFIRM' }
  });
  return reply.status(202).send({
    success: true,
    data: {
      status: HOLD_PENDING,
      holdId: hold.id,
      expiresAt: hold.expiresAt,
      message: 'Confirm this booking in your FixKaro app within 15 minutes.'
    }
  });
}

/** The person's own waiting requests (phone app only; a browser cannot reach this). */
export async function listWebBookingHoldsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  if (Math.random() < 0.05) {
    // Finished or expired requests hold an address: they do not stay
    await prisma.webBookingHold.deleteMany({ where: { expiresAt: { lt: new Date(Date.now() - 86_400_000) } } }).catch(() => undefined);
  }
  const rows = await prisma.webBookingHold.findMany({
    where: {
      userId: request.user!.userId, expiresAt: { gt: new Date() },
      OR: [{ status: HOLD_PENDING }, { status: 'CONFIRMING', resolvedAt: { lt: new Date(Date.now() - STALE_CONFIRMING_MS) } }]
    },
    orderBy: { createdAt: 'desc' }
  });
  return reply.send({ success: true, data: rows.map((r) => ({ id: r.id, expiresAt: r.expiresAt, requestedAt: r.createdAt, ...(r.summary as object) })) });
}

/** Takes a waiting request out of the pending state, once, only for its owner and only while it is alive. */
async function claim(prisma: PrismaClient, id: string, userId: string, next: string) {
  const result = await prisma.webBookingHold.updateMany({
    where: { id, userId, expiresAt: { gt: new Date() }, OR: [{ status: HOLD_PENDING }, { status: 'CONFIRMING', resolvedAt: { lt: new Date(Date.now() - STALE_CONFIRMING_MS) } }] },
    data: { status: next, resolvedAt: new Date() }
  });
  return result.count === 1;
}

const gone = (reply: FastifyReply, requestId: string) =>
  fail(reply, 404, 'HOLD_NOT_FOUND', 'This booking request is no longer waiting. It may have expired.', requestId);

export async function confirmWebBookingHoldHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.clientKind === 'web') return fail(reply, 403, 'FORBIDDEN', 'Confirm this in the FixKaro app.', request.id);
  const prisma = getPrisma();
  const { id } = request.params as { id: string };
  const userId = request.user!.userId;
  if (!/^[0-9a-f-]{36}$/i.test(id) || !(await claim(prisma, id, userId, 'CONFIRMING'))) return gone(reply, request.id);
  const hold = await prisma.webBookingHold.findUniqueOrThrow({ where: { id } });

  // The booking itself is made by the normal path, as this signed-in person, with all its checks.
  // The key ties it to this request, so a repeat can never make a second booking.
  request.body = hold.payload;
  request.headers['x-idempotency-key'] = `webhold-${id}`;
  let created = false;
  try {
    await createBookingHandler(request, reply);
    created = reply.statusCode < 300;
  } finally {
    // A refusal (slot gone, area closed) leaves the request waiting until it expires
    await prisma.webBookingHold.update({ where: { id }, data: created ? { status: 'CONFIRMED' } : { status: HOLD_PENDING, resolvedAt: null } });
    if (created) await audit(prisma, request, 'WEB_BOOKING_CONFIRMED', id);
  }
  return reply;
}

export async function rejectWebBookingHoldHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.clientKind === 'web') return fail(reply, 403, 'FORBIDDEN', 'Use the FixKaro app.', request.id);
  const prisma = getPrisma();
  const { id } = request.params as { id: string };
  if (!/^[0-9a-f-]{36}$/i.test(id) || !(await claim(prisma, id, request.user!.userId, 'REJECTED'))) return gone(reply, request.id);
  await audit(prisma, request, 'WEB_BOOKING_REJECTED', id);
  return reply.send({ success: true, data: { rejected: true } });
}
