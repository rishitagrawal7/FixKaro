// Backs up the LOCAL database, restores the dump into a throwaway database, compares row counts, then drops
// the throwaway database. Used by backup_now.ps1. Never touches the source database beyond reading it.
import path from 'node:path';
import os from 'node:os';
import dotenv from 'dotenv';
import { PrismaClient } from '@prisma/client';
import { performBackup, parseDatabaseUrl } from './backup-db.js';
import { performRestore } from './restore-db.js';
import { verifyBackupArchive } from './verify-backup.js';

dotenv.config();

const SCRATCH_DB = 'fixkaro_restore_check';

async function rowCounts(url: string): Promise<Map<string, number>> {
  const prisma = new PrismaClient({ datasources: { db: { url } } });
  try {
    const tables = await prisma.$queryRawUnsafe<{ tablename: string }[]>(
      "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename",
    );
    const counts = new Map<string, number>();
    for (const { tablename } of tables) {
      const [row] = await prisma.$queryRawUnsafe<{ n: bigint }[]>(`SELECT count(*) AS n FROM "${tablename}"`);
      counts.set(tablename, Number(row.n));
    }
    return counts;
  } finally {
    await prisma.$disconnect();
  }
}

async function main(): Promise<void> {
  const url = process.env.DATABASE_URL;
  if (!url) throw new Error('DATABASE_URL is not set (backend/.env)');
  const source = parseDatabaseUrl(url);
  if (!['localhost', '127.0.0.1', '::1', '[::1]'].includes(source.host)) {
    throw new Error('Local databases only. For the server use deploy/staging backups (docs/STAGING_RUNBOOK.md).');
  }
  if (source.database === SCRATCH_DB) throw new Error('DATABASE_URL points at the scratch database');

  // Dumps hold customer data, so they go outside the repository by default
  const backupDir = process.env.BACKUP_DIR || path.join(os.homedir(), 'fixkaro-backups');
  const backup = performBackup({ databaseUrl: url, backupDir });
  if (!backup.success || !backup.filePath) throw new Error(backup.error || 'backup failed');
  console.log(`PASS  backup - ${backup.filePath} (${Math.ceil((backup.fileSizeBytes ?? 0) / 1024)} KB)`);

  const archive = verifyBackupArchive(backup.filePath);
  if (!archive.valid) throw new Error(`archive check failed: ${archive.error || 'missing ' + archive.missingEssentialTables.join(', ')}`);
  console.log(`PASS  archive - ${archive.tableCount} tables of data`);

  const scratch = new URL(url);
  scratch.pathname = `/${SCRATCH_DB}`;
  const admin = new PrismaClient({ datasources: { db: { url } } });
  try {
    await admin.$executeRawUnsafe(`DROP DATABASE IF EXISTS ${SCRATCH_DB} WITH (FORCE)`);
    await admin.$executeRawUnsafe(`CREATE DATABASE ${SCRATCH_DB}`);
    const restore = performRestore({ backupFile: backup.filePath, targetDb: SCRATCH_DB, confirmTargetDb: SCRATCH_DB, databaseUrl: url });
    if (!restore.success) throw new Error(restore.error);

    const [before, after] = [await rowCounts(url), await rowCounts(scratch.toString())];
    const different = [...before].filter(([table, n]) => after.get(table) !== n).map(([table, n]) => `${table} ${n}->${after.get(table) ?? 'missing'}`);
    if (before.size === 0) throw new Error('source database has no tables');
    if (different.length) {
      throw new Error(`restored row counts differ (was the app writing during the backup?): ${different.slice(0, 10).join(', ')}`);
    }
    const rows = [...before.values()].reduce((a, b) => a + b, 0);
    console.log(`PASS  restore - ${before.size} tables and ${rows} rows match`);
  } finally {
    await admin.$executeRawUnsafe(`DROP DATABASE IF EXISTS ${SCRATCH_DB} WITH (FORCE)`);
    await admin.$disconnect();
  }
  console.log('Copy the dump file to a second place (another drive or cloud folder).');
}

main().catch((err) => {
  console.error(`FAIL  ${String(err.message).replace(/postgres(ql)?:\/\/\S+/g, '<database url>')}`);
  process.exit(1);
});
