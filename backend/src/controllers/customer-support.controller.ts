import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';

let prismaInstance: PrismaClient | null = null;

export function setCustomerSupportPrismaClient(client: PrismaClient) {
  prismaInstance = client;
}

function getPrisma(): PrismaClient {
  if (!prismaInstance) throw new Error('Prisma client not initialized for customer-support controller');
  return prismaInstance;
}

/** Office staff's own notes on a complaint they logged are not shown to the person. */
function forCustomer<T extends { loggedById?: string | null }>(ticket: T) {
  if (!ticket.loggedById) return ticket;
  const { loggedById: _staff, agentNotes: _notes, ...visible } = ticket as T & { agentNotes?: string | null };
  return visible;
}

const VALID_CATEGORIES = [
  'BILLING', 'TECHNICAL', 'GENERAL', 'QUALITY', 'SCHEDULING', 'PAYMENT', 'OTHER',
  'Booking & Scheduling', 'Technician Delay / No Show', 'Payment, Refunds & Invoices',
  '30-Day Warranty & Rework Claim', 'Other Service Issue'
];

function normalizeCategory(cat: string): string {
  const upper = cat.trim().toUpperCase();
  if (['BILLING', 'TECHNICAL', 'GENERAL', 'QUALITY', 'SCHEDULING', 'PAYMENT', 'OTHER'].includes(upper)) {
    return upper;
  }
  if (cat.includes('Schedul') || cat.includes('Book')) return 'SCHEDULING';
  if (cat.includes('Pay') || cat.includes('Refund') || cat.includes('Bill')) return 'PAYMENT';
  if (cat.includes('Delay') || cat.includes('Show') || cat.includes('Tech')) return 'TECHNICAL';
  if (cat.includes('Warrant') || cat.includes('Rework') || cat.includes('Quality')) return 'QUALITY';
  return 'GENERAL';
}

// POST /api/v1/customer/support/tickets
export async function createTicketHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const userId = request.user!.userId;

  const body = request.body as any;
  const { subject, description, category, bookingId, idempotencyKey } = body;

  // Validate
  if (!subject || typeof subject !== 'string' || subject.trim().length === 0 || subject.length > 200) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'subject is required and must be <= 200 chars' } });
  }
  if (!description || typeof description !== 'string' || description.trim().length === 0 || description.length > 2000) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'description is required and must be <= 2000 chars' } });
  }
  if (!category || !VALID_CATEGORIES.includes(category)) {
    return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: `category must be one of: ${VALID_CATEGORIES.join(', ')}` } });
  }

  // Idempotency: return existing ticket if key already used
  if (idempotencyKey) {
    const existing = await prisma.customerSupportTicket.findUnique({
      where: { idempotencyKey: String(idempotencyKey) }
    });
    if (existing) {
      if (existing.customerId !== userId) {
        return reply.status(409).send({ success: false, error: { code: 'IDEMPOTENCY_CONFLICT', message: 'Please send the request again.' } });
      }
      return reply.status(200).send({ success: true, data: { ticket: forCustomer(existing) } });
    }
  }

  // Booking ownership check (if bookingId provided)
  if (bookingId) {
    const booking = await prisma.booking.findFirst({
      where: { id: String(bookingId) },
      include: { customer: { select: { userId: true } } }
    });
    if (!booking) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Booking not found' } });
    }
    if (booking.customer.userId !== userId) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'You do not own this booking' } });
    }
  }

  const ticket = await prisma.customerSupportTicket.create({
    data: {
      customerId: userId,
      subject: subject.trim(),
      description: description.trim(),
      category: normalizeCategory(category),
      bookingId: bookingId ? String(bookingId) : null,
      idempotencyKey: idempotencyKey ? String(idempotencyKey) : null,
      status: 'OPEN',
      priority: 'MEDIUM',
    }
  });

  return reply.status(201).send({ success: true, data: { ticket } });
}

// GET /api/v1/customer/support/tickets
export async function getMyTicketsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const userId = request.user!.userId;
  const query = request.query as any;
  const statusFilter = query?.status as string | undefined;
  const page = Math.max(1, parseInt(query?.page || '1', 10));
  const limit = Math.min(50, Math.max(1, parseInt(query?.limit || '20', 10)));
  const skip = (page - 1) * limit;

  const where: any = { customerId: userId };
  if (statusFilter) {
    where.status = statusFilter;
  }

  const [tickets, total] = await Promise.all([
    prisma.customerSupportTicket.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      skip,
      take: limit,
    }),
    prisma.customerSupportTicket.count({ where })
  ]);

  return reply.status(200).send({
    success: true,
    data: { tickets: tickets.map(forCustomer), total, page, limit, totalPages: Math.ceil(total / limit) }
  });
}

// GET /api/v1/customer/support/tickets/:ticketId
export async function getTicketByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const userId = request.user!.userId;
  const { ticketId } = request.params as { ticketId: string };

  const ticket = await prisma.customerSupportTicket.findUnique({
    where: { id: ticketId }
  });

  if (!ticket) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Ticket not found' } });
  }
  if (ticket.customerId !== userId) {
    return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'Access denied' } });
  }

  return reply.status(200).send({ success: true, data: { ticket: forCustomer(ticket) } });
}
