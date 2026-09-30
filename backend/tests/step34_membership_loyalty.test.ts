import { describe, expect, it } from 'vitest';
import { LoyaltyService } from '../src/services/loyalty.service';
import { MembershipService } from '../src/services/membership.service';

describe('Step 34 — FixKaro AMC Membership & Customer Loyalty Subsystems', () => {
  const membershipService = MembershipService.getInstance();
  const loyaltyService = LoyaltyService.getInstance();
  const testUserId = 'usr_mem_loyalty_101';

  it('should list active AMC membership plans', () => {
    const plans = membershipService.getPlans();
    expect(plans.length).toBeGreaterThanOrEqual(2);
    expect(plans[0].name).toContain('AMC');
  });

  it('should subscribe customer to AMC plan and prevent duplicate active subscriptions', () => {
    const subRes = membershipService.subscribe(testUserId, 'plan_silver_amc');
    expect(subRes.success).toBe(true);
    expect(subRes.membership.status).toBe('ACTIVE');

    // Duplicate subscription attempt should throw error
    expect(() => membershipService.subscribe(testUserId, 'plan_gold_amc')).toThrow(
      /already has an active/
    );
  });

  it('should calculate customer loyalty tier and initialize welcome points', () => {
    const profile = loyaltyService.getLoyaltyProfile(testUserId);
    expect(profile.pointsBalance).toBe(100);
    expect(profile.tier).toBe('BRONZE');
  });

  it('should award points for completed booking and enforce idempotency', () => {
    const res = loyaltyService.awardBookingPoints(testUserId, 'bk_mem_1', 4500);
    expect(res.success).toBe(true);
    expect(res.pointsAwarded).toBe(450); // 4500 / 10 = 450 points
    expect(res.profile.pointsBalance).toBe(550); // 100 + 450 = 550
    expect(res.profile.tier).toBe('SILVER'); // 550 points >= 400 = SILVER tier

    // Duplicate reward attempt for same booking
    const dupRes = loyaltyService.awardBookingPoints(testUserId, 'bk_mem_1', 4500);
    expect(dupRes.pointsAwarded).toBe(0); // Idempotent
  });

  it('should redeem loyalty points for booking discount', () => {
    const res = loyaltyService.redeemPoints(testUserId, 200, 'bk_mem_checkout');
    expect(res.success).toBe(true);
    expect(res.discountAmount).toBe(200);
    expect(res.profile.pointsBalance).toBe(350); // 550 - 200 = 350
  });
});
