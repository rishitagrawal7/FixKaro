import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { hashValue, generateOtp, generateRandomToken, signJwt } from '../utils/crypto.js';
import { getSmsProvider } from '../services/sms.service.js';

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
  })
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

  const { phone } = parseResult.data;
  const prisma = getPrisma();
  const env = getEnv();

  // Rate-limiting check: Count unexpired OTPs created in last 10 minutes
  const tenMinutesAgo = new Date(Date.now() - 10 * 60 * 1000);
  const recentOtpsCount = await prisma.otpVerification.count({
    where: {
      phone,
      createdAt: { gte: tenMinutesAgo }
    }
  });

  if (recentOtpsCount >= env.MAX_OTP_ATTEMPTS) {
    return reply.status(429).send({
      success: false,
      error: {
        code: 'TOO_MANY_REQUESTS',
        message: 'Maximum OTP requests exceeded. Please wait 10 minutes before trying again.',
        requestId: request.id
      }
    });
  }

  // Generate 6-digit OTP & Hash
  const otp = generateOtp();
  const otpHash = hashValue(otp);
  const expiresAt = new Date(Date.now() + env.OTP_EXPIRY_SECONDS * 1000);

  // Store OTP Verification in DB
  await prisma.otpVerification.create({
    data: {
      phone,
      otpHash,
      expiresAt
    }
  });

  // Dispatch via SMS Provider (Dev or Production abstraction)
  const smsProvider = getSmsProvider();
  await smsProvider.sendOtp(phone, otp);

  request.log.info({ phone, requestId: request.id }, 'OTP verification record generated');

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

  // Fetch latest active OTP verification record for this phone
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
    return reply.status(400).send({
      success: false,
      error: {
        code: 'MAX_ATTEMPTS_EXCEEDED',
        message: 'Maximum invalid OTP attempts reached. Please request a new OTP.',
        requestId: request.id
      }
    });
  }

  // Compare Hashes
  const providedOtpHash = hashValue(otp);
  if (providedOtpHash !== otpRecord.otpHash) {
    await prisma.otpVerification.update({
      where: { id: otpRecord.id },
      data: { attempts: { increment: 1 } }
    });

    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_OTP',
        message: 'Incorrect OTP. Please check and try again.',
        requestId: request.id
      }
    });
  }

  // Mark OTP as used (Single-use protection)
  await prisma.otpVerification.update({
    where: { id: otpRecord.id },
    data: { isUsed: true }
  });

  // Upsert User by phone (Default role: CUSTOMER)
  let user = await prisma.user.findUnique({
    where: { phone }
  });

  if (!user) {
    // Generate a unique referral code at registration time
    const referralCode = 'FK' + generateRandomToken().substring(0, 8).toUpperCase();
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
  }

  // Generate Tokens
  const accessToken = signJwt(
    { userId: user.id, role: user.role },
    env.JWT_SECRET,
    900 // 15 minutes
  );

  const rawRefreshToken = generateRandomToken();
  const tokenHash = hashValue(rawRefreshToken);
  const refreshExpiresAt = new Date(Date.now() + env.REFRESH_TOKEN_EXPIRY_DAYS * 24 * 60 * 60 * 1000);

  await prisma.refreshToken.create({
    data: {
      userId: user.id,
      tokenHash,
      expiresAt: refreshExpiresAt
    }
  });

  return reply.status(200).send({
    success: true,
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
  });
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
    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_REFRESH_TOKEN',
        message: 'Invalid or expired refresh token. Please log in again.',
        requestId: request.id
      }
    });
  }

  // Revoke current refresh token (Token rotation)
  await prisma.refreshToken.update({
    where: { id: tokenRecord.id },
    data: { isRevoked: true }
  });

  // Issue new Access Token + new Refresh Token
  const newAccessToken = signJwt(
    { userId: tokenRecord.user.id, role: tokenRecord.user.role },
    env.JWT_SECRET,
    900
  );

  const newRawRefreshToken = generateRandomToken();
  const newTokenHash = hashValue(newRawRefreshToken);
  const refreshExpiresAt = new Date(Date.now() + env.REFRESH_TOKEN_EXPIRY_DAYS * 24 * 60 * 60 * 1000);

  await prisma.refreshToken.create({
    data: {
      userId: tokenRecord.user.id,
      tokenHash: newTokenHash,
      expiresAt: refreshExpiresAt
    }
  });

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
  const body = (request.body as { refreshToken?: string }) || {};
  const refreshToken = body.refreshToken;

  if (refreshToken) {
    const prisma = getPrisma();
    const tokenHash = hashValue(refreshToken);
    await prisma.refreshToken.updateMany({
      where: { tokenHash },
      data: { isRevoked: true }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      message: 'Successfully logged out'
    }
  });
}
