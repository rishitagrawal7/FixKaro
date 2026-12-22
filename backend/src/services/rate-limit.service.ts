import { otpDailyCaps } from '../config/pilot-settings.js';
import { PrismaClient } from '@prisma/client';
import { assertAllowedTestDatabase } from '../utils/test-db-guard.js';

/**
 * TEST_RATE_LIMIT_MULTIPLIER and TEST_DISABLE_OTP_COOLDOWN loosen login protection, so they work
 * only in a test run (never NODE_ENV=production) against a test database on this machine (or CI's).
 * Anything else ignores them, so a stray variable on a server changes nothing.
 */
export function isTestOverrideAllowed(): boolean {
  if (process.env.NODE_ENV !== 'test') return false;
  const dbUrl = process.env.DATABASE_URL;
  if (!dbUrl) return false;
  try {
    assertAllowedTestDatabase(dbUrl);
    const host = new URL(dbUrl).hostname;
    return ['localhost', '127.0.0.1', '::1', '[::1]'].includes(host);
  } catch {
    return false;
  }
}

export interface RateLimitResult {
  allowed: boolean;
  remaining: number;
  retryAfter: number;
  /** Requests counted in this window including this one, and the limit that applied (atomic path only) */
  count?: number;
  limit?: number;
}

const memoryRateLimit = new Map<string, { points: number; expireAt: number }>();

export async function consumeDbRateLimit(
  prisma: PrismaClient,
  key: string,
  maxRequests: number,
  windowMs: number
): Promise<RateLimitResult> {
  const testMult =
    isTestOverrideAllowed() && Number(process.env.TEST_RATE_LIMIT_MULTIPLIER) > 1
      ? Math.floor(Number(process.env.TEST_RATE_LIMIT_MULTIPLIER))
      : 1;
  const effectiveMax = maxRequests * testMult;
  const now = Date.now();
  // One statement counts and decides, so parallel requests cannot all see "under the limit"
  // (an SMS-spend burst, or unlimited parallel OTP guesses). Test doubles without raw SQL keep the old path.
  if (typeof (prisma as any).$queryRaw === 'function') {
    try {
      const rows = await prisma.$queryRaw<{ points: number; expire_at: Date }[]>`
        INSERT INTO rate_limit_records (id, key, points, expire_at, created_at, updated_at)
        VALUES (gen_random_uuid(), ${key}, 1, ${new Date(now + windowMs)}, now(), now())
        ON CONFLICT (key) DO UPDATE SET
          points = CASE WHEN rate_limit_records.expire_at <= now() THEN 1 ELSE rate_limit_records.points + 1 END,
          expire_at = CASE WHEN rate_limit_records.expire_at <= now() THEN EXCLUDED.expire_at ELSE rate_limit_records.expire_at END,
          updated_at = now()
        RETURNING points, expire_at`;
      if (rows.length === 1) {
        const points = Number(rows[0].points);
        const retryAfter = Math.max(1, Math.ceil((new Date(rows[0].expire_at).getTime() - Date.now()) / 1000));
        if (points > effectiveMax) return { allowed: false, remaining: 0, retryAfter, count: points, limit: effectiveMax };
        return { allowed: true, remaining: Math.max(0, effectiveMax - points), retryAfter, count: points, limit: effectiveMax };
      }
    } catch (err) {
      // Never fall back to the racy path: a broken limiter must be seen (an error), in every environment
      throw err;
    }
  }
  try {
    const existing = await prisma.rateLimitRecord.findUnique({
      where: { key }
    });

    if (existing && existing.expireAt.getTime() > now) {
      if (existing.points >= effectiveMax) {
        const retryAfter = Math.max(1, Math.ceil((existing.expireAt.getTime() - now) / 1000));
        return { allowed: false, remaining: 0, retryAfter };
      }

      const updated = await prisma.rateLimitRecord.update({
        where: { key },
        data: { points: { increment: 1 } }
      });

      return {
        allowed: true,
        remaining: Math.max(0, effectiveMax - updated.points),
        retryAfter: Math.max(1, Math.ceil((existing.expireAt.getTime() - now) / 1000))
      };
    }

    const expireAt = new Date(now + windowMs);
    await prisma.rateLimitRecord.upsert({
      where: { key },
      update: { points: 1, expireAt },
      create: { key, points: 1, expireAt }
    });

    return {
      allowed: true,
      remaining: effectiveMax - 1,
      retryAfter: Math.ceil(windowMs / 1000)
    };
  } catch (err) {
    if (process.env.NODE_ENV === 'production') {
      throw err;
    }
    const item = memoryRateLimit.get(key);
    if (item && item.expireAt > now) {
      if (item.points >= effectiveMax) {
        const retryAfter = Math.max(1, Math.ceil((item.expireAt - now) / 1000));
        return { allowed: false, remaining: 0, retryAfter };
      }
      item.points += 1;
      return {
        allowed: true,
        remaining: Math.max(0, effectiveMax - item.points),
        retryAfter: Math.max(1, Math.ceil((item.expireAt - now) / 1000))
      };
    }

    const expireAt = now + windowMs;
    memoryRateLimit.set(key, { points: 1, expireAt });
    return {
      allowed: true,
      remaining: effectiveMax - 1,
      retryAfter: Math.ceil(windowMs / 1000)
    };
  }
}

const DAY_MS = 24 * 3600_000;
const DEVICE_ID = /^[A-Za-z0-9._:-]{8,100}$/;

/**
 * The daily SMS caps (per phone, per device, per IP), counted in the same atomic way as the short limits.
 * Returns what to tell the caller when one is used up, or null. Every call that sends an SMS code asks first.
 */
export async function otpDailyCapDenial(
  prisma: PrismaClient,
  input: { phone: string; ip: string | undefined; deviceId: string | string[] | undefined }
): Promise<{ retryAfter: number; message: string } | null> {
  // The shared test database keeps day counters for 24 hours, so suites that send many codes from one test address
  // would trip them: tests that cover the caps switch them on explicitly
  if (isTestOverrideAllowed() && process.env.TEST_ENFORCE_OTP_DAILY_CAPS !== 'true') return null;
  const caps = otpDailyCaps();
  const rawDevice = Array.isArray(input.deviceId) ? input.deviceId[0] : input.deviceId;
  const device = rawDevice && DEVICE_ID.test(rawDevice) ? rawDevice : null;
  // The sender's own address and device are charged first, so one address cannot use up another person's phone cap
  // for long: it runs out of its own allowance before it can burn the phone's
  const checks: [string, number][] = [
    [`otp:day:ip:${input.ip || 'unknown'}`, caps.perIp],
    ...(device ? [[`otp:day:device:${device}`, caps.perDevice] as [string, number]] : []),
    [`otp:day:phone:${input.phone}`, caps.perPhone],
  ];
  const kinds = ['ip', 'device', 'phone'];
  for (const [key, max] of checks) {
    const result = await consumeDbRateLimit(prisma, key, max, DAY_MS);
    if (!result.allowed) {
      // Visible to the admins: the first refusal of each window leaves one audit row, with counts only (never a phone
      // number, device id or address), so the log shows which cap tripped without being flooded by repeats
      if (result.count === (result.limit ?? max) + 1) {
        const cap = kinds.find((k) => key.startsWith(`otp:day:${k}:`)) ?? 'unknown';
        await prisma.auditLog.create({
          data: { action: 'OTP_DAILY_CAP_HIT', entityType: 'RateLimit', newState: { cap, limit: result.limit ?? max, windowHours: 24 } },
        }).catch((err: any) => { console.error('[otp] could not write the daily cap audit row:', err?.code ?? err?.name); });
        console.warn(`[otp] daily cap hit: ${cap} cap of ${result.limit ?? max} per 24 h`);
      }
      return { retryAfter: result.retryAfter, message: 'Too many codes were requested today. Please try again tomorrow, or contact support.' };
    }
  }
  return null;
}

export async function checkOtpResendCooldown(
  prisma: PrismaClient,
  phone: string,
  cooldownSeconds = 60
): Promise<{ allowed: boolean; retryAfter: number }> {
  if (isTestOverrideAllowed() && process.env.TEST_DISABLE_OTP_COOLDOWN === 'true') {
    return { allowed: true, retryAfter: 0 };
  }
  try {
    const latestOtp = await prisma.otpVerification.findFirst({
      where: { phone },
      orderBy: { createdAt: 'desc' }
    });

    if (!latestOtp) {
      return { allowed: true, retryAfter: 0 };
    }

    const elapsedMs = Date.now() - latestOtp.createdAt.getTime();
    const cooldownMs = cooldownSeconds * 1000;
    if (elapsedMs < cooldownMs) {
      const retryAfter = Math.max(1, Math.ceil((cooldownMs - elapsedMs) / 1000));
      return { allowed: false, retryAfter };
    }

    return { allowed: true, retryAfter: 0 };
  } catch {
    return { allowed: true, retryAfter: 0 };
  }
}
