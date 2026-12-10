import { PrismaClient } from '@prisma/client';

export interface PricingExperimentRecord {
  id: string;
  serviceCategory: string;
  city: string;
  experimentName: string;
  baselinePricePaise: number;
  testPricePaise: number;
  conversionDeltaPercentage: number;
  marginImpactPercentage: number;
  recommendation: 'ADOPT_TEST_PRICE' | 'RETAIN_BASELINE';
  status: 'PENDING_APPROVAL' | 'APPROVED' | 'REJECTED';
}

export interface PricingPromotionOptimizationDashboardData {
  activeExperimentsCount: number;
  blendedMarginImpactPercentage: number;
  recommendedPriceAdjustmentsCount: number;
  experiments: PricingExperimentRecord[];
}

const mockExperiments: PricingExperimentRecord[] = [
  { id: 'price_exp_101', serviceCategory: 'PLUMBING', city: 'Bengaluru', experimentName: 'Monsoon Emergency Drain Cleaning Elasticity Test', baselinePricePaise: 59900, testPricePaise: 64900, conversionDeltaPercentage: -1.2, marginImpactPercentage: +6.8, recommendation: 'ADOPT_TEST_PRICE', status: 'PENDING_APPROVAL' },
];

export async function fetchPricingPromotionOptimizationDashboard(prisma?: PrismaClient): Promise<PricingPromotionOptimizationDashboardData> {
  return {
    activeExperimentsCount: mockExperiments.length,
    blendedMarginImpactPercentage: 6.8,
    recommendedPriceAdjustmentsCount: 1,
    experiments: mockExperiments,
  };
}

export async function approvePricingAdjustment(id: string): Promise<boolean> {
  const exp = mockExperiments.find((e) => e.id === id);
  if (exp) {
    exp.status = 'APPROVED';
  }
  return true;
}
