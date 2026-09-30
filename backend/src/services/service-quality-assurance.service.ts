import { PrismaClient } from '@prisma/client';

export interface QualityAuditScorecard {
  id: string;
  bookingId: string;
  category: string;
  workerName: string;
  customerRating: number;
  technicalQualityScore: number;
  repeatIssueFlag: boolean;
  correctiveActionStatus: 'NO_ACTION_REQUIRED' | 'TRAINING_ASSIGNED' | 'AUDIT_IN_PROGRESS';
  auditedAt: string;
}

export interface ServiceQualityAssuranceDashboardData {
  overallPlatformQualityScore: number;
  fiveStarRatingPercentage: number;
  repeatIssueRatePercentage: number;
  auditsCompletedThisMonth: number;
  scorecards: QualityAuditScorecard[];
}

const mockScorecards: QualityAuditScorecard[] = [
  { id: 'qa_score_01', bookingId: 'BK-9901', category: 'PLUMBING', workerName: 'Suresh Kumar', customerRating: 5.0, technicalQualityScore: 98.5, repeatIssueFlag: false, correctiveActionStatus: 'NO_ACTION_REQUIRED', auditedAt: new Date(Date.now() - 86400000).toISOString() },
  { id: 'qa_score_02', bookingId: 'BK-9902', category: 'ELECTRICAL', workerName: 'Anil Verma', customerRating: 4.0, technicalQualityScore: 85.0, repeatIssueFlag: true, correctiveActionStatus: 'TRAINING_ASSIGNED', auditedAt: new Date(Date.now() - 86400000 * 2).toISOString() },
];

export async function fetchServiceQualityAssuranceDashboard(prisma?: PrismaClient): Promise<ServiceQualityAssuranceDashboardData> {
  return {
    overallPlatformQualityScore: 94.8,
    fiveStarRatingPercentage: 91.2,
    repeatIssueRatePercentage: 1.4,
    auditsCompletedThisMonth: 840,
    scorecards: mockScorecards,
  };
}
