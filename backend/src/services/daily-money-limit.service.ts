/**
 * The founder's bonus and payout limits count what one worker has had today (IST), not one request.
 * Call inside the transaction that writes the money: the worker's row is locked first, so two requests
 * cannot both fit under the limit.
 */
const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;

export function startOfTodayIst(now = new Date()): Date {
  const day = new Date(now.getTime() + IST_OFFSET_MS).toISOString().slice(0, 10);
  return new Date(new Date(`${day}T00:00:00.000Z`).getTime() - IST_OFFSET_MS);
}

/** Locks the worker and returns both ids their money rows are filed under. */
export async function lockWorker(tx: any, workerRef: string): Promise<{ profileId?: string; ids: string[] }> {
  if (typeof tx.$executeRaw === 'function') {
    await tx.$executeRaw`SELECT id FROM worker_profiles WHERE id::text = ${workerRef} OR user_id::text = ${workerRef} FOR UPDATE`;
  }
  const profile = /^[0-9a-f-]{36}$/i.test(workerRef)
    ? await tx.workerProfile?.findFirst?.({ where: { OR: [{ id: workerRef }, { userId: workerRef }] }, select: { id: true, userId: true } })
    : null;
  return { profileId: profile?.id, ids: profile ? [profile.id, profile.userId] : [workerRef] };
}

const sum = (rows: any[]) => rows.reduce((total: bigint, row: any) => total + BigInt(row.amountPaise), 0n);

/** Bonuses (or penalties) recorded for this worker today, from the Money Hub and from booking adjustments. */
export async function adjustedTodayPaise(tx: any, worker: { profileId?: string; ids: string[] }, type: 'BONUS' | 'PENALTY'): Promise<bigint> {
  const since = startOfTodayIst();
  let total = sum(await tx.workerAdjustment?.findMany?.({ where: { workerId: { in: worker.ids }, type, status: 'APPROVED', createdAt: { gte: since } }, select: { amountPaise: true } }) ?? []);
  if (type === 'BONUS' && worker.profileId) {
    total += sum(await tx.financialLedger?.findMany?.({
      // Booking adjustments, made directly or through an approval
      where: {
        accountType: 'WORKER_EARNING', entryType: 'CREDIT', createdAt: { gte: since }, booking: { workerId: worker.profileId },
        OR: ['Admin worker earning adjustment', 'Approved Financial Adjustment'].map((start) => ({ description: { startsWith: start } })),
      },
      select: { amountPaise: true },
    }) ?? []);
  }
  return total;
}

/** Payouts marked paid to this worker today. */
export async function paidTodayPaise(tx: any, worker: { ids: string[] }, excludingPayoutId?: string): Promise<bigint> {
  return sum(await tx.workerPayout?.findMany?.({
    where: { workerId: { in: worker.ids }, status: 'PAID', updatedAt: { gte: startOfTodayIst() }, ...(excludingPayoutId ? { id: { not: excludingPayoutId } } : {}) },
    select: { amountPaise: true },
  }) ?? []);
}
