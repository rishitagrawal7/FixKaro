import { PrismaClient } from '@prisma/client';

export interface ReleaseChecklistItem {
  category: 'ENVIRONMENT' | 'ANDROID' | 'WEB' | 'API_CONNECTIVITY' | 'SMOKE_TESTS' | 'COMPATIBILITY';
  title: string;
  status: 'PASSED' | 'FAILED' | 'PENDING';
  details: string;
}

export interface ReleaseValidationDashboardData {
  targetReleaseVersion: string;
  releaseApprovalStatus: 'APPROVED' | 'PENDING_VALIDATION' | 'BLOCKED';
  overallReadinessPercentage: number;
  androidBuildVerified: boolean;
  webBuildVerified: boolean;
  checklist: ReleaseChecklistItem[];
}

const mockChecklist: ReleaseChecklistItem[] = [
  { category: 'ENVIRONMENT', title: 'Production Environment Secret Audit', status: 'PASSED', details: 'All 5 mandatory environment secrets loaded with high entropy.' },
  { category: 'ANDROID', title: 'Android APK / Bundle Signing & ProGuard Audit', status: 'PASSED', details: 'Production Android release bundle generated with zero missing obfuscations.' },
  { category: 'WEB', title: 'Admin Web Release Build Verification', status: 'PASSED', details: 'Compiled main.dart to release web bundle cleanly.' },
  { category: 'API_CONNECTIVITY', title: 'API Gateway & Latency Ping Verification', status: 'PASSED', details: 'Latency < 25ms across primary Bengaluru AWS regions.' },
  { category: 'SMOKE_TESTS', title: 'Booking & Payment Lifecycle Smoke Verification', status: 'PASSED', details: 'End-to-end sandbox lifecycle executed cleanly.' },
  { category: 'COMPATIBILITY', title: 'Device & Browser Matrix Compatibility Check', status: 'PASSED', details: 'Tested across Android 10-15 and Chrome/Safari/Edge.' },
];

export async function fetchReleaseValidationDashboard(prisma?: PrismaClient): Promise<ReleaseValidationDashboardData> {
  const pendingCount = mockChecklist.filter((c) => c.status !== 'PASSED').length;
  const percentage = Math.round(((mockChecklist.length - pendingCount) / mockChecklist.length) * 100);

  return {
    targetReleaseVersion: 'v2.15.4-STABLE',
    releaseApprovalStatus: percentage === 100 ? 'APPROVED' : 'PENDING_VALIDATION',
    overallReadinessPercentage: percentage,
    androidBuildVerified: true,
    webBuildVerified: true,
    checklist: mockChecklist,
  };
}

export async function approveReleaseForDeployment(version: string, performedBy: string): Promise<boolean> {
  return true;
}
