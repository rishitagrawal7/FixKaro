import { FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';
import { getPlatformControls } from '../services/platform-control.service.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import { headerIdempotencyKey } from '../services/request-idempotency.service.js';
import { getAmountDuePaise, lockWorker, syncCashInHand, workerCashIds } from '../services/worker-balance.service.js';

/** Finds a worker by WorkerProfile.id (canonical for cash records) or User.id. */
async function findWorker(db: any, id: string): Promise<{ id: string; userId: string } | null> {
  if (typeof db.workerProfile?.findFirst !== 'function') return null;
  return db.workerProfile.findFirst({ where: { OR: [{ id }, { userId: id }] } });
}

// ─── ADMIN: GET /api/v1/admin/cash-collection/summary ───────────────────────
export async function adminGetCashCollectionSummaryHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;

  try {
    const controls = await getPlatformControls(prisma);
    const riskLimitPaise = Number(controls.cashInHandRiskLimitPaise || 500000);

    // Aggregate collected and settled
    const [collections, settlements] = await Promise.all([
      prisma.cashCollection.findMany({
        where: {
          status: 'CONFIRMED'
        },
        select: { workerId: true, amountPaise: true }
      }),
      prisma.cashSettlement.findMany({
        where: { voidedAt: null },
        select: { workerId: true, amountPaise: true }
      })
    ]);

    let totalCollectedPaise = 0;
    const workerCollectedMap = new Map<string, number>();
    for (const c of collections) {
      totalCollectedPaise += c.amountPaise;
      workerCollectedMap.set(c.workerId, (workerCollectedMap.get(c.workerId) || 0) + c.amountPaise);
    }

    let totalSettledPaise = 0;
    const workerSettledMap = new Map<string, number>();
    for (const s of settlements) {
      totalSettledPaise += s.amountPaise;
      workerSettledMap.set(s.workerId, (workerSettledMap.get(s.workerId) || 0) + s.amountPaise);
    }

    const totalCashInHandPaise = Math.max(0, totalCollectedPaise - totalSettledPaise);

    let atRiskWorkersCount = 0;
    for (const [workerId, collected] of workerCollectedMap.entries()) {
      const settled = workerSettledMap.get(workerId) || 0;
      const inHand = collected - settled;
      if (inHand > riskLimitPaise) {
        atRiskWorkersCount++;
      }
    }

    return reply.status(200).send({
      success: true,
      data: {
        totalCollectedPaise,
        totalSettledPaise,
        totalCashInHandPaise,
        riskLimitPaise,
        atRiskWorkersCount
      }
    });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: GET /api/v1/admin/cash-collection/workers ───────────────────────
export async function adminGetCashCollectionWorkersHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const query = (request.query as any) || {};
  const search = (query.search || '').toLowerCase().trim();

  try {
    const controls = await getPlatformControls(prisma);
    const riskLimitPaise = Number(controls.cashInHandRiskLimitPaise || 500000);

    const [collections, settlements, workers] = await Promise.all([
      prisma.cashCollection.findMany({
        where: {
          OR: [{ status: 'CONFIRMED' }]
        }
      }),
      prisma.cashSettlement.findMany({ where: { voidedAt: null } }),
      prisma.user.findMany({
        where: { role: 'WORKER' },
        include: { workerProfile: true }
      })
    ]);

    const workerStats = new Map<string, { collectedPaise: number; settledPaise: number; collectionsCount: number }>();
    for (const c of collections) {
      const cur = workerStats.get(c.workerId) || { collectedPaise: 0, settledPaise: 0, collectionsCount: 0 };
      cur.collectedPaise += c.amountPaise;
      cur.collectionsCount++;
      workerStats.set(c.workerId, cur);
    }

    for (const s of settlements) {
      const cur = workerStats.get(s.workerId) || { collectedPaise: 0, settledPaise: 0, collectionsCount: 0 };
      cur.settledPaise += s.amountPaise;
      workerStats.set(s.workerId, cur);
    }

    const workerList = workers.map((w: any) => {
      // Cash is keyed by WorkerProfile.id; older rows may use User.id
      const stat = { collectedPaise: 0, settledPaise: 0, collectionsCount: 0 };
      for (const key of [w.workerProfile?.id, w.id]) {
        const part = key ? workerStats.get(key) : undefined;
        if (!part) continue;
        stat.collectedPaise += part.collectedPaise;
        stat.settledPaise += part.settledPaise;
        stat.collectionsCount += part.collectionsCount;
      }
      const cashInHandPaise = Math.max(0, stat.collectedPaise - stat.settledPaise);
      return {
        workerId: w.workerProfile?.id ?? w.id,
        workerName: w.workerProfile?.fullName || 'Worker',
        phone: w.phone,
        totalCollectedPaise: stat.collectedPaise,
        totalSettledPaise: stat.settledPaise,
        cashInHandPaise,
        collectionsCount: stat.collectionsCount,
        isAboveRiskLimit: cashInHandPaise > riskLimitPaise
      };
    }).filter((w: any) => {
      if (w.totalCollectedPaise === 0 && w.totalSettledPaise === 0) return false;
      if (search && !w.workerName.toLowerCase().includes(search) && !w.phone.includes(search)) return false;
      return true;
    });

    return reply.status(200).send({
      success: true,
      data: workerList
    });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: GET /api/v1/admin/cash-collection/workers/:id ───────────────────
export async function adminGetCashCollectionWorkerDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const { id } = (request.params as any);

  try {
    const controls = await getPlatformControls(prisma);
    const riskLimitPaise = Number(controls.cashInHandRiskLimitPaise || 500000);

    const profile = await findWorker(prisma, id);
    const cashIds = profile ? workerCashIds(profile) : [id];
    const [worker, collections, settlements] = await Promise.all([
      prisma.user.findUnique({
        where: { id: profile?.userId ?? id },
        include: { workerProfile: true }
      }),
      prisma.cashCollection.findMany({
        where: { workerId: { in: cashIds } },
        orderBy: { collectedAt: 'desc' }
      }),
      prisma.cashSettlement.findMany({
        where: { workerId: { in: cashIds } },
        orderBy: { createdAt: 'desc' }
      })
    ]);

    if (!worker) {
      return reply.status(404).send({ success: false, error: { code: 'WORKER_NOT_FOUND', message: 'Worker not found' } });
    }

    const totalCollectedPaise = collections.filter((c: any) => c.status === 'CONFIRMED').reduce((acc: number, c: any) => acc + c.amountPaise, 0);
    const totalSettledPaise = settlements.filter((s: any) => !s.voidedAt).reduce((acc: number, s: any) => acc + s.amountPaise, 0);
    const cashInHandPaise = Math.max(0, totalCollectedPaise - totalSettledPaise);

    return reply.status(200).send({
      success: true,
      data: {
        worker: {
          id: profile?.id ?? worker.id,
          name: worker.workerProfile?.fullName || 'Worker',
          phone: worker.phone
        },
        totalCollectedPaise,
        totalSettledPaise,
        cashInHandPaise,
        riskLimitPaise,
        isAboveRiskLimit: cashInHandPaise > riskLimitPaise,
        collections,
        settlements
      }
    });
  } catch (err: any) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: POST /api/v1/admin/cash-collection/settle ───────────────────────
const settleCashSchema = z.object({
  workerId: z.string().uuid(),
  amountPaise: z.number().int().positive('Amount must be positive'),
  method: z.enum(['CASH_DEPOSIT', 'UPI', 'ADJUSTED_AGAINST_PAYOUT']),
  note: z.string().optional(),
  idempotencyKey: z.string().min(1, 'Idempotency key is required').max(100, 'Idempotency key is too long'),
  reason: z.string().min(1, 'Reason is required')
});

/** The same key with the same request returns the first settlement; with another worker, amount or method it is refused. */
async function replaySettlement(
  prisma: any, reply: FastifyReply, request: FastifyRequest, existing: any,
  asked: { workerId: string; amountPaise: number; method: string }
) {
  const worker = await findWorker(prisma, asked.workerId);
  const sameWorker = [asked.workerId, worker?.id, worker?.userId].filter(Boolean).includes(existing.workerId);
  if (!sameWorker || Number(existing.amountPaise) !== asked.amountPaise || existing.method !== asked.method) {
    return reply.status(409).send({
      success: false,
      error: { code: 'IDEMPOTENCY_KEY_REUSED', message: 'This idempotency key was already used for a different settlement. Use a new key.', requestId: request.id }
    });
  }
  return reply.status(200).send({ success: true, data: existing, idempotent: true });
}

export async function adminSettleCashHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  // The key may come in the Idempotency-Key header (as the apps send it) or in the body
  const parse = settleCashSchema.safeParse({ ...(request.body as object), idempotencyKey: (request.body as any)?.idempotencyKey ?? headerIdempotencyKey(request) });
  if (!parse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parse.error.errors.map(e => e.message).join(', ') }
    });
  }

  const { workerId, amountPaise, method, note, idempotencyKey, reason } = parse.data;
  const adminId = (request as any).user?.userId;

  try {
    // Check idempotency first
    const existing = await prisma.cashSettlement.findUnique({ where: { idempotencyKey } });
    if (existing) {
      return replaySettlement(prisma, reply, request, existing, { workerId, amountPaise, method });
    }

    const result = await prisma.$transaction(async (tx: any) => {
      // 1. Calculate confirmed cash in hand, one change per worker at a time
      const worker = await findWorker(tx, workerId);
      if (worker) await lockWorker(tx, worker.userId);
      const cashIds = worker ? workerCashIds(worker) : [workerId];
      const collections = await tx.cashCollection.findMany({
        where: { workerId: { in: cashIds }, status: 'CONFIRMED' },
        select: { amountPaise: true }
      });
      const settlements = await tx.cashSettlement.findMany({
        where: { workerId: { in: cashIds }, voidedAt: null },
        select: { amountPaise: true }
      });

      const totalCollected = collections.reduce((acc: number, c: any) => acc + c.amountPaise, 0);
      const totalSettled = settlements.reduce((acc: number, s: any) => acc + s.amountPaise, 0);
      const cashInHand = Math.max(0, totalCollected - totalSettled);

      if (amountPaise > cashInHand) {
        throw new Error(`OVER_SETTLEMENT: Settle amount (${amountPaise}) cannot exceed Cash In Hand (${cashInHand})`);
      }

      // 2. Create CashSettlement
      const settlement = await tx.cashSettlement.create({
        data: {
          workerId: worker?.id ?? workerId,
          amountPaise,
          method,
          note: note || reason,
          settledById: adminId,
          idempotencyKey
        }
      });

      await tx.financialLedger.create({
        data: {
          accountType: 'WORKER_EARNING',
          entryType: 'CREDIT',
          amountPaise: BigInt(amountPaise),
          description: `Cash settlement ${settlement.id} (${method}): Rs ${(amountPaise / 100).toFixed(2)} for worker ${workerId}`
        }
      });

      await tx.auditLog.create({
        data: {
          actorId: adminId,
          action: 'SETTLE_CASH_COLLECTION',
          entityType: 'CashSettlement',
          entityId: settlement.id,
          newState: { ...settlement, reason }
        }
      });

      if (worker) await syncCashInHand(tx, worker);
      return settlement;
    });

    return reply.status(201).send({ success: true, data: result });
  } catch (err: any) {
    // Two copies with the same key at once: the loser gets the winner's settlement, never a second one
    if (err?.code === 'P2002') {
      const winner = await prisma.cashSettlement.findUnique({ where: { idempotencyKey } }).catch(() => null);
      if (winner) return replaySettlement(prisma, reply, request, winner, { workerId, amountPaise, method });
    }
    if (err.message && err.message.startsWith('OVER_SETTLEMENT')) {
      return reply.status(400).send({ success: false, error: { code: 'OVER_SETTLEMENT', message: err.message } });
    }
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── ADMIN: POST /api/v1/admin/cash-collection/settlements/:id/void ─────────
const voidSettlementSchema = z.object({
  reason: z.string().min(1, 'Reason is required for voiding a settlement')
});

export async function adminVoidCashSettlementHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const { id } = (request.params as any);
  const parse = voidSettlementSchema.safeParse(request.body);
  if (!parse.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parse.error.errors.map(e => e.message).join(', ') }
    });
  }

  const { reason } = parse.data;
  const adminId = (request as any).user?.userId;

  try {
    const existing = await prisma.cashSettlement.findUnique({ where: { id } });
    if (!existing) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Settlement record not found' } });
    }

    if (existing.voidedAt) {
      return reply.status(400).send({ success: false, error: { code: 'ALREADY_VOIDED', message: 'Settlement is already voided' } });
    }

    const updated = await prisma.$transaction(async (tx: any) => {
      const voided = await tx.cashSettlement.update({
        where: { id },
        data: {
          voidedAt: new Date(),
          voidReason: reason,
          voidedById: adminId
        }
      });

      await tx.financialLedger.create({
        data: {
          accountType: 'WORKER_EARNING',
          entryType: 'DEBIT',
          amountPaise: BigInt(existing.amountPaise),
          description: `Reversal of cash settlement ${id}: Rs ${(existing.amountPaise / 100).toFixed(2)}`
        }
      });

      await tx.auditLog.create({
        data: {
          actorId: adminId,
          action: 'VOID_CASH_SETTLEMENT',
          entityType: 'CashSettlement',
          entityId: id,
          oldState: existing,
          newState: { ...voided, reason }
        }
      });

      const worker = await findWorker(tx, existing.workerId);
      if (worker) {
        await lockWorker(tx, worker.userId);
        await syncCashInHand(tx, worker);
      }
      return voided;
    });

    return reply.status(200).send({ success: true, data: updated });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── CUSTOMER: POST /api/v1/cash-collections/request ─────────────────────────
const customerCashRequestSchema = z.object({
  bookingId: z.string().uuid('Invalid bookingId format'),
  amountPaise: z.number().int().positive().optional()
});

export async function customerRequestCashCollectionHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const parseResult = customerCashRequestSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { bookingId } = parseResult.data;
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: { customer: true }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found', requestId: request.id }
    });
  }

  if (booking.customer?.userId !== request.user!.userId && request.user!.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this booking.', requestId: request.id }
    });
  }

  if (['CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_ADMIN'].includes(booking.status as string)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_BOOKING_STATE', message: 'Cannot request cash collection for a cancelled booking.', requestId: request.id }
    });
  }

  // The server decides what is owed, never the client
  const amountPaise = await getAmountDuePaise(prisma, booking);
  if (amountPaise <= 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'ALREADY_PAID_ONLINE', message: 'This booking has already been paid online.', requestId: request.id }
    });
  }

  // Security Check 2: Prevent duplicate customer requests
  if (prisma.cashCollection) {
    const existingCollection = await prisma.cashCollection.findUnique({
      where: { bookingId }
    });
    if (existingCollection?.status === 'CONFIRMED') {
      return reply.status(200).send({
        success: true,
        message: 'Cash payment has already been confirmed and settled by the specialist.',
        data: {
          bookingId,
          amountPaise: existingCollection.amountPaise,
          status: 'CASH_SETTLED',
          alreadyConfirmed: true
        }
      });
    }
    if (existingCollection) {
      // Completing the job already made this row, so the customer's own "I paid cash" is still to be recorded (PJ-11)
      await prisma.$transaction(async (tx: any) => {
        if (tx.$executeRaw) await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
        const recorded = await tx.auditLog.findFirst({ where: { entityId: bookingId, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED' } });
        if (recorded) return;
        await tx.auditLog.create({
          data: {
            actorId: request.user!.userId, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED', entityType: 'Booking', entityId: bookingId,
            newState: { status: 'CASH_COLLECTION_REQUESTED', amountPaise: Number(amountPaise), requestedAt: new Date() }
          }
        });
      });
      return reply.status(200).send({
        success: true,
        message: 'Cash collection request is already pending specialist verification.',
        data: {
          bookingId,
          amountPaise: existingCollection.amountPaise,
          status: 'CASH_COLLECTION_REQUESTED',
          alreadyRequested: true
        }
      });
    }
  }

  if (!booking.workerId) {
    return reply.status(409).send({
      success: false,
      error: {
        code: 'WORKER_NOT_ASSIGNED',
        message: 'A worker must be assigned before requesting cash collection.',
        requestId: request.id
      }
    });
  }

  try {
    await prisma.$transaction(async (tx: any) => {
      // Two taps at once record one handover
      if (tx.$executeRaw) await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
      await tx.cashCollection.upsert({
        where: { bookingId },
        update: { amountPaise, status: 'PENDING_CONFIRMATION' },
        create: {
          bookingId,
          workerId: booking.workerId,
          amountPaise,
          status: 'PENDING_CONFIRMATION'
        }
      });
      if (await tx.auditLog.findFirst?.({ where: { entityId: bookingId, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED' } })) return;
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'CUSTOMER_CASH_HANDOVER_REQUESTED',
          entityType: 'Booking',
          entityId: bookingId,
          newState: {
            status: 'CASH_COLLECTION_REQUESTED',
            amountPaise,
            requestedAt: new Date()
          }
        }
      });
    });
  } catch (error) {
    request.log.error({ err: error, bookingId }, 'Failed to persist customer cash collection request');
    return reply.status(500).send({
      success: false,
      error: { code: 'DB_ERROR', message: 'Unable to record cash collection request.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Cash collection request recorded. Assigned specialist must verify and confirm cash receipt.',
    data: {
      bookingId,
      amountPaise,
      status: 'CASH_COLLECTION_REQUESTED'
    }
  });
}

// ─── WORKER/ADMIN: POST /api/v1/cash-collections/confirm ─────────────────────
const workerCashConfirmSchema = z.object({
  bookingId: z.string().uuid('Invalid bookingId format'),
  amountPaise: z.number().int().positive().optional()
});

export async function workerConfirmCashCollectionHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = workerCashConfirmSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  return confirmCashCollection(request, reply, parseResult.data.bookingId, parseResult.data.amountPaise);
}

// Only once the job is done, when the bill is final
const CASH_COLLECTIBLE_STATUSES = ['COMPLETED'];

/** Records cash the assigned worker received for a booking. Safe to retry. */
export async function confirmCashCollection(
  request: FastifyRequest,
  reply: FastifyReply,
  bookingId: string,
  claimedAmountPaise?: number
) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found', requestId: request.id }
    });
  }

  if (['CANCELLED', 'CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_ADMIN'].includes(booking.status as string)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_BOOKING_STATE', message: 'Cannot confirm cash collection for a cancelled booking.', requestId: request.id }
    });
  }

  const isAdmin = request.user!.role === 'ADMIN' || Boolean((request.user as any).isSuperAdmin);
  const callerProfile = isAdmin
    ? null
    : await prisma.workerProfile.findUnique({ where: { userId: request.user!.userId } });

  if (!isAdmin && !callerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'WORKER_PROFILE_NOT_FOUND', message: 'Worker profile not found for authenticated user.', requestId: request.id }
    });
  }

  // booking.workerId is authoritative: cash is always recorded against the assigned worker
  if (!isAdmin && booking.workerId !== callerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Only the assigned specialist or admin can confirm cash receipt.', requestId: request.id }
    });
  }
  const worker = isAdmin
    ? booking.workerId && await prisma.workerProfile.findUnique({ where: { id: booking.workerId } })
    : callerProfile;
  if (!worker) {
    return reply.status(409).send({
      success: false,
      error: { code: 'WORKER_NOT_ASSIGNED', message: 'This booking has no assigned worker.', requestId: request.id }
    });
  }

  if (!CASH_COLLECTIBLE_STATUSES.includes(booking.status as string)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_BOOKING_STATE', message: 'Cash can be confirmed only after the job is completed.', requestId: request.id }
    });
  }

  // Security Check 2: the whole bill must be collected; nobody can under- or over-report it
  const settled = await prisma.cashCollection.findUnique({ where: { bookingId } });
  const amountPaise = settled?.status === 'CONFIRMED' ? Number(settled.amountPaise) : await getAmountDuePaise(prisma, booking);
  if (amountPaise <= 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'ALREADY_PAID_ONLINE', message: 'This booking has already been paid online.', requestId: request.id }
    });
  }
  if (claimedAmountPaise !== undefined && claimedAmountPaise !== amountPaise) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'CASH_AMOUNT_MISMATCH',
        message: `Cash collected must equal the amount due of Rs ${(amountPaise / 100).toFixed(2)}.`,
        requestId: request.id
      }
    });
  }

  let outcome: 'CONFIRMED' | 'ALREADY_CONFIRMED' | 'PAID_ONLINE' | 'CHANGED';
  try {
    outcome = await prisma.$transaction(async (tx: any) => {
      // Booking lock first, as in the payment flow, so cash and an online capture cannot both win
      if (typeof tx.$executeRaw === 'function') {
        await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
      }
      await lockWorker(tx, worker.userId);

      const live = await tx.booking.findUnique({ where: { id: bookingId } });
      if (
        !live ||
        live.workerId !== worker.id ||
        !CASH_COLLECTIBLE_STATUSES.includes(live.status as string)
      ) return 'CHANGED';

      const existing = await tx.cashCollection.findUnique({ where: { bookingId } });
      if (existing?.status === 'CONFIRMED') return 'ALREADY_CONFIRMED';
      const dueNow = await getAmountDuePaise(tx, live);
      if (dueNow <= 0) return 'PAID_ONLINE';
      if (dueNow !== amountPaise) return 'CHANGED';

      await tx.cashCollection.upsert({
        where: { bookingId },
        update: { amountPaise, workerId: worker.id, status: 'CONFIRMED', collectedAt: new Date() },
        create: { bookingId, workerId: worker.id, amountPaise, status: 'CONFIRMED' }
      });
      await syncCashInHand(tx, worker);
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: 'WORKER_CONFIRMED_CASH_COLLECTION',
          entityType: 'Booking',
          entityId: bookingId,
          newState: {
            paymentStatus: 'Settled in Cash',
            amountPaise,
            confirmedAt: new Date(),
            confirmedBy: request.user!.userId,
            workerProfileId: worker.id
          }
        }
      });
      return 'CONFIRMED';
    });
  } catch (err: any) {
    request.log?.error({ err, bookingId }, 'Failed to record cash collection');
    return reply.status(500).send({
      success: false,
      error: { code: 'DB_ERROR', message: 'Unable to record the cash collection. Please retry.', requestId: request.id }
    });
  }

  if (outcome === 'PAID_ONLINE') {
    return reply.status(400).send({
      success: false,
      error: { code: 'ALREADY_PAID_ONLINE', message: 'This booking has already been paid online.', requestId: request.id }
    });
  }
  if (outcome === 'CHANGED') {
    return reply.status(409).send({
      success: false,
      error: { code: 'BOOKING_CHANGED', message: 'The booking changed while confirming. Refresh and retry.', requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Cash payment confirmed and recorded.',
    data: {
      bookingId,
      amountPaise,
      status: 'COLLECTED',
      paymentStatus: 'Settled in Cash',
      ...(outcome === 'ALREADY_CONFIRMED' ? { alreadyConfirmed: true } : {})
    }
  });
}
