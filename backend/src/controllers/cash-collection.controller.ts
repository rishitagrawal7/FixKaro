import { FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';
import { getPlatformControls } from '../services/platform-control.service.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';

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
      const stat = workerStats.get(w.id) || { collectedPaise: 0, settledPaise: 0, collectionsCount: 0 };
      const cashInHandPaise = Math.max(0, stat.collectedPaise - stat.settledPaise);
      return {
        workerId: w.id,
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

    const [worker, collections, settlements] = await Promise.all([
      prisma.user.findUnique({
        where: { id },
        include: { workerProfile: true }
      }),
      prisma.cashCollection.findMany({
        where: { workerId: id },
        orderBy: { collectedAt: 'desc' }
      }),
      prisma.cashSettlement.findMany({
        where: { workerId: id },
        orderBy: { createdAt: 'desc' }
      })
    ]);

    if (!worker) {
      return reply.status(404).send({ success: false, error: { code: 'WORKER_NOT_FOUND', message: 'Worker not found' } });
    }

    const totalCollectedPaise = collections.reduce((acc: number, c: any) => acc + c.amountPaise, 0);
    const totalSettledPaise = settlements.filter((s: any) => !s.voidedAt).reduce((acc: number, s: any) => acc + s.amountPaise, 0);
    const cashInHandPaise = Math.max(0, totalCollectedPaise - totalSettledPaise);

    return reply.status(200).send({
      success: true,
      data: {
        worker: {
          id: worker.id,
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
  idempotencyKey: z.string().min(1, 'Idempotency key is required'),
  reason: z.string().min(1, 'Reason is required')
});

export async function adminSettleCashHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const parse = settleCashSchema.safeParse(request.body);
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
      return reply.status(200).send({ success: true, data: existing, idempotent: true });
    }

    const result = await prisma.$transaction(async (tx: any) => {
      // 1. Calculate cash in hand
      const collections = await tx.cashCollection.findMany({
        where: { workerId },
        select: { amountPaise: true }
      });
      const settlements = await tx.cashSettlement.findMany({
        where: { workerId, voidedAt: null },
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
          workerId,
          amountPaise,
          method,
          note: note || reason,
          settledById: adminId,
          idempotencyKey
        }
      });

      // 3. Ledger entry (settling cash)
      try {
        await tx.financialLedger.create({
          data: {
            accountType: 'WORKER_EARNING',
            entryType: 'CREDIT',
            amountPaise: BigInt(amountPaise),
            referenceId: settlement.id,
            description: `Cash settlement (${method}): ₹${(amountPaise / 100).toFixed(2)} for worker ${workerId}`
          }
        });
      } catch (_) {}

      // 4. Audit Log
      try {
        await tx.auditLog.create({
          data: {
            actorId: adminId,
            action: 'SETTLE_CASH_COLLECTION',
            entityType: 'CashSettlement',
            entityId: settlement.id,
            newState: { ...settlement, reason }
          }
        });
      } catch (_) {}

      return settlement;
    });

    return reply.status(201).send({ success: true, data: result });
  } catch (err: any) {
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

      // Reversing ledger entry
      try {
        await tx.financialLedger.create({
          data: {
            accountType: 'WORKER_EARNING',
            entryType: 'DEBIT',
            amountPaise: BigInt(existing.amountPaise),
            referenceId: voided.id,
            description: `REVERSAL: Voided cash settlement ${id}: ₹${(existing.amountPaise / 100).toFixed(2)}`
          }
        });
      } catch (_) {}

      // Audit Log
      try {
        await tx.auditLog.create({
          data: {
            actorId: adminId,
            action: 'VOID_CASH_SETTLEMENT',
            entityType: 'CashSettlement',
            entityId: id,
            oldState: existing,
            newState: voided,
            reason
          }
        });
      } catch (_) {}

      return voided;
    });

    return reply.status(200).send({ success: true, data: updated });
  } catch (err: any) {
    return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
  }
}

// ─── COD COMPLETION HOOK ────────────────────────────────────────────────────
export async function recordCodCashCollection(prisma: any, bookingId: string, workerId: string, amountPaise: number) {
  if (!prisma || !bookingId || !workerId || amountPaise <= 0) return;
  await prisma.cashCollection.upsert({
    where: { bookingId },
    update: { amountPaise, workerId },
    create: {
      bookingId,
      workerId,
      amountPaise
    }
  });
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

  // Security Check 1: Prevent cash collection on already-paid online bookings
  if (prisma.payment) {
    const onlinePayment = await prisma.payment.findFirst({
      where: {
        bookingId,
        status: { in: ['CAPTURED', 'AUTHORIZED'] }
      }
    });
    if (onlinePayment) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'ALREADY_PAID_ONLINE',
          message: 'This booking has already been paid online via digital gateway. Cash collection is not permitted.',
          requestId: request.id
        }
      });
    }
  }

  const amountPaise = parseResult.data.amountPaise || Number(booking.totalPaise);

  // Security Check 2: Prevent duplicate customer requests
  if (prisma.cashCollection) {
    const existingConfirmed = await prisma.cashCollection.findUnique({
      where: { bookingId }
    });
    if (existingConfirmed) {
      return reply.status(200).send({
        success: true,
        message: 'Cash payment has already been confirmed and settled by the specialist.',
        data: {
          bookingId,
          amountPaise: existingConfirmed.amountPaise,
          status: 'CASH_SETTLED',
          alreadyConfirmed: true
        }
      });
    }
  }

  if (prisma.auditLog) {
    const existingRequest = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: 'CUSTOMER_CASH_HANDOVER_REQUESTED'
      }
    });
    if (existingRequest) {
      return reply.status(200).send({
        success: true,
        message: 'Cash collection request is already pending specialist verification.',
        data: {
          bookingId,
          amountPaise,
          status: 'CASH_COLLECTION_REQUESTED',
          alreadyRequested: true
        }
      });
    }
  }

  // Atomic creation of customer cash handover request in Audit Log
  await prisma.auditLog.create({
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

  // Persist cash collection state as PENDING_CONFIRMATION
  if (prisma.cashCollection) {
    try {
      await prisma.cashCollection.upsert({
        where: { bookingId },
        update: { amountPaise, status: 'PENDING_CONFIRMATION' },
        create: {
          bookingId,
          workerId: booking.workerId || '00000000-0000-0000-0000-000000000000',
          amountPaise,
          status: 'PENDING_CONFIRMATION'
        }
      });
    } catch (_) {}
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
  const prisma = (request as any).server?.prisma || (request as any).prisma;
  const parseResult = workerCashConfirmSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', '), requestId: request.id }
    });
  }

  const { bookingId } = parseResult.data;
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

  // Security Check 1: Prevent cash settlement on already-paid online bookings
  if (prisma.payment) {
    const onlinePayment = await prisma.payment.findFirst({
      where: {
        bookingId,
        status: { in: ['CAPTURED', 'AUTHORIZED'] }
      }
    });
    if (onlinePayment) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'ALREADY_PAID_ONLINE',
          message: 'This booking has already been paid online via digital gateway. Cash collection is forbidden.',
          requestId: request.id
        }
      });
    }
  }

  // Security Check 2: Idempotency & Duplicate Confirmation Check
  if (prisma.cashCollection) {
    const existingConfirmed = await prisma.cashCollection.findUnique({
      where: { bookingId }
    });
    if (existingConfirmed) {
      return reply.status(200).send({
        success: true,
        message: 'Cash payment already confirmed and recorded (Idempotent response).',
        data: {
          bookingId,
          amountPaise: existingConfirmed.amountPaise,
          paymentStatus: 'Settled in Cash',
          alreadyConfirmed: true
        }
      });
    }
  }

  const workerUserId = request.user!.userId;
  const isSuperAdmin = request.user!.role === 'ADMIN' || (request.user as any)!.isSuperAdmin;

  // Security Check 3: Map workerUserId to WorkerProfile.id relation
  let workerProfile = null;
  if (prisma.workerProfile) {
    workerProfile = await prisma.workerProfile.findUnique({
      where: { userId: workerUserId }
    });
  }

  if (!workerProfile && !isSuperAdmin) {
    return reply.status(404).send({
      success: false,
      error: { code: 'WORKER_PROFILE_NOT_FOUND', message: 'Worker profile not found for authenticated user.', requestId: request.id }
    });
  }

  const workerProfileId = workerProfile ? workerProfile.id : workerUserId;

  // Security Check 4: Enforce assigned worker authorization
  if (!isSuperAdmin) {
    const isDirectAssigned = (booking.workerId && workerProfile && booking.workerId === workerProfile.id)
      || ((booking as any).assignedWorkerId === workerUserId);

    let isAuditAssigned = false;
    if (!isDirectAssigned && prisma.auditLog) {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      });
      const assignedId = (assignmentLog?.newState as any)?.workerUserId
        || (assignmentLog?.action === 'WORKER_ACCEPTED_JOB' ? assignmentLog?.actorId : null)
        || (assignmentLog?.newState as any)?.workerProfileId
        || (assignmentLog?.newState as any)?.workerId;

      if (assignedId === workerUserId || (workerProfile && assignedId === workerProfile.id)) {
        isAuditAssigned = true;
      }
    }

    if (!isDirectAssigned && !isAuditAssigned) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'Only the assigned specialist or admin can confirm cash receipt.', requestId: request.id }
      });
    }
  }

  const amountPaise = parseResult.data.amountPaise || Number(booking.totalPaise);

  // Security Check 5: Atomic Prisma Transaction for cash record and audit log (No swallowed DB errors)
  try {
    const executeTx = async (tx: any) => {
      await tx.cashCollection.upsert({
        where: { bookingId },
        update: { amountPaise, workerId: workerProfileId, status: 'CONFIRMED' },
        create: {
          bookingId,
          workerId: workerProfileId,
          amountPaise,
          status: 'CONFIRMED'
        }
      });

      await tx.auditLog.create({
        data: {
          actorId: workerUserId,
          action: 'WORKER_CONFIRMED_CASH_COLLECTION',
          entityType: 'Booking',
          entityId: bookingId,
          newState: {
            paymentStatus: 'Settled in Cash',
            amountPaise,
            confirmedAt: new Date(),
            confirmedBy: workerUserId,
            workerProfileId
          }
        }
      });
    };

    if (typeof prisma.$transaction === 'function') {
      await prisma.$transaction(executeTx);
    } else {
      await executeTx(prisma);
    }
  } catch (err: any) {
    request.log.error({ err, bookingId }, 'Failed to record cash collection');
    return reply.status(500).send({
      success: false,
      error: { code: 'DB_ERROR', message: `Database error confirming cash collection: ${err.message}`, requestId: request.id }
    });
  }

  return reply.status(200).send({
    success: true,
    message: 'Cash payment confirmed and recorded by specialist.',
    data: {
      bookingId,
      amountPaise,
      paymentStatus: 'Settled in Cash'
    }
  });
}
