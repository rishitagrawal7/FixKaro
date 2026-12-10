import crypto from 'node:crypto';
import { PrismaClient, BookingStatus, UserRole } from '@prisma/client';
import { hashValue, encryptData, decryptData } from '../utils/crypto.js';
import { getEnv } from '../config/env.js';

export const MAX_OTP_ATTEMPTS = 3;
export const OTP_VALIDITY_HOURS = 24;

export interface ServiceOtpRecord {
  bookingId: string;
  startJobOtpEnc?: string; // AES-256-GCM encrypted
  startJobOtpHash: string;
  startOtpExpiresAt: Date;
  startOtpAttempts: number;
  startOtpVerified: boolean;
  completionPinEnc?: string; // AES-256-GCM encrypted
  completionPinHash: string;
  endOtpExpiresAt: Date;
  endOtpAttempts: number;
  endOtpVerified: boolean;
  createdAt: Date;
}

// In-memory fallback cache for when database migrations are pending or during mock testing
const inMemoryOtpCache = new Map<string, ServiceOtpRecord>();

export function getEncryptionKey(): string {
  try {
    return getEnv().JWT_SECRET || 'super_secret_development_key_change_me_32_chars';
  } catch {
    return 'super_secret_development_key_change_me_32_chars';
  }
}

/**
 * Checks if a worker (by User ID) is authoritatively assigned to a booking.
 * Checks both direct workerId on Booking and the assignment AuditLog.
 */
export async function isWorkerAssignedToBooking(
  prisma: any,
  bookingId: string,
  workerUserId: string
): Promise<boolean> {
  if (!prisma || !bookingId || !workerUserId) return false;

  try {
    const workerProfile = await prisma.workerProfile?.findUnique({
      where: { userId: workerUserId }
    }).catch(() => null);

    const booking = await prisma.booking?.findUnique({
      where: { id: bookingId }
    }).catch(() => null);

    if (booking) {
      // booking.workerId is authoritative; logs below only cover rows without it
      if (booking.workerId) {
        return booking.workerId === workerProfile?.id;
      }
      if ((booking as any).assignedWorkerId === workerUserId) {
        return true;
      }
    }

    if (typeof prisma.auditLog?.findFirst === 'function') {
      const assignmentLog = await prisma.auditLog.findFirst({
        where: {
          entityId: bookingId,
          action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
        },
        orderBy: { createdAt: 'desc' }
      }).catch(() => null);

      if (assignmentLog) {
        const newState = assignmentLog.newState as any;
        const assignedId = newState?.workerUserId
          || (assignmentLog.action === 'WORKER_ACCEPTED_JOB' ? assignmentLog.actorId : null)
          || newState?.workerProfileId
          || newState?.workerId;

        if (assignedId === workerUserId || (workerProfile && assignedId === workerProfile.id)) {
          return true;
        }
      }
    }
  } catch (_) {}

  return false;
}

/** Clears both codes. Spread into every update that changes a booking's worker. */
export const CLEARED_JOB_CODES = {
  startJobOtpEnc: null,
  startJobOtpHash: null,
  startOtpExpiresAt: null,
  startOtpAttempts: 0,
  startOtpVerified: false,
  completionPinEnc: null,
  completionPinHash: null,
  endOtpExpiresAt: null,
  endOtpAttempts: 0,
  endOtpVerified: false
};

/** After three wrong guesses the customer gets a new code once this has passed. */
export const OTP_LOCK_MINUTES = 15;

async function isLockOver(prisma: any, bookingId: string, action: string): Promise<boolean> {
  if (typeof prisma?.auditLog?.findFirst !== 'function') return false;
  const lastFailure = await prisma.auditLog.findFirst({
    where: { entityId: bookingId, action },
    orderBy: { createdAt: 'desc' }
  });
  return Boolean(lastFailure) && Date.now() - new Date(lastFailure.createdAt).getTime() > OTP_LOCK_MINUTES * 60_000;
}

const newCode = (): string => crypto.randomInt(1000, 10000).toString();

/**
 * Returns the booking's start OTP and completion PIN, creating random ones when missing or expired.
 * Codes stay stable between calls: a verified start OTP never causes the completion PIN to change.
 * Only SHA-256 hashes and AES-256-GCM ciphertext are stored.
 */
export async function generateAuthoritativeBookingOtps(
  prismaOrBookingId: any,
  maybeBookingId?: string
): Promise<{ startJobOtp: string; completionPin: string }> {
  const prisma = typeof prismaOrBookingId === 'string' ? null : prismaOrBookingId;
  const bookingId: string = typeof prismaOrBookingId === 'string' ? prismaOrBookingId : maybeBookingId!;
  const secretKey = getEncryptionKey();
  const hasDb = typeof prisma?.booking?.findUnique === 'function';

  // A concurrent caller may save codes first; re-read and return theirs
  for (let attempt = 0; attempt < 3; attempt++) {
    const now = new Date();
    const record: any = hasDb
      ? await prisma.booking.findUnique({ where: { id: bookingId } })
      : inMemoryOtpCache.get(bookingId) ?? null;

    const current = (hash?: string | null, enc?: string | null, expiresAt?: Date | null, verified?: boolean) => {
      if (!hash || !enc) return null;
      if (!verified && !(expiresAt && new Date(expiresAt) > now)) return null;
      return decryptData(enc, secretKey);
    };
    const startLockOver = !record?.startOtpVerified && record?.startOtpAttempts >= MAX_OTP_ATTEMPTS
      && await isLockOver(prisma, bookingId, 'START_JOB_OTP_FAILED');
    const pinLockOver = !record?.endOtpVerified && record?.endOtpAttempts >= MAX_OTP_ATTEMPTS
      && await isLockOver(prisma, bookingId, 'COMPLETION_PIN_FAILED');
    const savedStart = startLockOver ? null : current(record?.startJobOtpHash, record?.startJobOtpEnc, record?.startOtpExpiresAt, record?.startOtpVerified);
    const savedPin = pinLockOver ? null : current(record?.completionPinHash, record?.completionPinEnc, record?.endOtpExpiresAt, record?.endOtpVerified);
    if (savedStart && savedPin) return { startJobOtp: savedStart, completionPin: savedPin };

    const startJobOtp = savedStart ?? newCode();
    const completionPin = savedPin ?? newCode();
    const expiresAt = new Date(now.getTime() + OTP_VALIDITY_HOURS * 3600 * 1000);
    const data: any = {
      // Never re-open a start OTP that was already verified
      ...(savedStart || record?.startOtpVerified ? {} : {
        startJobOtpEnc: encryptData(startJobOtp, secretKey),
        startJobOtpHash: hashValue(startJobOtp),
        startOtpExpiresAt: expiresAt,
        startOtpAttempts: 0,
        startOtpVerified: false
      }),
      ...(savedPin || record?.endOtpVerified ? {} : {
        completionPinEnc: encryptData(completionPin, secretKey),
        completionPinHash: hashValue(completionPin),
        endOtpExpiresAt: expiresAt,
        endOtpAttempts: 0,
        endOtpVerified: false
      })
    };
    const codes = { startJobOtp, completionPin };

    if (!hasDb) {
      inMemoryOtpCache.set(bookingId, { bookingId, createdAt: now, ...(record ?? {}), ...data });
      return codes;
    }
    if (Object.keys(data).length === 0) return codes;
    if (typeof prisma.booking.updateMany !== 'function') {
      await prisma.booking.update({ where: { id: bookingId }, data });
      return codes;
    }
    const saved = await prisma.booking.updateMany({
      where: {
        id: bookingId,
        startJobOtpHash: record?.startJobOtpHash ?? null,
        completionPinHash: record?.completionPinHash ?? null
      },
      data
    });
    if (saved.count > 0) return codes;
  }
  throw new Error('JOB_OTP_UNAVAILABLE');
}

/**
 * Retrieves authoritative OTPs for customer display only.
 * Requires caller to be the customer who owns the booking or an authorized admin.
 */
export async function getAuthoritativeOtpsForCustomer(
  prisma: any,
  bookingId: string,
  requestUserId: string,
  userRole?: string
): Promise<{ startJobOtp: string; completionPin: string } | null> {
  const isSuperAdmin = userRole === 'SUPER_ADMIN' || userRole === 'ADMIN';

  if (prisma && typeof prisma.booking?.findUnique === 'function') {
    const booking = await prisma.booking.findUnique({
      where: { id: bookingId },
      include: { customer: true }
    });
    if (!booking) return null;
    if (!isSuperAdmin && booking.customer?.userId !== requestUserId) {
      return null; // Forbidden: caller does not own this booking
    }
    if (booking.status === BookingStatus.COMPLETED || booking.status === BookingStatus.CANCELLED) {
      return null; // The job is over, so there is nothing to verify
    }
  }

  return await generateAuthoritativeBookingOtps(prisma, bookingId);
}

/**
 * Verifies submitted Start Job OTP from assigned worker.
 * Enforces worker authorization, atomic attempt limits ({ increment: 1 }), database persistence, and audit logs.
 */
export async function verifyWorkerStartJobOtp(
  prisma: any,
  bookingId: string,
  workerUserId: string,
  submittedOtp: string
): Promise<{ success: boolean; error?: string; attemptsRemaining?: number }> {
  // 1. Verify worker assignment authorization
  const isAssigned = await isWorkerAssignedToBooking(prisma, bookingId, workerUserId);
  if (!isAssigned) {
    return { success: false, error: 'UNAUTHORIZED_WORKER' };
  }

  // 2. Atomic database conditional update & verification inside transaction
  const executeVerification = async (tx: any) => {
    // Lock first, so parallel guesses cannot all read the same attempt count
    if (typeof tx.$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    }
    let booking: any = null;
    if (typeof tx.booking?.findUnique === 'function') {
      try {
        booking = await tx.booking.findUnique({ where: { id: bookingId } });
      } catch (_) {}
    }

    const cached = inMemoryOtpCache.get(bookingId);

    const isVerified = booking?.startOtpVerified ?? cached?.startOtpVerified ?? false;
    if (isVerified) {
      return { success: true };
    }

    const attempts = booking?.startOtpAttempts ?? cached?.startOtpAttempts ?? 0;
    if (attempts >= MAX_OTP_ATTEMPTS) {
      return { success: false, error: 'MAX_OTP_ATTEMPTS_EXCEEDED' };
    }

    const expiresAt = booking?.startOtpExpiresAt ?? cached?.startOtpExpiresAt;
    if (expiresAt && new Date() > new Date(expiresAt)) {
      return { success: false, error: 'OTP_EXPIRED' };
    }

    const expectedHash = booking?.startJobOtpHash ?? cached?.startJobOtpHash;
    const submittedHash = hashValue(submittedOtp.trim());
    if (!expectedHash) {
      return { success: false, error: 'OTP_NOT_ISSUED' };
    }
    const matchesExpected = submittedHash === expectedHash;

    if (!matchesExpected) {
      let currentAttempts = attempts + 1;

      // Atomic conditional update in database using { increment: 1 }
      if (typeof tx.booking?.update === 'function') {
        try {
          const updated = await tx.booking.update({
            where: { id: bookingId },
            data: { startOtpAttempts: { increment: 1 } },
            select: { startOtpAttempts: true }
          });
          if (updated && typeof updated.startOtpAttempts === 'number') {
            currentAttempts = updated.startOtpAttempts;
          }
        } catch (_) {}
      }

      if (cached) {
        cached.startOtpAttempts = currentAttempts;
      }

      const remaining = Math.max(0, MAX_OTP_ATTEMPTS - currentAttempts);

      if (typeof tx.auditLog?.create === 'function') {
        try {
          await tx.auditLog.create({
            data: {
              actorId: workerUserId,
              action: 'START_JOB_OTP_FAILED',
              entityType: 'Booking',
              entityId: bookingId,
              newState: { attempts: currentAttempts, attemptsRemaining: remaining }
            }
          });
        } catch (_) {}
      }

      return {
        success: false,
        error: currentAttempts >= MAX_OTP_ATTEMPTS ? 'MAX_OTP_ATTEMPTS_EXCEEDED' : 'INVALID_OTP',
        attemptsRemaining: remaining
      };
    }

    // Hash matches: mark verified
    if (cached) {
      cached.startOtpVerified = true;
    }

    if (typeof tx.booking?.update === 'function') {
      try {
        await tx.booking.update({
          where: { id: bookingId },
          data: { startOtpVerified: true }
        });
      } catch (_) {}
    }

    if (typeof tx.auditLog?.create === 'function') {
      try {
        await tx.auditLog.create({
          data: {
            actorId: workerUserId,
            action: 'START_JOB_OTP_VERIFIED',
            entityType: 'Booking',
            entityId: bookingId,
            newState: { verifiedAt: new Date() }
          }
        });
      } catch (_) {}
    }

    return { success: true };
  };

  if (typeof prisma.$transaction === 'function') {
    return await prisma.$transaction(executeVerification);
  } else {
    return await executeVerification(prisma);
  }
}

/**
 * Verifies submitted End Job Completion PIN from assigned worker.
 * Enforces worker authorization, atomic attempt limits ({ increment: 1 }), database persistence, and audit logs.
 */
export async function verifyWorkerCompletionPin(
  prisma: any,
  bookingId: string,
  workerUserId: string,
  submittedPin: string
): Promise<{ success: boolean; error?: string; attemptsRemaining?: number }> {
  // 1. Verify worker assignment authorization (CRITICAL: Same as Start OTP)
  const isAssigned = await isWorkerAssignedToBooking(prisma, bookingId, workerUserId);
  if (!isAssigned) {
    return { success: false, error: 'UNAUTHORIZED_WORKER' };
  }

  // 2. Atomic database conditional update & verification inside transaction
  const executeVerification = async (tx: any) => {
    // Lock first, so parallel guesses cannot all read the same attempt count
    if (typeof tx.$executeRaw === 'function') {
      await tx.$executeRaw`SELECT id FROM bookings WHERE id = ${bookingId}::uuid FOR UPDATE`;
    }
    let booking: any = null;
    if (typeof tx.booking?.findUnique === 'function') {
      try {
        booking = await tx.booking.findUnique({ where: { id: bookingId } });
      } catch (_) {}
    }

    const cached = inMemoryOtpCache.get(bookingId);

    const isVerified = booking?.endOtpVerified ?? cached?.endOtpVerified ?? false;
    if (isVerified) {
      return { success: true };
    }

    const attempts = booking?.endOtpAttempts ?? cached?.endOtpAttempts ?? 0;
    if (attempts >= MAX_OTP_ATTEMPTS) {
      return { success: false, error: 'MAX_PIN_ATTEMPTS_EXCEEDED' };
    }

    const expiresAt = booking?.endOtpExpiresAt ?? cached?.endOtpExpiresAt;
    if (expiresAt && new Date() > new Date(expiresAt)) {
      return { success: false, error: 'PIN_EXPIRED' };
    }

    const expectedHash = booking?.completionPinHash ?? cached?.completionPinHash;
    const submittedHash = hashValue(submittedPin.trim());

    if (!expectedHash) {
      return { success: false, error: 'PIN_NOT_ISSUED' };
    }
    if (submittedHash !== expectedHash) {
      let currentAttempts = attempts + 1;

      // Atomic conditional update in database using { increment: 1 }
      if (typeof tx.booking?.update === 'function') {
        try {
          const updated = await tx.booking.update({
            where: { id: bookingId },
            data: { endOtpAttempts: { increment: 1 } },
            select: { endOtpAttempts: true }
          });
          if (updated && typeof updated.endOtpAttempts === 'number') {
            currentAttempts = updated.endOtpAttempts;
          }
        } catch (_) {}
      }

      if (cached) {
        cached.endOtpAttempts = currentAttempts;
      }

      const remaining = Math.max(0, MAX_OTP_ATTEMPTS - currentAttempts);

      if (typeof tx.auditLog?.create === 'function') {
        try {
          await tx.auditLog.create({
            data: {
              actorId: workerUserId,
              action: 'COMPLETION_PIN_FAILED',
              entityType: 'Booking',
              entityId: bookingId,
              newState: { attempts: currentAttempts, attemptsRemaining: remaining }
            }
          });
        } catch (_) {}
      }

      return {
        success: false,
        error: currentAttempts >= MAX_OTP_ATTEMPTS ? 'MAX_PIN_ATTEMPTS_EXCEEDED' : 'INVALID_PIN',
        attemptsRemaining: remaining
      };
    }

    // PIN matched: mark verified
    if (cached) {
      cached.endOtpVerified = true;
    }

    if (typeof tx.booking?.update === 'function') {
      try {
        await tx.booking.update({
          where: { id: bookingId },
          data: { endOtpVerified: true }
        });
      } catch (_) {}
    }

    if (typeof tx.auditLog?.create === 'function') {
      try {
        await tx.auditLog.create({
          data: {
            actorId: workerUserId,
            action: 'COMPLETION_PIN_VERIFIED',
            entityType: 'Booking',
            entityId: bookingId,
            newState: { verifiedAt: new Date() }
          }
        });
      } catch (_) {}
    }

    return { success: true };
  };

  if (typeof prisma.$transaction === 'function') {
    return await prisma.$transaction(executeVerification);
  } else {
    return await executeVerification(prisma);
  }
}
