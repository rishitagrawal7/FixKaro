import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { hashValue, generateOtp, generateRandomToken, signJwt } from '../utils/crypto.js';
import { getSmsProvider } from '../services/sms.service.js';
import { normalizeIndianPhone } from './auth.controller.js';
import { shouldSkipOtpForDemoPhone } from '../utils/dev-skip-otp.util.js';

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

let prismaClient: PrismaClient | null = null;

export function setWorkerAuthPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for WorkerAuthController');
  }
  return prismaClient;
}

async function issueWorkerTokens(user: { id: string; phone: string; role: UserRole }, requestId: string) {
  const prisma = getPrisma();
  const env = getEnv();

  const accessToken = signJwt({ userId: user.id, role: user.role }, env.JWT_SECRET, 900);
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

  return {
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
    },
    requestId
  };
}

export async function requestWorkerOtpHandler(request: FastifyRequest, reply: FastifyReply) {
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

  const tenMinutesAgo = new Date(Date.now() - 10 * 60 * 1000);
  const recentOtpsCount = await prisma.otpVerification.count({
    where: { phone, createdAt: { gte: tenMinutesAgo } }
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

  const otp = generateOtp();
  const otpHash = hashValue(otp);
  const expiresAt = new Date(Date.now() + env.OTP_EXPIRY_SECONDS * 1000);

  await prisma.otpVerification.create({
    data: { phone, otpHash, expiresAt }
  });

  await getSmsProvider().sendOtp(phone, otp);

  return reply.status(200).send({
    success: true,
    data: {
      message: 'OTP sent successfully to registered mobile number',
      expiresInSeconds: env.OTP_EXPIRY_SECONDS
    }
  });
}

export async function verifyWorkerOtpHandler(request: FastifyRequest, reply: FastifyReply) {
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

  if (!shouldSkipOtpForDemoPhone(env, phone)) {
    const otpRecord = await prisma.otpVerification.findFirst({
      where: { phone, isUsed: false, expiresAt: { gt: new Date() } },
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

    await prisma.otpVerification.update({
      where: { id: otpRecord.id },
      data: { isUsed: true }
    });
  }

  let user = await prisma.user.findUnique({ where: { phone } });

  if (user && user.role === UserRole.CUSTOMER) {
    return reply.status(409).send({
      success: false,
      error: {
        code: 'PHONE_REGISTERED_AS_CUSTOMER',
        message: 'This phone number is registered as a customer account.',
        requestId: request.id
      }
    });
  }

  if (!user) {
    user = await prisma.user.create({
      data: {
        phone,
        role: UserRole.WORKER,
        workerProfile: {
          create: {
            fullName: 'FixKaro Service Professional',
            verificationStatus: 'PENDING',
            isOnline: false,
            selectedServices: []
          }
        }
      }
    });
  } else if (user.role !== UserRole.WORKER) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Worker authentication is not available for this account.',
        requestId: request.id
      }
    });
  } else {
    // Ensure workerProfile exists for existing worker account
    const existingProfile = await prisma.workerProfile.findUnique({ where: { userId: user.id } });
    if (!existingProfile) {
      await prisma.workerProfile.create({
        data: {
          userId: user.id,
          fullName: 'FixKaro Service Professional',
          verificationStatus: 'PENDING',
          isOnline: false,
          selectedServices: []
        }
      });
    }
  }

  const authData = await issueWorkerTokens(user, request.id);

  return reply.status(200).send({
    success: true,
    data: {
      user: authData.user,
      tokens: authData.tokens
    }
  });
}
