import { PrismaClient } from '@prisma/client';

export interface WorkerSupplyGapRecord {
  city: string;
  category: string;
  requiredWorkersCount: number;
  activeWorkersCount: number;
  supplyGapCount: number;
  acquisitionChannel: string;
  wacPaise: number;
  recruitmentStatus: 'URGENT_HIRING' | 'BALANCED' | 'CAPACITY_FULL';
}

export interface WorkerSupplyAcquisitionDashboardData {
  totalWorkerSupplyGap: number;
  blendedWacPaise: number;
  activeRecruitmentCampaignsCount: number;
  gaps: WorkerSupplyGapRecord[];
}

const mockGaps: WorkerSupplyGapRecord[] = [
  { city: 'Bengaluru', category: 'AIR_CONDITIONER', requiredWorkersCount: 300, activeWorkersCount: 220, supplyGapCount: 80, acquisitionChannel: 'LOCAL_TRADE_PARTNERS', wacPaise: 450000, recruitmentStatus: 'URGENT_HIRING' },
  { city: 'Mumbai', category: 'PLUMBING', requiredWorkersCount: 250, activeWorkersCount: 210, supplyGapCount: 40, acquisitionChannel: 'REFERRAL_NETWORK', wacPaise: 380000, recruitmentStatus: 'URGENT_HIRING' },
];

export async function fetchWorkerSupplyAcquisitionDashboard(prisma?: PrismaClient): Promise<WorkerSupplyAcquisitionDashboardData> {
  return {
    totalWorkerSupplyGap: 120,
    blendedWacPaise: 415000,
    activeRecruitmentCampaignsCount: 4,
    gaps: mockGaps,
  };
}
