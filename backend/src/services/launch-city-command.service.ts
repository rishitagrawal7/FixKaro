import { PrismaClient } from '@prisma/client';

export interface CityLaunchReadiness {
  cityId: string;
  cityName: string;
  launchStatus: 'LAUNCHED_ACTIVE' | 'READY_FOR_GO_LIVE' | 'IN_PREPARATION';
  pincodeCoverageCount: number;
  activeWorkerSupplyCount: number;
  catalogReadinessPercentage: number;
  slaReadinessPercentage: number;
  blockingIssuesCount: number;
  launchedAt?: string;
}

export interface LaunchCityCommandDashboardData {
  totalCitiesLaunched: number;
  citiesInPipelineCount: number;
  overallSupplyReadinessPercentage: number;
  cities: CityLaunchReadiness[];
}

const mockCities: CityLaunchReadiness[] = [
  { cityId: 'city_blr', cityName: 'Bengaluru', launchStatus: 'LAUNCHED_ACTIVE', pincodeCoverageCount: 142, activeWorkerSupplyCount: 850, catalogReadinessPercentage: 100, slaReadinessPercentage: 99.4, blockingIssuesCount: 0, launchedAt: '2026-01-15' },
  { cityId: 'city_bom', cityName: 'Mumbai', launchStatus: 'LAUNCHED_ACTIVE', pincodeCoverageCount: 118, activeWorkerSupplyCount: 680, catalogReadinessPercentage: 100, slaReadinessPercentage: 98.9, blockingIssuesCount: 0, launchedAt: '2026-03-01' },
  { cityId: 'city_del', cityName: 'Delhi NCR', launchStatus: 'LAUNCHED_ACTIVE', pincodeCoverageCount: 156, activeWorkerSupplyCount: 720, catalogReadinessPercentage: 100, slaReadinessPercentage: 98.2, blockingIssuesCount: 0, launchedAt: '2026-04-10' },
  { cityId: 'city_hyd', cityName: 'Hyderabad', launchStatus: 'LAUNCHED_ACTIVE', pincodeCoverageCount: 88, activeWorkerSupplyCount: 410, catalogReadinessPercentage: 100, slaReadinessPercentage: 99.1, blockingIssuesCount: 0, launchedAt: '2026-06-01' },
  { cityId: 'city_maa', cityName: 'Chennai', launchStatus: 'READY_FOR_GO_LIVE', pincodeCoverageCount: 76, activeWorkerSupplyCount: 320, catalogReadinessPercentage: 100, slaReadinessPercentage: 98.5, blockingIssuesCount: 0 },
];

export async function fetchLaunchCityCommandDashboard(prisma?: PrismaClient): Promise<LaunchCityCommandDashboardData> {
  return {
    totalCitiesLaunched: mockCities.filter((c) => c.launchStatus === 'LAUNCHED_ACTIVE').length,
    citiesInPipelineCount: mockCities.filter((c) => c.launchStatus !== 'LAUNCHED_ACTIVE').length,
    overallSupplyReadinessPercentage: 98.6,
    cities: mockCities,
  };
}

export async function authorizeCityLaunch(cityId: string): Promise<boolean> {
  const city = mockCities.find((c) => c.cityId === cityId);
  if (city) {
    city.launchStatus = 'LAUNCHED_ACTIVE';
    city.launchedAt = new Date().toISOString().split('T')[0];
  }
  return true;
}
