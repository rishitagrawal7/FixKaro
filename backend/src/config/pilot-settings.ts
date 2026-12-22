/**
 * Values the pilot changes by editing prisma/pilot_config.json, without a code change.
 * PILOT_CONFIG_PATH points elsewhere in tests.
 */
import fs from 'node:fs';
import path from 'node:path';

const cache = new Map<string, number>();

/** GST on the service price, in basis points (1800 = 18%). */
export function gstBasisPoints(): number {
  const file = process.env.PILOT_CONFIG_PATH || path.resolve(process.cwd(), 'prisma', 'pilot_config.json');
  const cached = cache.get(file);
  if (cached !== undefined) return cached;
  const percent = JSON.parse(fs.readFileSync(file, 'utf8')).gstPercent;
  // No fallback: a missing value must stop pricing rather than charge a guessed tax
  if (typeof percent !== 'number' || percent < 0 || percent > 28) {
    throw new Error('pilot_config.json: gstPercent must be a number from 0 to 28');
  }
  const basisPoints = Math.round(percent * 100);
  cache.set(file, basisPoints);
  return basisPoints;
}

export const gstPercent = () => gstBasisPoints() / 100;

export interface PilotHealthThresholds {
  cashMismatchPerDay: number;
  /** The runbook's money stop trigger: cash that does not add up by more than this many rupees in a day */
  cashMismatchRupeesPerDay: number;
  cancelFailPctFirst20: number;
  cancelFailPctLast24h: number;
  /** Fewer bookings than this: the percentage is shown but cannot trip the trigger (one cancel of two is not a signal) */
  cancelFailMinSample: number;
  workerComplaintsPerDay: number;
  loginFailPct15m: number;
  /** Fewer login attempts than this in 15 minutes cannot trip the login trigger */
  loginMinAttempts15m: number;
  /** A customer who says the cash was handed over, but the worker has not confirmed it after this many hours, counts as a mismatch */
  cashUnconfirmedAfterHours: number;
}

const DEFAULT_PILOT_HEALTH: PilotHealthThresholds = {
  cashMismatchPerDay: 2,
  cashMismatchRupeesPerDay: 500,
  cancelFailPctFirst20: 30,
  cancelFailPctLast24h: 30,
  cancelFailMinSample: 5,
  workerComplaintsPerDay: 3,
  loginFailPct15m: 20,
  loginMinAttempts15m: 5,
  cashUnconfirmedAfterHours: 2,
};

/**
 * The stop-trigger thresholds of the launch-day runbook, from pilot_config.json "pilotHealth". A missing or invalid
 * value uses the default above. Read on every call, so an edit applies at once.
 */
export function pilotHealthThresholds(): PilotHealthThresholds {
  const file = process.env.PILOT_CONFIG_PATH || path.resolve(process.cwd(), 'prisma', 'pilot_config.json');
  let raw: Record<string, unknown> = {};
  try {
    raw = JSON.parse(fs.readFileSync(file, 'utf8')).pilotHealth ?? {};
  } catch {
    raw = {};
  }
  const out = { ...DEFAULT_PILOT_HEALTH } as Record<string, number>;
  for (const key of Object.keys(DEFAULT_PILOT_HEALTH) as (keyof PilotHealthThresholds)[]) {
    const value = raw[key];
    if (typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 100000) out[key] = value;
  }
  return out as unknown as PilotHealthThresholds;
}

export interface OtpDailyCaps { perPhone: number; perDevice: number; perIp: number }
// A pilot area shares mobile-network addresses between many people, so the per-address cap is generous
const DEFAULT_OTP_DAILY_CAPS: OtpDailyCaps = { perPhone: 10, perDevice: 20, perIp: 300 };

/**
 * Hard daily limits on SMS codes sent (each SMS costs money): per phone number, per device and per IP
 * address, over 24 hours. From pilot_config.json "otpDailyCaps"; a missing or invalid value uses the
 * default above, never "no limit". Read on every call so an edit applies at the next restart of the file cache.
 */
export function otpDailyCaps(): OtpDailyCaps {
  const file = process.env.PILOT_CONFIG_PATH || path.resolve(process.cwd(), 'prisma', 'pilot_config.json');
  try {
    const caps = JSON.parse(fs.readFileSync(file, 'utf8')).otpDailyCaps ?? {};
    const pick = (value: unknown, fallback: number) => (Number.isInteger(value) && (value as number) >= 1 && (value as number) <= 1000 ? (value as number) : fallback);
    return { perPhone: pick(caps.perPhone, DEFAULT_OTP_DAILY_CAPS.perPhone), perDevice: pick(caps.perDevice, DEFAULT_OTP_DAILY_CAPS.perDevice), perIp: pick(caps.perIp, DEFAULT_OTP_DAILY_CAPS.perIp) };
  } catch {
    return DEFAULT_OTP_DAILY_CAPS;
  }
}
