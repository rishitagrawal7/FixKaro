import { PrismaClient } from '@prisma/client';
import { refundNeedsFounder } from './refund-approval.service.js';

/** Statuses a booking does not leave by hand, except by an administrator. */
const FINAL_STATUSES = ['COMPLETED', 'CANCELLED', 'DISPUTED'];
export const REOPENED_ACTION = 'BOOKING_REOPENED_ADMIN';

export type Denial = { status: number; code: string; message: string };

const isAdminRole = (role?: string) => ['ADMIN', 'SUPER_ADMIN'].includes(String(role || '').toUpperCase());

/** A finished job that an administrator opened again: cancelling it never refunds by itself. */
export async function wasReopened(prisma: any, bookingId: string): Promise<boolean> {
  return Boolean(await prisma.auditLog?.findFirst?.({ where: { entityId: bookingId, action: REOPENED_ACTION }, select: { id: true } }));
}

/** Why this person may not force the booking to `target`, or null. */
export function forceStatusDenial(current: string, target: string, role?: string): Denial | null {
  if (target === 'COMPLETED') {
    return { status: 409, code: 'USE_COMPLETION', message: 'A job is completed from the worker app, not forced.' };
  }
  if (FINAL_STATUSES.includes(current) && !isAdminRole(role)) {
    return { status: 409, code: 'ADMIN_REQUIRED', message: 'Only an administrator can reopen a finished booking.' };
  }
  return null;
}

/** Why this person may not cancel the booking from the admin screens, or null. */
export async function adminCancelDenial(
  prisma: PrismaClient,
  booking: { id: string; status: string },
  user: { userId: string; role?: string },
  opts: { refund: boolean; feePaise?: bigint },
): Promise<Denial | null> {
  const reopened = await wasReopened(prisma, booking.id);
  if (!isAdminRole(user.role) && (booking.status === 'DISPUTED' || reopened)) {
    return { status: 409, code: 'ADMIN_REQUIRED', message: 'Only an administrator can cancel a disputed or reopened booking.' };
  }
  if (!opts.refund || reopened || !prisma.payment?.findMany) return null;
  const payments = await prisma.payment.findMany({ where: { bookingId: booking.id, status: 'CAPTURED' }, select: { amountPaise: true } });
  const captured = payments.reduce((sum, p) => sum + p.amountPaise, 0n);
  const refundable = captured - (opts.feePaise ?? 0n);
  // The same founder limit as every other refund
  if (refundable > 0n && await refundNeedsFounder(prisma, user.userId, refundable)) {
    return { status: 403, code: 'FOUNDER_APPROVAL_REQUIRED', message: 'This refund is over the founder limit. Only the founder can cancel this booking with a refund.' };
  }
  return null;
}
