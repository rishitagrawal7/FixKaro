import { PrismaClient } from '@prisma/client';

export interface RateLimitResult {
  allowed: boolean;
  remaining: number;
  retryAfter: number;
}

const memoryRateLimit = new Map<string, { points: number; expireAt: number }>();

export async function consumeDbRateLimit(
  prisma: PrismaClient,
  key: string,
  maxRequests: number,
  windowMs: number
): Promise<RateLimitResult> {
  const testMult =
    process.env.NODE_ENV === 'test' && Number(process.env.TEST_RATE_LIMIT_MULTIPLIER) > 1
      ? Math.floor(Number(process.env.TEST_RATE_LIMIT_MULTIPLIER))
      : 1;
  const effectiveMax = maxRequests * testMult;
  const now = Date.now();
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

export async function checkOtpResendCooldown(
  prisma: PrismaClient,
  phone: string,
  cooldownSeconds = 60
): Promise<{ allowed: boolean; retryAfter: number }> {
  if (process.env.NODE_ENV === 'test' && process.env.TEST_DISABLE_OTP_COOLDOWN === 'true') {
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
