/**
 * Daily cash reconciliation, per professional per India calendar day. A worker's cash confirmation is one-sided
 * (the worker says "I was paid"), so this lines it up with what the customer said and with what was due:
 *
 *  - cash expected: what was still owed on each completed job after online payments (getAmountDuePaise)
 *  - customer-confirmed: the customer pressed "I handed over the cash" (audit CUSTOMER_CASH_HANDOVER_REQUESTED)
 *  - worker-confirmed: the worker confirmed receipt (cash record CONFIRMED)
 *  - mismatch: confirmed amount differs from what was due, or the customer says it was handed over and the worker has
 *    not confirmed after N hours (the worker may be holding it)
 *  - worker-only: confirmed by the worker, never by the customer (reported, not a mismatch)
 *  - unconfirmed over 24 h: completed more than 24 hours ago, nobody confirmed, and cash was due
 *
 * Read-only. Phone numbers are masked.
 */
import { PrismaClient } from '@prisma/client';
import { PAID_ONLINE_STATUSES } from './worker-balance.service.js';
import { maskPhone } from '../utils/crypto.js';
import { istDate } from '../utils/ist.js';

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
const DAY_MS = 24 * 3600_000;
export const MAX_RECONCILIATION_DAYS = 31;
const MAX_BOOKINGS = 20000;

const dayStartUtc = (day: string) => new Date(new Date(`${day}T00:00:00.000Z`).getTime() - IST_OFFSET_MS);

export interface ReconciliationRow {
  day: string;
  workerId: string;
  workerName: string;
  workerPhone: string;
  jobsCompleted: number;
  cashJobs: number;
  cashExpectedPaise: number;
  customerConfirmed: { count: number; paise: number };
  workerConfirmed: { count: number; paise: number };
  mismatches: { count: number; amountDiffers: number; customerSaysPaidWorkerNotConfirmed: number; paise: number };
  workerOnlyConfirmations: number;
  unconfirmedOver24h: { count: number; paise: number };
  /** Cash the worker confirmed more than 24 hours ago that no admin has settled yet (the worker's whole balance, repeated on each row) */
  workerUnsettledOver24hPaise: number;
}

export interface Reconciliation {
  from: string;
  to: string;
  generatedAt: string;
  rows: ReconciliationRow[];
  /** True when more than MAX_BOOKINGS jobs were completed in the range: the latest ones are left out, so narrow the dates */
  truncated: boolean;
  totals: { jobsCompleted: number; cashJobs: number; cashExpectedPaise: number; customerConfirmedPaise: number; workerConfirmedPaise: number; mismatches: number; mismatchPaise: number; workerOnlyConfirmations: number; unconfirmedOver24hCount: number };
}

export function isValidDay(day: unknown): day is string {
  return typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day) && !Number.isNaN(Date.parse(`${day}T00:00:00Z`)) && istDate(new Date(`${day}T12:00:00Z`)) === day;
}

export async function buildCashReconciliation(
  prisma: PrismaClient,
  input: { from: string; to: string; now?: Date; unconfirmedAfterHours?: number }
): Promise<Reconciliation> {
  const now = input.now ?? new Date();
  const afterMs = (input.unconfirmedAfterHours ?? 2) * 3600_000;
  const start = dayStartUtc(input.from);
  const end = new Date(dayStartUtc(input.to).getTime() + DAY_MS);

  const bookings = await prisma.booking.findMany({
    where: { status: 'COMPLETED', isTestBooking: false, workerId: { not: null }, completedAt: { gte: start, lt: end } },
    select: { id: true, workerId: true, totalPaise: true, completedAt: true },
    orderBy: { completedAt: 'asc' },
    take: MAX_BOOKINGS + 1,
  });
  const truncated = bookings.length > MAX_BOOKINGS;
  if (truncated) bookings.length = MAX_BOOKINGS;
  const ids = bookings.map((b) => b.id);
  const workerIds = [...new Set(bookings.map((b) => b.workerId as string))];

  const [onlinePaid, collections, audits, profiles, settlements, confirmedOld] = await Promise.all([
    // One query for every booking's online payments (not one per job)
    ids.length ? prisma.payment.groupBy({ by: ['bookingId'], where: { bookingId: { in: ids }, status: { in: PAID_ONLINE_STATUSES } }, _sum: { amountPaise: true } }) : [],
    ids.length ? prisma.cashCollection.findMany({ where: { bookingId: { in: ids } } }) : [],
    ids.length ? prisma.auditLog.findMany({ where: { entityId: { in: ids }, action: 'CUSTOMER_CASH_HANDOVER_REQUESTED' }, select: { entityId: true, createdAt: true } }) : [],
    workerIds.length ? prisma.workerProfile.findMany({ where: { id: { in: workerIds } }, select: { id: true, fullName: true, user: { select: { phone: true } } } }) : [],
    workerIds.length ? prisma.cashSettlement.groupBy({ by: ['workerId'], where: { workerId: { in: workerIds }, voidedAt: null }, _sum: { amountPaise: true } }) : [],
    workerIds.length ? prisma.cashCollection.groupBy({ by: ['workerId'], where: { workerId: { in: workerIds }, status: 'CONFIRMED', collectedAt: { lt: new Date(now.getTime() - DAY_MS) } }, _sum: { amountPaise: true } }) : [],
  ]);

  const collectionByBooking = new Map(collections.map((c) => [c.bookingId, c]));
  const onlineByBooking = new Map(onlinePaid.map((p) => [p.bookingId, Number(p._sum.amountPaise ?? 0)]));
  const customerAt = new Map<string, Date>();
  for (const a of audits) {
    if (!a.entityId) continue;
    const prev = customerAt.get(a.entityId);
    if (!prev || a.createdAt < prev) customerAt.set(a.entityId, a.createdAt);
  }
  const profileById = new Map(profiles.map((p) => [p.id, p]));
  const settledByWorker = new Map(settlements.map((s) => [s.workerId, Number(s._sum.amountPaise ?? 0)]));
  const confirmedOldByWorker = new Map(confirmedOld.map((c) => [c.workerId, Number(c._sum.amountPaise ?? 0)]));

  const rowsByKey = new Map<string, ReconciliationRow>();
  for (const b of bookings) {
    const workerId = b.workerId as string;
    const day = istDate(b.completedAt as Date);
    const key = `${day}|${workerId}`;
    let row = rowsByKey.get(key);
    if (!row) {
      const p = profileById.get(workerId);
      row = {
        day, workerId, workerName: p?.fullName ?? 'Unknown', workerPhone: maskPhone(p?.user?.phone ?? ''),
        jobsCompleted: 0, cashJobs: 0, cashExpectedPaise: 0,
        customerConfirmed: { count: 0, paise: 0 }, workerConfirmed: { count: 0, paise: 0 },
        mismatches: { count: 0, amountDiffers: 0, customerSaysPaidWorkerNotConfirmed: 0, paise: 0 },
        workerOnlyConfirmations: 0, unconfirmedOver24h: { count: 0, paise: 0 },
        workerUnsettledOver24hPaise: Math.max(0, (confirmedOldByWorker.get(workerId) ?? 0) - (settledByWorker.get(workerId) ?? 0)),
      };
      rowsByKey.set(key, row);
    }
    row.jobsCompleted++;
    const online = onlineByBooking.get(b.id) ?? 0;
    const due = Math.max(0, Number(b.totalPaise) - online);
    const cash = collectionByBooking.get(b.id);
    const workerConfirmed = cash?.status === 'CONFIRMED';
    // Cash that was confirmed counts as cash expected even if online money arrived later
    const expected = workerConfirmed ? Number(cash!.amountPaise) : due;
    if (expected <= 0) continue;
    row.cashJobs++;
    row.cashExpectedPaise += expected;
    const customerWhen = customerAt.get(b.id);
    if (customerWhen) { row.customerConfirmed.count++; row.customerConfirmed.paise += expected; }
    if (workerConfirmed) { row.workerConfirmed.count++; row.workerConfirmed.paise += Number(cash!.amountPaise); }
    const amountDiffers = workerConfirmed && Number(cash!.amountPaise) !== due && due > 0;
    // Paid in full online AND confirmed in cash: the customer paid twice, whatever the amount due says now
    const paidTwice = !amountDiffers && workerConfirmed && online > 0 && online + Number(cash!.amountPaise) > Number(b.totalPaise);
    const customerSaysPaid = Boolean(customerWhen) && !workerConfirmed && now.getTime() - customerWhen!.getTime() > afterMs;
    if (amountDiffers) { row.mismatches.count++; row.mismatches.amountDiffers++; row.mismatches.paise += Math.abs(due - Number(cash!.amountPaise)); }
    if (paidTwice) { row.mismatches.count++; row.mismatches.amountDiffers++; row.mismatches.paise += online + Number(cash!.amountPaise) - Number(b.totalPaise); }
    if (customerSaysPaid) { row.mismatches.count++; row.mismatches.customerSaysPaidWorkerNotConfirmed++; row.mismatches.paise += expected; }
    if (workerConfirmed && !customerWhen) row.workerOnlyConfirmations++;
    if (!workerConfirmed && !customerWhen && now.getTime() - (b.completedAt as Date).getTime() > DAY_MS) {
      row.unconfirmedOver24h.count++;
      row.unconfirmedOver24h.paise += expected;
    }
  }

  const rows = [...rowsByKey.values()].sort((a, b) => (a.day === b.day ? a.workerName.localeCompare(b.workerName) : a.day.localeCompare(b.day)));
  const totals = rows.reduce((t, r) => ({
    jobsCompleted: t.jobsCompleted + r.jobsCompleted,
    cashJobs: t.cashJobs + r.cashJobs,
    cashExpectedPaise: t.cashExpectedPaise + r.cashExpectedPaise,
    customerConfirmedPaise: t.customerConfirmedPaise + r.customerConfirmed.paise,
    workerConfirmedPaise: t.workerConfirmedPaise + r.workerConfirmed.paise,
    mismatches: t.mismatches + r.mismatches.count,
    mismatchPaise: t.mismatchPaise + r.mismatches.paise,
    workerOnlyConfirmations: t.workerOnlyConfirmations + r.workerOnlyConfirmations,
    unconfirmedOver24hCount: t.unconfirmedOver24hCount + r.unconfirmedOver24h.count,
  }), { jobsCompleted: 0, cashJobs: 0, cashExpectedPaise: 0, customerConfirmedPaise: 0, workerConfirmedPaise: 0, mismatches: 0, mismatchPaise: 0, workerOnlyConfirmations: 0, unconfirmedOver24hCount: 0 });
  return { from: input.from, to: input.to, generatedAt: now.toISOString(), rows, truncated, totals };
}

/** The number the pilot-health trigger uses: mismatches among the jobs completed on one India day. */
export async function cashMismatchesForDay(prisma: PrismaClient, day: string, now: Date, unconfirmedAfterHours: number): Promise<{ count: number; paise: number }> {
  const result = await buildCashReconciliation(prisma, { from: day, to: day, now, unconfirmedAfterHours });
  return { count: result.totals.mismatches, paise: result.totals.mismatchPaise };
}

const CSV_COLUMNS = [
  'day', 'worker_id', 'worker_name', 'worker_phone_masked', 'jobs_completed', 'cash_jobs',
  'cash_expected_paise', 'cash_expected_rupees', 'customer_confirmed_count', 'customer_confirmed_paise',
  'worker_confirmed_count', 'worker_confirmed_paise', 'mismatches', 'mismatch_paise', 'mismatch_amount_differs',
  'mismatch_customer_paid_worker_not_confirmed', 'worker_only_confirmations',
  'unconfirmed_over_24h_count', 'unconfirmed_over_24h_paise', 'worker_unsettled_over_24h_paise',
] as const;

/** A spreadsheet must never run a name as a formula. */
const csvCell = (value: string | number): string => {
  let text = String(value);
  if (/^[=+\-@\t\r]/.test(text)) text = `'${text}`;
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
};

export function reconciliationToCsv(report: Reconciliation): string {
  const lines = [CSV_COLUMNS.join(',')];
  for (const r of report.rows) {
    lines.push([
      r.day, r.workerId, r.workerName, r.workerPhone, r.jobsCompleted, r.cashJobs,
      r.cashExpectedPaise, (r.cashExpectedPaise / 100).toFixed(2), r.customerConfirmed.count, r.customerConfirmed.paise,
      r.workerConfirmed.count, r.workerConfirmed.paise, r.mismatches.count, r.mismatches.paise, r.mismatches.amountDiffers,
      r.mismatches.customerSaysPaidWorkerNotConfirmed, r.workerOnlyConfirmations,
      r.unconfirmedOver24h.count, r.unconfirmedOver24h.paise, r.workerUnsettledOver24hPaise,
    ].map(csvCell).join(','));
  }
  return lines.join('\r\n') + '\r\n';
}
