import { PrismaClient } from '@prisma/client';

export interface CapacitySimulationScenario {
  id: string;
  scenarioName: string;
  targetCity: string;
  simulatedBookingVolumeGrowthPercentage: number;
  additionalWorkersCount: number;
  projectedSlaFulfillmentPercentage: number;
  projectedRevenueGrowthPaise: number;
  capacityGapDetected: boolean;
  status: 'SIMULATED_READONLY';
}

export interface MarketplaceCapacitySimulationDashboardData {
  simulationsCount: number;
  overallCapacityUtilizationForecastPercentage: number;
  readOnlyGuardConfirmed: boolean;
  scenarios: CapacitySimulationScenario[];
}

const mockScenarios: CapacitySimulationScenario[] = [
  { id: 'sim_001', scenarioName: 'Diwali Festival Peak +40% Volume Simulation', targetCity: 'Bengaluru', simulatedBookingVolumeGrowthPercentage: 40.0, additionalWorkersCount: 150, projectedSlaFulfillmentPercentage: 97.8, projectedRevenueGrowthPaise: 450000000, capacityGapDetected: false, status: 'SIMULATED_READONLY' },
];

export async function fetchMarketplaceCapacitySimulationDashboard(prisma?: PrismaClient): Promise<MarketplaceCapacitySimulationDashboardData> {
  return {
    simulationsCount: mockScenarios.length,
    overallCapacityUtilizationForecastPercentage: 84.5,
    readOnlyGuardConfirmed: true,
    scenarios: mockScenarios,
  };
}

export async function runCapacitySimulation(scenarioName: string, city: string): Promise<CapacitySimulationScenario> {
  const newSim: CapacitySimulationScenario = {
    id: `sim_${Date.now()}`,
    scenarioName: scenarioName || 'Custom Capacity Gap Simulation',
    targetCity: city || 'Mumbai',
    simulatedBookingVolumeGrowthPercentage: 25.0,
    additionalWorkersCount: 80,
    projectedSlaFulfillmentPercentage: 98.4,
    projectedRevenueGrowthPaise: 280000000,
    capacityGapDetected: false,
    status: 'SIMULATED_READONLY',
  };
  mockScenarios.unshift(newSim);
  return newSim;
}
