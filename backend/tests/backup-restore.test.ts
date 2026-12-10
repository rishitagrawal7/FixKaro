import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseDatabaseUrl, findPgTool, performBackup, pruneBackups } from '../scripts/backup-db.js';
import { performRestore } from '../scripts/restore-db.js';
import { verifyBackupArchive } from '../scripts/verify-backup.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

describe('PostgreSQL Backup, Restore & Disaster Recovery Tooling', () => {
  it('1. parseDatabaseUrl correctly parses PostgreSQL credentials and connection components', () => {
    const raw = 'postgresql://myuser:mypassword123@db.example.com:5433/fixkaro_prod?schema=public';
    const parsed = parseDatabaseUrl(raw);
    expect(parsed.host).toBe('db.example.com');
    expect(parsed.port).toBe('5433');
    expect(parsed.username).toBe('myuser');
    expect(parsed.password).toBe('mypassword123');
    expect(parsed.database).toBe('fixkaro_prod');
  });

  it('2. parseDatabaseUrl handles URL-encoded special characters safely', () => {
    const raw = 'postgresql://admin%40fixkaro:P%40ssw%23rd@localhost:5432/fixkaro_db';
    const parsed = parseDatabaseUrl(raw);
    expect(parsed.username).toBe('admin@fixkaro');
    expect(parsed.password).toBe('P@ssw#rd');
    expect(parsed.database).toBe('fixkaro_db');
  });

  it('3. restore safety guard: Rejects restore when target database matches active DB without explicit override', () => {
    const fakeFile = path.join(__dirname, 'fake_backup.dump');
    fs.writeFileSync(fakeFile, 'DUMMY DATA');

    try {
      const res = performRestore({
        backupFile: fakeFile,
        targetDb: 'fixkaro',
        confirmTargetDb: 'fixkaro',
        databaseUrl: 'postgresql://postgres:pass@localhost:5432/fixkaro',
        allowActiveDbOverwrite: false,
      });

      expect(res.success).toBe(false);
      expect(res.error).toContain('SAFETY GUARD');
      expect(res.error).toContain('matches the active development/production database');
    } finally {
      if (fs.existsSync(fakeFile)) fs.unlinkSync(fakeFile);
    }
  });

  it('4. restore safety guard: Rejects restore when confirmation database name does not match target', () => {
    const fakeFile = path.join(__dirname, 'fake_backup.dump');
    fs.writeFileSync(fakeFile, 'DUMMY DATA');

    try {
      const res = performRestore({
        backupFile: fakeFile,
        targetDb: 'fixkaro_staging',
        confirmTargetDb: 'fixkaro_wrong',
        databaseUrl: 'postgresql://postgres:pass@localhost:5432/fixkaro_dev',
      });

      expect(res.success).toBe(false);
      expect(res.error).toContain('Confirmation mismatch');
    } finally {
      if (fs.existsSync(fakeFile)) fs.unlinkSync(fakeFile);
    }
  });

  it('5. restore safety guard: Rejects restore when backup file does not exist', () => {
    const res = performRestore({
      backupFile: path.join(__dirname, 'non_existent_file.dump'),
      targetDb: 'fixkaro_test',
      confirmTargetDb: 'fixkaro_test',
    });

    expect(res.success).toBe(false);
    expect(res.error).toContain('Backup file not found');
  });

  it('6. verifyBackupArchive: Correctly detects and flags empty or non-existent backup archives', () => {
    // Non-existent
    const res1 = verifyBackupArchive(path.join(__dirname, 'missing.dump'));
    expect(res1.valid).toBe(false);
    expect(res1.error).toContain('does not exist');

    // 0 bytes
    const emptyFile = path.join(__dirname, 'empty.dump');
    fs.writeFileSync(emptyFile, '');
    try {
      const res2 = verifyBackupArchive(emptyFile);
      expect(res2.valid).toBe(false);
      expect(res2.error).toContain('0 bytes');
    } finally {
      if (fs.existsSync(emptyFile)) fs.unlinkSync(emptyFile);
    }
  });

  it('7. Real backup verification: Validates existing backup archive TOC if available on disk', () => {
    const backupsDir = path.resolve(__dirname, '..', 'backups');
    if (!fs.existsSync(backupsDir)) return;

    const files = fs.readdirSync(backupsDir).filter((f) => f.endsWith('.dump'));
    if (files.length === 0) return;

    const latestBackup = path.join(backupsDir, files[files.length - 1]);
    const res = verifyBackupArchive(latestBackup);

    expect(res.valid).toBe(true);
    expect(res.fileSizeBytes).toBeGreaterThan(100000); // >100KB
    expect(res.tableCount).toBeGreaterThan(50);
    expect(res.essentialTablesFound).toContain('users');
    expect(res.essentialTablesFound).toContain('bookings');
    expect(res.essentialTablesFound).toContain('financial_ledger');
    expect(res.essentialTablesFound).toContain('payments');
    expect(res.missingEssentialTables.length).toBe(0);
  });

  it('8. pruneBackups: Correctly prunes backup archives older than retention window while preserving newer ones', () => {
    const testDir = path.join(__dirname, 'temp_retention_test');
    if (!fs.existsSync(testDir)) fs.mkdirSync(testDir, { recursive: true });

    try {
      const oldFile = path.join(testDir, 'fixkaro_old_backup.dump');
      const newFile = path.join(testDir, 'fixkaro_new_backup.dump');
      const otherFile = path.join(testDir, 'irrelevant_file.txt');

      fs.writeFileSync(oldFile, 'OLD BACKUP CONTENT');
      fs.writeFileSync(newFile, 'NEW BACKUP CONTENT');
      fs.writeFileSync(otherFile, 'IRRELEVANT TEXT CONTENT');

      // Set mtime of oldFile to 15 days ago
      const fifteenDaysAgo = new Date(Date.now() - 15 * 24 * 60 * 60 * 1000);
      fs.utimesSync(oldFile, fifteenDaysAgo, fifteenDaysAgo);

      // Set mtime of newFile to 1 day ago
      const oneDayAgo = new Date(Date.now() - 1 * 24 * 60 * 60 * 1000);
      fs.utimesSync(newFile, oneDayAgo, oneDayAgo);

      const pruneRes = pruneBackups({ backupDir: testDir, retentionDays: 7 });

      expect(pruneRes.prunedFiles).toContain('fixkaro_old_backup.dump');
      expect(pruneRes.retainedFiles).toContain('fixkaro_new_backup.dump');
      expect(fs.existsSync(oldFile)).toBe(false);
      expect(fs.existsSync(newFile)).toBe(true);
      expect(fs.existsSync(otherFile)).toBe(true); // non-dump files should not be pruned
    } finally {
      if (fs.existsSync(testDir)) {
        fs.rmSync(testDir, { recursive: true, force: true });
      }
    }
  });

  it('9. performBackup failure handling: Safely returns error and cleans up without unhandled crashes when host is unreachable', () => {
    const res = performBackup({
      databaseUrl: 'postgresql://invalid_user:invalid_pass@127.0.0.1:59999/non_existent_db',
    });

    expect(res.success).toBe(false);
    expect(res.error).toBeDefined();
    expect(res.error).toMatch(/(failed|exit code|connection)/i);
  });

  it('10. restore-target protection: Rejects restore when targetDb is empty or missing', () => {
    const fakeFile = path.join(__dirname, 'fake_restore.dump');
    fs.writeFileSync(fakeFile, 'DUMMY DATA');

    try {
      const res = performRestore({
        backupFile: fakeFile,
        targetDb: '',
        confirmTargetDb: '',
      });

      expect(res.success).toBe(false);
      expect(res.error).toContain('strictly required');
    } finally {
      if (fs.existsSync(fakeFile)) fs.unlinkSync(fakeFile);
    }
  });

  it('11. pruneBackups boundary dates: Retains file just inside boundary and prunes file just outside boundary', () => {
    const testDir = path.join(__dirname, 'temp_boundary_test');
    if (!fs.existsSync(testDir)) fs.mkdirSync(testDir, { recursive: true });

    try {
      const retainedBoundaryFile = path.join(testDir, 'fixkaro_just_inside.dump');
      const prunedBoundaryFile = path.join(testDir, 'fixkaro_just_outside.dump');

      fs.writeFileSync(retainedBoundaryFile, 'JUST INSIDE CONTENT');
      fs.writeFileSync(prunedBoundaryFile, 'JUST OUTSIDE CONTENT');

      const now = Date.now();
      const cutoffMs = 7 * 24 * 60 * 60 * 1000;

      // 1 hour newer than cutoff (should be retained)
      const justInsideTime = new Date(now - (cutoffMs - 3600 * 1000));
      fs.utimesSync(retainedBoundaryFile, justInsideTime, justInsideTime);

      // 1 hour older than cutoff (should be pruned)
      const justOutsideTime = new Date(now - (cutoffMs + 3600 * 1000));
      fs.utimesSync(prunedBoundaryFile, justOutsideTime, justOutsideTime);

      const pruneRes = pruneBackups({ backupDir: testDir, retentionDays: 7 });

      expect(pruneRes.prunedFiles).toContain('fixkaro_just_outside.dump');
      expect(pruneRes.retainedFiles).toContain('fixkaro_just_inside.dump');
      expect(fs.existsSync(retainedBoundaryFile)).toBe(true);
      expect(fs.existsSync(prunedBoundaryFile)).toBe(false);
    } finally {
      if (fs.existsSync(testDir)) {
        fs.rmSync(testDir, { recursive: true, force: true });
      }
    }
  });

  it('12. performBackup failed backup cleanup: Leaves zero partial files in target backup directory', () => {
    const testBackupDir = path.join(__dirname, 'temp_failed_backup_dir');
    if (!fs.existsSync(testBackupDir)) fs.mkdirSync(testBackupDir, { recursive: true });

    try {
      const res = performBackup({
        backupDir: testBackupDir,
        databaseUrl: 'postgresql://invalid_user:invalid_pass@127.0.0.1:59998/non_existent_db',
      });

      expect(res.success).toBe(false);
      // Target directory must remain clean with zero partial or orphan files
      const files = fs.readdirSync(testBackupDir);
      expect(files.length).toBe(0);
    } finally {
      if (fs.existsSync(testBackupDir)) {
        fs.rmSync(testBackupDir, { recursive: true, force: true });
      }
    }
  });
});


