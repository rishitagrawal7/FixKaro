import { PrismaClient } from '@prisma/client';

export interface WorkerPerformanceHealthRecord {
  workerId: string;
  workerName: string;
  category: string;
  healthScore: number;
  monthlyEarningsPaise: number;
  completionQualityRate: number;
  cancellationRatePercentage: number;
  retentionRiskLevel: 'LOW_RISK' | 'MODERATE_RISK' | 'HIGH_RISK_ATTRITION';
  retentionRecommendation: string;
}

export interface WorkerRetentionPerformanceDashboardData {
  activeWorkerPoolSize: number;
  avgWorkerHealthScore: number;
  highRiskAttritionCount: number;
  avgMonthlyWorkerEarningsPaise: number;
  workers: WorkerPerformanceHealthRecord[];
}

const mockWorkers: WorkerPerformanceHealthRecord[] = [
  { workerId: 'wrk_801', workerName: 'Suresh Kumar', category: 'PLUMBING', healthScore: 96, monthlyEarningsPaise: 4850000, completionQualityRate: 98.4, cancellationRatePercentage: 1.2, retentionRiskLevel: 'LOW_RISK', retentionRecommendation: 'Eligible for Monthly Star Performer Bonus.' },
  { workerId: 'wrk_802', workerName: 'Anil Verma', category: 'ELECTRICAL', healthScore: 68, monthlyEarningsPaise: 2400000, completionQualityRate: 91.0, cancellationRatePercentage: 6.8, retentionRiskLevel: 'MODERATE_RISK', retentionRecommendation: 'Schedule Refresher Skill Training Module.' },
];

export async function fetchWorkerRetentionPerformanceDashboard(prisma?: PrismaClient): Promise<WorkerRetentionPerformanceDashboardData> {
  return {
    activeWorkerPoolSize: 2660,
    avgWorkerHealthScore: 92.4,
    highRiskAttritionCount: 45,
    avgMonthlyWorkerEarningsPaise: 4250000,
    workers: mockWorkers,
  };
}
