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
