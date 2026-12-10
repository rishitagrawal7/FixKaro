import dotenv from 'dotenv';
import { z } from 'zod';
import { assertSafeLocalDevEnvironment } from '../utils/dev-db-guard.js';

// Load environment files (.env.test in local non-CI test mode, .env otherwise)
if (process.env.NODE_ENV === 'test' && process.env.CI !== 'true') {
  dotenv.config({ path: '.env.test', override: true });
}
dotenv.config();

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().default(3000),
  HOST: z.string().default('0.0.0.0'),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace']).default('info'),
  CORS_ORIGIN: z.string().default('*'),
  CORS_ORIGINS: z.string().optional(),
  DATABASE_URL: z.string().url('DATABASE_URL must be a valid connection string').default('postgresql://postgres:postgres@localhost:5432/fixkaro_db?schema=public'),
  REDIS_URL: z.string().optional(),
  JWT_SECRET: z.string().min(16, 'JWT_SECRET must be at least 16 characters long').default('super_secret_development_key_change_me_32_chars'),
  
  // Auth Configuration
  ACCESS_TOKEN_EXPIRY: z.string().default('15m'),
  REFRESH_TOKEN_EXPIRY_DAYS: z.coerce.number().default(7),
  OTP_EXPIRY_SECONDS: z.coerce.number().default(300),
  MAX_OTP_ATTEMPTS: z.coerce.number().default(3),
  SMS_PROVIDER: z.enum(['dev', 'dev_test', 'production']).default('dev'),

  // Razorpay & Payment Gateway Configuration
  RAZORPAY_KEY_ID: z.string().default('rzp_test_dev_key_id'),
  RAZORPAY_KEY_SECRET: z.string().default('rzp_test_dev_key_secret_32_chars'),
  RAZORPAY_WEBHOOK_SECRET: z.string().default('rzp_webhook_secret_dev_32_chars'),
  PAYMENT_GATEWAY_PROVIDER: z.enum(['dev', 'razorpay']).default('dev'),

  // SMS Gateway (required when SMS_PROVIDER=production)
  SMS_GATEWAY_URL: z.string().url().optional(),
  SMS_API_KEY: z.string().optional(),

  // Firebase service account: push notifications and file uploads (both stay off until set)
  FIREBASE_PROJECT_ID: z.string().optional(),
  FIREBASE_CLIENT_EMAIL: z.string().optional(),
  FIREBASE_PRIVATE_KEY: z.string().optional(),
  FIREBASE_STORAGE_BUCKET: z.string().optional(),

  // Referral Configuration (server-authoritative, never sent from client)
  REFERRAL_REWARD_PAISE: z.coerce.number().int().min(0).default(5000), // default ₹50

  // Unpaid booking expiry window (minutes before CREATED/PENDING_PAYMENT transitions to PAYMENT_FAILED)
  UNPAID_EXPIRY_MINUTES: z.coerce.number().int().min(1).default(15),

  // Reverse Proxy Trust Boundary:
  // - 'false': direct internet access (ignores X-Forwarded-For completely to prevent header spoofing)
  // - 'true': trusts upstream proxy (only safe when edge proxy authoritatively strips/overwrites X-Forwarded-For)
  // - '1', '2': exact hop count behind reverse proxy (e.g. NGINX, AWS ALB, Cloudflare)
  // - '10.0.0.0/8,172.16.0.0/12': trusted proxy CIDR allowlist
  TRUST_PROXY: z.string().default(process.env.NODE_ENV === 'test' ? 'true' : 'false'),

  // Feature Flag for postponed/advanced admin modules (defaults to false for launch)
  ADVANCED_MODULES: z.enum(['true', 'false']).default('false').transform((v) => v === 'true'),

  // YouPI-PG sandbox (observer-based UPI). Never in production; see services/youpi.service.ts
  YOUPI_BASE_URL: z.string().url().optional(),
  YOUPI_MERCHANT_ID: z.string().optional(),
  YOUPI_MERCHANT_KEY: z.string().optional(),
  YOUPI_WEBHOOK_SECRET: z.string().optional(),
  YOUPI_MAX_PAISE: z.coerce.number().int().min(100).default(100000), // ₹1,000 per booking

  // Dev-only OTP skip for local demo phones (defaults to false; forbidden in production or non-fixkaro_test_b DBs)
  DEV_SKIP_OTP: z.enum(['true', 'false']).default('false').transform((v) => v === 'true')
});

export type Env = z.infer<typeof envSchema>;

let _env: Env | null = null;

export function getEnv(): Env {
  if (!_env) {
    const result = envSchema.safeParse(process.env);
    if (!result.success) {
      const errorMsg = result.error.errors.map(e => `${e.path.join('.')}: ${e.message}`).join(', ');
      throw new Error(`Environment validation error: ${errorMsg}`);
    }
    const candidateEnv = result.data;

    if (candidateEnv.NODE_ENV === 'production' && (candidateEnv.YOUPI_BASE_URL || candidateEnv.YOUPI_MERCHANT_KEY)) {
      throw new Error('[PRODUCTION] YouPI-PG is a sandbox-only payment provider and must not be configured in production.');
    }
    if (candidateEnv.DEV_SKIP_OTP) {
      if (candidateEnv.NODE_ENV === 'production') {
        throw new Error('[PRODUCTION] DEV_SKIP_OTP=true is strictly forbidden in production.');
      }
      assertSafeLocalDevEnvironment({
        nodeEnv: candidateEnv.NODE_ENV,
        databaseUrl: candidateEnv.DATABASE_URL,
      });
    }

    // ── TEST DATABASE GUARD ──────────────────────────────────────────────
    // Refuse to run test suites against the live database "fixkaro"
    if (candidateEnv.NODE_ENV === 'test') {
      try {
        const parsed = new URL(candidateEnv.DATABASE_URL.replace(/^postgresql:\/\//i, 'http://'));
        const dbName = parsed.pathname.replace(/^\//, '').split('?')[0].toLowerCase();
        if (dbName === 'fixkaro') {
          throw new Error('DATABASE SAFETY GUARD: Refusing to run tests against live DB "fixkaro". Use a separate test database (e.g. fixkaro_test) or mock.');
        }
      } catch (e: any) {
        if (e.message && e.message.includes('DATABASE SAFETY GUARD')) throw e;
      }
    }

    // ── PRODUCTION SECRET ENFORCEMENT ──────────────────────────────────────────
    // Fail-safe: missing or weak secrets in production must never silently fall
    // back to development defaults.  Throw at startup so the process never
    // serves traffic with insecure configuration.
    if (candidateEnv.NODE_ENV === 'production') {
      const KNOWN_DEV_JWTS = [
        'super_secret_development_key_change_me_32_chars',
        'super_secret_change_me_in_production_min_32_chars',
        'fixkaro-super-secret-jwt-key-2026',
        'secret',
        'changeme',
      ];
      const DEV_RZP_ID    = 'rzp_test_dev_key_id';
      const DEV_RZP_SEC   = 'rzp_test_dev_key_secret_32_chars';
      const DEV_RZP_HOOK  = 'rzp_webhook_secret_dev_32_chars';

      const effectiveCors = candidateEnv.CORS_ORIGINS || candidateEnv.CORS_ORIGIN;
      if (effectiveCors === '*' || !effectiveCors) {
        throw new Error('[PRODUCTION] CORS_ORIGIN / CORS_ORIGINS must not be wildcard (*) in production. Set it to your allowed origin(s).');
      }
      if (
        KNOWN_DEV_JWTS.includes(candidateEnv.JWT_SECRET) ||
        candidateEnv.JWT_SECRET.toLowerCase().includes('change_me') ||
        candidateEnv.JWT_SECRET.length < 32
      ) {
        throw new Error('[PRODUCTION] JWT_SECRET is still set to the development default or lacks sufficient length (min 32 chars). Set a strong production secret.');
      }
      if (candidateEnv.TRUST_PROXY === 'true') {
        throw new Error('[PRODUCTION] TRUST_PROXY=true is unsafe in production because it blindly trusts all upstream headers. Specify trusted proxy CIDRs/IPs (e.g. "10.0.0.0/8,172.16.0.0/12") or hop count (e.g. "1"), or "false".');
      }
      if (candidateEnv.RAZORPAY_KEY_ID === DEV_RZP_ID) {
        throw new Error('[PRODUCTION] RAZORPAY_KEY_ID is still set to the development default.');
      }
      if (candidateEnv.RAZORPAY_KEY_SECRET === DEV_RZP_SEC) {
        throw new Error('[PRODUCTION] RAZORPAY_KEY_SECRET is still set to the development default.');
      }
      if (candidateEnv.RAZORPAY_WEBHOOK_SECRET === DEV_RZP_HOOK) {
        throw new Error('[PRODUCTION] RAZORPAY_WEBHOOK_SECRET is still set to the development default.');
      }
      if (candidateEnv.SMS_PROVIDER === 'dev_test' || candidateEnv.SMS_PROVIDER === 'dev') {
        throw new Error('[PRODUCTION] SMS_PROVIDER=dev_test/dev is a test-only mechanism and must never be used in production.');
      }
      if (candidateEnv.PAYMENT_GATEWAY_PROVIDER === 'dev') {
        throw new Error('[PRODUCTION] PAYMENT_GATEWAY_PROVIDER=dev is a mock mechanism and must never be used in production.');
      }
      const DEV_DB = 'postgresql://postgres:postgres@localhost:5432/fixkaro_db?schema=public';
      if (candidateEnv.DATABASE_URL === DEV_DB || candidateEnv.DATABASE_URL.includes('localhost:5432/fixkaro_db')) {
        throw new Error('[PRODUCTION] DATABASE_URL is set to local default. Configure production PostgreSQL connection string.');
      }
      const dbUrlLower = candidateEnv.DATABASE_URL.toLowerCase();
      if (!dbUrlLower.includes('sslmode=') && !dbUrlLower.includes('ssl=true')) {
        throw new Error('[PRODUCTION] DATABASE_URL must configure TLS/SSL (e.g. ?sslmode=require or ?sslmode=verify-full). Plaintext connections are prohibited in production.');
      }
      if (candidateEnv.SMS_PROVIDER === 'production') {
        if (!candidateEnv.SMS_GATEWAY_URL) {
          throw new Error('[PRODUCTION] SMS_GATEWAY_URL is required when SMS_PROVIDER=production.');
        }
        if (!candidateEnv.SMS_API_KEY) {
          throw new Error('[PRODUCTION] SMS_API_KEY is required when SMS_PROVIDER=production.');
        }
      }
    }

    _env = candidateEnv;
  }
  return _env;
}

export function resetEnvForTesting(): void {
  _env = null;
}

export function setEnvForTesting(overrides: Partial<Env>): void {
  _env = { ...getEnv(), ...overrides };
}

