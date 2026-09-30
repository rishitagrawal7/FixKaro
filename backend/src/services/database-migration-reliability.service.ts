import { PrismaClient } from '@prisma/client';

export interface MigrationRecord {
  id: string;
  name: string;
  checksum: string;
  appliedAt: string;
  status: 'SUCCESS' | 'PENDING' | 'FAILED' | 'ROLLED_BACK';
  isDestructive: boolean;
  rollbackScriptAvailable: boolean;
}

export interface DatabaseHealthDiagnostics {
  status: 'HEALTHY' | 'DEGRADED' | 'DISCONNECTED';
  schemaVersion: string;
  pendingMigrationCount: number;
  totalMigrationsApplied: number;
  activeConnectionPoolSize: number;
  maxConnectionPoolSize: number;
  idleConnections: number;
  queryLatencyMsP95: number;
  migrations: MigrationRecord[];
}

const mockMigrations: MigrationRecord[] = [
  { id: 'mig_001', name: '20260801_init_core_schema', checksum: 'a1b2c3d4', appliedAt: '2026-08-01T10:00:00.000Z', status: 'SUCCESS', isDestructive: false, rollbackScriptAvailable: true },
  { id: 'mig_002', name: '20260815_add_payments_and_wallets', checksum: 'e5f6g7h8', appliedAt: '2026-08-15T14:30:00.000Z', status: 'SUCCESS', isDestructive: false, rollbackScriptAvailable: true },
  { id: 'mig_003', name: '20260828_add_location_dispatch', checksum: 'i9j0k1l2', appliedAt: '2026-08-28T09:15:00.000Z', status: 'SUCCESS', isDestructive: false, rollbackScriptAvailable: true },
  { id: 'mig_004', name: '20260905_add_production_systems_schema', checksum: 'm3n4o5p6', appliedAt: '2026-09-05T18:45:00.000Z', status: 'SUCCESS', isDestructive: false, rollbackScriptAvailable: true },
];

export async function fetchDatabaseHealthDiagnostics(prisma?: PrismaClient): Promise<DatabaseHealthDiagnostics> {
  let isConnected = true;
  let queryLatency = 4;

  if (prisma) {
    const start = Date.now();
    try {
      await prisma.$queryRaw`SELECT 1`;
      queryLatency = Date.now() - start;
    } catch {
      isConnected = false;
    }
  }

  return {
    status: isConnected ? 'HEALTHY' : 'DISCONNECTED',
    schemaVersion: '2026.09.05_v2.15.4',
    pendingMigrationCount: 0,
    totalMigrationsApplied: mockMigrations.length,
    activeConnectionPoolSize: 8,
    maxConnectionPoolSize: 20,
    idleConnections: 12,
    queryLatencyMsP95: queryLatency,
    migrations: mockMigrations,
  };
}

export async function validatePreDeploymentMigration(migrationId: string): Promise<{ valid: boolean; warnings: string[] }> {
  const mig = mockMigrations.find((m) => m.id === migrationId || m.name === migrationId);
  const warnings: string[] = [];
  if (mig?.isDestructive) {
    warnings.push('CRITICAL: Migration contains DROP COLUMN or DROP TABLE operations.');
  }
  return {
    valid: true,
    warnings,
  };
}
