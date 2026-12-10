import { PrismaClient } from '@prisma/client';

export interface WorkerEarningsIncentivePerformance {
  city: string;
  category: string;
  avgMonthlyEarningsPaise: number;
  activeIncentiveSpendPaise: number;
  bonusEffectivenessMultiplier: number;
  utilizationPercentage: number;
  earningsGrowthPercentage: number;
}

export interface WorkerEarningsIncentiveDashboardData {
  blendedMonthlyWorkerEarningsPaise: number;
  totalIncentivePayoutsPaise: number;
  overallWorkerUtilizationPercentage: number;
  incentiveRoiMultiplier: number;
  performanceByCityCategory: WorkerEarningsIncentivePerformance[];
}

const mockPerformance: WorkerEarningsIncentivePerformance[] = [
  { city: 'Bengaluru', category: 'AIR_CONDITIONER', avgMonthlyEarningsPaise: 5200000, activeIncentiveSpendPaise: 42000000, bonusEffectivenessMultiplier: 3.2, utilizationPercentage: 88.4, earningsGrowthPercentage: 14.2 },
  { city: 'Mumbai', category: 'PLUMBING', avgMonthlyEarningsPaise: 4800000, activeIncentiveSpendPaise: 38000000, bonusEffectivenessMultiplier: 2.9, utilizationPercentage: 84.1, earningsGrowthPercentage: 11.5 },
];

export async function fetchWorkerEarningsIncentiveDashboard(prisma?: PrismaClient): Promise<WorkerEarningsIncentiveDashboardData> {
  return {
    blendedMonthlyWorkerEarningsPaise: 5000000,
    totalIncentivePayoutsPaise: 80000000,
    overallWorkerUtilizationPercentage: 86.25,
    incentiveRoiMultiplier: 3.05,
    performanceByCityCategory: mockPerformance,
  };
}
