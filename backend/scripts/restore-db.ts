import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import dotenv from 'dotenv';
import { findPgTool, parseDatabaseUrl } from './backup-db.js';

dotenv.config();

export interface RestoreOptions {
  backupFile: string;
  targetDb: string;
  confirmTargetDb: string;
  databaseUrl?: string;
  allowActiveDbOverwrite?: boolean;
  clean?: boolean; // pg_restore -c (clean existing objects before recreation)
}

export interface RestoreResult {
  success: boolean;
  targetDatabase: string;
  backupFile: string;
  message?: string;
  error?: string;
}

export function performRestore(options: RestoreOptions): RestoreResult {
  if (!options.backupFile || !fs.existsSync(options.backupFile)) {
    return {
      success: false,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      error: `Backup file not found: ${options.backupFile}`,
    };
  }

  if (!options.targetDb) {
    return {
      success: false,
      targetDatabase: '',
      backupFile: options.backupFile,
      error: 'Target database name (--target-db=<name>) is strictly required.',
    };
  }

  if (options.targetDb !== options.confirmTargetDb) {
    return {
      success: false,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      error: `Confirmation mismatch: --confirm-target-db ('${options.confirmTargetDb}') does not match --target-db ('${options.targetDb}').`,
    };
  }

  const databaseUrl = options.databaseUrl || process.env.DATABASE_URL;
  if (!databaseUrl) {
    return {
      success: false,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      error: 'DATABASE_URL is required to authenticate against PostgreSQL.',
    };
  }

  const dbConfig = parseDatabaseUrl(databaseUrl);

  // Safety Gate: Prevent accidental restore over active development database
  if (dbConfig.database.toLowerCase() === options.targetDb.toLowerCase() && !options.allowActiveDbOverwrite) {
    return {
      success: false,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      error: `SAFETY GUARD: Target database '${options.targetDb}' matches the active development/production database in DATABASE_URL. To prevent accidental data loss, restoring over active database requires '--allow-active-db-overwrite'.`,
    };
  }

  const isPlainSql = options.backupFile.endsWith('.sql');
  const toolName = isPlainSql ? 'psql' : 'pg_restore';

  try {
    const pgTool = findPgTool(toolName);
    const args: string[] = [
      '-h', dbConfig.host,
      '-p', dbConfig.port,
      '-U', dbConfig.username,
      '-d', options.targetDb,
    ];

    if (!isPlainSql) {
      if (options.clean) {
        args.push('--clean');
      }
      args.push('--no-owner', '--no-privileges', options.backupFile);
    } else {
      args.push('-f', options.backupFile);
    }

    const proc = spawnSync(pgTool, args, {
      env: {
        ...process.env,
        PGPASSWORD: dbConfig.password,
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });

    // pg_restore exit code 0 is clean success; exit code 1 indicates non-fatal warnings (e.g. object already exists); >1 is fatal error
    if (proc.status !== 0 && proc.status !== 1) {
      const stderr = proc.stderr?.toString() || 'Unknown restore error';
      return {
        success: false,
        targetDatabase: options.targetDb,
        backupFile: options.backupFile,
        error: `${toolName} failed with exit code ${proc.status}: ${stderr.trim()}`,
      };
    }

    return {
      success: true,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      message: `Database '${options.targetDb}' restored successfully from ${path.basename(options.backupFile)}.`,
    };
  } catch (err: any) {
    return {
      success: false,
      targetDatabase: options.targetDb,
      backupFile: options.backupFile,
      error: err.message,
    };
  }
}

// CLI Execution Entry Point
if (process.argv[1] && process.argv[1].endsWith('restore-db.ts')) {
  const args = process.argv.slice(2);
  const getArg = (prefix: string) => {
    const found = args.find((a) => a.startsWith(prefix));
    return found ? found.slice(prefix.length) : undefined;
  };

  const backupFile = getArg('--file=');
  const targetDb = getArg('--target-db=');
  const confirmTargetDb = getArg('--confirm-target-db=');
  const allowOverwrite = args.includes('--allow-active-db-overwrite');
  const clean = args.includes('--clean');

  if (!backupFile || !targetDb || !confirmTargetDb) {
    console.error('Usage: npx tsx scripts/restore-db.ts --file=<path> --target-db=<dbname> --confirm-target-db=<dbname> [--allow-active-db-overwrite] [--clean]');
    process.exit(1);
  }

  console.log('--- FixKaro PostgreSQL Restore Utility ---');
  const result = performRestore({
    backupFile,
    targetDb,
    confirmTargetDb,
    allowActiveDbOverwrite: allowOverwrite,
    clean,
  });

  if (result.success) {
    console.log(`[SUCCESS] ${result.message}`);
    process.exit(0);
  } else {
    console.error(`[ERROR] Restore failed: ${result.error}`);
    process.exit(1);
  }
}
