import { describe, it, expect } from 'vitest';
import { assertAllowedTestDatabase } from '../src/utils/test-db-guard.js';

describe('Test DB Guard', () => {
  it('allows exact fixkaro_test_b regardless of CI flag', () => {
    expect(assertAllowedTestDatabase('postgresql://u:p@localhost:5432/fixkaro_test_b?schema=public', undefined)).toBe('fixkaro_test_b');
    expect(assertAllowedTestDatabase('postgresql://u:p@localhost:5432/fixkaro_test_b', 'true')).toBe('fixkaro_test_b');
  });

  it('allows exact fixkaro_ci ONLY when CI=true', () => {
    expect(assertAllowedTestDatabase('postgresql://u:p@localhost:5432/fixkaro_ci?schema=public', 'true')).toBe('fixkaro_ci');
    expect(() => assertAllowedTestDatabase('postgresql://u:p@localhost:5432/fixkaro_ci?schema=public', undefined)).toThrow(/TEST REFUSED/);
    expect(() => assertAllowedTestDatabase('postgresql://u:p@localhost:5432/fixkaro_ci?schema=public', 'false')).toThrow(/TEST REFUSED/);
  });

  it('refuses unlisted, prefix/wildcard, and production-like database names', () => {
    for (const badDb of ['fixkaro', 'fixkaro_prod', 'fixkaro_ci_prod', 'fixkaro_ci_2', 'fixkaro_test_b_copy', 'postgres']) {
      expect(() => assertAllowedTestDatabase(`postgresql://u:p@localhost:5432/${badDb}?schema=public`, 'true')).toThrow(/TEST REFUSED/);
    }
  });
});
