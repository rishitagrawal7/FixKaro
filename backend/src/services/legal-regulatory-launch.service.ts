import { PrismaClient } from '@prisma/client';

export interface LegalComplianceItem {
  id: string;
  category: 'DPDP_ACT' | 'GST_TAX' | 'CONSUMER_PROTECTION' | 'WORKER_AGREEMENTS' | 'TERMS_PRIVACY';
  title: string;
  status: 'COMPLIANT' | 'NEEDS_REMEDIATION' | 'NON_COMPLIANT';
  dueDate: string;
  remediationPlan: string;
}

export interface LegalRegulatoryLaunchDashboardData {
  overallComplianceScore: number;
  dpdpReadinessPercentage: number;
  gstReadinessPercentage: number;
  activeTermsVersion: string;
  activePrivacyVersion: string;
  openRemediationsCount: number;
  complianceChecklist: LegalComplianceItem[];
}

const mockChecklist: LegalComplianceItem[] = [
  { id: 'leg_01', category: 'DPDP_ACT', title: 'Data Principal Consent Management & Notice Audit', status: 'COMPLIANT', dueDate: '2026-10-01', remediationPlan: 'Audit log consent events server-authoritatively.' },
  { id: 'leg_02', category: 'GST_TAX', title: 'E-Invoicing & Reverse Charge GST Registration Audit', status: 'COMPLIANT', dueDate: '2026-09-30', remediationPlan: 'Sync monthly tax ledgers.' },
  { id: 'leg_03', category: 'CONSUMER_PROTECTION', title: 'Grievance Officer Contact & Nodal Escalation Portal', status: 'COMPLIANT', dueDate: '2026-09-15', remediationPlan: 'Maintain 48h grievance SLA.' },
  { id: 'leg_04', category: 'WORKER_AGREEMENTS', title: 'Independent Contractor Service Agreement Versioning', status: 'COMPLIANT', dueDate: '2026-09-20', remediationPlan: 'Require digital signature before onboarding.' },
];

export async function fetchLegalRegulatoryLaunchDashboard(prisma?: PrismaClient): Promise<LegalRegulatoryLaunchDashboardData> {
  return {
    overallComplianceScore: 98,
    dpdpReadinessPercentage: 100,
    gstReadinessPercentage: 100,
    activeTermsVersion: 'v2026.4.1',
    activePrivacyVersion: 'v2026.4.1',
    openRemediationsCount: mockChecklist.filter((c) => c.status !== 'COMPLIANT').length,
    complianceChecklist: mockChecklist,
  };
}

export async function updateLegalComplianceStatus(id: string, status: 'COMPLIANT' | 'NEEDS_REMEDIATION'): Promise<boolean> {
  const item = mockChecklist.find((c) => c.id === id);
  if (item) {
    item.status = status;
  }
  return true;
}
