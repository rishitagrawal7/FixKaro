import { paidTodayPaise, lockWorker } from './daily-money-limit.service.js';
import { isSuperAdmin } from './platform-control.service.js';

export const DEFAULT_PAYOUT_LIMIT_PAISE = 5000000;

export async function payoutLimitPaise(db: any): Promise<bigint> {
  const row = await db.moneyHubSetting?.findUnique?.({ where: { settingKey: 'payoutBatchApprovalLimitPaise' } });
  return BigInt(row?.settingValue ? String(row.settingValue).replace(/"/g, '') : DEFAULT_PAYOUT_LIMIT_PAISE);
}

type Refusal = { status: number; code: string; message: string };

/**
 * Moves a waiting payout on, only from the status just read. Marking paid counts against what the worker
 * was already paid today: over the founder's limit only the founder may.
 */
export async function changePayoutStatus(prisma: any, payout: { id: string; workerId: string; status: string; amountPaise: bigint }, status: string, userId: string, data: Record<string, unknown>): Promise<'OK' | Refusal> {
  const founder = status === 'PAID' ? await isSuperAdmin(userId, prisma) : true;
  return prisma.$transaction(async (tx: any) => {
    if (!founder) {
      const paid = await paidTodayPaise(tx, await lockWorker(tx, payout.workerId), payout.id);
      if (paid + BigInt(payout.amountPaise) > await payoutLimitPaise(tx)) {
        return { status: 403, code: 'FOUNDER_APPROVAL_REQUIRED', message: 'With what was paid today this is over the founder limit. Only the founder can mark it paid.' };
      }
    }
    const changed = await tx.workerPayout.updateMany({ where: { id: payout.id, status: payout.status }, data: { status, ...data } });
    return changed.count === 1 ? 'OK' : { status: 409, code: 'PAYOUT_CHANGED', message: 'This payout was changed by someone else. Refresh and try again.' };
  });
}
