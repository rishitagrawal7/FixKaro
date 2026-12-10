import { PrismaClient } from '@prisma/client';

export interface BackupJobRecord {
  id: string;
  backupType: 'FULL_DAILY' | 'INCREMENTAL_HOURLY' | 'WAL_ARCHIVE';
  sizeMb: number;
  status: 'COMPLETED' | 'IN_PROGRESS' | 'FAILED' | 'VERIFIED';
  integrityChecksum: string;
  createdAt: string;
  retentionUntil: string;
}

export interface RestoreDrillRecord {
  id: string;
  drillName: string;
  sourceBackupId: string;
  targetIsolatedDb: string;
  status: 'SUCCESS' | 'RUNNING' | 'FAILED';
  durationSeconds: number;
  dataIntegrityPercentage: number;
  performedBy: string;
  executedAt: string;
}

export interface BackupRestoreDashboardData {
  lastBackupStatus: 'COMPLETED' | 'FAILED';
  lastBackupTime: string;
  totalBackupsRetained: number;
  totalStorageUsedGb: number;
  lastRestoreDrillStatus: 'SUCCESS' | 'FAILED';
  lastRestoreDrillTime: string;
  rtoMinutesActual: number;
  rpoMinutesActual: number;
  backups: BackupJobRecord[];
  restoreDrills: RestoreDrillRecord[];
}

const mockBackups: BackupJobRecord[] = [
  { id: 'bak_9001', backupType: 'FULL_DAILY', sizeMb: 4120, status: 'VERIFIED', integrityChecksum: 'sha256:7f8a...9c10', createdAt: new Date(Date.now() - 86400000).toISOString(), retentionUntil: new Date(Date.now() + 86400000 * 30).toISOString() },
  { id: 'bak_9002', backupType: 'INCREMENTAL_HOURLY', sizeMb: 350, status: 'COMPLETED', integrityChecksum: 'sha256:1a2b...3c4d', createdAt: new Date(Date.now() - 3600000 * 2).toISOString(), retentionUntil: new Date(Date.now() + 86400000 * 7).toISOString() },
];

const mockDrills: RestoreDrillRecord[] = [
  { id: 'drill_801', drillName: 'Q3 Disaster Recovery Sandbox Drill', sourceBackupId: 'bak_9001', targetIsolatedDb: 'sandbox_test_db_restore', status: 'SUCCESS', durationSeconds: 310, dataIntegrityPercentage: 100.0, performedBy: 'usr_admin_ops', executedAt: new Date(Date.now() - 86400000 * 3).toISOString() }
];

export async function fetchBackupRestoreDashboard(prisma?: PrismaClient): Promise<BackupRestoreDashboardData> {
  return {
    lastBackupStatus: 'COMPLETED',
    lastBackupTime: mockBackups[0].createdAt,
    totalBackupsRetained: mockBackups.length,
    totalStorageUsedGb: 4.47,
    lastRestoreDrillStatus: 'SUCCESS',
    lastRestoreDrillTime: mockDrills[0].executedAt,
    rtoMinutesActual: 5.2,
    rpoMinutesActual: 1.0,
    backups: mockBackups,
    restoreDrills: mockDrills,
  };
}

export async function triggerRestoreDrill(sourceBackupId: string, performedBy: string): Promise<RestoreDrillRecord> {
  const newDrill: RestoreDrillRecord = {
    id: `drill_${Date.now()}`,
    drillName: `On-Demand Automated Restore Drill (${sourceBackupId})`,
    sourceBackupId,
    targetIsolatedDb: `isolated_sandbox_db_${Date.now()}`,
    status: 'SUCCESS',
    durationSeconds: 145,
    dataIntegrityPercentage: 100.0,
    performedBy,
    executedAt: new Date().toISOString(),
  };
  mockDrills.unshift(newDrill);
  return newDrill;
}
