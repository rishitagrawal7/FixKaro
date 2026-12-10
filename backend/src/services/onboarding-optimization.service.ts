import { PrismaClient } from '@prisma/client';

export interface OnboardingFunnelStep {
  stepIndex: number;
  stepName: string;
  userType: 'CUSTOMER' | 'WORKER';
  enteredCount: number;
  completedCount: number;
  conversionRatePercentage: number;
  dropOffRatePercentage: number;
}

export interface OnboardingOptimizationDashboardData {
  customerConversionRate: number;
  workerConversionRate: number;
  incompleteWorkerQueueCount: number;
  avgCustomerOnboardingTimeMinutes: number;
  avgWorkerOnboardingTimeDays: number;
  funnelSteps: OnboardingFunnelStep[];
}

const mockSteps: OnboardingFunnelStep[] = [
  { stepIndex: 1, stepName: 'OTP Verification', userType: 'CUSTOMER', enteredCount: 10000, completedCount: 9600, conversionRatePercentage: 96.0, dropOffRatePercentage: 4.0 },
  { stepIndex: 2, stepName: 'Profile & Primary Address Entry', userType: 'CUSTOMER', enteredCount: 9600, completedCount: 9120, conversionRatePercentage: 95.0, dropOffRatePercentage: 5.0 },
  { stepIndex: 3, stepName: 'First Service Search / Booking Creation', userType: 'CUSTOMER', enteredCount: 9120, completedCount: 8208, conversionRatePercentage: 90.0, dropOffRatePercentage: 10.0 },
  { stepIndex: 1, stepName: 'Mobile OTP Verification', userType: 'WORKER', enteredCount: 1500, completedCount: 1450, conversionRatePercentage: 96.7, dropOffRatePercentage: 3.3 },
  { stepIndex: 2, stepName: 'Govt ID / Aadhaar / Pan Upload', userType: 'WORKER', enteredCount: 1450, completedCount: 1320, conversionRatePercentage: 91.0, dropOffRatePercentage: 9.0 },
  { stepIndex: 3, stepName: 'Skill Certification & Training SOP', userType: 'WORKER', enteredCount: 1320, completedCount: 1200, conversionRatePercentage: 90.9, dropOffRatePercentage: 9.1 },
];

export async function fetchOnboardingOptimizationDashboard(prisma?: PrismaClient): Promise<OnboardingOptimizationDashboardData> {
  return {
    customerConversionRate: 82.1,
    workerConversionRate: 80.0,
    incompleteWorkerQueueCount: 120,
    avgCustomerOnboardingTimeMinutes: 1.8,
    avgWorkerOnboardingTimeDays: 2.4,
    funnelSteps: mockSteps,
  };
}
