import { Env } from '../config/env.js';
import { assertSafeLocalDevEnvironment } from './dev-db-guard.js';

export const DEMO_SKIP_OTP_PHONES = new Set<string>([
  '+919999000001', // admin
  '+919999000002', // worker
  '+919999000003', // customer
]);

/**
 * Returns true ONLY when DEV_SKIP_OTP=true, NODE_ENV is not production,
 * DATABASE_URL targets fixkaro_test_b, and phone is one of the 3 demo phones.
 */
export function shouldSkipOtpForDemoPhone(env: Env, normalizedPhone: string): boolean {
  if (!env.DEV_SKIP_OTP) return false;
  if (env.NODE_ENV === 'production') return false;
  if (!DEMO_SKIP_OTP_PHONES.has(normalizedPhone)) return false;
  try {
    assertSafeLocalDevEnvironment({
      nodeEnv: env.NODE_ENV,
      databaseUrl: env.DATABASE_URL,
    });
    return true;
  } catch {
    return false;
  }
}
