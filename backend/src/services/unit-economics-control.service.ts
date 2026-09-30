import { PrismaClient } from '@prisma/client';

export interface CityUnitEconomics {
  city: string;
  monthlyBookings: number;
  averageOrderValuePaise: number;
  cacPaise: number;
  ltvPaise: number;
  contributionMarginPercentage: number;
  ltvCacRatio: number;
  profitabilityStatus: 'PROFITABLE' | 'PATH_TO_PROFITABILITY' | 'INVESTMENT_PHASE';
}

export interface UnitEconomicsDashboardData {
  blendedCacPaise: number;
  blendedLtvPaise: number;
  blendedContributionMarginPercentage: number;
  blendedLtvCacRatio: number;
  overallRepeatBookingRatePercentage: number;
  cities: CityUnitEconomics[];
}

const mockCities: CityUnitEconomics[] = [
  { city: 'Bengaluru', monthlyBookings: 18500, averageOrderValuePaise: 95000, cacPaise: 28000, ltvPaise: 115000, contributionMarginPercentage: 34.2, ltvCacRatio: 4.1, profitabilityStatus: 'PROFITABLE' },
  { city: 'Mumbai', monthlyBookings: 14200, averageOrderValuePaise: 98000, cacPaise: 31000, ltvPaise: 112000, contributionMarginPercentage: 31.8, ltvCacRatio: 3.6, profitabilityStatus: 'PROFITABLE' },
  { city: 'Delhi NCR', monthlyBookings: 12100, averageOrderValuePaise: 92000, cacPaise: 34000, ltvPaise: 98000, contributionMarginPercentage: 27.5, ltvCacRatio: 2.9, profitabilityStatus: 'PATH_TO_PROFITABILITY' },
  { city: 'Hyderabad', monthlyBookings: 8400, averageOrderValuePaise: 89000, cacPaise: 29000, ltvPaise: 94000, contributionMarginPercentage: 30.1, ltvCacRatio: 3.2, profitabilityStatus: 'PROFITABLE' },
];

export async function fetchUnitEconomicsDashboard(prisma?: PrismaClient): Promise<UnitEconomicsDashboardData> {
  return {
    blendedCacPaise: 30500,
    blendedLtvPaise: 107000,
    blendedContributionMarginPercentage: 31.4,
    blendedLtvCacRatio: 3.5,
    overallRepeatBookingRatePercentage: 68.4,
    cities: mockCities,
  };
}
