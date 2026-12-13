/**
 * Late-cancellation fee on a booking nobody paid online. There is nothing to deduct it from, so it
 * is added to the customer's next booking and collected there. Off unless late_fee_cash_enabled.
 */
import { isFeatureEnabled } from './feature-flag.service.js';
import { getPlatformControls } from './platform-control.service.js';
import { PAID_ONLINE_STATUSES } from './worker-balance.service.js';

export const LATE_FEE_CASH_FLAG = 'late_fee_cash_enabled';

/** Fees still to be collected. Empty while the flag is off. */
export async function pendingFeeDues(prisma: any, customerProfileId: string): Promise<{ id: string; amountPaise: bigint }[]> {
  if (!prisma.customerFeeDue?.findMany || !(await isFeatureEnabled(prisma, LATE_FEE_CASH_FLAG))) return [];
  return prisma.customerFeeDue.findMany({ where: { customerId: customerProfileId, appliedBookingId: null } });
}

/** Call inside the cancellation's transaction. */
export async function recordCashLateFee(
  db: any,
  booking: { id: string; customerId: string },
  feePaise: bigint
): Promise<void> {
  if (feePaise <= 0n || !db.customerFeeDue?.upsert || !(await isFeatureEnabled(db, LATE_FEE_CASH_FLAG))) return;
  const paid = await db.payment.findMany({ where: { bookingId: booking.id, status: { in: PAID_ONLINE_STATUSES } } });
  if (paid.length > 0) return; // taken from the refund instead
  await db.customerFeeDue.upsert({
    where: { sourceBookingId: booking.id },
    update: {},
    create: { customerId: booking.customerId, sourceBookingId: booking.id, amountPaise: feePaise }
  });
}

export async function pendingLateFeePaise(prisma: any, userId: string): Promise<number> {
  if (!prisma.customerFeeDue?.findMany) return 0;
  const profile = await prisma.customerProfile.findUnique({ where: { userId } });
  const dues = profile ? await pendingFeeDues(prisma, profile.id) : [];
  return dues.reduce((sum, due) => sum + Number(due.amountPaise), 0);
}

/** What the customer is told before booking. */
export async function lateFeeNotice(prisma: any, userId: string) {
  const enabled = await isFeatureEnabled(prisma, LATE_FEE_CASH_FLAG);
  const profile = await prisma.customerProfile.findUnique({ where: { userId } });
  const dues = profile ? await pendingFeeDues(prisma, profile.id) : [];
  const controls = await getPlatformControls(prisma);
  return {
    enabled,
    duePaise: dues.reduce((sum, due) => sum + Number(due.amountPaise), 0),
    feePaise: Number(controls.cancellationFeePaise ?? 0)
  };
}
