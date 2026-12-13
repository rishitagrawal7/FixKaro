import { watchDatabase } from '../utils/db-outage-guard.js';
import { PrismaClient } from '@prisma/client';
import pino from 'pino';

const logger = pino({ name: 'LoyaltyService' });

export type LoyaltyTierLevel = 'BRONZE' | 'SILVER' | 'GOLD' | 'PLATINUM';

export interface LoyaltyPointsRecord {
  id: string;
  userId: string;
  points: number;
  type: 'EARN' | 'REDEEM' | 'EXPIRE' | 'REVERSAL' | 'ADMIN_ADJUSTMENT';
  bookingId?: string;
  description: string;
  createdAt: Date;
}

export interface CustomerLoyaltyProfile {
  userId: string;
  pointsBalance: number;
  tier: LoyaltyTierLevel;
  totalPointsEarned: number;
  nextTierPointsRequired: number;
  transactions: LoyaltyPointsRecord[];
}

export class LoyaltyService {
  private static instance: LoyaltyService;
  private prisma: PrismaClient;

  private profiles: Map<string, CustomerLoyaltyProfile> = new Map();

  private constructor() {
    this.prisma = watchDatabase(new PrismaClient());
  }

  public static getInstance(): LoyaltyService {
    if (!LoyaltyService.instance) {
      LoyaltyService.instance = new LoyaltyService();
    }
    return LoyaltyService.instance;
  }

  public calculateTier(totalEarned: number): { tier: LoyaltyTierLevel; nextRequired: number } {
    if (totalEarned >= 2000) return { tier: 'PLATINUM', nextRequired: 0 };
    if (totalEarned >= 1000) return { tier: 'GOLD', nextRequired: 2000 - totalEarned };
    if (totalEarned >= 400) return { tier: 'SILVER', nextRequired: 1000 - totalEarned };
    return { tier: 'BRONZE', nextRequired: 400 - totalEarned };
  }

  public getLoyaltyProfile(userId: string): CustomerLoyaltyProfile {
    let profile = this.profiles.get(userId);
    if (!profile) {
      profile = {
        userId,
        pointsBalance: 100, // 100 bonus welcome points
        tier: 'BRONZE',
        totalPointsEarned: 100,
        nextTierPointsRequired: 300,
        transactions: [
          {
            id: `lpt_init_${Date.now()}`,
            userId,
            points: 100,
            type: 'EARN',
            description: 'FixKaro Loyalty Welcome Points',
            createdAt: new Date(),
          },
        ],
      };
      this.profiles.set(userId, profile);
    }
    return profile;
  }

  public awardBookingPoints(
    userId: string,
    bookingId: string,
    bookingAmount: number
  ): { success: boolean; pointsAwarded: number; profile: CustomerLoyaltyProfile } {
    const profile = this.getLoyaltyProfile(userId);

    // Idempotency check: prevent duplicate points for the same booking
    const exists = profile.transactions.some((t) => t.bookingId === bookingId && t.type === 'EARN');
    if (exists) {
      return { success: true, pointsAwarded: 0, profile };
    }

    // Earn 1 point for every ₹10 spent
    const points = Math.max(10, Math.floor(bookingAmount / 10));

    const rec: LoyaltyPointsRecord = {
      id: `lpt_earn_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`,
      userId,
      points,
      type: 'EARN',
      bookingId,
      description: `Earned ${points} points for Booking #${bookingId}`,
      createdAt: new Date(),
    };

    profile.pointsBalance += points;
    profile.totalPointsEarned += points;
    profile.transactions.unshift(rec);

    const tierInfo = this.calculateTier(profile.totalPointsEarned);
    profile.tier = tierInfo.tier;
    profile.nextTierPointsRequired = tierInfo.nextRequired;

    logger.info({ userId, bookingId, points, newBalance: profile.pointsBalance }, 'Loyalty points awarded');
    return { success: true, pointsAwarded: points, profile };
  }

  public redeemPoints(
    userId: string,
    pointsToRedeem: number,
    bookingId: string
  ): { success: boolean; discountAmount: number; profile: CustomerLoyaltyProfile } {
    const profile = this.getLoyaltyProfile(userId);

    if (pointsToRedeem <= 0) {
      throw new Error('Points to redeem must be greater than zero.');
    }
    if (profile.pointsBalance < pointsToRedeem) {
      throw new Error(`Insufficient loyalty points. Balance: ${profile.pointsBalance}, Requested: ${pointsToRedeem}`);
    }

    // 1 point = ₹1 discount
    const discountAmount = pointsToRedeem * 1.0;

    const rec: LoyaltyPointsRecord = {
      id: `lpt_red_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`,
      userId,
      points: pointsToRedeem,
      type: 'REDEEM',
      bookingId,
      description: `Redeemed ${pointsToRedeem} points for ₹${discountAmount.toFixed(0)} discount on Booking #${bookingId}`,
      createdAt: new Date(),
    };

    profile.pointsBalance -= pointsToRedeem;
    profile.transactions.unshift(rec);

    logger.info({ userId, pointsToRedeem, discountAmount }, 'Loyalty points redeemed');
    return { success: true, discountAmount, profile };
  }

  public adminAdjustPoints(
    userId: string,
    adminId: string,
    points: number,
    type: 'EARN' | 'REVERSAL' | 'ADMIN_ADJUSTMENT',
    reason: string
  ): { success: boolean; profile: CustomerLoyaltyProfile } {
    if (points <= 0 || !reason) {
      throw new Error('Valid positive points and audit reason required.');
    }

    const profile = this.getLoyaltyProfile(userId);
    if ((type === 'REVERSAL' || type === 'ADMIN_ADJUSTMENT') && points > profile.pointsBalance && points < 0) {
      throw new Error('Cannot reduce points balance below zero.');
    }

    const delta = type === 'EARN' ? points : -points;
    profile.pointsBalance = Math.max(0, profile.pointsBalance + delta);
    if (delta > 0) profile.totalPointsEarned += delta;

    const rec: LoyaltyPointsRecord = {
      id: `lpt_admin_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`,
      userId,
      points: Math.abs(points),
      type,
      description: `Admin Adjustment (${adminId}): ${reason}`,
      createdAt: new Date(),
    };

    profile.transactions.unshift(rec);

    const tierInfo = this.calculateTier(profile.totalPointsEarned);
    profile.tier = tierInfo.tier;
    profile.nextTierPointsRequired = tierInfo.nextRequired;

    logger.info({ userId, adminId, delta }, 'Admin loyalty points adjustment processed');
    return { success: true, profile };
  }
}
