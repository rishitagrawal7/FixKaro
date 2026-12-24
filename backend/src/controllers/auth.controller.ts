import { maskPhone, underAgeError } from '../services/privacy.service.js';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { hashValue, generateOtp, generateRandomToken, signJwt, verifyJwt, constantTimeCompare } from '../utils/crypto.js';
import { getSmsProvider, DevTestSmsProvider } from '../services/sms.service.js';
import { consumeDbRateLimit, checkOtpResendCooldown, otpDailyCapDenial } from '../services/rate-limit.service.js';
import { shouldSkipOtpForDemoPhone } from '../utils/dev-skip-otp.util.js';
import { SessionMeta, newSession, reverifyReason, deviceFromRequest, refreshExpiry } from '../services/session.service.js';

// Phone normalization helper (+91XXXXXXXXXX)
export function normalizeIndianPhone(input: string): string {
  const digitsOnly = input.replace(/\D/g, '');
  if (digitsOnly.length === 10 && /^[6-9]/.test(digitsOnly)) {
    return `+91${digitsOnly}`;
  }
  if (digitsOnly.length === 12 && digitsOnly.startsWith('91') && /^91[6-9]/.test(digitsOnly)) {
    return `+${digitsOnly}`;
  }
  throw new Error('Invalid Indian mobile phone number. Must be a valid 10-digit mobile number starting with 6-9.');
}

// Request Schemas
const requestOtpSchema = z.object({
  phone: z.string().transform((val, ctx) => {
    try {
      return normalizeIndianPhone(val);
    } catch (err) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: (err as Error).message
      });
      return z.NEVER;
    }
  }),
  consentTimestamp: z.string().optional(),
  ageConfirmed: z.boolean().optional()
});

const verifyOtpSchema = z.object({
  phone: z.string().transform((val, ctx) => {
    try {
      return normalizeIndianPhone(val);
    } catch (err) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: (err as Error).message
      });
      return z.NEVER;
    }
  }),
  otp: z.string().regex(/^\d{6}$/, 'OTP must be exactly 6 digits')
});

const refreshTokenSchema = z.object({
  refreshToken: z.string().min(1, 'Refresh token is required')
});

let prismaClient: PrismaClient | null = null;

export function setAuthPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for AuthController');
  }
  return prismaClient;
}

/** Runs a statement again after a short random pause if Postgres stopped it as a deadlock victim (40P01). */
async function retryOnDeadlock<T>(run: () => Promise<T>): Promise<T> {
  for (let attempt = 0; ; attempt++) {
    try {
      return await run();
    } catch (err: any) {
      if (attempt < 4 && String(err?.meta?.code ?? err?.code) === '40P01') {
        await new Promise((resolve) => setTimeout(resolve, 5 + Math.floor(Math.random() * 25)));
        continue;
      }
      throw err;
    }
  }
}

/** Ends the named sessions (the oldest ones, when a person is over the session limit), locking them in id order like revokeAllRefreshTokens. */
export async function revokeRefreshTokensById(prisma: PrismaClient, ids: string[]): Promise<void> {
  if (!ids.length) return;
  if (typeof (prisma as any).$executeRaw !== 'function') {
    if (typeof (prisma as any).refreshToken?.updateMany === 'function') await prisma.refreshToken.updateMany({ where: { id: { in: ids } }, data: { isRevoked: true } });
    return;
  }
  await retryOnDeadlock(() => prisma.$executeRaw`
    UPDATE refresh_tokens SET is_revoked = true
    WHERE id IN (SELECT id FROM refresh_tokens WHERE id = ANY(${ids}::uuid[]) AND is_revoked = false ORDER BY id FOR UPDATE)`);
}

/**
 * Ends every live session of a person (the "stolen token" response). Every statement that changes several of one
 * person's sessions locks them in id order (ORDER BY id FOR UPDATE), so two of them running at once wait for each
 * other instead of deadlocking.
 */
export async function revokeAllRefreshTokens(prisma: PrismaClient, userId: string): Promise<void> {
  if (typeof (prisma as any).$executeRaw !== 'function') {
    if (typeof (prisma as any).refreshToken?.updateMany === 'function') await prisma.refreshToken.updateMany({ where: { userId }, data: { isRevoked: true } });
    return;
  }
  await retryOnDeadlock(() => prisma.$executeRaw`
    UPDATE refresh_tokens SET is_revoked = true
    WHERE id IN (SELECT id FROM refresh_tokens WHERE user_id = ${userId}::uuid AND is_revoked = false ORDER BY id FOR UPDATE)`);
}

/**
 * Stores a new refresh token (retiring the one it replaces, if any), then revokes all but the
 * newest `maxSessions`. Each step is one statement, with no lock held across them: a lock on the
 * user, held by an interactive transaction, made every concurrent login for that user wait while
 * holding a pool connection (starving all other requests), and a transaction Prisma had given up
 * on could keep that lock for hours. Returns false when the replaced token was already used.
 */
export async function issueRefreshToken(
  prisma: PrismaClient,
  data: {
    userId: string; tokenHash: string; expiresAt: Date;
    sessionId?: string; deviceId?: string | null; deviceLabel?: string | null; clientKind?: string; verifiedAt?: Date;
  },
  maxSessions = 5,
  replaces?: { id: string; tokenHash: string }
): Promise<boolean> {
  if (replaces && typeof (prisma as any).$queryRaw === 'function') {
    // Retire the old token and store the new one in one statement: a second use of the old token
    // then waits for it, sees it used, and its "stolen" sweep also catches the new one
    const issued = await prisma.$queryRaw<{ id: string }[]>`
      WITH retired AS (
        UPDATE refresh_tokens SET is_revoked = true
        WHERE id = ${replaces.id}::uuid AND token_hash = ${replaces.tokenHash} AND is_revoked = false
        RETURNING user_id, COALESCE(session_id, id) AS session_id, device_id, device_label, client_kind, COALESCE(verified_at, created_at) AS verified_at
      )
      INSERT INTO refresh_tokens (id, user_id, token_hash, expires_at, session_id, device_id, device_label, client_kind, verified_at, last_used_at)
      SELECT gen_random_uuid(), user_id, ${data.tokenHash}, ${data.expiresAt}, session_id, device_id, device_label, client_kind, verified_at, NOW() FROM retired
      RETURNING id`;
    if (issued.length === 0) {
      // Already used: treat it as stolen and end every session
      await revokeAllRefreshTokens(prisma, data.userId);
      return false;
    }
  } else if (replaces) {
    const rotated = typeof prisma.refreshToken?.updateMany === 'function'
      ? await prisma.refreshToken.updateMany({ where: { id: replaces.id, tokenHash: replaces.tokenHash, isRevoked: false }, data: { isRevoked: true } })
      : (await prisma.refreshToken.update({ where: { id: replaces.id }, data: { isRevoked: true } }), { count: 1 });
    if (rotated.count === 0) {
      await revokeAllRefreshTokens(prisma, data.userId);
      return false;
    }
    await prisma.refreshToken.create({ data });
  } else {
    await prisma.refreshToken.create({ data: { ...data, verifiedAt: data.verifiedAt ?? new Date(), lastUsedAt: new Date() } });
  }

  if (typeof (prisma as any).$executeRaw !== 'function') return true;
  // Keep the newest few. Every login runs this after its own insert, so the last one to run sees
  // them all; two at once that lock the same rows in another order make Postgres stop one (40P01)
  // The rows to retire are locked in id order (ORDER BY id FOR UPDATE), so two of these running at once take the
  // same locks in the same order and wait for each other instead of deadlocking. If Postgres still stops one
  // (40P01), it is run again after a short random pause.
  const trim = () => prisma.$executeRaw`
    UPDATE refresh_tokens SET is_revoked = true
    WHERE id IN (
      SELECT id FROM refresh_tokens
      WHERE user_id = ${data.userId}::uuid AND is_revoked = false AND id NOT IN (
        SELECT id FROM refresh_tokens
        WHERE user_id = ${data.userId}::uuid AND is_revoked = false AND expires_at > NOW()
        ORDER BY created_at DESC, id DESC
        LIMIT ${maxSessions}
      )
      ORDER BY id
      FOR UPDATE
    )`;
  await retryOnDeadlock(trim);
  return true;
}

export async function requestOtpHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = requestOtpSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { phone, consentTimestamp, ageConfirmed } = parseResult.data;
  // Refused when the person says they are under age; REQUIRE_AGE_CONFIRMATION is turned on once the apps send it
  if (ageConfirmed === false || (process.env.REQUIRE_AGE_CONFIRMATION === 'true' && ageConfirmed !== true)) {
    return reply.status(400).send(underAgeError(request.id));
  }
  const prisma = getPrisma();
  const env = getEnv();

  const cooldown = await checkOtpResendCooldown(prisma, phone, 60);
  if (!cooldown.allowed) {
    reply.header('Retry-After', cooldown.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: `Please wait ${cooldown.retryAfter} seconds before requesting another OTP.`,
        retryAfter: cooldown.retryAfter,
        requestId: request.id
      }
    });
  }

  const phoneLimit = await consumeDbRateLimit(prisma, `otp:req:phone:${phone}`, env.MAX_OTP_ATTEMPTS, 600000);
  if (!phoneLimit.allowed) {
    reply.header('Retry-After', phoneLimit.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Maximum OTP requests exceeded. Please wait 10 minutes before trying again.',
        retryAfter: phoneLimit.retryAfter,
        requestId: request.id
      }
    });
  }

  const clientIp = request.ip || 'unknown';
  const ipLimit = await consumeDbRateLimit(prisma, `otp:req:ip:${clientIp}`, 20, 600000);
  if (!ipLimit.allowed) {
    reply.header('Retry-After', ipLimit.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Too many OTP requests from this IP address. Please try again later.',
        retryAfter: ipLimit.retryAfter,
        requestId: request.id
      }
    });
  }

  const dayCap = await otpDailyCapDenial(prisma, { phone: phone, ip: request.ip, deviceId: request.headers['x-device-id'] });
  if (dayCap) {
    reply.header('Retry-After', String(dayCap.retryAfter));
    return reply.status(429).send({ success: false, error: { code: 'DAILY_OTP_LIMIT', message: dayCap.message, retryAfter: dayCap.retryAfter, requestId: request.id } });
  }

  const otp = generateOtp();
  const otpHash = hashValue(otp);
  const expiresAt = new Date(Date.now() + env.OTP_EXPIRY_SECONDS * 1000);

  await prisma.otpVerification.updateMany({
    where: {
      phone,
      isUsed: false
    },
    data: {
      isUsed: true
    }
  });

  await prisma.otpVerification.create({
    data: {
      phone,
      otpHash,
      expiresAt
    }
  });

  if (consentTimestamp) {
    try {
      await prisma.auditLog.create({
        data: {
          action: 'TERMS_CONSENT',
          entityType: 'CustomerProfile',
          newState: { phone, consentTimestamp, ipAddress: request.ip }
        }
      });
    } catch {}
  }

  // Dispatch via SMS Provider (Dev or Production abstraction)
  const smsProvider = getSmsProvider();
  const sent = await smsProvider.sendOtp(phone, otp).catch(() => false);
  if (!sent) {
    // Forget the code, so the resend cooldown does not punish the user for our failure
    await prisma.otpVerification.deleteMany({ where: { phone, otpHash } });
    request.log.error({ requestId: request.id }, 'OTP SMS could not be sent');
    return reply.status(503).send({
      success: false,
      error: { code: 'OTP_SEND_FAILED', message: 'We could not send the OTP. Please try again in a moment.', requestId: request.id }
    });
  }

  request.log.info({ phone: maskPhone(phone), requestId: request.id }, 'OTP verification record generated');

  return reply.status(200).send({
    success: true,
    data: {
      message: 'OTP sent successfully to registered mobile number',
      expiresInSeconds: env.OTP_EXPIRY_SECONDS
    }
  });
}

export async function verifyOtpHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = verifyOtpSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { phone, otp } = parseResult.data;
  const prisma = getPrisma();
  const env = getEnv();

  const phoneVerifyLimit = await consumeDbRateLimit(prisma, `otp:verify:phone:${phone}`, 10, 600000);
  if (!phoneVerifyLimit.allowed) {
    reply.header('Retry-After', phoneVerifyLimit.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Too many verification attempts for this phone number. Please try again later.',
        retryAfter: phoneVerifyLimit.retryAfter,
        requestId: request.id
      }
    });
  }

  const clientIp = request.ip || 'unknown';
  const ipVerifyLimit = await consumeDbRateLimit(prisma, `otp:verify:ip:${clientIp}`, 30, 600000);
  if (!ipVerifyLimit.allowed) {
    reply.header('Retry-After', ipVerifyLimit.retryAfter.toString());
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Too many verification attempts from this IP address. Please try again later.',
        retryAfter: ipVerifyLimit.retryAfter,
        requestId: request.id
      }
    });
  }

  if (!shouldSkipOtpForDemoPhone(env, phone)) {
    const otpRecord = await prisma.otpVerification.findFirst({
      where: {
        phone,
        isUsed: false,
        expiresAt: { gt: new Date() }
      },
      orderBy: { createdAt: 'desc' }
    });

    if (!otpRecord) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'OTP_EXPIRED_OR_INVALID',
          message: 'OTP has expired or is invalid. Please request a new OTP.',
          requestId: request.id
        }
      });
    }

    if (otpRecord.attempts >= env.MAX_OTP_ATTEMPTS) {
      await prisma.otpVerification.update({
        where: { id: otpRecord.id },
        data: { isUsed: true }
      });

      return reply.status(400).send({
        success: false,
        error: {
          code: 'MAX_ATTEMPTS_EXCEEDED',
          message: 'Maximum invalid OTP attempts reached. Please request a new OTP.',
          requestId: request.id
        }
      });
    }

    const providedOtpHash = hashValue(otp);
    if (!constantTimeCompare(providedOtpHash, otpRecord.otpHash)) {
      // Counted in the database, so parallel wrong guesses cannot all write the same number
      const bumped = await prisma.otpVerification.update({ where: { id: otpRecord.id }, data: { attempts: { increment: 1 } } });
      const updatedAttempts = bumped.attempts;
      if (updatedAttempts >= env.MAX_OTP_ATTEMPTS) await prisma.otpVerification.updateMany({ where: { id: otpRecord.id }, data: { isUsed: true } });

      if (updatedAttempts >= env.MAX_OTP_ATTEMPTS) {
        request.log.warn({
          alert: 'SECURITY_ALERT_OTP_ABUSE',
          ip: request.ip,
          phone: otpRecord.phone ? `${otpRecord.phone.slice(-4)}` : undefined,
          attempts: updatedAttempts
        }, 'SECURITY_ALERT: Maximum invalid OTP attempts reached; record invalidated');
      }

      return reply.status(400).send({
        success: false,
        error: {
          code: updatedAttempts >= env.MAX_OTP_ATTEMPTS ? 'MAX_ATTEMPTS_EXCEEDED' : 'INVALID_OTP',
          message: updatedAttempts >= env.MAX_OTP_ATTEMPTS
            ? 'Maximum invalid OTP attempts reached. Please request a new OTP.'
            : 'Incorrect OTP. Please check and try again.',
          requestId: request.id
        }
      });
    }

    const markResult = await prisma.otpVerification.updateMany({
      where: { id: otpRecord.id, isUsed: false },
      data: { isUsed: true }
    });

    if (markResult.count === 0) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'OTP_ALREADY_USED',
          message: 'This OTP has already been verified.',
          requestId: request.id
        }
      });
    }

    DevTestSmsProvider.removeOtp(phone);
  }

  const signedIn = await signInCustomerByPhone(prisma, env, phone, shouldSkipOtpForDemoPhone(env, phone), newSession(request));
  if (!signedIn.ok) {
    return reply.status(signedIn.status).send({
      success: false,
      error: { code: signedIn.code, message: signedIn.message, requestId: request.id }
    });
  }
  return reply.status(200).send({ success: true, data: signedIn.data });
}

export type PhoneSignIn =
  | { ok: true; data: { user: { id: string; phone: string; role: UserRole }; tokens: { accessToken: string; refreshToken: string; tokenType: string; expiresInSeconds: number } } }
  | { ok: false; status: number; code: string; message: string };

/**
 * Signs in (or creates) the customer who owns an already-proven phone number and issues their tokens.
 * Shared by the OTP and Truecaller logins, so both follow the same account rules.
 * Admin and staff accounts never sign in by phone alone; only the guarded local demo login may.
 */
export async function signInCustomerByPhone(prisma: PrismaClient, env: ReturnType<typeof getEnv>, phone: string, allowStaff: boolean, session: SessionMeta = newSession()): Promise<PhoneSignIn> {
  let user = await prisma.user.findUnique({
    where: { phone }
  });

  if (user && (user.role === UserRole.ADMIN || user.role === UserRole.STAFF) && !allowStaff) {
    return { ok: false, status: 403, code: 'ADMIN_LOGIN_REQUIRED', message: 'Administrative accounts must sign in to the admin console with a password.' };
  }

  if (!user) {
    const referralCode = 'FK' + generateRandomToken().substring(0, 8).toUpperCase();
    try {
      user = await prisma.user.create({
        data: {
          phone,
          role: UserRole.CUSTOMER,
          customerProfile: {
            create: {
              fullName: 'FixKaro Customer',
              referralCode,
            }
          }
        }
      });
    } catch (error) {
      // Two sign-ins for a new number at once: the other one created it, so go on with that account
      if ((error as { code?: string }).code !== 'P2002') throw error;
      user = await prisma.user.findUnique({ where: { phone } });
      if (!user) throw error;
    }
  }

  // A professional's number is not a customer account: no session is issued, and nothing is changed
  if (user.role === UserRole.WORKER) {
    return { ok: false, status: 409, code: 'PHONE_REGISTERED_AS_WORKER', message: 'This number is already used for a FixKaro professional account. Please use a different number for the customer app.' };
  }

  // sid ties the access token to this one sign-in, so ending the session ends the token and step-up proofs can be bound to it
  const accessToken = signJwt(
    { userId: user.id, role: user.role, sid: session.sessionId, ck: session.clientKind },
    env.JWT_SECRET,
    900
  );

  const rawRefreshToken = generateRandomToken();
  const tokenHash = hashValue(rawRefreshToken);
  const refreshExpiresAt = new Date(Date.now() + env.REFRESH_TOKEN_EXPIRY_DAYS * 24 * 60 * 60 * 1000);

  await issueRefreshToken(prisma, {
    userId: user.id, tokenHash, expiresAt: refreshExpiresAt,
    sessionId: session.sessionId, deviceId: session.deviceId, deviceLabel: session.deviceLabel, clientKind: session.clientKind, verifiedAt: new Date()
  }, 5);

  return {
    ok: true,
    data: {
      user: {
        id: user.id,
        phone: user.phone,
        role: user.role
      },
      tokens: {
        accessToken,
        refreshToken: rawRefreshToken,
        tokenType: 'Bearer',
        expiresInSeconds: 900
      }
    }
  };
}

export async function refreshTokenHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = refreshTokenSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { refreshToken } = parseResult.data;
  const prisma = getPrisma();
  const env = getEnv();

  const tokenHash = hashValue(refreshToken);
  const tokenRecord = await prisma.refreshToken.findFirst({
    where: {
      tokenHash,
      isRevoked: false,
      expiresAt: { gt: new Date() }
    },
    include: { user: true }
  });

  if (!tokenRecord || !tokenRecord.user) {
    // Check if token was previously revoked (Refresh Token Replay Attack Detection)
    const revokedRecord = await prisma.refreshToken.findFirst({
      where: { tokenHash, isRevoked: true }
    });
    if (revokedRecord) {
      // Security breach: Revoke all active refresh tokens for this user immediately!
      await revokeAllRefreshTokens(prisma, revokedRecord.userId);
      return reply.status(401).send({
        success: false,
        error: {
          code: 'INVALID_REFRESH_TOKEN',
          message: 'Security alert: Stale or revoked session detected. Please log in again.',
          requestId: request.id
        }
      });
    }

    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_REFRESH_TOKEN',
        message: 'Invalid or expired refresh token. Please log in again.',
        requestId: request.id
      }
    });
  }

  if (tokenRecord.user.isActive === false) {
    await prisma.refreshToken.update({
      where: { id: tokenRecord.id },
      data: { isRevoked: true }
    });
    return reply.status(401).send({
      success: false,
      error: {
        code: 'ACCOUNT_DISABLED',
        message: 'Your account has been deactivated. Please contact an administrator.',
        requestId: request.id
      }
    });
  }

  // Revoke current refresh token atomically (Token rotation + concurrency guard)
  // Resolve effective role for ADMIN/STAFF (OPS, FINANCE, SUPPORT, CONTENT are stored as STAFF in User.role)
  let effectiveRole: string = tokenRecord.user.role;
  if (
    (effectiveRole === 'STAFF' || effectiveRole === 'ADMIN') &&
    typeof (prisma as any).adminUser?.findFirst === 'function'
  ) {
    const adminUser = await (prisma as any).adminUser.findFirst({
      where: { userId: tokenRecord.user.id },
      include: { adminUserRoles: { include: { role: true } } }
    }).catch(() => null);
    if (adminUser) {
      const assignedRoles = (adminUser.adminUserRoles || [])
        .map((aur: any) => (aur.role?.name || '').toUpperCase().replace(/^STAFFROLE_/, '').trim())
        .filter(Boolean);
      const presetRole = assignedRoles.find((r: string) =>
        ['SUPER_ADMIN', 'ADMIN', 'OPS', 'FINANCE', 'SUPPORT', 'CONTENT', 'STAFF'].includes(r)
      );
      if (presetRole) {
        effectiveRole = presetRole;
      }
    }
  }

  // A remembered device carries on; a different device, or one not verified for 90 days, signs in again
  const customerOrWorker = tokenRecord.user.role === UserRole.CUSTOMER || tokenRecord.user.role === UserRole.WORKER;
  const reverify = customerOrWorker ? reverifyReason(tokenRecord, deviceFromRequest(request).deviceId) : null;
  if (reverify) {
    // Removed (not just revoked) so the real owner's next refresh is a plain "sign in again", not a theft alarm
    await prisma.refreshToken.deleteMany({
      where: { userId: tokenRecord.user.id, OR: [{ sessionId: tokenRecord.sessionId ?? tokenRecord.id }, { id: tokenRecord.id }] }
    });
    await prisma.auditLog.create({
      data: { actorId: tokenRecord.user.id, action: 'SESSION_REVERIFY_REQUIRED', entityType: 'User', entityId: tokenRecord.user.id, ipAddress: (request.ip || '').slice(0, 45) || null, newState: { reason: reverify } as object }
    }).catch(() => undefined);
    return reply.status(401).send({
      success: false,
      error: { code: 'REVERIFY_REQUIRED', message: 'Please sign in again to continue.', requestId: request.id }
    });
  }

  // Issue new Access Token + new Refresh Token (the session id carries over, so one sign-in stays one session)
  const sessionId = tokenRecord.sessionId ?? tokenRecord.id;
  const newAccessToken = signJwt(
    customerOrWorker
      ? { userId: tokenRecord.user.id, role: effectiveRole, sid: sessionId, ck: tokenRecord.clientKind }
      : { userId: tokenRecord.user.id, role: effectiveRole },
    env.JWT_SECRET,
    900
  );

  const newRawRefreshToken = generateRandomToken();
  const newTokenHash = hashValue(newRawRefreshToken);
  // A browser session keeps its absolute 7-day end across refreshes
  const refreshExpiresAt = refreshExpiry(tokenRecord, env.REFRESH_TOKEN_EXPIRY_DAYS);

  const issued = await issueRefreshToken(
    prisma,
    { userId: tokenRecord.user.id, tokenHash: newTokenHash, expiresAt: refreshExpiresAt },
    5,
    { id: tokenRecord.id, tokenHash }
  );
  if (!issued) {
    // The same refresh token was used twice at once: every session was ended as stolen
    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_REFRESH_TOKEN',
        message: 'Security alert: Concurrent refresh token reuse detected. Please log in again.',
        requestId: request.id
      }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      accessToken: newAccessToken,
      refreshToken: newRawRefreshToken,
      tokenType: 'Bearer',
      expiresInSeconds: 900
    }
  });
}

export async function logoutHandler(request: FastifyRequest, reply: FastifyReply) {
  const body = (request.body as { refreshToken?: string; fcmToken?: string }) || {};
  const refreshToken = body.refreshToken;
  const prisma = getPrisma();
  const env = getEnv();

  let userId = request.user?.userId;

  if (!userId && request.headers.authorization?.startsWith('Bearer ')) {
    try {
      const token = request.headers.authorization.substring(7);
      const decoded = verifyJwt(token, env.JWT_SECRET);
      if (decoded?.sub) {
        userId = decoded.sub;
      }
    } catch {
      // Ignore token verification failure during logout
    }
  }

  if (refreshToken) {
    const tokenHash = hashValue(refreshToken);
    if (!userId) {
      const tokenRecord = await prisma.refreshToken.findFirst({
        where: { tokenHash },
        select: { userId: true }
      });
      if (tokenRecord?.userId) {
        userId = tokenRecord.userId;
      }
    }
    await prisma.refreshToken.updateMany({
      where: { tokenHash },
      data: { isRevoked: true }
    });
  }

  if (userId) {
    if ((prisma as any).deviceFcmToken) {
      await (prisma as any).deviceFcmToken.deleteMany({ where: { userId } }).catch(() => {});
    }
  }

  if (body.fcmToken && typeof body.fcmToken === 'string') {
    const cleanToken = body.fcmToken.trim();
    if (cleanToken && (prisma as any).deviceFcmToken) {
      await (prisma as any).deviceFcmToken.deleteMany({ where: { token: cleanToken } }).catch(() => {});
    }
  }

  return reply.status(200).send({
    success: true,
    data: {
      message: 'Successfully logged out'
    }
  });
}
