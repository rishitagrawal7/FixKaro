import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { findPgTool } from './backup-db.js';

export interface VerificationResult {
  valid: boolean;
  backupFile: string;
  fileSizeBytes: number;
  tableCount: number;
  essentialTablesFound: string[];
  missingEssentialTables: string[];
  error?: string;
}

const ESSENTIAL_TABLES = [
  'users',
  'bookings',
  'financial_ledger',
  'payments',
  'audit_logs',
  'worker_profiles',
  'customer_profiles'
];

export function verifyBackupArchive(backupFile: string): VerificationResult {
  if (!fs.existsSync(backupFile)) {
    return {
      valid: false,
      backupFile,
      fileSizeBytes: 0,
      tableCount: 0,
      essentialTablesFound: [],
      missingEssentialTables: ESSENTIAL_TABLES,
      error: `Backup file does not exist: ${backupFile}`,
    };
  }

  const stat = fs.statSync(backupFile);
  if (stat.size === 0) {
    return {
      valid: false,
      backupFile,
      fileSizeBytes: 0,
      tableCount: 0,
      essentialTablesFound: [],
      missingEssentialTables: ESSENTIAL_TABLES,
      error: 'Backup file has 0 bytes (empty file).',
    };
  }

  try {
    const pgRestore = findPgTool('pg_restore');
    const proc = spawnSync(pgRestore, ['--list', backupFile], {
      stdio: ['ignore', 'pipe', 'pipe'],
    });

    if (proc.status !== 0) {
      return {
        valid: false,
        backupFile,
        fileSizeBytes: stat.size,
        tableCount: 0,
        essentialTablesFound: [],
        missingEssentialTables: ESSENTIAL_TABLES,
        error: `pg_restore --list failed with exit code ${proc.status}: ${proc.stderr?.toString().trim()}`,
      };
    }

    const output = proc.stdout.toString();
    const tableDataLines = output.split('\n').filter((l) => l.includes('TABLE DATA'));
    const tableCount = tableDataLines.length;

    const foundTables: string[] = [];
    const missingTables: string[] = [];

    for (const table of ESSENTIAL_TABLES) {
      const regex = new RegExp(`TABLE DATA public ${table} `, 'i');
      if (regex.test(output)) {
        foundTables.push(table);
      } else {
        missingTables.push(table);
      }
    }

    const valid = missingTables.length === 0;

    return {
      valid,
      backupFile,
      fileSizeBytes: stat.size,
      tableCount,
      essentialTablesFound: foundTables,
      missingEssentialTables: missingTables,
    };
  } catch (err: any) {
    return {
      valid: false,
      backupFile,
      fileSizeBytes: stat.size,
      tableCount: 0,
      essentialTablesFound: [],
      missingEssentialTables: ESSENTIAL_TABLES,
      error: err.message,
    };
  }
}

// CLI Execution Entry Point
if (process.argv[1] && process.argv[1].endsWith('verify-backup.ts')) {
  const fileArg = process.argv[2];
  if (!fileArg) {
    console.error('Usage: npx tsx scripts/verify-backup.ts <path_to_backup_file>');
    process.exit(1);
  }

  console.log('--- FixKaro PostgreSQL Backup Verification ---');
  const res = verifyBackupArchive(fileArg);
  if (res.valid) {
    console.log(`[PASS] Backup archive is VALID and healthy.`);
    console.log(`  File: ${res.backupFile}`);
    console.log(`  Size: ${(res.fileSizeBytes / 1024).toFixed(2)} KB`);
    console.log(`  Total Data Tables: ${res.tableCount}`);
    console.log(`  Verified Core Tables: ${res.essentialTablesFound.join(', ')}`);
    process.exit(0);
  } else {
    console.error(`[FAIL] Backup archive verification failed: ${res.error || 'Missing essential tables'}`);
    if (res.missingEssentialTables.length > 0) {
      console.error(`  Missing Tables: ${res.missingEssentialTables.join(', ')}`);
    }
    process.exit(1);
  }
}
