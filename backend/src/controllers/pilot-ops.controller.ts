/**
 * Office work for the pilot: complaints taken by phone, cash refunds and the daily numbers.
 * Registered inside the admin routes, so the admin sign-in and role checks apply.
 */
import { checkIdempotency, linkIdempotencyKey, claimedEntityId } from '../services/money-idempotency.service.js';
import { extractIdempotencyKey } from '../services/idempotency.service.js';
import crypto from 'node:crypto';
import { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { gstPercent } from '../config/pilot-settings.js';
import { normaliseUtr, statementRefundIds, YOUPI_ORDER_PREFIX } from '../services/youpi.service.js';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const fail = (reply: FastifyReply, status: number, code: string, message: string) =>
  reply.status(status).send({ success: false, error: { code, message } });

const invalid = (reply: FastifyReply, error: z.ZodError) =>
  fail(reply, 400, 'VALIDATION_ERROR', `${error.issues[0]?.path.join('.')}: ${error.issues[0]?.message}`);

const findBooking = (db: any, idOrReference: string) =>
  db.booking.findFirst({
    where: UUID_RE.test(idOrReference) ? { id: idOrReference } : { bookingReference: idOrReference.toUpperCase() },
    include: { customer: true, assignedWorker: true }
  });

// ── Complaints ───────────────────────────────────────────────────────────────

const complaintSchema = z.object({
  raisedBy: z.enum(['CUSTOMER', 'WORKER']),
  phone: z.string().trim().min(10).max(15),
  source: z.enum(['PHONE', 'WHATSAPP', 'IN_PERSON']),
  booking: z.string().trim().max(60).optional(),
  category: z.enum(['SERVICE_QUALITY', 'PAYMENT', 'BEHAVIOUR', 'SOS', 'OTHER']),
  priority: z.enum(['LOW', 'MEDIUM', 'HIGH', 'URGENT']).default('MEDIUM'),
  subject: z.string().trim().min(3).max(200),
  complaint: z.string().trim().min(5).max(2000),
  notes: z.string().trim().max(2000).optional(),
  idempotencyKey: z.string().trim().min(8).max(200).optional()
});

const SLA_HOURS = { URGENT: 1, HIGH: 4, MEDIUM: 24, LOW: 48 } as const;

async function logComplaint(prisma: any, request: FastifyRequest, reply: FastifyReply) {
  const parsed = complaintSchema.safeParse(request.body);
  if (!parsed.success) return invalid(reply, parsed.error);
  const input = parsed.data;

  const digits = input.phone.replace(/\D/g, '');
  const phone = digits.length === 10 ? `+91${digits}` : `+${digits}`;
  const person = await prisma.user.findUnique({ where: { phone } });
  if (!person || person.role !== input.raisedBy) {
    return fail(reply, 404, 'PERSON_NOT_FOUND', `No ${input.raisedBy.toLowerCase()} account has that phone number.`);
  }

  let bookingId: string | null = null;
  if (input.booking) {
    const booking = await findBooking(prisma, input.booking);
    const owner = input.raisedBy === 'CUSTOMER' ? booking?.customer?.userId : booking?.assignedWorker?.userId;
    if (!booking || owner !== person.id) {
      return fail(reply, 404, 'BOOKING_NOT_FOUND', 'That booking is not one of this person\'s bookings.');
    }
    bookingId = booking.id;
  }

  const key = input.idempotencyKey ? `complaint:${input.idempotencyKey}` : null;
  if (key) {
    const existing = await prisma.customerSupportTicket.findUnique({ where: { idempotencyKey: key } });
    if (existing) return reply.send({ success: true, data: existing, idempotent: true });
  }

  const ticket = await prisma.$transaction(async (tx: any) => {
    const created = await tx.customerSupportTicket.create({
      data: {
        customerId: person.id,
        bookingId,
        subject: input.subject,
        description: input.complaint,
        category: input.category,
        priority: input.priority,
        status: 'OPEN',
        agentNotes: input.notes || null,
        source: input.source,
        raisedByRole: input.raisedBy,
        loggedById: request.user!.userId,
        idempotencyKey: key,
        slaDeadline: new Date(Date.now() + SLA_HOURS[input.priority] * 60 * 60 * 1000)
      }
    });
    // Filed under the booking when there is one, so it shows in that booking's history
    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'COMPLAINT_LOGGED',
        entityType: bookingId ? 'Booking' : 'CustomerSupportTicket',
        entityId: bookingId,
        newState: { ticketId: created.id, source: input.source, raisedBy: input.raisedBy, category: input.category }
      }
    });
    return created;
  });
  return reply.status(201).send({ success: true, data: ticket });
}

// ── Cash refunds ─────────────────────────────────────────────────────────────

const owedSchema = z.object({
  booking: z.string().trim().min(1).max(60),
  amountPaise: z.number().int().positive(),
  reason: z.string().trim().min(5).max(500),
  /** For a UPI credit that could not confirm the booking (wrong amount): its UTR on the uploaded bank statement. */
  statementUtr: z.string().trim().max(35).optional()
});

const paidSchema = z.object({
  paidBy: z.enum(['ADMIN', 'WORKER']),
  paidOn: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  proofNote: z.string().trim().min(5).max(500),
  reimburseWorker: z.boolean().default(false)
});

export const refundView = (refund: any) => ({ ...refund, amountPaise: Number(refund.amountPaise) });

async function recordRefundOwed(prisma: any, request: FastifyRequest, reply: FastifyReply) {
  const parsed = owedSchema.safeParse(request.body);
  if (!parsed.success) return invalid(reply, parsed.error);
  const { amountPaise, reason, statementUtr } = parsed.data;
  const booking = await findBooking(prisma, parsed.data.booking);
  if (!booking) return fail(reply, 404, 'BOOKING_NOT_FOUND', 'Booking not found.');

  const utr = statementUtr ? normaliseUtr(statementUtr) : null;
  if (statementUtr && !utr) return fail(reply, 400, 'VALIDATION_ERROR', 'That is not a UTR.');
  const refundId = crypto.randomUUID();
  const key = extractIdempotencyKey(request);

  const record = async (tx: any): Promise<{ error?: string[]; refund?: any }> => {
    // The same lock a confirmation takes, so one credit cannot be refunded and used to pay at once
    if (utr) await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${'youpi_utr_' + utr}))`;
    // One change per booking at a time, so two requests cannot both fit under the cash taken
    await tx.$queryRaw`SELECT id FROM bookings WHERE id = ${booking.id}::uuid FOR UPDATE`;
    if (utr) {
      const line = await tx.youpiStatementLine.findUnique({ where: { utr } });
      // The credit has to be from around a time this booking was being paid by UPI
      const near = line && { gte: new Date(line.txnDate.getTime() - 3 * 86400000), lt: new Date(line.txnDate.getTime() + 3 * 86400000) };
      const session = line && await tx.payment.findFirst({
        where: { bookingId: booking.id, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX }, createdAt: near },
        orderBy: { createdAt: 'desc' }
      });
      if (!line || line.paymentId || !session) {
        return { error: ['NO_UNMATCHED_CREDIT', 'That UTR is not an unmatched credit on the statement, or this booking was not being paid by UPI around then.'] };
      }
      // Another booking is still waiting for exactly this amount: the credit is far more likely theirs
      if (await tx.payment.findFirst({
        where: { bookingId: { not: booking.id }, amountPaise: line.amountPaise, status: { in: ['CREATED', 'FAILED'] }, gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX }, createdAt: near }
      })) {
        return { error: ['NO_UNMATCHED_CREDIT', 'Another booking is waiting for exactly this amount. Confirm it under UPI pilot instead.'] };
      }
      // A credit that already paid some booking is not spare money, whatever the report says about it
      if (await tx.payment.findFirst({ where: { gatewayPaymentId: line.utr } })) {
        return { error: ['NO_UNMATCHED_CREDIT', 'That UTR has already paid a booking.'] };
      }
      if (BigInt(amountPaise) > line.amountPaise) return { error: ['OVER_REFUND', 'That is more than the bank credit.'] };
      await tx.payment.updateMany({ where: { id: session.id, status: 'CREATED' }, data: { status: 'FAILED' } });
    }
    const cash = await tx.cashCollection.findUnique({ where: { bookingId: booking.id } });
    const upi = await tx.payment.aggregate({
      where: { bookingId: booking.id, status: 'CAPTURED', gatewayOrderId: { startsWith: YOUPI_ORDER_PREFIX } },
      _sum: { amountPaise: true }
    });
    // Cash that was only expected, or written off on cancellation, was never taken. YouPI money was
    const taken = (cash?.status === 'CONFIRMED' ? cash.amountPaise : 0) + Number(upi._sum.amountPaise ?? 0);
    if (!statementUtr && taken <= 0) return { error: ['NO_CASH_ON_BOOKING', 'No confirmed cash or UPI (YouPI) money on this booking. Confirm the collection first, or use online Refunds.'] };
    const earlier = await tx.cashRefund.aggregate({ where: { bookingId: booking.id, id: { notIn: await statementRefundIds(tx) } }, _sum: { amountPaise: true } });
    if (!statementUtr && Number(earlier._sum.amountPaise ?? 0) + amountPaise > taken) {
      return { error: ['OVER_REFUND', 'Refunds on this booking would be more than the money taken.'] };
    }
    const refund = await tx.cashRefund.create({
      data: { id: refundId, bookingId: booking.id, amountPaise: BigInt(amountPaise), reason, recordedById: request.user!.userId }
    });
    // The line now points at the refund that accounts for it, so it is never used twice (the UTR lock
    // above means nobody else can have taken it since it was read)
    if (utr) await tx.youpiStatementLine.update({ where: { utr }, data: { paymentId: refundId } });
    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CASH_REFUND_OWED',
        entityType: 'Booking',
        entityId: booking.id,
        newState: { cashRefundId: refund.id, amountPaise, reason }
      }
    });
    return { refund };
  };
  const result = await prisma.$transaction(async (tx: any): Promise<{ error?: string[]; refund?: any }> => {
    if (await checkIdempotency(tx, key, 'CASH_REFUND')) {
      const first = await tx.cashRefund.findUnique({ where: { id: (await claimedEntityId(tx, key))! } });
      if (!first || first.bookingId !== booking.id || Number(first.amountPaise) !== amountPaise) {
        return { error: ['IDEMPOTENCY_KEY_REUSED', 'This key was already used for a different refund.'] };
      }
      return { refund: first };
    }
    const outcome = await record(tx);
    // A refused request leaves its key free for the corrected one
    if (key && outcome.refund) await linkIdempotencyKey(tx, key, outcome.refund.id);
    else if (key) await tx.moneyIdempotencyKey.delete({ where: { idempotencyKey: key } });
    return outcome;
  });
  if (result.error) return fail(reply, result.error[0] === 'IDEMPOTENCY_KEY_REUSED' ? 409 : 400, result.error[0], result.error[1]);
  return reply.status(201).send({ success: true, data: refundView(result.refund) });
}

async function markRefundPaid(prisma: any, request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const parsed = paidSchema.safeParse(request.body);
  if (!parsed.success) return invalid(reply, parsed.error);
  const { paidBy, paidOn, proofNote, reimburseWorker } = parsed.data;
  const paidAt = new Date(`${paidOn}T12:00:00+05:30`);
  if (Number.isNaN(paidAt.getTime()) || paidOn > new Date(Date.now() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10)) {
    return fail(reply, 400, 'VALIDATION_ERROR', 'paidOn must be a real date, today or earlier.');
  }
  if (reimburseWorker && paidBy !== 'WORKER') {
    return fail(reply, 400, 'VALIDATION_ERROR', 'Only money the worker paid can be returned to the worker.');
  }
  if (!UUID_RE.test(id)) return fail(reply, 404, 'NOT_FOUND', 'Refund not found.');

  if (reimburseWorker) {
    const refund = await prisma.cashRefund.findUnique({ where: { id } });
    const booking = refund && await prisma.booking.findUnique({ where: { id: refund.bookingId } });
    const cash = refund && await prisma.cashCollection.findUnique({ where: { bookingId: refund.bookingId } });
    // Earnings are credited by booking, so a job that moved to someone else would pay the wrong person
    if (refund && booking?.workerId !== cash?.workerId) {
      return fail(reply, 400, 'WORKER_CHANGED', 'This booking is no longer with the professional who took the cash. Settle with them directly.');
    }
  }

  const result = await prisma.$transaction(async (tx: any) => {
    // Claimed on the OWED status, so a second request changes nothing
    const claimed = await tx.cashRefund.updateMany({
      where: { id, status: 'OWED' },
      data: { status: 'PAID', paidByType: paidBy, paidAt, proofNote, reimburseWorker, markedById: request.user!.userId }
    });
    const refund = await tx.cashRefund.findUnique({ where: { id } });
    if (claimed.count === 0) return { refund, claimed: false };
    if (reimburseWorker) {
      await tx.financialLedger.create({
        data: {
          bookingId: refund.bookingId,
          accountType: 'WORKER_EARNING',
          entryType: 'CREDIT',
          amountPaise: refund.amountPaise,
          description: `Cash refund you paid the customer, returned to you [cashrefund:${refund.id}]`
        }
      });
    }
    await tx.auditLog.create({
      data: {
        actorId: request.user!.userId,
        action: 'CASH_REFUND_PAID',
        entityType: 'Booking',
        entityId: refund.bookingId,
        newState: { cashRefundId: id, amountPaise: Number(refund.amountPaise), paidBy, paidOn, proofNote, reimburseWorker }
      }
    });
    return { refund, claimed: true };
  });
  if (!result.refund) return fail(reply, 404, 'NOT_FOUND', 'Refund not found.');
  if (!result.claimed) return fail(reply, 409, 'ALREADY_PAID', 'This refund is already marked paid.');
  return reply.send({ success: true, data: refundView(result.refund) });
}

async function listCashRefunds(prisma: any, request: FastifyRequest, reply: FastifyReply) {
  const { status } = request.query as { status?: string };
  const refunds = await prisma.cashRefund.findMany({
    where: status ? { status } : {},
    orderBy: { createdAt: 'desc' },
    take: 200
  });
  const bookings = await prisma.booking.findMany({
    where: { id: { in: refunds.map((r: any) => r.bookingId) } },
    select: { id: true, bookingReference: true }
  });
  const reference = new Map(bookings.map((b: any) => [b.id, b.bookingReference]));
  return reply.send({
    success: true,
    data: refunds.map((r: any) => ({ ...refundView(r), bookingReference: reference.get(r.bookingId) ?? r.bookingId }))
  });
}

// ── Daily numbers ────────────────────────────────────────────────────────────

const DAY_MS = 24 * 60 * 60 * 1000;
const istDay = (date: Date) => new Date(date.getTime() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);

export const DAILY_METRIC_COLUMNS = [
  'date', 'bookings', 'completed', 'cancelled', 'avg_rating', 'ratings', 'cash_collected_rs',
  'online_paid_rs', 'online_refunds_rs', 'cash_refunds_rs', 'complaints'
] as const;

async function dailyMetrics(prisma: any, from: string, to: string) {
  const start = new Date(`${from}T00:00:00+05:30`);
  const end = new Date(new Date(`${to}T00:00:00+05:30`).getTime() + DAY_MS);
  // Days are Indian days. Test bookings are left out everywhere a booking is involved
  const [bookings, completed, cancelled, ratings, cash, online, onlineRefunds, cashRefunds, complaints] = await Promise.all([
    prisma.$queryRaw`SELECT to_char(created_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, COUNT(*)::int AS value
      FROM bookings WHERE NOT is_test_booking AND created_at >= ${start} AND created_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(completed_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, COUNT(*)::int AS value
      FROM bookings WHERE NOT is_test_booking AND status = 'COMPLETED' AND completed_at >= ${start} AND completed_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(cancelled_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, COUNT(*)::int AS value
      FROM bookings WHERE NOT is_test_booking AND status = 'CANCELLED' AND cancelled_at >= ${start} AND cancelled_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(created_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, COUNT(*)::int AS value,
      SUM(score)::int AS total FROM worker_ratings WHERE created_at >= ${start} AND created_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(c.collected_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, SUM(c.amount_paise)::bigint AS value
      FROM cash_collections c LEFT JOIN bookings b ON b.id::text = c.booking_id
      WHERE c.status = 'CONFIRMED' AND NOT COALESCE(b.is_test_booking, false) AND c.collected_at >= ${start} AND c.collected_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(p.created_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, SUM(p.amount_paise)::bigint AS value
      FROM payments p JOIN bookings b ON b.id = p.booking_id
      WHERE p.status IN ('CAPTURED', 'AUTHORIZED', 'REFUNDED') AND NOT b.is_test_booking AND p.created_at >= ${start} AND p.created_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(r.updated_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, SUM(r.amount_paise)::bigint AS value
      FROM payment_refunds r JOIN bookings b ON b.id = r.booking_id
      WHERE r.status = 'PROCESSED' AND NOT b.is_test_booking AND r.updated_at >= ${start} AND r.updated_at < ${end} GROUP BY 1`,
    prisma.$queryRaw`SELECT to_char(r.paid_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day, SUM(r.amount_paise)::bigint AS value
      FROM cash_refunds r JOIN bookings b ON b.id = r.booking_id
      WHERE r.status = 'PAID' AND NOT b.is_test_booking AND r.paid_at >= ${start} AND r.paid_at < ${end} GROUP BY 1`,
    // App complaints about a booking are tickets on the professional with a message from the customer
    prisma.$queryRaw`SELECT day, COUNT(*)::int AS value FROM (
        SELECT to_char(created_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day
          FROM customer_support_tickets WHERE created_at >= ${start} AND created_at < ${end}
        UNION ALL
        SELECT to_char(t.created_at AT TIME ZONE 'Asia/Kolkata', 'YYYY-MM-DD') AS day
          FROM worker_support_tickets t WHERE t.created_at >= ${start} AND t.created_at < ${end}
          AND EXISTS (SELECT 1 FROM worker_support_messages m WHERE m.ticket_id = t.id AND m.sender_role = 'CUSTOMER')
      ) AS all_complaints GROUP BY day`
  ]);

  const byDay = (rows: any[]) => new Map<string, any>(rows.map((row) => [row.day, row]));
  const maps = [bookings, completed, cancelled, ratings, cash, online, onlineRefunds, cashRefunds, complaints].map(byDay);
  const [b, done, gone, rated, cashIn, onlineIn, onlineBack, cashBack, complained] = maps;
  const count = (map: Map<string, any>, day: string) => Number(map.get(day)?.value ?? 0);
  const rupees = (map: Map<string, any>, day: string) => (count(map, day) / 100).toFixed(2);

  const rows: (string | number)[][] = [];
  for (let at = start.getTime(); at < end.getTime(); at += DAY_MS) {
    const day = istDay(new Date(at));
    const scores = count(rated, day);
    rows.push([
      day, count(b, day), count(done, day), count(gone, day),
      scores ? (Number(rated.get(day).total) / scores).toFixed(2) : '', scores,
      rupees(cashIn, day), rupees(onlineIn, day), rupees(onlineBack, day), rupees(cashBack, day), count(complained, day)
    ]);
  }
  return rows;
}

async function exportDailyMetrics(prisma: any, request: FastifyRequest, reply: FastifyReply) {
  const query = request.query as { from?: string; to?: string };
  const to = query.to || istDay(new Date());
  const from = query.from || istDay(new Date(Date.now() - 29 * DAY_MS));
  const span = (Date.parse(to) - Date.parse(from)) / DAY_MS;
  if (![from, to].every((d) => /^\d{4}-\d{2}-\d{2}$/.test(d)) || !(span >= 0 && span <= 91)) {
    return fail(reply, 400, 'VALIDATION_ERROR', 'from and to must be YYYY-MM-DD, at most 92 days apart.');
  }
  const rows = await dailyMetrics(prisma, from, to);
  return reply
    .header('Content-Type', 'text/csv; charset=utf-8')
    .header('Content-Disposition', `attachment; filename="fixkaro-daily-${from}-to-${to}.csv"`)
    .send([DAILY_METRIC_COLUMNS.join(','), ...rows.map((row) => row.join(','))].join('\n') + '\n');
}

export function registerPilotOpsRoutes(fastify: FastifyInstance, prisma: () => any) {
  const staff = { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF', 'SUPPORT', 'OPS', 'FINANCE', 'SUPER_ADMIN')] };
  const run = (handler: (db: any, request: FastifyRequest, reply: FastifyReply) => unknown) =>
    async (request: FastifyRequest, reply: FastifyReply) => handler(prisma(), request, reply);

  fastify.post('/api/v1/admin/support/complaints', staff, run(logComplaint));
  fastify.get('/api/v1/admin/money-hub/cash-refunds', staff, run(listCashRefunds));
  fastify.post('/api/v1/admin/money-hub/cash-refunds', staff, run(recordRefundOwed));
  fastify.post('/api/v1/admin/money-hub/cash-refunds/:id/paid', staff, run(markRefundPaid));
  fastify.get('/api/v1/admin/reports/daily-metrics', staff, run(exportDailyMetrics));

  // What the apps need to show a price before a booking is made
  fastify.get('/api/v1/public/pricing-config', async (_request, reply) =>
    reply.send({ success: true, data: { gstPercent: gstPercent() } }));

}
