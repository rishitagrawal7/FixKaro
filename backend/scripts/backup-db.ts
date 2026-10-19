import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync, spawnSync } from 'node:child_process';
import dotenv from 'dotenv';

// Load environment variables
dotenv.config();

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export interface BackupOptions {
  databaseUrl?: string;
  backupDir?: string;
  pgDumpPath?: string;
  pgRestorePath?: string;
  format?: 'custom' | 'plain';
}

export interface BackupResult {
  success: boolean;
  filePath?: string;
  fileName?: string;
  fileSizeBytes?: number;
  tableCount?: number;
  timestamp: string;
  error?: string;
}

export function findPgTool(toolName: string, explicitPath?: string): string {
  if (explicitPath && fs.existsSync(explicitPath)) {
    return explicitPath;
  }

  const envVar = process.env[`${toolName.toUpperCase()}_PATH`];
  if (envVar && fs.existsSync(envVar)) {
    return envVar;
  }

  // Check system PATH
  const isWin = process.platform === 'win32';
  const binaryName = isWin ? `${toolName}.exe` : toolName;
  const pathDirs = (process.env.PATH || '').split(path.delimiter);
  for (const dir of pathDirs) {
    const candidate = path.join(dir, binaryName);
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }

  // Windows standard PostgreSQL installation paths (versions 18 down to 14)
  if (isWin) {
    for (const ver of ['18', '17', '16', '15', '14']) {
      const candidate = path.join('C:', 'Program Files', 'PostgreSQL', ver, 'bin', binaryName);
      if (fs.existsSync(candidate)) {
        return candidate;
      }
    }
  }

  throw new Error(
    `Required PostgreSQL tool '${toolName}' not found. Please install PostgreSQL client tools or set ${toolName.toUpperCase()}_PATH.`
  );
}

export function parseDatabaseUrl(rawUrl: string) {
  try {
    const parsed = new URL(rawUrl);
    return {
      host: parsed.hostname || 'localhost',
      port: parsed.port || '5432',
      username: decodeURIComponent(parsed.username || 'postgres'),
      password: decodeURIComponent(parsed.password || ''),
      database: parsed.pathname.replace(/^\//, '') || 'postgres',
    };
  } catch (err: any) {
    throw new Error(`Failed to parse DATABASE_URL: ${err.message}`);
  }
}

export function performBackup(options: BackupOptions = {}): BackupResult {
  const timestamp = new Date().toISOString().replace(/[:.]/g, '-').replace('T', '_').slice(0, 19);
  const databaseUrl = options.databaseUrl || process.env.DATABASE_URL;

  if (!databaseUrl) {
    return {
      success: false,
      timestamp,
      error: 'DATABASE_URL is required to perform a backup.',
    };
  }

  const dbConfig = parseDatabaseUrl(databaseUrl);
  const backupDir = options.backupDir || process.env.BACKUP_DIR || path.resolve(__dirname, '..', 'backups');

  if (!fs.existsSync(backupDir)) {
    fs.mkdirSync(backupDir, { recursive: true });
  }

  const ext = options.format === 'plain' ? 'sql' : 'dump';
  const fileName = `fixkaro_${dbConfig.database}_${timestamp}.${ext}`;
  const targetFilePath = path.join(backupDir, fileName);

  try {
    const pgDump = findPgTool('pg_dump', options.pgDumpPath);
    const args: string[] = [
      '-h', dbConfig.host,
      '-p', dbConfig.port,
      '-U', dbConfig.username,
      '-d', dbConfig.database,
      '-f', targetFilePath,
    ];

    if (options.format === 'plain') {
      args.push('-F', 'p');
    } else {
      args.push('-F', 'c', '--blobs');
    }

    // Execute pg_dump with credentials isolated in child process env (never in args or logs)
    const proc = spawnSync(pgDump, args, {
      env: {
        ...process.env,
        PGPASSWORD: dbConfig.password,
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });

    if (proc.status !== 0) {
      const stderr = proc.stderr?.toString() || 'Unknown error occurred in pg_dump.';
      // Clean up partial file
      if (fs.existsSync(targetFilePath)) {
        fs.unlinkSync(targetFilePath);
      }
      return {
        success: false,
        timestamp,
        error: `pg_dump failed with exit code ${proc.status}: ${stderr.trim()}`,
      };
    }

    if (!fs.existsSync(targetFilePath)) {
      return {
        success: false,
        timestamp,
        error: 'Backup completed but output file was not found on disk.',
      };
    }

    const stat = fs.statSync(targetFilePath);
    if (stat.size === 0) {
      fs.unlinkSync(targetFilePath);
      return {
        success: false,
        timestamp,
        error: 'Backup file was created with 0 bytes (empty file).',
      };
    }

    // Integrity Verification using pg_restore --list for custom archive format
    let tableCount: number | undefined;
    if (options.format !== 'plain') {
      try {
        const pgRestore = findPgTool('pg_restore', options.pgRestorePath);
        const listProc = spawnSync(pgRestore, ['--list', targetFilePath], {
          stdio: ['ignore', 'pipe', 'pipe'],
        });
        if (listProc.status === 0) {
          const listOutput = listProc.stdout.toString();
          const tableMatches = listOutput.split('\n').filter((line) => line.includes('TABLE DATA'));
          tableCount = tableMatches.length;
        }
      } catch {
        // Warning only; file is still validly created
      }
    }

    return {
      success: true,
      filePath: targetFilePath,
      fileName,
      fileSizeBytes: stat.size,
      tableCount,
      timestamp,
    };
  } catch (err: any) {
    if (fs.existsSync(targetFilePath)) {
      try { fs.unlinkSync(targetFilePath); } catch {}
    }
    return {
      success: false,
      timestamp,
      error: err.message,
    };
  }
}

export interface PruneOptions {
  backupDir?: string;
  retentionDays: number;
}

export interface PruneResult {
  prunedFiles: string[];
  retainedFiles: string[];
  totalDeletedBytes: number;
}

export function pruneBackups(options: PruneOptions): PruneResult {
  const backupDir = options.backupDir || process.env.BACKUP_DIR || path.resolve(__dirname, '..', 'backups');
  if (!fs.existsSync(backupDir)) {
    return { prunedFiles: [], retainedFiles: [], totalDeletedBytes: 0 };
  }

  const now = Date.now();
  const cutoffMs = options.retentionDays * 24 * 60 * 60 * 1000;
  const prunedFiles: string[] = [];
  const retainedFiles: string[] = [];
  let totalDeletedBytes = 0;

  const entries = fs.readdirSync(backupDir);
  for (const file of entries) {
    if (!file.endsWith('.dump') && !file.endsWith('.sql')) continue;
    const fullPath = path.join(backupDir, file);
    try {
      const stat = fs.statSync(fullPath);
      const ageMs = now - stat.mtimeMs;

      if (ageMs > cutoffMs) {
        totalDeletedBytes += stat.size;
        fs.unlinkSync(fullPath);
        prunedFiles.push(file);
      } else {
        retainedFiles.push(file);
      }
    } catch {}
  }

  return { prunedFiles, retainedFiles, totalDeletedBytes };
}

// CLI Execution Entry Point
if (process.argv[1] && process.argv[1].endsWith('backup-db.ts')) {
  console.log('--- FixKaro PostgreSQL Backup Utility ---');
  const retentionDaysArgIndex = process.argv.indexOf('--retention-days');
  let retentionDays = process.env.BACKUP_RETENTION_DAYS ? parseInt(process.env.BACKUP_RETENTION_DAYS, 10) : undefined;
  if (retentionDaysArgIndex !== -1 && process.argv[retentionDaysArgIndex + 1]) {
    retentionDays = parseInt(process.argv[retentionDaysArgIndex + 1], 10);
  }

  const result = performBackup({ retentionDays });
  if (result.success) {
    console.log(`[SUCCESS] Backup completed successfully.`);
    console.log(`  File: ${result.filePath}`);
    console.log(`  Size: ${(result.fileSizeBytes! / 1024).toFixed(2)} KB`);
    if (result.tableCount !== undefined) {
      console.log(`  TOC Table Entries: ${result.tableCount}`);
    }
    console.log(`  Timestamp: ${result.timestamp}`);

    if (retentionDays && retentionDays > 0) {
      const pruneRes = pruneBackups({ retentionDays });
      if (pruneRes.prunedFiles.length > 0) {
        console.log(`  Pruned ${pruneRes.prunedFiles.length} snapshot(s) older than ${retentionDays} day(s).`);
      }
    }

    process.exit(0);
  } else {
    console.error(`[ERROR] Backup failed: ${result.error}`);
    process.exit(1);
  }
}

