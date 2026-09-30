import { PrismaClient } from '@prisma/client';

export interface SelfServiceAutomationRule {
  id: string;
  intent: 'BOOKING_STATUS' | 'RESCHEDULE_GUIDANCE' | 'REFUND_QUERY' | 'WORKER_PAYOUT_STATUS';
  autoResolvedPercentage: number;
  escalatedToHumanPercentage: number;
  ruleStatus: 'ACTIVE' | 'PAUSED';
}

export interface SelfServiceAutomationDashboardData {
  totalAutomatedIntakes24h: number;
  autoResolutionRatePercentage: number;
  humanEscalationRatePercentage: number;
  avgResolutionLatencySeconds: number;
  rules: SelfServiceAutomationRule[];
}

const mockRules: SelfServiceAutomationRule[] = [
  { id: 'rule_101', intent: 'BOOKING_STATUS', autoResolvedPercentage: 94.2, escalatedToHumanPercentage: 5.8, ruleStatus: 'ACTIVE' },
  { id: 'rule_102', intent: 'RESCHEDULE_GUIDANCE', autoResolvedPercentage: 88.5, escalatedToHumanPercentage: 11.5, ruleStatus: 'ACTIVE' },
  { id: 'rule_103', intent: 'REFUND_QUERY', autoResolvedPercentage: 85.0, escalatedToHumanPercentage: 15.0, ruleStatus: 'ACTIVE' },
  { id: 'rule_104', intent: 'WORKER_PAYOUT_STATUS', autoResolvedPercentage: 91.0, escalatedToHumanPercentage: 9.0, ruleStatus: 'ACTIVE' },
];

export async function fetchSelfServiceAutomationDashboard(prisma?: PrismaClient): Promise<SelfServiceAutomationDashboardData> {
  return {
    totalAutomatedIntakes24h: 3450,
    autoResolutionRatePercentage: 89.6,
    humanEscalationRatePercentage: 10.4,
    avgResolutionLatencySeconds: 4.2,
    rules: mockRules,
  };
}
