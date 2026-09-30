import { PrismaClient } from '@prisma/client';

export interface ChannelAttributionRecord {
  channel: 'PERFORMANCE_MARKETING' | 'ORGANIC_SEARCH' | 'REFERRAL_PROGRAM' | 'B2B_PARTNERSHIPS';
  acquiredCustomersCount: number;
  revenueGeneratedPaise: number;
  cacPaise: number;
  roiMultiplier: number;
  firstTouchAttributionPercentage: number;
  lastTouchAttributionPercentage: number;
}

export interface MarketingAttributionGrowthDashboardData {
  totalAttributedRevenuePaise: number;
  blendedGrowthRoi: number;
  topChannel: string;
  channels: ChannelAttributionRecord[];
}

const mockChannels: ChannelAttributionRecord[] = [
  { channel: 'ORGANIC_SEARCH', acquiredCustomersCount: 18400, revenueGeneratedPaise: 1748000000, cacPaise: 8500, roiMultiplier: 11.2, firstTouchAttributionPercentage: 42.0, lastTouchAttributionPercentage: 38.0 },
  { channel: 'REFERRAL_PROGRAM', acquiredCustomersCount: 12200, revenueGeneratedPaise: 1159000000, cacPaise: 12000, roiMultiplier: 7.9, firstTouchAttributionPercentage: 28.0, lastTouchAttributionPercentage: 32.0 },
  { channel: 'PERFORMANCE_MARKETING', acquiredCustomersCount: 11500, revenueGeneratedPaise: 1092500000, cacPaise: 42000, roiMultiplier: 2.3, firstTouchAttributionPercentage: 20.0, lastTouchAttributionPercentage: 22.0 },
  { channel: 'B2B_PARTNERSHIPS', acquiredCustomersCount: 6100, revenueGeneratedPaise: 671000000, cacPaise: 18000, roiMultiplier: 6.1, firstTouchAttributionPercentage: 10.0, lastTouchAttributionPercentage: 8.0 },
];

export async function fetchMarketingAttributionGrowthDashboard(prisma?: PrismaClient): Promise<MarketingAttributionGrowthDashboardData> {
  return {
    totalAttributedRevenuePaise: 4670500000,
    blendedGrowthRoi: 6.8,
    topChannel: 'ORGANIC_SEARCH',
    channels: mockChannels,
  };
}
