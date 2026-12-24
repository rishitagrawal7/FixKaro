/**
 * Founder approval for refunds and money adjustments (security review SR-02, SR-03, SR-07).
 *
 *  - A refund over the founder's limit (platform controls refundApprovalLimitPaise) needs the founder (a
 *    super admin) to approve it. Under the limit any admin may refund.
 *  - Approving a refund really sends it: it goes through the same gateway path as every other refund
 *    (reserve, gateway call, PROCESSED or FAILED with the gateway's own refund id). If it cannot be sent (no
 *    captured gateway payment, a UPI payment, over-refund, gateway refused), the approval stays
 *    APPROVED_PENDING and nothing is written as PROCESSED.
 */
import { PrismaClient } from '@prisma/client';
import { sendRefunds } from './booking-cancellation.service.js';
import { getPlatformControls, isSuperAdmin } from './platform-control.service.js';
import { isYoupiPayment } from './youpi.service.js';

/** True when this refund needs the founder and the caller is not the founder. */
export async function refundNeedsFounder(prisma: PrismaClient, userId: string, amountPaise: bigint, alreadyRefundedPaise = 0n): Promise<boolean> {
  const controls = await getPlatformControls(prisma);
  // The limit is on what one payment has refunded in total, so several small refunds cannot add up past it
  if (amountPaise + alreadyRefundedPaise <= BigInt(controls.refundApprovalLimitPaise)) return false;
  return !(await isSuperAdmin(userId, prisma));
}

/** The approval already waiting for this payment's refund, if any (a retry must not make a second one). */
export async function findPendingRefundApproval(prisma: PrismaClient, paymentId: string): Promise<string | null> {
  const found = await prisma.platformRuleDefinition.findFirst({
    where: { category: 'APPROVAL_REQUEST', approvalStatus: 'PENDING_APPROVAL', OR: [
      { ruleId: { startsWith: 'APR-REF-' }, conditionJson: { contains: `"entityId":"${paymentId}"` } },
      { ruleId: { startsWith: 'APR-ADJ-' }, conditionJson: { contains: `"paymentId":"${paymentId}"` } },
    ] },
    select: { ruleId: true },
  });
  return found?.ruleId ?? null;
}

/** False when the request already waiting is for a different amount: that one must be decided first. */
export async function waitingAmountIs(prisma: PrismaClient, approvalId: string, amountPaise: number): Promise<boolean> {
  const waiting = await waitingAmount(prisma, approvalId);
  return waiting === null || waiting === amountPaise;
}

/** The amount the waiting approval asks for, or null when it cannot be read. */
export async function waitingAmount(prisma: PrismaClient, approvalId: string): Promise<number | null> {
  const row = await prisma.platformRuleDefinition.findFirst({ where: { ruleId: approvalId }, select: { conditionJson: true } });
  try {
    const amount = JSON.parse(row?.conditionJson ?? '{}').amountPaise;
    return amount === undefined ? null : Number(amount);
  } catch {
    return null;
  }
}

export const otherRefundWaiting = (requestId: string) => ({
  success: false,
  error: { code: 'REFUND_APPROVAL_PENDING', message: 'A different refund of this payment is waiting for approval. Approve or reject it first.', requestId }
});

export const founderLimitReached = (requestId: string) => ({
  success: false,
  error: { code: 'FOUNDER_APPROVAL_REQUIRED', message: 'Earlier refunds of this payment now put it over the founder limit. Send it again to ask the founder.', requestId }
});

/** Writes the same approval request an admin refund over the limit creates, and returns its id (the existing one on a retry). */
export async function routeRefundForApproval(
  prisma: PrismaClient,
  input: { requesterId: string; paymentId: string; bookingId: string; amountPaise: bigint; reason: string }
): Promise<string> {
  const existing = await findPendingRefundApproval(prisma, input.paymentId);
  if (existing) return existing;
  const approvalId = `APR-REF-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
  const payload = {
    id: approvalId, entityType: 'PAYMENT_REFUND', entityId: input.paymentId, amountPaise: Number(input.amountPaise),
    reason: input.reason, requesterId: input.requesterId, status: 'PENDING_APPROVAL', createdAt: new Date().toISOString(),
  };
  await prisma.$transaction(async (tx) => {
    await tx.platformRuleDefinition.create({
      data: {
        ruleId: approvalId, ruleName: `Over-Limit Refund: Rs ${(Number(input.amountPaise) / 100).toFixed(2)}`, category: 'APPROVAL_REQUEST',
        conditionJson: JSON.stringify(payload), valueJson: input.reason, priority: 1, isActive: true,
        approvalStatus: 'PENDING_APPROVAL', approvedBy: input.requesterId,
      },
    });
    await tx.auditLog.create({
      data: { actorId: input.requesterId, action: 'REFUND_ROUTED_FOR_APPROVAL', entityType: 'PAYMENT', entityId: input.paymentId, newState: payload },
    });
  });
  return approvalId;
}

export type ApprovedRefundResult =
  | { status: 'PROCESSED'; refundId: string }
  | { status: 'FAILED'; refundId: string; reason: string }
  /** The gateway was called but the result is not recorded yet: money may have left. Never pay it by hand. */
  | { status: 'SENDING'; refundId: string }
  | { status: 'NOT_REFUNDABLE'; reason: string; manualAllowed?: boolean };

/** Sends an approved refund through the gateway. Never writes PROCESSED unless the gateway accepted it. */
export async function executeApprovedRefund(
  prisma: PrismaClient,
  input: { paymentId: string; amountPaise: bigint; reason: string; actorUserId: string; actorName?: string }
): Promise<ApprovedRefundResult> {
  const payment = await prisma.payment.findUnique({ where: { id: input.paymentId }, include: { booking: { select: { customerId: true } } } });
  if (!payment) return { status: 'NOT_REFUNDABLE', reason: 'PAYMENT_NOT_FOUND' };
  if (payment.status !== 'CAPTURED' || !payment.gatewayPaymentId || isYoupiPayment(payment)) {
    // By hand only when the money is still with us and the gateway cannot send it (UPI, or no gateway payment)
    const manualAllowed = payment.status === 'CAPTURED' && (isYoupiPayment(payment) || !payment.gatewayPaymentId);
    return { status: 'NOT_REFUNDABLE', reason: 'NOT_A_CAPTURED_GATEWAY_PAYMENT', manualAllowed };
  }
  let refund: { id: string; reservedBefore: bigint; processedBefore: bigint };
  try {
    refund = await prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT id FROM payments WHERE id = ${payment.id}::uuid FOR UPDATE`;
      const rows = await tx.paymentRefund.findMany({ where: { paymentId: payment.id, status: { in: ['PROCESSED', 'PENDING'] } } });
      const reserved = rows.reduce((sum, r) => sum + r.amountPaise, 0n);
      const processed = rows.filter((r) => r.status === 'PROCESSED').reduce((sum, r) => sum + r.amountPaise, 0n);
      if (input.amountPaise <= 0n || reserved + input.amountPaise > payment.amountPaise) throw new Error('OVER_REFUND');
      const created = await tx.paymentRefund.create({
        data: {
          paymentId: payment.id, bookingId: payment.bookingId, customerId: payment.booking.customerId, amountPaise: input.amountPaise,
          reason: input.reason, status: 'PENDING', approvedBy: input.actorUserId, approvedByName: input.actorName ?? null,
        },
      });
      return { id: created.id, reservedBefore: reserved, processedBefore: processed };
    });
  } catch (err: any) {
    if (err?.message === 'OVER_REFUND') return { status: 'NOT_REFUNDABLE', reason: 'OVER_REFUND' };
    // A refund for this payment is already waiting (one pending refund per payment)
    if (err?.code === 'P2002') return { status: 'NOT_REFUNDABLE', reason: 'REFUND_ALREADY_PENDING' };
    throw err;
  }
  // If recording fails after the gateway answered, the row stays PENDING: report that, never "not paid"
  await sendRefunds(
    prisma,
    { bookingId: payment.bookingId, actorUserId: input.actorUserId, reason: input.reason, auditPrefix: 'REFUND', ledgerLabel: 'Approved Refund' },
    [{ id: refund.id, amountPaise: input.amountPaise, paymentId: payment.id, gatewayPaymentId: payment.gatewayPaymentId, isFull: refund.processedBefore + input.amountPaise >= payment.amountPaise }]
  ).catch(() => undefined);
  // The money may have gone by now: a failed read must say "being confirmed", never "not paid"
  const final = await prisma.paymentRefund.findUniqueOrThrow({ where: { id: refund.id } }).catch(() => null);
  if (!final) return { status: 'SENDING', refundId: refund.id };
  if (final.status === 'PROCESSED') return { status: 'PROCESSED', refundId: refund.id };
  if (final.status === 'PENDING') return { status: 'SENDING', refundId: refund.id };
  return { status: 'FAILED', refundId: refund.id, reason: final.failureReason ?? 'GATEWAY_REFUSED' };
}
