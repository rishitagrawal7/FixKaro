import { PrismaClient } from '@prisma/client';

export interface MembershipPlanPerformance {
  planTier: 'FIXKARO_PLUS_GOLD' | 'FIXKARO_PLUS_PLATINUM' | 'ENTERPRISE_AMC';
  activeSubscribersCount: number;
  monthlyRenewalRatePercentage: number;
  avgBenefitUtilizationRatePercentage: number;
  subscriberRetentionMultiplier: number;
  membershipRoiPercentage: number;
}

export interface MembershipBenefitsOptimizationDashboardData {
  totalActiveMemberships: number;
  overallRenewalRatePercentage: number;
  avgMonthlySubscriberSavingsPaise: number;
  plans: MembershipPlanPerformance[];
}

const mockPlans: MembershipPlanPerformance[] = [
  { planTier: 'FIXKARO_PLUS_GOLD', activeSubscribersCount: 8400, monthlyRenewalRatePercentage: 88.5, avgBenefitUtilizationRatePercentage: 74.2, subscriberRetentionMultiplier: 2.8, membershipRoiPercentage: 340 },
  { planTier: 'FIXKARO_PLUS_PLATINUM', activeSubscribersCount: 3200, monthlyRenewalRatePercentage: 92.1, avgBenefitUtilizationRatePercentage: 82.0, subscriberRetentionMultiplier: 3.5, membershipRoiPercentage: 420 },
];

export async function fetchMembershipBenefitsOptimizationDashboard(prisma?: PrismaClient): Promise<MembershipBenefitsOptimizationDashboardData> {
  return {
    totalActiveMemberships: 11600,
    overallRenewalRatePercentage: 89.5,
    avgMonthlySubscriberSavingsPaise: 145000,
    plans: mockPlans,
  };
}
