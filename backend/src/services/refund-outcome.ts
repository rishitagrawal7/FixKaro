/**
 * A gateway call that did not give a clear answer (timeout, network drop, 5xx, busy) may still have moved the money.
 * Such a refund is never marked FAILED and never suggested for payment by hand: it stays PENDING (so it keeps the
 * money reserved and blocks a second refund) with a PENDING_RECONCILE note until the gateway's webhook or a re-check
 * with the same idempotency key settles it.
 */
export class RefundOutcomeUnknownError extends Error {
  readonly outcomeUnknown = true;
}
export const isOutcomeUnknown = (err: unknown): boolean => (err as any)?.outcomeUnknown === true;

export const PENDING_RECONCILE = 'PENDING_RECONCILE';
export const PENDING_RECONCILE_MESSAGE =
  'The gateway has not confirmed this refund. The money may already be on its way: do NOT pay it by hand. Re-check it from Money Hub.';

export async function markRefundUnknown(prisma: any, refundId: string, detail: string): Promise<void> {
  await prisma.paymentRefund.updateMany({
    where: { id: refundId, status: 'PENDING' },
    data: { failureReason: `${PENDING_RECONCILE}: ${detail}`.slice(0, 500) },
  });
}
