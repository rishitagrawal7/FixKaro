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

function spawnLockWorker(
  lockId: bigint,
  holdUntilReleased = false
): {
  result: Promise<{ acquired: boolean; stdout: string; stderr: string }>;
  acquired: Promise<void>;
  release: () => void;
} {
  let markAcquired!: () => void;
  const acquired = new Promise<void>((res) => {
    markAcquired = res;
  });
  let releaseFn = () => {};

  const result = new Promise<{ acquired: boolean; stdout: string; stderr: string }>((resolve, reject) => {
    const script = `
      import { PrismaClient } from '@prisma/client';
      const prisma = new PrismaClient();
      const lockId = BigInt(${lockId.toString()});
      const holdUntilReleased = ${holdUntilReleased};
      try {
        const res = await prisma.$transaction(async (tx) => {
          const rows = await tx.$queryRaw\`SELECT pg_try_advisory_xact_lock(\${lockId}) AS locked\`;
          const locked = Boolean(rows?.[0]?.locked);
          if (!locked) return { acquired: false };
          console.log('LOCK_ACQUIRED');
          if (holdUntilReleased) {
            await new Promise((r) => {
              process.stdin.resume();
              process.stdin.once('end', r);
              setTimeout(r, 15000);
            });
          }
          return { acquired: true };
        }, { maxWait: 10000, timeout: 20000 });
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
        stdio: ['pipe', 'pipe', 'pipe'],
      }
    );

    releaseFn = () => {
      try {
        child.stdin.end();
      } catch {
        // ignore if already closed
      }
    };

    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (d) => {
      stdout += d.toString();
      if (stdout.includes('LOCK_ACQUIRED')) {
        markAcquired();
      }
    });
    child.stderr.on('data', (d) => {
      stderr += d.toString();
    });
    child.on('error', (err) => {
      markAcquired();
      reject(err);
    });
    child.on('close', (code) => {
      markAcquired();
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

  return { result, acquired, release: releaseFn };
}

describe('Item 6: PostgreSQL advisory lock across two processes', () => {
  afterAll(async () => {
    await prisma.$disconnect();
  });

  it('allows only one of two concurrent processes to acquire UNPAID_EXPIRY_LOCK_ID', async () => {
    const p1 = spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, true);
    await p1.acquired;
    const p2 = spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, false);
    const r2 = await p2.result;
    p1.release();
    const r1 = await p1.result;

    expect(r1.acquired).toBe(true);
    expect(r2.acquired).toBe(false);

    // After Process A commits and releases the lock, Process C can acquire it again
    const p3 = spawnLockWorker(UNPAID_EXPIRY_LOCK_ID, false);
    const r3 = await p3.result;
    expect(r3.acquired).toBe(true);
  }, 30000);

  it('allows only one of two concurrent processes to acquire ASSIGNMENT_TIMEOUT_LOCK_ID', async () => {
    const p1 = spawnLockWorker(ASSIGNMENT_TIMEOUT_LOCK_ID, true);
    await p1.acquired;
    const p2 = spawnLockWorker(ASSIGNMENT_TIMEOUT_LOCK_ID, false);
    const r2 = await p2.result;
    p1.release();
    const r1 = await p1.result;

    expect(r1.acquired).toBe(true);
    expect(r2.acquired).toBe(false);
  }, 30000);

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

  it('second process skips runWithAdvisoryLock job body while first process is still working inside the transaction', async () => {
    let signalWorkStarted!: () => void;
    const workStartedPromise = new Promise<void>((res) => {
      signalWorkStarted = res;
    });

    const startWorkingProcess = () =>
      new Promise<{ acquired: boolean; workRan: boolean }>((resolve, reject) => {
        const script = `
          import { PrismaClient } from '@prisma/client';
          import { runWithAdvisoryLock, UNPAID_EXPIRY_LOCK_ID } from './src/jobs/scheduler.ts';
          (async () => {
            const prisma = new PrismaClient();
            let workRan = false;
            try {
              const res = await runWithAdvisoryLock(prisma, UNPAID_EXPIRY_LOCK_ID, async (_tx) => {
                workRan = true;
                console.log('WORK_STARTED');
                await new Promise((r) => setTimeout(r, 700));
                return { ok: true };
              });
              console.log('RESULT:' + JSON.stringify({ acquired: res.acquired, workRan }));
            } finally {
              await prisma.$disconnect();
            }
          })();
        `;
        const child = spawn(
          process.execPath,
          ['node_modules/tsx/dist/cli.mjs', '-e', script],
          {
            cwd: path.resolve(process.cwd()),
            env: { ...process.env },
            stdio: ['ignore', 'pipe', 'pipe'],
          }
        );
        let stdout = '';
        let stderr = '';
        child.stdout.on('data', (d) => {
          const chunk = d.toString();
          stdout += chunk;
          if (stdout.includes('WORK_STARTED')) {
            signalWorkStarted();
          }
        });
        child.stderr.on('data', (d) => (stderr += d.toString()));
        child.on('error', reject);
        child.on('close', (code) => {
          if (code !== 0) return reject(new Error(`P1 failed (${code}): ${stderr}\n${stdout}`));
          const m = stdout.match(/RESULT:(\{.*\})/);
          if (!m) return reject(new Error(`Missing RESULT: ${stdout} | ${stderr}`));
          resolve(JSON.parse(m[1]));
        });
      });

    const p1Promise = startWorkingProcess();
    await workStartedPromise;

    let secondJobBodyExecuted = false;
    const p2Res = await runWithAdvisoryLock(prisma, UNPAID_EXPIRY_LOCK_ID, async () => {
      secondJobBodyExecuted = true;
      return { ok: true };
    });

    const p1Res = await p1Promise;
    expect(p1Res.acquired).toBe(true);
    expect(p1Res.workRan).toBe(true);
    expect(p2Res.acquired).toBe(false);
    expect(p2Res.result).toBeNull();
    expect(secondJobBodyExecuted).toBe(false);
  }, 20000);
});
