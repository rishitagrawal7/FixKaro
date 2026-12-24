import { BookingStatus, PrismaClient } from '@prisma/client';
import { transitionBookingStatus } from '../services/booking-state.service.js';
import { reverseCouponForBooking } from '../controllers/coupon.controller.js';
import { dispatchBookingToCandidate, isUnacceptedOffer, reassignBookingToNextCandidate } from '../services/worker-dispatch.service.js';
import { retryPendingFileDeletions } from '../services/account-erasure.service.js';

export const UNPAID_EXPIRY_LOCK_ID = 1001n;
export const ASSIGNMENT_TIMEOUT_LOCK_ID = 1002n;
export const ERASURE_FILES_LOCK_ID = 1003n;

export interface AdvisoryLockResult<T> {
  acquired: boolean;
  result: T | null;
}

/**
 * Executes a scheduled job while holding a PostgreSQL transaction-scoped advisory lock
 * (`pg_try_advisory_xact_lock`). Because the lock is bound to the active DB transaction,
 * it is always acquired and released on the exact same PostgreSQL backend connection and
 * automatically released if the process crashes or rolls back — no in-memory mutex needed.
 */
export async function runWithAdvisoryLock<T>(
  prisma: PrismaClient,
  lockId: bigint,
  job: (tx: PrismaClient) => Promise<T>,
  options?: { timeoutMs?: number }
): Promise<AdvisoryLockResult<T>> {
  const timeoutMs = options?.timeoutMs ?? 30000;
  return prisma.$transaction(
    async (tx) => {
      const rows = await tx.$queryRaw<Array<{ locked: boolean }>>`
        SELECT pg_try_advisory_xact_lock(${lockId}) AS locked
      `;
      const locked = Boolean(rows?.[0]?.locked);
      if (!locked) {
        return { acquired: false, result: null };
      }
      const result = await job(tx as unknown as PrismaClient);
      return { acquired: true, result };
    },
    { maxWait: 5000, timeout: timeoutMs }
  );
}

/**
 * Expires stale CREATED / PENDING_PAYMENT bookings that have an uncaptured online payment
 * attempt older than `UNPAID_EXPIRY_MINUTES` (default 15).
 */
export async function runUnpaidBookingExpiryJob(
  prisma: PrismaClient
): Promise<{ expired: number }> {
  const windowMinutes = Number(process.env.UNPAID_EXPIRY_MINUTES ?? 15);
  const cutoff = new Date(Date.now() - windowMinutes * 60 * 1000);

  const expirableStatuses = [BookingStatus.CREATED, BookingStatus.PENDING_PAYMENT];
  const staleBookings = await prisma.booking.findMany({
    where: {
      status: { in: expirableStatuses },
      createdAt: { lt: cutoff },
    },
    include: { payments: { where: { status: { in: ['CREATED', 'AUTHORIZED'] } } } },
  });

  let expired = 0;
  for (const booking of staleBookings) {
    const hasOnlinePaymentAttempt = booking.payments && booking.payments.length > 0;
    if (!hasOnlinePaymentAttempt) continue;
    try {
      await transitionBookingStatus(
        prisma,
        booking.id,
        BookingStatus.PAYMENT_FAILED,
        undefined,
        'UNPAID_EXPIRED',
        (tx) => reverseCouponForBooking(tx, booking.id)
      );
      expired++;
    } catch {
      // Skip bookings that transitioned concurrently
    }
  }

  return { expired };
}

/**
 * Finds bookings stuck in ASSIGNING_WORKER, or auto-assigned to a worker who has not accepted,
 * past `ASSIGNMENT_TIMEOUT_MINUTES` (default 5) and re-dispatches them to the next eligible
 * candidate. Jobs a worker accepted or an admin assigned are never taken away.
 */
export async function runAssignmentTimeoutJob(
  prisma: PrismaClient
): Promise<{ checked: number; reassigned: number }> {
  const timeoutMinutes = Number(process.env.ASSIGNMENT_TIMEOUT_MINUTES ?? 5);
  const cutoff = new Date(Date.now() - timeoutMinutes * 60 * 1000);

  // Only bookings recently offered to a worker can time out while ASSIGNED. Narrowing here keeps
  // long-lived accepted jobs from filling the batch below.
  const recentOffers = await prisma.auditLog.findMany({
    where: {
      action: { in: ['WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] },
      entityId: { not: null },
      createdAt: { gt: new Date(Date.now() - 24 * 60 * 60 * 1000) },
    },
    select: { entityId: true },
    distinct: ['entityId'],
  });
  const offeredIds = recentOffers.map((o) => o.entityId).filter((id): id is string => Boolean(id));

  // Never hand out a job whose time has long passed; offer unclaimed jobs only close to their slot
  const hour = 60 * 60 * 1000;
  const stillDue = new Date(Date.now() - 2 * hour);
  const offerUntil = new Date(Date.now() + Number(process.env.AUTO_OFFER_WINDOW_HOURS ?? 24) * hour);

  const timedOutBookings = await prisma.booking.findMany({
    where: {
      updatedAt: { lt: cutoff },
      OR: [
        { status: BookingStatus.ASSIGNING_WORKER, scheduledStartTime: { gt: stillDue } },
        { status: BookingStatus.ASSIGNED, id: { in: offeredIds } },
      ],
    },
    select: { id: true, status: true },
    orderBy: { scheduledStartTime: 'asc' },
    take: 50,
  });

  let reassigned = 0;
  for (const b of timedOutBookings) {
    try {
      if (b.status === BookingStatus.ASSIGNED && !(await isUnacceptedOffer(prisma, b.id))) continue;
      const res = await reassignBookingToNextCandidate(prisma, b.id, 'ASSIGNMENT_TIMEOUT');
      if (res.matched) reassigned++;
    } catch {
      // Ignore individual booking errors so remaining bookings still process
    }
  }

  // Pay-after-service bookings nobody has claimed are never otherwise offered (online-paid ones are alerted)
  const unclaimed = await prisma.booking.findMany({
    where: {
      status: BookingStatus.CONFIRMED,
      workerId: null,
      updatedAt: { lt: cutoff },
      scheduledStartTime: { gt: stillDue, lt: offerUntil },
      payments: { none: { status: 'CAPTURED' } },
    },
    select: { id: true },
    orderBy: { scheduledStartTime: 'asc' },
    take: 50,
  });
  for (const b of unclaimed) {
    try {
      await dispatchBookingToCandidate(prisma, b.id);
    } catch {
      // One booking that cannot be offered must not stop the others
    }
  }

  return { checked: timedOutBookings.length, reassigned };
}

export function startScheduledJobs(
  prisma: PrismaClient,
  logger?: { info: (msg: any) => void; warn: (msg: any) => void },
  intervalMs = 60_000
): () => void {
  const runCycle = async () => {
    try {
      const expiry = await runWithAdvisoryLock(prisma, UNPAID_EXPIRY_LOCK_ID, runUnpaidBookingExpiryJob);
      if (expiry.acquired && expiry.result && expiry.result.expired > 0) {
        logger?.info({ msg: 'Unpaid booking expiry job completed', ...expiry.result });
      }
    } catch (err) {
      logger?.warn({ msg: 'Unpaid booking expiry job failed', err });
    }

    try {
      const timeout = await runWithAdvisoryLock(
        prisma,
        ASSIGNMENT_TIMEOUT_LOCK_ID,
        // Lock tx is only a mutex: each booking commits in its own short transaction
        () => runAssignmentTimeoutJob(prisma)
      );
      if (timeout.acquired && timeout.result && timeout.result.reassigned > 0) {
        logger?.info({ msg: 'Assignment timeout job completed', ...timeout.result });
      }
    } catch (err) {
      logger?.warn({ msg: 'Assignment timeout job failed', err });
    }
  };

  const retryErasedFiles = async () => {
    try {
      const files = await runWithAdvisoryLock(prisma, ERASURE_FILES_LOCK_ID, () => retryPendingFileDeletions(prisma), { timeoutMs: 120000 });
      if (files.result?.filesLeft) logger?.warn({ msg: 'Files of deleted accounts are still waiting for storage', ...files.result });
    } catch (err) {
      logger?.warn({ msg: 'Deleted-account file cleanup failed', err });
    }
  };

  const timer = setInterval(async () => {
    await runCycle();
    await retryErasedFiles();
  }, intervalMs);
  timer.unref();
  return () => clearInterval(timer);
}
