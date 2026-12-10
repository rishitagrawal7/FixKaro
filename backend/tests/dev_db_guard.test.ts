import { describe, expect, it } from 'vitest';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { assertSafeLocalDevEnvironment } from '../src/utils/dev-db-guard.js';

const backendRoot = path.resolve(import.meta.dirname, '..');
const tsxBin = path.join(backendRoot, 'node_modules', 'tsx', 'dist', 'cli.mjs');

function runScriptExpectingFailure(scriptRelPath: string, extraEnv: Record<string, string>) {
  let failed = false;
  let output = '';
  try {
    execFileSync(process.execPath, [tsxBin, path.join(backendRoot, scriptRelPath)], {
      cwd: backendRoot,
      env: {
        ...process.env,
        ...extraEnv,
      },
      encoding: 'utf8',
      stdio: 'pipe',
    });
  } catch (err: any) {
    failed = true;
    output = `${err.stdout || ''}\n${err.stderr || ''}\n${err.message || ''}`;
  }
  return { failed, output };
}

describe('Production & Non-Local DB Safety Guards', () => {
  it('refuses NODE_ENV=production even when DATABASE_URL is fixkaro_test_b', () => {
    expect(() =>
      assertSafeLocalDevEnvironment({
        nodeEnv: 'production',
        databaseUrl: 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public',
      })
    ).toThrow(/NODE_ENV=production/);
  });

  it('refuses non-local or live DB names such as fixkaro and prod_db', () => {
    for (const badDb of ['fixkaro', 'fixkaro_prod', 'prod_db']) {
      expect(() =>
        assertSafeLocalDevEnvironment({
          nodeEnv: 'development',
          databaseUrl: `postgresql://postgres:postgres@db.example.com:5432/${badDb}?schema=public`,
        })
      ).toThrow(/SAFETY GUARD/);
    }
  });

  it('allows development mode with expected local dev DB fixkaro_test_b', () => {
    const res = assertSafeLocalDevEnvironment({
      nodeEnv: 'development',
      databaseUrl: 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public',
    });
    expect(res).toEqual({ nodeEnv: 'development', dbName: 'fixkaro_test_b' });
  });

  it('seed_demo.ts refuses to run in NODE_ENV=production (demo phones +919999000001/2/3/4 cannot be seeded)', () => {
    const res = runScriptExpectingFailure('prisma/seed_demo.ts', {
      NODE_ENV: 'production',
      DATABASE_URL: 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public',
    });
    expect(res.failed).toBe(true);
    expect(res.output).toContain('SAFETY GUARD');
  });

  it('seed_demo.ts refuses to run against a non-local DB name', () => {
    const res = runScriptExpectingFailure('prisma/seed_demo.ts', {
      NODE_ENV: 'development',
      DATABASE_URL: 'postgresql://postgres:postgres@localhost:5432/fixkaro?schema=public',
    });
    expect(res.failed).toBe(true);
    expect(res.output).toContain('SAFETY GUARD');
  });

  it('seed.ts and seed_gwalior_pilot.ts refuse NODE_ENV=production and non-local DBs', () => {
    for (const script of ['prisma/seed.ts', 'prisma/seed_gwalior_pilot.ts']) {
      const prodRes = runScriptExpectingFailure(script, {
        NODE_ENV: 'production',
        DATABASE_URL: 'postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public',
      });
      expect(prodRes.failed).toBe(true);
      expect(prodRes.output).toContain('SAFETY GUARD');

      const liveDbRes = runScriptExpectingFailure(script, {
        NODE_ENV: 'development',
        DATABASE_URL: 'postgresql://postgres:postgres@localhost:5432/fixkaro_prod?schema=public',
      });
      expect(liveDbRes.failed).toBe(true);
      expect(liveDbRes.output).toContain('SAFETY GUARD');
    }
  });
});
