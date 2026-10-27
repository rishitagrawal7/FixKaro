import { FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';
import { getPlatformControls } from '../services/platform-control.service.js';

// ─── ADMIN: GET /api/v1/admin/cash-collection/summary ───────────────────────
export async function adminGetCashCollectionSummaryHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = (request as any).server?.prisma || (request as any).prisma;

  try {
    const controls = await getPlatformControls(prisma);
    const riskLimitPaise = Number(controls.cashInHandRiskLimitPaise || 500000);

    // Aggregate collected and settled
    const [collections, settlements] = await Promise.all([
      prisma.cashCollection.findMany({ select: { workerId: true, amountPaise: true } }),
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
      prisma.cashCollection.findMany(),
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
            newState: { ...settlement, reason },
            reason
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
  try {
    await prisma.cashCollection.upsert({
      where: { bookingId },
      update: { amountPaise, workerId },
      create: {
        bookingId,
        workerId,
        amountPaise
      }
    });
  } catch (_) {}
}
