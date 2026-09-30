import { PrismaClient } from '@prisma/client';

export interface MobileAppReleaseRecord {
  id: string;
  platform: 'ANDROID' | 'IOS';
  versionName: string;
  buildNumber: number;
  releaseChannel: 'PRODUCTION' | 'BETA' | 'STAGED_ROLLOUT';
  rolloutPercentage: number;
  approvalStatus: 'APPROVED' | 'IN_REVIEW' | 'DRAFT';
  releaseNotes: string;
  submittedAt: string;
}

export interface MobileAppStoreReleaseDashboardData {
  latestAndroidVersion: string;
  latestIosVersion: string;
  androidRolloutPercentage: number;
  iosRolloutPercentage: number;
  submissionsInReviewCount: number;
  releases: MobileAppReleaseRecord[];
}

const mockReleases: MobileAppReleaseRecord[] = [
  { id: 'rel_app_001', platform: 'ANDROID', versionName: '2.15.4', buildNumber: 21504, releaseChannel: 'STAGED_ROLLOUT', rolloutPercentage: 50, approvalStatus: 'APPROVED', releaseNotes: 'Improved live tracking latency, instant worker payout reconciliation.', submittedAt: new Date(Date.now() - 86400000 * 2).toISOString() },
  { id: 'rel_app_002', platform: 'IOS', versionName: '2.15.4', buildNumber: 21504, releaseChannel: 'PRODUCTION', rolloutPercentage: 100, approvalStatus: 'APPROVED', releaseNotes: 'iOS performance enhancements and payment verification fixes.', submittedAt: new Date(Date.now() - 86400000 * 3).toISOString() },
];

export async function fetchMobileAppStoreReleaseDashboard(prisma?: PrismaClient): Promise<MobileAppStoreReleaseDashboardData> {
  return {
    latestAndroidVersion: '2.15.4',
    latestIosVersion: '2.15.4',
    androidRolloutPercentage: 50,
    iosRolloutPercentage: 100,
    submissionsInReviewCount: 0,
    releases: mockReleases,
  };
}

export async function updateAppReleaseRolloutPercentage(id: string, percentage: number): Promise<boolean> {
  const rel = mockReleases.find((r) => r.id === id);
  if (rel) {
    rel.rolloutPercentage = percentage;
  }
  return true;
}
