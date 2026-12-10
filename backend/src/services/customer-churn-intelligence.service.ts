import { PrismaClient } from '@prisma/client';

export interface CustomerChurnCohortItem {
  id: string;
  customerId: string;
  customerName: string;
  lifecycleState: 'HIGH_LOYALTY' | 'ENGAGED' | 'AT_RISK_INACTIVE' | 'CHURNED';
  churnRiskScorePercentage: number;
  lastBookingDate: string;
  totalBookingsCount: number;
  churnRiskFactors: string[];
  recommendedReactivationAction: string;
}

export interface CustomerChurnIntelligenceDashboardData {
  totalActiveCustomers: number;
  atRiskCustomersCount: number;
  churnedCustomersCount: number;
  thirtyDayRetentionRatePercentage: number;
  churnPredictiveAccuracyPercentage: number;
  customers: CustomerChurnCohortItem[];
}

const mockCohort: CustomerChurnCohortItem[] = [
  { id: 'churn_cust_101', customerId: 'cust_901', customerName: 'Rajesh Sharma', lifecycleState: 'HIGH_LOYALTY', churnRiskScorePercentage: 4, lastBookingDate: new Date(Date.now() - 86400000 * 4).toISOString(), totalBookingsCount: 14, churnRiskFactors: [], recommendedReactivationAction: 'Send VIP Membership renewal discount.' },
  { id: 'churn_cust_102', customerId: 'cust_902', customerName: 'Priya Nair', lifecycleState: 'AT_RISK_INACTIVE', churnRiskScorePercentage: 78, lastBookingDate: new Date(Date.now() - 86400000 * 45).toISOString(), totalBookingsCount: 3, churnRiskFactors: ['Inactivity > 40 days', 'Previous rating 3 stars'], recommendedReactivationAction: 'Dispatch ₹200 wallet credit coupon via WhatsApp.' },
];

export async function fetchCustomerChurnIntelligenceDashboard(prisma?: PrismaClient): Promise<CustomerChurnIntelligenceDashboardData> {
  return {
    totalActiveCustomers: 48200,
    atRiskCustomersCount: 1420,
    churnedCustomersCount: 680,
    thirtyDayRetentionRatePercentage: 74.5,
    churnPredictiveAccuracyPercentage: 92.4,
    customers: mockCohort,
  };
}
