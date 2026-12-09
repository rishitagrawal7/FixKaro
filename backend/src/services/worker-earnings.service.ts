import { Prisma } from '@prisma/client';

type EarningBooking = {
  id: string;
  bookingReference: string;
  subtotalPaise: bigint;
};

type EarningConfig = {
  commissionPercent: number;
  travelAllowancePerKmPaise?: number;
};

/** What the worker is paid for a job's base work: the rule both the job offer and the final credit use. */
export function estimateWorkerEarningPaise(subtotalPaise: bigint | number, config: EarningConfig): number {
  const subtotal = Number(subtotalPaise);
  const commissionPaise = Math.round(subtotal * (config.commissionPercent / 100));
  const travelPaise = config.travelAllowancePerKmPaise
    ? Math.round(6.2 * config.travelAllowancePerKmPaise)
    : 0;
  return Math.max(0, subtotal - commissionPaise + travelPaise);
}

export async function recordWorkerEarning(
  tx: Prisma.TransactionClient,
  booking: EarningBooking,
  workerUserId: string,
  actorUserId: string,
  config: EarningConfig,
  incrementCompletedJobs: boolean
) {
  const workerProfile = await tx.workerProfile.findUnique({ where: { userId: workerUserId } });
  if (!workerProfile) throw new Error('WORKER_PROFILE_NOT_FOUND');

  if (incrementCompletedJobs) {
    await tx.workerProfile.update({
      where: { id: workerProfile.id },
      data: { totalJobs: { increment: 1 } }
    });
  }

  const existingEntry = await tx.financialLedger.findFirst({
    // Match the job's base pay only: extra-work credits on the same booking must not replace it
    where: {
      bookingId: booking.id,
      accountType: 'WORKER_EARNING',
      entryType: 'CREDIT',
      description: { startsWith: 'Earnings for completed job' }
    }
  });
  if (existingEntry) {
    return {
      ledgerId: existingEntry.id,
      workerEarningsPaise: Number(existingEntry.amountPaise),
      alreadyCredited: true
    };
  }

  if (booking.subtotalPaise <= 0n) {
    throw new Error(`Cannot compute worker earnings for booking ${booking.id} with a non-positive subtotal.`);
  }

  const workerEarningsPaise = estimateWorkerEarningPaise(booking.subtotalPaise, config);
  const ledgerEntry = await tx.financialLedger.create({
    data: {
      bookingId: booking.id,
      entryType: 'CREDIT',
      accountType: 'WORKER_EARNING',
      amountPaise: BigInt(workerEarningsPaise),
      description: `Earnings for completed job ${booking.bookingReference || booking.id}`
    }
  });
  await tx.auditLog.create({
    data: {
      actorId: actorUserId,
      action: 'WORKER_EARNING_CREDITED',
      entityType: 'FinancialLedger',
      entityId: ledgerEntry.id,
      newState: { bookingId: booking.id, workerId: workerProfile.id, amountPaise: workerEarningsPaise }
    }
  });

  return {
    ledgerId: ledgerEntry.id,
    workerEarningsPaise,
    alreadyCredited: false
  };
}
