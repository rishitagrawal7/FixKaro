import { Prisma } from '@prisma/client';

/** Reserve the key inside the same transaction as the financial mutation. True means it was already used. */
export async function checkIdempotency(tx: Prisma.TransactionClient, key: string | undefined, entityType: string): Promise<boolean> {
  if (!key) return false;
  const result = await tx.moneyIdempotencyKey.createMany({
    data: [{ idempotencyKey: key, entityType }],
    skipDuplicates: true,
  });
  return result.count === 0;
}

export async function linkIdempotencyKey(tx: Prisma.TransactionClient, key: string | undefined, entityId: string): Promise<void> {
  if (!key) return;
  await tx.moneyIdempotencyKey.update({
    where: { idempotencyKey: key },
    data: { entityId },
  });
}

/** What the first request with this key created, if there was one. */
export async function claimedEntityId(db: any, key: string | undefined): Promise<string | null> {
  if (!key) return null;
  return (await db.moneyIdempotencyKey?.findUnique?.({ where: { idempotencyKey: key } }))?.entityId ?? null;
}

/** Whether an admin has already credited the worker for this cancelled booking. */
export async function compensationCredited(db: any, bookingId: string): Promise<boolean> {
  const row = await db.financialLedger?.findFirst?.({
    where: {
      bookingId, accountType: 'WORKER_EARNING', entryType: 'CREDIT',
      OR: [{ description: { startsWith: 'Admin worker earning adjustment' } }, { description: { startsWith: 'Approved Financial Adjustment' } }, { description: { contains: '[noshow:' } }]
    }
  });
  return !!row;
}

/**
 * A cancelled booking pays its worker compensation at most once. Call inside the crediting transaction:
 * false means it was already credited. Other bookings are not limited by this.
 */
export async function claimCompensation(tx: any, bookingId: string): Promise<boolean> {
  const booking = await tx.booking?.findUnique?.({ where: { id: bookingId }, select: { status: true } });
  if (booking?.status !== 'CANCELLED') return true;
  if (await compensationCredited(tx, bookingId)) return false;
  return !(await checkIdempotency(tx, `worker-comp:${bookingId}`, 'WORKER_COMPENSATION'));
}
