import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient, Prisma, ReferralStatus } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { generateRandomToken } from '../utils/crypto.js';

let prisma: PrismaClient;

export function setReferralPrismaClient(client: PrismaClient): void {
  prisma = client;
}

// ── Helpers ────────────────────────────────────────────────────────────────

/** Generates a unique referral code: "FK" + 8 uppercase alphanumeric chars from random hex */
function generateReferralCode(): string {
  return 'FK' + generateRandomToken().substring(0, 8).toUpperCase();
}

/** Ensures the customer has a referral code, creating one if absent. */
async function ensureReferralCode(profileId: string): Promise<string> {
  const profile = await prisma.customerProfile.findUnique({
    where: { id: profileId },
    select: { referralCode: true },
  });

  if (profile?.referralCode) return profile.referralCode;

  // Generate a unique code — retry on rare collision
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = generateReferralCode();
    try {
      const updated = await prisma.customerProfile.update({
        where: { id: profileId },
        data: { referralCode: code },
        select: { referralCode: true },
      });
      return updated.referralCode;
    } catch (err) {
      if (err instanceof Prisma.PrismaClientKnownRequestError && err.code === 'P2002') {
        continue; // unique conflict — retry
      }
      throw err;
    }
  }
  throw new Error('Failed to generate a unique referral code after 5 attempts');
}

// ── GET /referrals/me ──────────────────────────────────────────────────────

export async function getMyReferral(
  request: FastifyRequest,
  reply: FastifyReply,
): Promise<void> {
  const userId = request.user!.userId;

  const customer = await prisma.customerProfile.findUnique({
    where: { userId },
    select: {
      id: true,
      referralCode: true,
      referralsMade: {
        select: {
          id: true,
          status: true,
          rewardPaise: true,
          appliedAt: true,
          completedAt: true,
          referredProfile: { select: { fullName: true } },
        },
        orderBy: { appliedAt: 'desc' },
      },
    },
  });

  if (!customer) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_NOT_FOUND', message: 'Customer profile not found.' },
    });
  }

  const code = await ensureReferralCode(customer.id);

  const totalRewardPaise = customer.referralsMade
    .filter((r) => r.status === ReferralStatus.COMPLETED)
    .reduce((sum, r) => sum + r.rewardPaise, 0);

  return reply.send({
    success: true,
    data: {
      referralCode: code,
      rewardPerReferralPaise: getEnv().REFERRAL_REWARD_PAISE,
      totalRewardPaise,
      referrals: customer.referralsMade.map((r) => ({
        id: r.id,
        status: r.status,
        rewardPaise: r.rewardPaise,
        appliedAt: r.appliedAt,
        completedAt: r.completedAt,
        referredName: r.referredProfile.fullName,
      })),
    },
  });
}

// ── POST /referrals/apply ──────────────────────────────────────────────────

interface ApplyReferralBody {
  code: string;
}

export async function applyReferral(
  request: FastifyRequest<{ Body: ApplyReferralBody }>,
  reply: FastifyReply,
): Promise<void> {
  const userId = request.user!.userId;
  const rawCode = (request.body.code ?? '').trim().toUpperCase();

  if (!rawCode) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_CODE', message: 'Referral code is required.' },
    });
  }

  // ── Load referred customer profile ─────────────────────────────────────
  const referredProfile = await prisma.customerProfile.findUnique({
    where: { userId },
    select: { id: true, referralCode: true, referralReceived: { select: { id: true } } },
  });

  if (!referredProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_NOT_FOUND', message: 'Customer profile not found.' },
    });
  }

  // ── Prevent duplicate application ──────────────────────────────────────
  if (referredProfile.referralReceived) {
    return reply.status(409).send({
      success: false,
      error: { code: 'ALREADY_APPLIED', message: 'You have already applied a referral code.' },
    });
  }

  // ── Prevent self-referral ───────────────────────────────────────────────
  if (referredProfile.referralCode === rawCode) {
    return reply.status(400).send({
      success: false,
      error: { code: 'SELF_REFERRAL', message: 'You cannot use your own referral code.' },
    });
  }

  // ── Find referrer ────────────────────────────────────────────────────────
  const referrerProfile = await prisma.customerProfile.findUnique({
    where: { referralCode: rawCode },
    select: { id: true },
  });

  if (!referrerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'INVALID_CODE', message: 'Referral code not found or inactive.' },
    });
  }

  if (referrerProfile.id === referredProfile.id) {
    return reply.status(400).send({
      success: false,
      error: { code: 'SELF_REFERRAL', message: 'You cannot use your own referral code.' },
    });
  }

  // ── Create referral record (race-safe via unique constraint) ────────────
  try {
    const referral = await prisma.referral.create({
      data: {
        referrerProfileId: referrerProfile.id,
        referredProfileId: referredProfile.id,
        status: ReferralStatus.PENDING,
      },
      select: { id: true, status: true, appliedAt: true },
    });

    return reply.status(201).send({
      success: true,
      data: {
        referralId: referral.id,
        status: referral.status,
        appliedAt: referral.appliedAt,
        message: 'Referral code applied successfully! Your reward will be credited after your first booking is completed.',
      },
    });
  } catch (err) {
    if (
      err != null &&
      typeof err === 'object' &&
      'code' in err &&
      (err as any).code === 'P2002'
    ) {
      return reply.status(409).send({
        success: false,
        error: { code: 'ALREADY_APPLIED', message: 'You have already applied a referral code.' },
      });
    }
    throw err;
  }
}

// ── Internal: complete referral on first booking ───────────────────────────
// Called by booking.controller after first booking COMPLETED status change.

export async function completeReferralOnFirstBooking(customerIdOrUserId: string): Promise<void> {
  if (!prisma) return;
  const profile = await prisma.customerProfile.findFirst({
    where: {
      OR: [
        { userId: customerIdOrUserId },
        { id: customerIdOrUserId }
      ]
    },
    select: {
      id: true,
      referralReceived: {
        where: { status: ReferralStatus.PENDING },
        select: { id: true, referrerProfileId: true },
      },
      bookings: {
        where: { status: 'COMPLETED' },
        select: { id: true },
      },
    },
  });

  if (!profile?.referralReceived) return; // no pending referral
  if ((profile.bookings?.length ?? 0) !== 1) return; // not exactly the first completed booking

  const referral = profile.referralReceived;
  const rewardPaise = getEnv().REFERRAL_REWARD_PAISE;

  await prisma.$transaction([
    prisma.referral.update({
      where: { id: referral.id },
      data: {
        status: ReferralStatus.COMPLETED,
        rewardPaise,
        completedAt: new Date(),
      },
    }),
    // Record reward in ledger for both referrer and referred
    prisma.financialLedger.create({
      data: {
        accountType: 'REFERRAL_REWARD',
        entryType: 'CREDIT',
        amountPaise: BigInt(rewardPaise),
        description: `Referral reward for referrer (referral ${referral.id})`,
      },
    }),
    prisma.financialLedger.create({
      data: {
        accountType: 'REFERRAL_REWARD',
        entryType: 'CREDIT',
        amountPaise: BigInt(rewardPaise),
        description: `Referral reward for referred customer (referral ${referral.id})`,
      },
    }),
  ]);
}
