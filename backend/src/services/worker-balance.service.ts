import { PaymentStatus, Prisma, PrismaClient } from '@prisma/client';

type Db = PrismaClient | Prisma.TransactionClient;
type WorkerRef = { id: string; userId: string };

const sumPaise = (rows: Array<{ amountPaise: bigint | number }>): number =>
  rows.reduce((total, row) => total + Number(row.amountPaise), 0);

/**
 * Cash is recorded against WorkerProfile.id. Rows written by older versions may carry
 * the User.id instead, so reads accept both.
 */
export const workerCashIds = (worker: WorkerRef): string[] => [worker.id, worker.userId];

/** Confirmed cash the worker has not yet handed over. */
export async function getCashInHandPaise(db: Db, worker: WorkerRef): Promise<number> {
  const workerId = { in: workerCashIds(worker) };
  const collected = await db.cashCollection.findMany({ where: { workerId, status: 'CONFIRMED' } });
  const settled = await db.cashSettlement.findMany({ where: { workerId, voidedAt: null } });
  return Math.max(0, sumPaise(collected) - sumPaise(settled));
}

/** Serializes cash and payout changes for one worker. Call inside a transaction. */
export async function lockWorker(tx: Prisma.TransactionClient, workerUserId: string): Promise<void> {
  if (typeof tx.$executeRaw === 'function') {
    await tx.$executeRaw`SELECT id FROM worker_profiles WHERE user_id = ${workerUserId}::uuid FOR UPDATE`;
  }
}

/** Recomputes the denormalized WorkerProfile.cashInHandPaise from the cash records. */
export async function syncCashInHand(tx: Prisma.TransactionClient, worker: WorkerRef): Promise<void> {
  const cashInHandPaise = BigInt(await getCashInHandPaise(tx, worker));
  await tx.workerProfile.update({ where: { id: worker.id }, data: { cashInHandPaise } });
}

/** Reported but unconfirmed cash. A customer's request only counts once the job is done. */
export async function getPendingCashPaise(db: Db, worker: WorkerRef): Promise<number> {
  const pending = await db.cashCollection.findMany({
    where: { workerId: { in: workerCashIds(worker) }, status: 'PENDING_CONFIRMATION' }
  });
  if (pending.length === 0) return 0;
  const completed = await db.booking.findMany({
    where: { id: { in: pending.map((p) => p.bookingId) }, status: 'COMPLETED' },
    select: { id: true }
  });
  const completedIds = new Set(completed.map((b) => b.id));
  return sumPaise(pending.filter((p) => completedIds.has(p.bookingId)));
}

/**
 * Payment states that mean the job was paid online, so no cash is due. REFUNDED counts:
 * a refund must not turn into a demand for cash.
 */
export const PAID_ONLINE_STATUSES: PaymentStatus[] = ['CAPTURED', 'AUTHORIZED', 'REFUNDED'];

/** What the customer still owes: the bill (which extra work can raise) less online payments. */
export async function getAmountDuePaise(db: any, booking: { id: string; totalPaise: bigint | number }): Promise<number> {
  const payments: Array<{ amountPaise: bigint }> = await db.payment.findMany({
    where: { bookingId: booking.id, status: { in: PAID_ONLINE_STATUSES } }
  });
  return Math.max(0, Number(booking.totalPaise) - sumPaise(payments));
}

/** Once cash is confirmed the bill is closed: its total must not change. */
export async function isCashConfirmed(db: any, bookingId: string): Promise<boolean> {
  if (typeof db?.cashCollection?.findUnique !== 'function') return false;
  const cash = await db.cashCollection.findUnique({ where: { bookingId } });
  return cash?.status === 'CONFIRMED';
}

/**
 * Marks an unpaid job's total as cash owed by the worker who completed it. It stays
 * PENDING_CONFIRMATION until they confirm receipt, but already reduces what they can withdraw.
 * Returns whether the job's cash is now tracked.
 */
export async function recordCashDueOnCompletion(
  tx: Prisma.TransactionClient,
  bookingId: string,
  workerProfileId: string
): Promise<boolean> {
  if (typeof (tx as any).cashCollection?.findUnique !== 'function') return false;
  const booking = await tx.booking.findUnique({ where: { id: bookingId } });
  if (!booking || typeof (tx as any).payment?.findMany !== 'function') return false;
  const amountPaise = await getAmountDuePaise(tx, booking);
  if (amountPaise <= 0) return false;
  const existing = await tx.cashCollection.findUnique({ where: { bookingId } });
  if (!existing) {
    await tx.cashCollection.create({
      data: { bookingId, workerId: workerProfileId, amountPaise, status: 'PENDING_CONFIRMATION' }
    });
  } else if (existing.status !== 'CONFIRMED') {
    // The worker or the bill may have changed since the customer reported it or paid online
    await tx.cashCollection.update({
      where: { bookingId },
      data: { workerId: workerProfileId, amountPaise, status: 'PENDING_CONFIRMATION' }
    });
  }
  return true;
}

/** A payout's `providerReference` starts with this while it sits in an admin payout batch. */
export const PAYOUT_BATCH_PREFIX = 'PAY-BATCH-';

/** Whether a batch is about to pay this payout, so settling it by hand as well would pay or free it twice. */
export const isInPayoutBatch = (payout: { status: string; providerReference?: string | null }) =>
  payout.status === 'PROCESSING' && Boolean(payout.providerReference?.startsWith(PAYOUT_BATCH_PREFIX));

/** An open HIGH-priority ticket about a worker pauses their withdrawals; resolving or closing it resumes them. */
export const PAYOUT_HOLD_TICKET: Prisma.WorkerSupportTicketWhereInput = { status: { in: ['OPEN', 'IN_PROGRESS'] }, priority: 'HIGH' };

export const isPayoutHoldTicket = (ticket: { status: string; priority: string }) =>
  ticket.priority === 'HIGH' && ['OPEN', 'IN_PROGRESS'].includes(ticket.status);

/**
 * Puts a ticket's pause, or the end of one, in the audit log so it is never silent. `before` is the
 * ticket as it was (absent when new). Another open ticket keeps the pause going, so nothing is lifted.
 */
export async function auditPayoutHold(
  db: any,
  ticket: { id: string; workerId: string; subject: string; status: string; priority: string },
  before: { status: string; priority: string } | null,
  actorId: string
) {
  const was = Boolean(before && isPayoutHoldTicket(before));
  const is = isPayoutHoldTicket(ticket);
  if (was === is || typeof db?.auditLog?.create !== 'function') return;
  const stillHeld = !is && typeof db.workerSupportTicket?.count === 'function'
    && await db.workerSupportTicket.count({ where: { workerId: ticket.workerId, id: { not: ticket.id }, ...PAYOUT_HOLD_TICKET } }) > 0;
  if (stillHeld) return;
  await db.auditLog.create({
    data: {
      actorId, action: is ? 'WORKER_PAYOUT_PAUSED_BY_TICKET' : 'WORKER_PAYOUT_RESUMED', entityType: 'WorkerSupportTicket', entityId: ticket.id,
      newState: { workerUserId: ticket.workerId, subject: ticket.subject, status: ticket.status }
    }
  });
}

export interface WorkerBalance {
  totalEarnedPaise: number;
  totalWithdrawnPaise: number;
  pendingPayoutPaise: number;
  /** Cash the worker holds or still owes, which is recovered before any payout. */
  cashHeldPaise: number;
  availableBalancePaise: number;
}

/**
 * Withdrawable balance = earnings - payouts - cash held - cash already adjusted against payouts.
 * `fallbackPayouts` is used only where the payout table is unavailable (tests).
 */
export async function getWorkerBalance(
  db: Db,
  workerUserId: string,
  fallbackPayouts: Array<{ status: string; amountPaise: number }> = []
): Promise<WorkerBalance> {
  const credits = typeof (db as any).financialLedger?.findMany === 'function'
    ? await db.financialLedger.findMany({
        where: {
          booking: { assignedWorker: { userId: workerUserId } },
          accountType: { in: ['WORKER_EARNING', 'REFERRAL_REWARD'] },
          entryType: 'CREDIT',
          // Extra work on a job that was then cancelled was never paid for
          AND: [{ OR: [
            { booking: { status: { not: 'CANCELLED' } } },
            { description: null },
            { NOT: { description: { contains: '[quote:' } } }
          ] }]
        }
      })
    : [];
  const payouts: Array<{ status: string; amountPaise: bigint | number }> =
    typeof (db as any).workerPayout?.findMany === 'function'
      ? await db.workerPayout.findMany({ where: { workerId: workerUserId } })
      : fallbackPayouts;

  let cashHeldPaise = 0;
  let adjustedPaise = 0;
  if (typeof (db as any).cashCollection?.findMany === 'function') {
    const worker = await db.workerProfile.findUnique({ where: { userId: workerUserId } });
    if (worker) {
      const workerId = { in: workerCashIds(worker) };
      const adjusted = await db.cashSettlement.findMany({
        where: { workerId, voidedAt: null, method: 'ADJUSTED_AGAINST_PAYOUT' }
      });
      cashHeldPaise = (await getCashInHandPaise(db, worker)) + (await getPendingCashPaise(db, worker));
      adjustedPaise = sumPaise(adjusted);
    }
  }

  const totalEarnedPaise = sumPaise(credits);
  const totalWithdrawnPaise = sumPaise(payouts.filter((p) => p.status === 'PAID'));
  const pendingPayoutPaise = sumPaise(payouts.filter((p) => p.status === 'REQUESTED' || p.status === 'PROCESSING'));
  return {
    totalEarnedPaise,
    totalWithdrawnPaise,
    pendingPayoutPaise,
    cashHeldPaise,
    availableBalancePaise: Math.max(
      0,
      totalEarnedPaise - totalWithdrawnPaise - pendingPayoutPaise - cashHeldPaise - adjustedPaise
    )
  };
}
