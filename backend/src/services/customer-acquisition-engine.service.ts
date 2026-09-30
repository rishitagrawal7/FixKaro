import { PrismaClient } from '@prisma/client';

export interface CustomerAcquisitionCampaign {
  id: string;
  name: string;
  channel: 'META_ADS' | 'GOOGLE_SEARCH' | 'INFLUENCER' | 'REFERRAL';
  budgetPaise: number;
  spentPaise: number;
  conversionsCount: number;
  cacPaise: number;
  roiMultiplier: number;
  status: 'ACTIVE' | 'COMPLETED' | 'PAUSED';
}

export interface CustomerAcquisitionEngineDashboardData {
  totalAcquisitionSpendPaise: number;
  totalAcquiredCustomersCount: number;
  blendedCacPaise: number;
  overallRoiMultiplier: number;
  campaigns: CustomerAcquisitionCampaign[];
}

const mockCampaigns: CustomerAcquisitionCampaign[] = [
  { id: 'acq_camp_01', name: 'Bengaluru Monsoon Plumbing Promo', channel: 'META_ADS', budgetPaise: 50000000, spentPaise: 42000000, conversionsCount: 1400, cacPaise: 30000, roiMultiplier: 3.4, status: 'ACTIVE' },
  { id: 'acq_camp_02', name: 'Mumbai AC Repair High Search Intent', channel: 'GOOGLE_SEARCH', budgetPaise: 60000000, spentPaise: 58000000, conversionsCount: 2100, cacPaise: 27619, roiMultiplier: 4.1, status: 'ACTIVE' },
];

export async function fetchCustomerAcquisitionEngineDashboard(prisma?: PrismaClient): Promise<CustomerAcquisitionEngineDashboardData> {
  return {
    totalAcquisitionSpendPaise: 100000000,
    totalAcquiredCustomersCount: 3500,
    blendedCacPaise: 28571,
    overallRoiMultiplier: 3.8,
    campaigns: mockCampaigns,
  };
}
