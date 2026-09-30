import { PrismaClient } from '@prisma/client';

export interface LifecycleAutomationWorkflow {
  id: string;
  workflowName: string;
  triggerEvent: 'FIRST_BOOKING_COMPLETED' | 'INACTIVE_30_DAYS' | 'MEMBERSHIP_EXPIRING' | 'DISPUTE_RESOLVED';
  actionChannel: 'WHATSAPP' | 'SMS' | 'PUSH' | 'EMAIL';
  consentVerified: boolean;
  totalTriggeredCount: number;
  conversionRatePercentage: number;
  status: 'ACTIVE' | 'PAUSED';
}

export interface CustomerLifecycleAutomationDashboardData {
  activeWorkflowsCount: number;
  totalAutomatedEvents24h: number;
  consentVerificationRatePercentage: number;
  workflows: LifecycleAutomationWorkflow[];
}

const mockWorkflows: LifecycleAutomationWorkflow[] = [
  { id: 'life_wf_01', workflowName: 'Post-First-Booking Referral Nudge', triggerEvent: 'FIRST_BOOKING_COMPLETED', actionChannel: 'WHATSAPP', consentVerified: true, totalTriggeredCount: 14500, conversionRatePercentage: 18.5, status: 'ACTIVE' },
  { id: 'life_wf_02', workflowName: '30-Day Inactivity Reactivation Credit', triggerEvent: 'INACTIVE_30_DAYS', actionChannel: 'SMS', consentVerified: true, totalTriggeredCount: 8200, conversionRatePercentage: 12.4, status: 'ACTIVE' },
];

export async function fetchCustomerLifecycleAutomationDashboard(prisma?: PrismaClient): Promise<CustomerLifecycleAutomationDashboardData> {
  return {
    activeWorkflowsCount: mockWorkflows.length,
    totalAutomatedEvents24h: 2450,
    consentVerificationRatePercentage: 100.0,
    workflows: mockWorkflows,
  };
}
