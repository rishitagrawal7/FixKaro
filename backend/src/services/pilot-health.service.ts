/**
 * Pilot health: the stop triggers of docs/pilot-ops/PILOT_WEEK1_OPS.md section 4, as numbers an admin can read in
 * one call. Read-only, counts and percentages only: no names, phone numbers, ids or amounts.
 * Each trigger is { key, label, value, unit, threshold, breached, window, note }, so a dashboard or a person can
 * go straight from "breached" to the flag to flip (docs/PILOT_REMAINING.md, runbook mapping).
 */
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { pilotHealthThresholds, PilotHealthThresholds } from '../config/pilot-settings.js';
import { readinessWindow, ReadinessWindow } from './readiness-history.js';
import { istDate } from '../utils/ist.js';
import { cashMismatchesForDay } from './cash-reconciliation.service.js';

const IST_OFFSET_MS = 5.5 * 60 * 60 * 1000;
/** The start of the India calendar day that contains `at`, as a UTC instant. */
export function istDayStart(at: Date): Date {
  const day = istDate(at);
  return new Date(new Date(`${day}T00:00:00.000Z`).getTime() - IST_OFFSET_MS);
}

export interface Trigger {
  key: string;
  label: string;
  value: number | null;
  unit: 'count' | 'percent' | 'manual';
  threshold: number | 'manual';
  breached: boolean;
  window: string;
  /** What the number is made of, and when it cannot trip */
  note: string;
  /** The inputs behind a percentage */
  sample?: number;
}

const pct = (part: number, whole: number) => (whole > 0 ? Math.round((part / whole) * 1000) / 10 : 0);

export interface PilotHealth {
  generatedAt: string;
  istDay: string;
  anyBreached: boolean;
  breachedKeys: string[];
  triggers: Trigger[];
  info: {
    bookings: { first20: { sample: number; cancelled: number; failed: number }; last24h: { created: number; cancelled: number; failed: number; completed: number } };
    login: { truecaller15m: { succeeded: number; failed: number }; otp15m: { succeeded: number; failed: number } };
    ready: ReadinessWindow;
    otpDailyCapHits: { today: number; last15m: number; byCapToday: Record<string, number> };
    support: { openTickets: number; openSos: number };
    webBookingHoldsPending: number;
  };
  thresholds: PilotHealthThresholds;
}

export async function computePilotHealth(prisma: PrismaClient, now: Date = new Date()): Promise<PilotHealth> {
  const t = pilotHealthThresholds();
  const dayStart = istDayStart(now);
  const since24h = new Date(now.getTime() - 24 * 3600_000);
  const since15m = new Date(now.getTime() - 15 * 60_000);
  const maxOtpAttempts = getEnv().MAX_OTP_ATTEMPTS;

  const real = { isTestBooking: false };
  const [first20, created24, cancelled24, failed24, completed24] = await Promise.all([
    prisma.booking.findMany({ where: real, orderBy: { createdAt: 'asc' }, take: 20, select: { status: true } }),
    prisma.booking.count({ where: { ...real, createdAt: { gte: since24h } } }),
    prisma.booking.count({ where: { ...real, createdAt: { gte: since24h }, status: 'CANCELLED' } }),
    prisma.booking.count({ where: { ...real, createdAt: { gte: since24h }, status: 'PAYMENT_FAILED' } }),
    prisma.booking.count({ where: { ...real, createdAt: { gte: since24h }, status: 'COMPLETED' } }),
  ]);
  const first20Cancelled = first20.filter((b) => b.status === 'CANCELLED').length;
  const first20Failed = first20.filter((b) => b.status === 'PAYMENT_FAILED').length;

  const [tcOk, tcFail, otpRows] = await Promise.all([
    prisma.auditLog.count({ where: { action: 'TRUECALLER_LOGIN_SUCCEEDED', createdAt: { gte: since15m } } }),
    prisma.auditLog.count({ where: { action: 'TRUECALLER_LOGIN_FAILED', createdAt: { gte: since15m } } }),
    prisma.otpVerification.findMany({ where: { createdAt: { gte: since15m } }, select: { isUsed: true, attempts: true } }),
  ]);
  // A code that was used up by too many wrong tries is a failure; a code that was used by a right one is a success;
  // a code nobody tried yet is neither.
  const otpFail = otpRows.filter((r) => r.attempts > 0 && (!r.isUsed || r.attempts >= maxOtpAttempts)).length;
  const otpOk = otpRows.filter((r) => r.isUsed && r.attempts < maxOtpAttempts).length;

  const [noShowsToday, complaintTickets, disputes, capToday, capRecent, openCustomerTickets, openWorkerTickets, openSos, holds] = await Promise.all([
    prisma.auditLog.count({ where: { action: 'CUSTOMER_REPORTED_WORKER_NO_SHOW', createdAt: { gte: dayStart } } }),
    prisma.customerSupportTicket.count({ where: { createdAt: { gte: dayStart }, raisedByRole: 'CUSTOMER', bookingId: { not: null }, NOT: { category: 'CUSTOMER_NO_SHOW' } } }),
    prisma.supportDispute.count({ where: { createdAt: { gte: dayStart } } }),
    prisma.auditLog.findMany({ where: { action: 'OTP_DAILY_CAP_HIT', createdAt: { gte: dayStart } }, select: { newState: true, createdAt: true } }),
    prisma.auditLog.count({ where: { action: 'OTP_DAILY_CAP_HIT', createdAt: { gte: since15m } } }),
    prisma.customerSupportTicket.count({ where: { status: { notIn: ['RESOLVED', 'CLOSED'] } } }),
    prisma.workerSupportTicket.count({ where: { status: { notIn: ['RESOLVED', 'CLOSED'] } } }),
    prisma.customerSosIncident.count({ where: { status: { in: ['ACTIVE', 'ACKNOWLEDGED', 'DISPATCHED_RESPONDER'] } } }),
    prisma.webBookingHold.count({ where: { status: 'PENDING_APP_CONFIRM', expiresAt: { gt: now } } }),
  ]);
  const byCapToday: Record<string, number> = {};
  for (const row of capToday) {
    const cap = String((row.newState as { cap?: string } | null)?.cap ?? 'unknown');
    byCapToday[cap] = (byCapToday[cap] ?? 0) + 1;
  }

  const cashToday = await cashMismatchesForDay(prisma, istDate(now), now, t.cashUnconfirmedAfterHours);
  const cashMismatchesToday = cashToday.count;
  const cashMismatchRupeesToday = Math.round(cashToday.paise / 100);
  const complaintsToday = complaintTickets + disputes;

  const first20Bad = first20Cancelled + first20Failed;
  const first20Pct = pct(first20Bad, first20.length);
  const last24Bad = cancelled24 + failed24;
  const last24Pct = pct(last24Bad, created24);
  const tcAttempts = tcOk + tcFail;
  const otpAttempts = otpOk + otpFail;
  const tcFailPct = pct(tcFail, tcAttempts);
  const otpFailPct = pct(otpFail, otpAttempts);

  const triggers: Trigger[] = [
    {
      key: 'p0_manual', label: 'Safety incident, double charge, leaked data or key', value: null, unit: 'manual', threshold: 'manual', breached: false, window: 'any time',
      note: `Judged by a person. Open SOS alerts now: ${openSos} (must be zero).`,
    },
    {
      key: 'cash_mismatch_today', label: 'Cash mismatches today', value: cashMismatchesToday, unit: 'count', threshold: t.cashMismatchPerDay,
      breached: cashMismatchesToday > t.cashMismatchPerDay, window: 'India calendar day',
      note: 'Completed cash jobs today where the confirmed amount differs from what was due, or the customer says the cash was handed over and the worker has not confirmed it after the configured hours. One-sided worker confirmations are in the reconciliation report, not counted here.',
    },
    {
      key: 'cash_mismatch_amount_today', label: 'Cash that does not add up today, in rupees', value: cashMismatchRupeesToday, unit: 'count', threshold: t.cashMismatchRupeesPerDay,
      breached: cashMismatchRupeesToday > t.cashMismatchRupeesPerDay, window: 'India calendar day',
      note: 'The runbook money trigger (over 500 rupees): the amount differences plus the cash a customer says was handed over that the worker has not confirmed. Rupees, rounded.',
    },
    {
      key: 'cancel_fail_first20', label: 'Cancelled or failed share of the first 20 bookings', value: first20Pct, unit: 'percent', threshold: t.cancelFailPctFirst20,
      breached: first20.length >= t.cancelFailMinSample && first20Pct > t.cancelFailPctFirst20, window: 'first 20 real bookings ever', sample: first20.length,
      note: `Cancelled plus payment-failed, of the first 20 non-test bookings. Cannot trip with fewer than ${t.cancelFailMinSample} bookings.`,
    },
    {
      key: 'cancel_fail_last24h', label: 'Cancelled or failed share of bookings made in the last 24 hours', value: last24Pct, unit: 'percent', threshold: t.cancelFailPctLast24h,
      breached: created24 >= t.cancelFailMinSample && last24Pct > t.cancelFailPctLast24h, window: 'last 24 hours', sample: created24,
      note: `Cannot trip with fewer than ${t.cancelFailMinSample} bookings.`,
    },
    {
      key: 'worker_complaints_today', label: 'Complaints about professionals today', value: complaintsToday, unit: 'count', threshold: t.workerComplaintsPerDay,
      breached: complaintsToday > t.workerComplaintsPerDay, window: 'India calendar day',
      note: `Customer support tickets about a booking plus disputes opened today. Reported worker no-shows today (counted separately): ${noShowsToday}.`,
    },
    {
      key: 'login_fail_truecaller_15m', label: 'Truecaller login failure rate', value: tcFailPct, unit: 'percent', threshold: t.loginFailPct15m,
      breached: tcAttempts >= t.loginMinAttempts15m && tcFailPct > t.loginFailPct15m, window: 'last 15 minutes', sample: tcAttempts,
      note: `Cannot trip with fewer than ${t.loginMinAttempts15m} attempts. Flag to flip: login_truecaller_enabled.`,
    },
    {
      key: 'login_fail_otp_15m', label: 'OTP login failure rate', value: otpFailPct, unit: 'percent', threshold: t.loginFailPct15m,
      breached: otpAttempts >= t.loginMinAttempts15m && otpFailPct > t.loginFailPct15m, window: 'last 15 minutes', sample: otpAttempts,
      note: `Codes sent in the window that were used up by wrong tries, or tried wrongly and still open, against codes used correctly. Cannot trip with fewer than ${t.loginMinAttempts15m} attempts.`,
    },
  ];

  const breachedKeys = triggers.filter((x) => x.breached).map((x) => x.key);
  return {
    generatedAt: now.toISOString(),
    istDay: istDate(now),
    anyBreached: breachedKeys.length > 0,
    breachedKeys,
    triggers,
    info: {
      bookings: {
        first20: { sample: first20.length, cancelled: first20Cancelled, failed: first20Failed },
        last24h: { created: created24, cancelled: cancelled24, failed: failed24, completed: completed24 },
      },
      login: { truecaller15m: { succeeded: tcOk, failed: tcFail }, otp15m: { succeeded: otpOk, failed: otpFail } },
      ready: readinessWindow(15, now.getTime()),
      otpDailyCapHits: { today: capToday.length, last15m: capRecent, byCapToday },
      support: { openTickets: openCustomerTickets + openWorkerTickets, openSos },
      webBookingHoldsPending: holds,
    },
    thresholds: t,
  };
}
