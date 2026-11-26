import { describe, it, expect, afterAll } from 'vitest';
import { spawn } from 'node:child_process';
import path from 'node:path';
import { PrismaClient } from '@prisma/client';
import {
  ASSIGNMENT_TIMEOUT_LOCK_ID,
  UNPAID_EXPIRY_LOCK_ID,
  runAssignmentTimeoutJob,
  runUnpaidBookingExpiryJob,
  runWithAdvisoryLock,
} from '../src/jobs/scheduler.js';

const prisma = new PrismaClient();

function spawnLockWorker(lockId: bigint, holdMs: number): Promise<{ acquired: boolean; stdout: string; stderr: string }> {
  return new Promise((resolve, reject) => {
    const script = `
      import { PrismaClient } from '@prisma/client';
      const prisma = new PrismaClient();
      const lockId = BigInt(${lockId.toString()});
      const holdMs = ${holdMs};
      try {
        const res = await prisma.$transaction(async (tx) => {
          const rows = await tx.$queryRaw\`SELECT pg_try_advisory_xact_lock(\${lockId}) AS locked\`;
          const locked = Boolean(rows?.[0]?.locked);
          if (!locked) return { acquired: false };
          console.log('LOCK_ACQUIRED');
          await new Promise((r) => setTimeout(r, holdMs));
          return { acquired: true };
        }, { maxWait: 5000, timeout: holdMs + 5000 });
        console.log('RESULT:' + JSON.stringify(res));
      } finally {
        await prisma.$disconnect();
      }
    `;

    const child = spawn(
      process.execPath,
      ['--input-type=module', '-e', script],
      {
        cwd: path.resolve(process.cwd()),
        env: { ...process.env },
        stdio: ['ignore', 'pipe', 'pipe'],
      }
    );

    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (d) => {
      stdout += d.toString();
    });
    child.stderr.on('data', (d) => {
      stderr += d.toString();
    });
    child.on('error', reject);
    child.on('close', (code) => {
      if (code !== 0) {
        return reject(new Error(`Worker exited with code ${code}: ${stderr}\n${stdout}`));
      }
      const match = stdout.match(/RESULT:(\{.*\})/);
      if (!match) {
        return reject(new Error(`Missing RESULT line in worker output: ${stdout} | ${stderr}`));
      }
      resolve({ acquired: JSON.parse(match[1]).acquired, stdout, stderr });
    });
  });
}

describe('Item 6: PostgreSQL advisory lock across two processes', () => {
  afterAll(async () => {
    await prisma.$disconnect();
  });

  it('allows only one of two concurrent processes to acquire UNPAID_EXPIRY_LOCK_ID', async () => {
    // Spawn Process A holding the advisory lock for 600ms
    const p1 = spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, 600);
    // Give Process A a short head start to enter the transaction and acquire the lock
    await new Promise((r) => setTimeout(r, 200));
    // Spawn Process B attempting the same advisory lock concurrently
    const p2 = spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, 100);

    const [r1, r2] = await Promise.all([p1, p2]);
    expect(r1.acquired).toBe(true);
    expect(r2.acquired).toBe(false);

    // After Process A commits and releases the lock, Process C can acquire it again
    const r3 = await spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, 50);
    expect(r3.acquired).toBe(true);
  }, 15000);

  it('allows only one of two concurrent processes to acquire ASSIGNMENT_TIMEOUT_LOCK_ID', async () => {
    const p1 = spawnLockWorker(ASSIGNMENT_TIMEOUT_LOCK_ID, 600);
    await new Promise((r) => setTimeout(r, 200));
    const p2 = spawnLockWorker(ASSIGNMENT_TIMEOUT_LOCK_ID, 100);

    const [r1, r2] = await Promise.all([p1, p2]);
    expect(r1.acquired).toBe(true);
    expect(r2.acquired).toBe(false);
  }, 15000);

  it('runs unpaid expiry and assignment timeout jobs cleanly inside runWithAdvisoryLock', async () => {
    const expiryRes = await runWithAdvisoryLock(
      prisma,
      UNPAID_EXPIRY_LOCK_ID,
      runUnpaidBookingExpiryJob
    );
    expect(expiryRes.acquired).toBe(true);
    expect(typeof expiryRes.result?.expired).toBe('number');

    const timeoutRes = await runWithAdvisoryLock(
      prisma,
      ASSIGNMENT_TIMEOUT_LOCK_ID,
      runAssignmentTimeoutJob
    );
    expect(timeoutRes.acquired).toBe(true);
    expect(typeof timeoutRes.result?.checked).toBe('number');
    expect(typeof timeoutRes.result?.reassigned).toBe('number');
  }, 15000);
});
