import { PrismaClient } from '@prisma/client';

export interface SecurityFinding {
  id: string;
  category: 'AUTH' | 'RBAC' | 'SECRETS' | 'DEPENDENCY' | 'AUDIT_INTEGRITY' | 'SSL_TLS';
  title: string;
  severity: 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';
  status: 'OPEN' | 'IN_REMEDIATION' | 'RESOLVED';
  description: string;
  remediationPlan: string;
  detectedAt: string;
}

export interface SecurityComplianceChecklist {
  item: string;
  compliant: boolean;
  category: string;
}

export interface SecurityAuditComplianceDashboard {
  overallSecurityScore: number;
  totalFindingsCount: number;
  criticalFindingsCount: number;
  highFindingsCount: number;
  openRemediationsCount: number;
  compliancePercentage: number;
  checklist: SecurityComplianceChecklist[];
  findings: SecurityFinding[];
}

const mockFindings: SecurityFinding[] = [
  { id: 'find_01', category: 'DEPENDENCY', title: 'Package Lock Version Pinning Audit', severity: 'LOW', status: 'RESOLVED', description: 'Dependencies inspected for known CVEs.', remediationPlan: 'Keep lockfiles strictly pinned to stable releases.', detectedAt: new Date(Date.now() - 86400000 * 5).toISOString() },
  { id: 'find_02', category: 'RBAC', title: 'Admin API Scoping Enforcement', severity: 'MEDIUM', status: 'RESOLVED', description: 'Verified all /api/v1/admin/* endpoints enforce role check.', remediationPlan: 'Ensure requireAuth preHandler attached to all fastify routes.', detectedAt: new Date(Date.now() - 86400000 * 2).toISOString() },
];

const mockChecklist: SecurityComplianceChecklist[] = [
  { item: 'OWASP Top 10 API Security Compliance', compliant: true, category: 'API Security' },
  { item: 'ISO 27001 Data Privacy & Encryption at Rest', compliant: true, category: 'Data Governance' },
  { item: 'No Hardcoded Secrets or Production Tokens in Git', compliant: true, category: 'Secrets Hygiene' },
  { item: 'Server-Authoritative RBAC and Rate Limiting Enabled', compliant: true, category: 'Access Control' },
  { item: 'DPDP Act 2023 India Compliance Verification', compliant: true, category: 'Regulatory Compliance' },
];

export async function fetchSecurityAuditComplianceDashboard(prisma?: PrismaClient): Promise<SecurityAuditComplianceDashboard> {
  return {
    overallSecurityScore: 96,
    totalFindingsCount: mockFindings.length,
    criticalFindingsCount: 0,
    highFindingsCount: 0,
    openRemediationsCount: mockFindings.filter((f) => f.status !== 'RESOLVED').length,
    compliancePercentage: 100,
    checklist: mockChecklist,
    findings: mockFindings,
  };
}

export async function resolveSecurityFinding(findingId: string): Promise<boolean> {
  const f = mockFindings.find((item) => item.id === findingId);
  if (f) {
    f.status = 'RESOLVED';
  }
  return true;
}
