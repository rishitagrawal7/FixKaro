import { isPushConfigured } from './push.service.js';
import { CLEARED_JOB_CODES } from './service-otp.service.js';
import { Prisma, PrismaClient, BookingStatus, VerificationStatus } from '@prisma/client';
import { applyBookingTransition, notifyBookingStatus, transitionBookingStatus } from './booking-state.service.js';
import { checkWorkerLocationEligibility, WorkerAreaContext } from './location-distance.service.js';
import { claimedJobIds, sendFcmNotificationToWorker, workerCashLimitPaise } from '../controllers/worker.controller.js';
import { getCashInHandPaise, getPendingCashPaise } from './worker-balance.service.js';

const HOUR_MS = 60 * 60 * 1000;

/**
 * Which of a professional's active jobs make them busy for this one: a job at an overlapping time
 * (with `bufferMs` for travel), and for a job starting soon, one they are still travelling to or doing.
 */
export function busyForBooking(
  booking: { scheduledStartTime?: Date | null; scheduledEndTime?: Date | null },
  bufferMs = 0
): Prisma.BookingWhereInput {
  const { scheduledStartTime: start, scheduledEndTime: end } = booking;
  if (!start || !end) return {};
  const from = new Date(start.getTime() - bufferMs);
  const to = new Date(end.getTime() + bufferMs);
  // With travel time, a gap of exactly the buffer clashes (as accept treats it); without, back to back is free
  const overlap = bufferMs > 0
    ? { scheduledStartTime: { lte: to }, scheduledEndTime: { gte: from } }
    : { scheduledStartTime: { lt: to }, scheduledEndTime: { gt: from } };
  if (start.getTime() > Date.now() + 3 * HOUR_MS) return overlap;
  return {
    OR: [
      overlap,
      {
        status: { in: [BookingStatus.WORKER_EN_ROUTE, BookingStatus.WORK_IN_PROGRESS] },
        scheduledStartTime: { gt: new Date(Date.now() - 24 * HOUR_MS), lt: end }
      }
    ]
  };
}

export interface MatchedWorkerCandidate {
  id: string;
  userId: string;
  fullName: string;
  ratingAvg: number;
  totalJobs: number;
  city?: string | null;
  pincode?: string | null;
  distanceKm?: number | null;
  selectedServices: string[];
}

export interface DispatchResult {
  success: boolean;
  matched: boolean;
  reason?: string;
  assignedWorker?: MatchedWorkerCandidate;
  booking?: any;
}

/** Booking fields the job-matching rule reads. */
type MatchableBooking = {
  address?: { pincode: string; latitude?: number | null; longitude?: number | null; [key: string]: any } | null;
  bookingItems?: Array<{ serviceId?: string | null; service?: { title?: string | null; categoryId?: string | null; category?: { id?: string; name?: string | null; slug?: string | null } | null } | null }>;
};

/**
 * What the worker app's sign-up form calls each trade, by category slug. Its "Plumber" is our
 * "plumbing", so without this a plumber was never offered a plumbing job.
 */
export const TRADE_NAMES: Record<string, string[]> = {
  electrical: ['Electrician', 'electrician'],
  plumbing: ['Plumber', 'plumber'],
  ac: ['AC Repair', 'ac_repair'],
  appliance: ['Appliance Repair', 'appliance_repair'],
  carpentry: ['Carpenter', 'carpenter'],
  painting: ['Painter', 'painter'],
  cleaning: ['Cleaning', 'cleaning'],
  pest: ['Pest Control', 'pest_control'],
  tutor: ['Home Tutor', 'home_tutor']
};

const asWords = (text: string) => text.toLowerCase().replace(/[^\p{L}\p{M}\p{N}]+/gu, ' ').trim();

/** Whole words only: as plain text "ac" is inside "washing machine" and inside many ids. */
const sharesWords = (a: string, b: string) => a !== '' && b !== '' && (` ${a} `.includes(` ${b} `) || ` ${b} `.includes(` ${a} `));

/**
 * Whether a worker may do this job: one of their skills matches a booked service (when they list any),
 * and the address is in one of their service areas or close enough. Used for dispatch, the job list and accepting.
 */
export async function checkWorkerFitsBooking(
  prisma: PrismaClient,
  worker: { userId: string; selectedServices?: string[] | null },
  booking: MatchableBooking,
  preloaded?: WorkerAreaContext
): Promise<{ fits: boolean; distanceKm: number | null; reason?: 'SKILL_MISMATCH' | 'OUT_OF_AREA' }> {
  const requiredCategories: string[] = [];
  const requiredTitles: string[] = [];
  const requiredServiceIds: string[] = [];
  for (const item of booking.bookingItems ?? []) {
    if (item.serviceId) requiredServiceIds.push(item.serviceId.toLowerCase());
    if (item.service?.title) requiredTitles.push(asWords(item.service.title));
    if (item.service?.category?.name) requiredCategories.push(asWords(item.service.category.name));
    if (item.service?.category?.slug) {
      requiredCategories.push(asWords(item.service.category.slug));
      requiredCategories.push(...(TRADE_NAMES[item.service.category.slug.toLowerCase()] ?? []).map(asWords));
    }
    // Skills are stored as category ids by the worker app
    const categoryId = item.service?.categoryId ?? item.service?.category?.id;
    if (categoryId) requiredServiceIds.push(categoryId.toLowerCase());
  }

  const skills = (worker.selectedServices ?? []).map((s) => s.toLowerCase());
  if (skills.length > 0 && (requiredCategories.length > 0 || requiredTitles.length > 0)) {
    const hasMatchingSkill = skills.some((skill) =>
      requiredServiceIds.includes(skill) ||
      requiredCategories.some((cat) => sharesWords(cat, asWords(skill))) ||
      requiredTitles.includes(asWords(skill))
    );
    if (!hasMatchingSkill) return { fits: false, distanceKm: null, reason: 'SKILL_MISMATCH' };
  }

  if (!booking.address) return { fits: true, distanceKm: null };
  const location = await checkWorkerLocationEligibility(prisma, worker.userId, booking.address as any, preloaded);
  return location.eligible
    ? { fits: true, distanceKm: location.distanceKm }
    : { fits: false, distanceKm: null, reason: 'OUT_OF_AREA' };
}

/**
 * Task 1: Server-side Worker Matching
 * Matches verified, online workers suitable for a dispatchable booking based on service compatibility,
 * service-area eligibility, distance, availability, and busy-state.
 */
export async function findEligibleWorkersForBooking(
  prisma: PrismaClient,
  bookingId: string
): Promise<MatchedWorkerCandidate[]> {
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId },
    include: {
      address: true,
      bookingItems: {
        include: {
          service: {
            include: { category: true }
          }
        }
      }
    }
  });

  if (!booking) {
    return [];
  }

  // 1. Query online, verified workers
  const onlineVerifiedWorkers = await prisma.workerProfile.findMany({
    where: {
      isOnline: true,
      verificationStatus: VerificationStatus.VERIFIED,
      accountStatus: 'ACTIVE'
    }
  });

  if (onlineVerifiedWorkers.length === 0) {
    return [];
  }

  // 2. Identify busy workers who have an active job at this time (the same overlap rule as admin assign)
  const activeBookings = await prisma.booking.findMany({
    where: {
      id: { not: bookingId },
      AND: [busyForBooking(booking, HOUR_MS)],
      status: {
        in: [
          BookingStatus.ASSIGNED,
          BookingStatus.WORKER_EN_ROUTE,
          BookingStatus.WORK_IN_PROGRESS
        ]
      }
    }
  });

  // Find busy worker user IDs from audit logs of active bookings
  // booking.workerId is authoritative; audit logs cover only bookings that lack it
  const busyWorkerUserIds = new Set<string>();
  const busyWorkerProfileIds = new Set(activeBookings.map(b => b.workerId).filter(Boolean));
  const activeBookingIds = activeBookings.filter(b => !b.workerId).map(b => b.id);
  if (activeBookingIds.length > 0) {
    const assignmentLogs = await prisma.auditLog.findMany({
      where: {
        entityId: { in: activeBookingIds },
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED'] }
      }
    });
    for (const log of assignmentLogs) {
      if (log.actorId) {
        busyWorkerUserIds.add(log.actorId);
      }
      const newState = log.newState as any;
      if (newState?.workerUserId) {
        busyWorkerUserIds.add(newState.workerUserId);
      }
    }
  }

  // 3. Filter candidates by skills and location / service-area eligibility
  const eligibleCandidates: MatchedWorkerCandidate[] = [];

  for (const worker of onlineVerifiedWorkers) {
    // Skip busy workers
    if (busyWorkerUserIds.has(worker.userId) || busyWorkerProfileIds.has(worker.id)) {
      continue;
    }

    const eligibility = await checkWorkerFitsBooking(prisma, worker, booking);
    if (!eligibility.fits) {
      continue;
    }
    const distanceKm = eligibility.distanceKm;

    eligibleCandidates.push({
      id: worker.id,
      userId: worker.userId,
      fullName: worker.fullName,
      ratingAvg: Number(worker.ratingAvg),
      totalJobs: worker.totalJobs,
      city: worker.city,
      pincode: worker.pincode,
      distanceKm,
      selectedServices: worker.selectedServices
    });
  }

  // 4. Rank candidates (Highest rating first, closer distance second, lowest job load third)
  eligibleCandidates.sort((a, b) => {
    if (b.ratingAvg !== a.ratingAvg) {
      return b.ratingAvg - a.ratingAvg;
    }
    if (a.distanceKm != null && b.distanceKm != null && a.distanceKm !== b.distanceKm) {
      return a.distanceKm - b.distanceKm;
    }
    return a.totalJobs - b.totalJobs;
  });

  return eligibleCandidates;
}

/**
 * Task 2, 3 & 4: Job Dispatch, Candidate Selection & Assignment Persistence
 * Takes a dispatchable booking, selects the top-ranked candidate, and atomically assigns the job.
 * If no worker is available, preserves the booking safely in ASSIGNING_WORKER state.
 */
export async function dispatchBookingToCandidate(
  prisma: PrismaClient,
  bookingId: string
): Promise<DispatchResult> {
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return {
      success: false,
      matched: false,
      reason: 'BOOKING_NOT_FOUND'
    };
  }

  if (booking.status !== BookingStatus.CONFIRMED && booking.status !== BookingStatus.ASSIGNING_WORKER) {
    return {
      success: false,
      matched: false,
      reason: `INVALID_BOOKING_STATUS_${booking.status}`
    };
  }

  const eligibleWorkers = await findEligibleWorkersForBooking(prisma, bookingId);

  // Task 4: Dispatch Failure / No Match Handling
  if (eligibleWorkers.length === 0) {
    if (booking.status === BookingStatus.CONFIRMED) {
      try {
        await transitionBookingStatus(
          prisma,
          bookingId,
          BookingStatus.ASSIGNING_WORKER,
          undefined,
          'Auto-dispatch: Awaiting eligible worker match'
        );
      } catch (_) {
        // Safe no-op if transition is idempotent
      }
    }
    return {
      success: true,
      matched: false,
      reason: 'NO_ELIGIBLE_WORKERS_AVAILABLE'
    };
  }

  // Task 2 & 3: Select top candidate & persist assignment atomically
  // A job still to be paid in cash is not offered to someone at their cash-hold limit (accept refuses it too):
  // checked best first, so only the professionals actually considered are looked up
  const topCandidate = await firstUnderCashLimit(prisma, bookingId, eligibleWorkers);
  if (!topCandidate) {
    return { success: true, matched: false, reason: 'NO_ELIGIBLE_WORKERS_AVAILABLE' };
  }

  const result = await prisma.$transaction(async (tx) => {
    // Lock first, so a claim made at the same moment is seen and never overwritten
    if (typeof (tx as any).$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    }
    // Re-check current booking status inside transaction
    const currentBooking = await tx.booking.findUnique({
      where: { id: bookingId }
    });

    if (!currentBooking || currentBooking.workerId || (currentBooking.status !== BookingStatus.CONFIRMED && currentBooking.status !== BookingStatus.ASSIGNING_WORKER)) {
      return {
        success: false,
        matched: false,
        reason: 'BOOKING_STATE_CHANGED_CONCURRENTLY'
      };
    }

    const assignedBooking = await transitionBookingStatus(
      tx as any,
      bookingId,
      BookingStatus.ASSIGNED,
      topCandidate.userId,
      'SERVER_DISPATCH_ASSIGNMENT'
    );
    await tx.booking.update({
      where: { id: bookingId },
      data: { workerId: topCandidate.id, ...CLEARED_JOB_CODES }
    });

    await tx.auditLog.create({
      data: {
        actorId: topCandidate.userId,
        action: 'WORKER_DISPATCH_ASSIGNED',
        entityType: 'Booking',
        entityId: bookingId,
        newState: {
          workerProfileId: topCandidate.id,
          workerUserId: topCandidate.userId,
          status: BookingStatus.ASSIGNED
        }
      }
    });

    return {
      success: true,
      matched: true,
      transitioned: assignedBooking,
      assignedWorker: topCandidate,
      booking: {
        id: assignedBooking.id,
        bookingReference: assignedBooking.bookingReference,
        status: assignedBooking.status
      }
    };
  });

  if (result.success && result.matched && result.assignedWorker && result.booking) {
    if (result.transitioned) void notifyBookingStatus(prisma, result.transitioned, bookingId, BookingStatus.ASSIGNED);
    sendFcmNotificationToWorker(result.assignedWorker.userId, {
      title: 'New Service Job Assigned! 🛠️',
      body: `Booking #${result.booking.bookingReference} has been assigned to you. Tap to review.`,
      data: {
        type: 'JOB_ASSIGNED',
        bookingId: result.booking.id,
        bookingReference: result.booking.bookingReference
      }
    }).catch(() => {});
  }

  return result;
}

async function firstUnderCashLimit(prisma: PrismaClient, bookingId: string, candidates: MatchedWorkerCandidate[]) {
  if (!prisma.cashCollection || !prisma.cashSettlement
    || (await prisma.payment.findFirst({ where: { bookingId, status: 'CAPTURED' }, select: { id: true } }))) {
    return candidates[0];
  }
  const limitPaise = await workerCashLimitPaise(prisma);
  for (const candidate of candidates) {
    if ((await getCashInHandPaise(prisma, candidate)) + (await getPendingCashPaise(prisma, candidate)) < limitPaise) return candidate;
  }
  return undefined;
}

/** True when the booking's latest assignment is an automatic offer the worker has not accepted. */
export async function isUnacceptedOffer(
  db: PrismaClient | Prisma.TransactionClient,
  bookingId: string
): Promise<boolean> {
  const lastAssignment = await db.auditLog.findFirst({
    where: {
      entityId: bookingId,
      action: {
        in: [
          'WORKER_ACCEPTED_JOB',
          'ADMIN_WORKER_ASSIGNED',
          'ADMIN_WORKER_REASSIGNED',
          // The founder's reassignment from Bookings Center: the offer timer must not undo it
          'BOOKING_WORKER_REASSIGNED',
          'WORKER_DISPATCH_ASSIGNED',
          'WORKER_REASSIGNED'
        ]
      }
    },
    orderBy: { createdAt: 'desc' }
  });
  return ['WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'].includes(lastAssignment?.action ?? '');
}

/**
 * Task: Smart Worker Reassignment
 * Automatically finds the next eligible candidate excluding workers who already declined or were tried.
 */
export async function reassignBookingToNextCandidate(
  prisma: PrismaClient,
  bookingId: string,
  reassignmentReason: string = 'AUTOMATIC_REASSIGNMENT'
): Promise<DispatchResult> {
  const booking = await prisma.booking.findUnique({
    where: { id: bookingId }
  });

  if (!booking) {
    return {
      success: false,
      matched: false,
      reason: 'BOOKING_NOT_FOUND'
    };
  }

  // Find all previously attempted/declined workers for this booking
  const attemptedWorkerUserIds = new Set<string>();
  // By profile: admin assignments and released offers name the worker that way
  const attemptedProfileIds = new Set<string>(booking.workerId ? [booking.workerId] : []);
  if ((prisma as any).auditLog) {
    const logs = await prisma.auditLog.findMany({
      where: {
        entityId: bookingId,
        action: {
          in: [
            'WORKER_DECLINED_JOB',
            'WORKER_DISPATCH_ASSIGNED',
            'WORKER_REASSIGNED',
            'WORKER_ACCEPTED_JOB',
            'ADMIN_WORKER_ASSIGNED',
            'ADMIN_WORKER_REASSIGNED',
            'BOOKING_WORKER_REASSIGNED',
            'DISPATCH_OFFER_RELEASED'
          ]
        }
      }
    });

    for (const log of logs) {
      if (log.actorId) attemptedWorkerUserIds.add(log.actorId);
      const newState = log.newState as any;
      if (newState?.workerUserId) attemptedWorkerUserIds.add(newState.workerUserId);
      for (const id of [newState?.workerProfileId, newState?.workerId, newState?.previousWorkerProfileId]) {
        if (id) attemptedProfileIds.add(id);
      }
    }
  }

  // Discover eligible workers
  const eligibleWorkers = await findEligibleWorkersForBooking(prisma, bookingId);

  // Exclude previously attempted workers
  const nextCandidates = eligibleWorkers.filter(w => !attemptedWorkerUserIds.has(w.userId) && !attemptedProfileIds.has(w.id));

  const runInTx = <T>(fn: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> =>
    '$transaction' in prisma ? prisma.$transaction(fn) : fn(prisma as Prisma.TransactionClient);

  // Locks the booking and returns false if it was claimed, moved or accepted while we searched
  const lockAndCheckUnchanged = async (tx: Prisma.TransactionClient): Promise<boolean> => {
    if (typeof tx.$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    }
    const current = await tx.booking.findUnique({ where: { id: bookingId } });
    if (!current || current.status !== booking.status || current.workerId !== booking.workerId) return false;
    if (reassignmentReason === 'ASSIGNMENT_TIMEOUT' && current.status === BookingStatus.ASSIGNED) {
      return isUnacceptedOffer(tx, bookingId);
    }
    return true;
  };

  // The same cash-hold rule as a first offer
  const nextCandidate = nextCandidates.length ? await firstUnderCashLimit(prisma as PrismaClient, bookingId, nextCandidates) : undefined;

  if (!nextCandidate) {
    // If no more candidates, release the booking back to the queue
    try {
      const released = await runInTx(async (tx) => {
        const releasable: BookingStatus[] = [BookingStatus.ASSIGNED, BookingStatus.WORKER_EN_ROUTE];
        if (!releasable.includes(booking.status) || !(await lockAndCheckUnchanged(tx))) return null;
        const updated = await applyBookingTransition(
          tx,
          bookingId,
          BookingStatus.ASSIGNING_WORKER,
          undefined,
          'Auto-reassignment: No additional eligible candidates available'
        );
        await tx.booking.update({ where: { id: bookingId }, data: { workerId: null, ...CLEARED_JOB_CODES } });
        // Records that the offer was taken back, so the earlier assignment record grants nothing
        await tx.auditLog.create({
          data: {
            action: 'DISPATCH_OFFER_RELEASED',
            entityType: 'Booking',
            entityId: bookingId,
            newState: { previousWorkerProfileId: booking.workerId ?? null, status: BookingStatus.ASSIGNING_WORKER }
          }
        });
        return updated;
      });
      if (released) {
        claimedJobIds.delete(bookingId);
        await notifyBookingStatus(prisma, released, bookingId, BookingStatus.ASSIGNING_WORKER);
      }
    } catch (_) {}

    return {
      success: true,
      matched: false,
      reason: 'NO_ELIGIBLE_WORKERS_REMAINING'
    };
  }

  // Status, worker and audit trail change together, so a job is never ASSIGNED to nobody
  const assignedBooking = await runInTx(async (tx) => {
    if (!(await lockAndCheckUnchanged(tx))) return null;

    // A worker already en route who did not turn up: release first, then assign the next
    if (booking.status === BookingStatus.WORKER_EN_ROUTE) {
      await applyBookingTransition(tx, bookingId, BookingStatus.ASSIGNING_WORKER, undefined, `RELEASED_${reassignmentReason}`);
    }
    const updated = await applyBookingTransition(
      tx,
      bookingId,
      BookingStatus.ASSIGNED,
      nextCandidate.userId,
      `REASSIGNMENT_${reassignmentReason}`
    );
    await tx.booking.update({ where: { id: bookingId }, data: { workerId: nextCandidate.id, ...CLEARED_JOB_CODES } });
    await tx.auditLog.create({
      data: {
        action: 'WORKER_REASSIGNED',
        entityType: 'Booking',
        entityId: bookingId,
        actorId: nextCandidate.userId || null,
        newState: {
          workerProfileId: nextCandidate.id,
          workerUserId: nextCandidate.userId,
          status: BookingStatus.ASSIGNED,
          reason: reassignmentReason
        }
      }
    });
    return updated;
  });

  if (!assignedBooking) {
    return { success: false, matched: false, reason: 'BOOKING_STATE_CHANGED_CONCURRENTLY' };
  }

  await notifyBookingStatus(prisma, assignedBooking, bookingId, BookingStatus.ASSIGNED);

  if (nextCandidate?.userId && assignedBooking) {
    sendFcmNotificationToWorker(nextCandidate.userId, {
      title: 'Priority Service Job Assigned! ⚡',
      body: `Booking #${assignedBooking.bookingReference} is now assigned to you. Tap to view.`,
      data: {
        type: 'JOB_ASSIGNED',
        bookingId: assignedBooking.id,
        bookingReference: assignedBooking.bookingReference
      }
    }).catch(() => {});
  }

  return {
    success: true,
    matched: true,
    assignedWorker: nextCandidate,
    booking: {
      id: assignedBooking.id,
      bookingReference: assignedBooking.bookingReference,
      status: assignedBooking.status
    }
  };
}

/**
 * Tells free, suitable workers that a confirmed booking is waiting to be claimed.
 * Best effort: never throws and does nothing when push is off.
 */
export async function notifyEligibleWorkers(prisma: PrismaClient, bookingId: string): Promise<void> {
  if (!isPushConfigured()) return;
  try {
    const workers = (await findEligibleWorkersForBooking(prisma, bookingId)).slice(0, 20);
    await Promise.all(
      workers.map((worker) =>
        sendFcmNotificationToWorker(worker.userId, {
          title: 'New job available',
          body: 'A new job near you is waiting. Tap to view and accept.',
          data: { type: 'NEW_TASK', bookingId }
        })
      )
    );
  } catch {
    // A failed alert must not affect the booking
  }
}
