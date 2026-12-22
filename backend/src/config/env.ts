import { assertProductionSafe } from '../utils/production-guard.js';
import dotenv from 'dotenv';
import { z } from 'zod';
import { assertSafeLocalDevEnvironment } from '../utils/dev-db-guard.js';

// Load environment files (.env.test in local non-CI test mode, .env otherwise)
if (process.env.NODE_ENV === 'test' && process.env.CI !== 'true') {
  dotenv.config({ path: '.env.test', override: true });
}
dotenv.config();

// Fail closed: a server started without NODE_ENV is a production server. Only an explicit
// "development" or "test" opens the development paths (dev tokens, DEV_SKIP_OTP, the dev SMS provider).
if (!process.env.NODE_ENV) process.env.NODE_ENV = 'production';

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('production'),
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
  // 'gateway' is the stand-in used locally and on staging; 'msg91' is the real provider
  SMS_ADAPTER: z.enum(['gateway', 'msg91']).default('gateway'),
  SMS_API_URL: z.string().url().optional(),
  SMS_TEMPLATE_ID: z.string().optional(),
  SMS_SENDER_ID: z.string().optional(),
  SMS_DLT_ENTITY_ID: z.string().optional(),
  SMS_DLT_TEMPLATE_ID: z.string().optional(),
  SMS_OTP_TEMPLATE: z.string().optional(),
  SMS_OTP_VARIABLE: z.string().default('OTP'),

  // Encrypts stored bank account numbers (32 bytes, base64 or hex). PREVIOUS is for rotation only.
  DATA_ENCRYPTION_KEY: z.string().optional(),
  DATA_ENCRYPTION_KEY_PREVIOUS: z.string().optional(),

  // A staging server runs with NODE_ENV=production and DEPLOY_ENV=staging
  DEPLOY_ENV: z.enum(['production', 'staging']).default('production'),

  // Firebase service account: push notifications and file uploads (both stay off until set)
  FIREBASE_PROJECT_ID: z.string().optional(),
  FIREBASE_CLIENT_EMAIL: z.string().optional(),
  FIREBASE_PRIVATE_KEY: z.string().optional(),
  FIREBASE_STORAGE_BUCKET: z.string().optional(),
  // Opens the memory-only admin tools without the database flag; refused on a production server
  ADMIN_UNSAVED_TOOLS: z.enum(['true', 'false']).default('false').transform((v) => v === 'true'),
  // Tests only: a local stand-in for the Cloud Storage API
  STORAGE_API_BASE: z.string().url().optional(),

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

  // Truecaller 1-tap login: the client IDs registered for each Android app (public identifiers, not secrets).
  // The login stays unavailable until the flag login_truecaller_enabled is on and the app's ID is set
  TRUECALLER_CLIENT_ID_CUSTOMER: z.string().optional(),
  TRUECALLER_CLIENT_ID_WORKER: z.string().optional(),
  // Truecaller's server and how long to wait for it (tests point the base at a local stand-in)
  TRUECALLER_API_BASE: z.string().url().optional(),
  // Worst case for one login: exchange + profile read + one retry = 3 waits, kept under the app's 15 s limit
  TRUECALLER_TIMEOUT_MS: z.coerce.number().int().min(200).max(15000).default(4000),

  // YouPI-PG (observer-based UPI): a local sandbox, or a capped pilot; see services/youpi.service.ts
  YOUPI_BASE_URL: z.string().url().optional(),
  YOUPI_MERCHANT_ID: z.string().optional(),
  YOUPI_MERCHANT_KEY: z.string().optional(),
  YOUPI_WEBHOOK_SECRET: z.string().optional(),
  YOUPI_MAX_PAISE: z.coerce.number().int().min(100).default(100000), // ₹1,000 per booking
  YOUPI_DAILY_CAP_PAISE: z.coerce.number().int().min(100).default(2000000), // ₹20,000 per day
  // The UPI ID customers pay; shown to them on the payment screen
  YOUPI_MERCHANT_VPA: z.string().optional(),
  // The owner's explicit acceptance that real money goes through YouPI. Required outside the sandbox
  YOUPI_PILOT_ACK: z.enum(['true', 'false']).default('false').transform((v) => v === 'true'),
  // YouPI is hidden when the observer has not reported for this long
  YOUPI_HEARTBEAT_MINUTES: z.coerce.number().int().min(1).default(10),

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

    if (candidateEnv.DEV_SKIP_OTP) {
      if (candidateEnv.NODE_ENV === 'production') assertProductionSafe(candidateEnv);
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

    // One guard for every production requirement (utils/production-guard.ts)
    if (candidateEnv.NODE_ENV === 'production') assertProductionSafe(candidateEnv);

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

