import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { requireDatabaseUrl } from '../src/utils/test-db-guard.js';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
// Stand-ins used by docs, examples and unit tests; none of them opens anything
const PLACEHOLDER =
  /^([a-z]|pass|password|postgres|postgres_ci_password|secret\w*|test|[*<[$].*|.*(example|placeholder|your|change|super|strong|s3cr3t|p%40ss).*)$/i;

describe('No secret is written in the code', () => {
  const tracked = execFileSync('git', ['ls-files', '-z'], { cwd: ROOT, maxBuffer: 1 << 26 }).toString().split('\0');

  it('has no real database password, private key or live payment key in any tracked file', () => {
    const found: string[] = [];
    for (const file of tracked) {
      if (!/\.(ts|js|mjs|cjs|dart|ps1|sh|ya?ml|md|py|json|toml|example)$/.test(file) || file.endsWith('package-lock.json')) continue;
      let text: string;
      try {
        text = readFileSync(ROOT + file, 'utf8');
      } catch {
        continue; // deleted, not yet committed
      }
      text.split('\n').forEach((line, i) => {
        // Greedy to the last @, since a password may hold one
        for (const m of line.matchAll(/postgres(?:ql)?:\/\/[^:/\s'"`]+:([^\s'"`/]+)@/g)) {
          if (!PLACEHOLDER.test(m[1]) && !/:\/\/(myuser|invalid_user):/.test(m[0])) found.push(`${file}:${i + 1} database password`);
        }
        if (/-----BEGIN (RSA |EC )?PRIVATE KEY-----(\\n)?[A-Za-z0-9+/]{40}/.test(line)) found.push(`${file}:${i + 1} private key`);
        if (/rzp_live_[A-Za-z0-9]{14}/.test(line)) found.push(`${file}:${i + 1} live Razorpay key`);
      });
    }
    expect(found).toEqual([]);
  });

  it('never tracks an .env file', () => {
    expect(tracked.filter((f) => /(^|\/)\.env(\.|$)/.test(f) && !f.endsWith('.example'))).toEqual([]);
  });

  it('says so when DATABASE_URL is missing', () => {
    const saved = process.env.DATABASE_URL;
    delete process.env.DATABASE_URL;
    try {
      expect(() => requireDatabaseUrl()).toThrow('DATABASE_URL is not set');
    } finally {
      if (saved !== undefined) process.env.DATABASE_URL = saved;
    }
  });
});
