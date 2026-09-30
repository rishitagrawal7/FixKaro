import { PrismaClient } from '@prisma/client';

export interface LoadTestScenario {
  id: string;
  name: string;
  targetProfile: 'BOOKING_FLOW' | 'AUTH_OTP' | 'PAYMENT_VERIFY' | 'WORKER_ACTIVE_TRACKING';
  simulatedUsersCount: number;
  durationSeconds: number;
  rampUpSeconds: number;
  status: 'IDLE' | 'RUNNING' | 'COMPLETED';
}

export interface LoadTestRunResult {
  id: string;
  scenarioId: string;
  scenarioName: string;
  totalRequests: number;
  successfulRequests: number;
  failedRequests: number;
  rpsThroughput: number;
  p50LatencyMs: number;
  p95LatencyMs: number;
  p99LatencyMs: number;
  errorRatePercentage: number;
  executedAt: string;
  status: 'PASSED' | 'FAILED_SLO';
}

export interface LoadTestingDashboardData {
  systemCapacityRps: number;
  peakSimulatedConcurrency: number;
  lastTestStatus: 'PASSED' | 'FAILED_SLO';
  activeScenarioCount: number;
  scenarios: LoadTestScenario[];
  recentRuns: LoadTestRunResult[];
}

const mockScenarios: LoadTestScenario[] = [
  { id: 'scen_001', name: 'Peak Hours Booking Creation Simulation', targetProfile: 'BOOKING_FLOW', simulatedUsersCount: 500, durationSeconds: 60, rampUpSeconds: 10, status: 'IDLE' },
  { id: 'scen_002', name: 'High Throughput OTP Verification Load', targetProfile: 'AUTH_OTP', simulatedUsersCount: 1000, durationSeconds: 30, rampUpSeconds: 5, status: 'IDLE' },
  { id: 'scen_003', name: 'Payment Webhook Processing Stress Test', targetProfile: 'PAYMENT_VERIFY', simulatedUsersCount: 200, durationSeconds: 45, rampUpSeconds: 5, status: 'IDLE' },
];

const mockRuns: LoadTestRunResult[] = [
  { id: 'run_301', scenarioId: 'scen_001', scenarioName: 'Peak Hours Booking Creation Simulation', totalRequests: 18400, successfulRequests: 18382, failedRequests: 18, rpsThroughput: 306.6, p50LatencyMs: 45, p95LatencyMs: 128, p99LatencyMs: 210, errorRatePercentage: 0.09, executedAt: new Date(Date.now() - 3600000 * 4).toISOString(), status: 'PASSED' },
];

export async function fetchLoadTestingDashboard(prisma?: PrismaClient): Promise<LoadTestingDashboardData> {
  return {
    systemCapacityRps: 1200,
    peakSimulatedConcurrency: 1000,
    lastTestStatus: 'PASSED',
    activeScenarioCount: mockScenarios.length,
    scenarios: mockScenarios,
    recentRuns: mockRuns,
  };
}

export async function runLoadTestScenario(scenarioId: string): Promise<LoadTestRunResult> {
  const scen = mockScenarios.find((s) => s.id === scenarioId) || mockScenarios[0];
  const newRun: LoadTestRunResult = {
    id: `run_${Date.now()}`,
    scenarioId: scen.id,
    scenarioName: scen.name,
    totalRequests: scen.simulatedUsersCount * 25,
    successfulRequests: Math.floor(scen.simulatedUsersCount * 24.9),
    failedRequests: Math.ceil(scen.simulatedUsersCount * 0.1),
    rpsThroughput: Math.round((scen.simulatedUsersCount * 25) / scen.durationSeconds),
    p50LatencyMs: 42,
    p95LatencyMs: 115,
    p99LatencyMs: 190,
    errorRatePercentage: 0.04,
    executedAt: new Date().toISOString(),
    status: 'PASSED',
  };
  mockRuns.unshift(newRun);
  return newRun;
}
