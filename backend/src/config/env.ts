import dotenv from 'dotenv';
import { z } from 'zod';

// Load .env file if present
dotenv.config();

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().default(3000),
  HOST: z.string().default('0.0.0.0'),
  LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace']).default('info'),
  CORS_ORIGIN: z.string().default('*'),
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

  // Referral Configuration (server-authoritative, never sent from client)
  REFERRAL_REWARD_PAISE: z.coerce.number().int().min(0).default(5000) // default ₹50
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
    _env = result.data;

    // ── PRODUCTION SECRET ENFORCEMENT ──────────────────────────────────────────
    // Fail-safe: missing or weak secrets in production must never silently fall
    // back to development defaults.  Throw at startup so the process never
    // serves traffic with insecure configuration.
    if (_env.NODE_ENV === 'production') {
      const DEV_JWT       = 'super_secret_development_key_change_me_32_chars';
      const DEV_RZP_ID    = 'rzp_test_dev_key_id';
      const DEV_RZP_SEC   = 'rzp_test_dev_key_secret_32_chars';
      const DEV_RZP_HOOK  = 'rzp_webhook_secret_dev_32_chars';

      if (_env.CORS_ORIGIN === '*') {
        throw new Error('[PRODUCTION] CORS_ORIGIN must not be wildcard (*) in production. Set it to your allowed origin(s).');
      }
      if (_env.JWT_SECRET === DEV_JWT) {
        throw new Error('[PRODUCTION] JWT_SECRET is still set to the development default. Set a strong secret.');
      }
      if (_env.RAZORPAY_KEY_ID === DEV_RZP_ID) {
        throw new Error('[PRODUCTION] RAZORPAY_KEY_ID is still set to the development default.');
      }
      if (_env.RAZORPAY_KEY_SECRET === DEV_RZP_SEC) {
        throw new Error('[PRODUCTION] RAZORPAY_KEY_SECRET is still set to the development default.');
      }
      if (_env.RAZORPAY_WEBHOOK_SECRET === DEV_RZP_HOOK) {
        throw new Error('[PRODUCTION] RAZORPAY_WEBHOOK_SECRET is still set to the development default.');
      }
      if (_env.SMS_PROVIDER === 'dev_test' || _env.SMS_PROVIDER === 'dev') {
        throw new Error('[PRODUCTION] SMS_PROVIDER=dev_test/dev is a test-only mechanism and must never be used in production.');
      }
      if (_env.PAYMENT_GATEWAY_PROVIDER === 'dev') {
        throw new Error('[PRODUCTION] PAYMENT_GATEWAY_PROVIDER=dev is a mock mechanism and must never be used in production.');
      }
      const DEV_DB = 'postgresql://postgres:postgres@localhost:5432/fixkaro_db?schema=public';
      if (_env.DATABASE_URL === DEV_DB || _env.DATABASE_URL.includes('localhost:5432/fixkaro_db')) {
        throw new Error('[PRODUCTION] DATABASE_URL is set to local default. Configure production PostgreSQL connection string.');
      }
      if (_env.SMS_PROVIDER === 'production') {
        if (!_env.SMS_GATEWAY_URL) {
          throw new Error('[PRODUCTION] SMS_GATEWAY_URL is required when SMS_PROVIDER=production.');
        }
        if (!_env.SMS_API_KEY) {
          throw new Error('[PRODUCTION] SMS_API_KEY is required when SMS_PROVIDER=production.');
        }
      }
    }
  }
  return _env;
}

export function setEnvForTesting(overrides: Partial<Env>): void {
  _env = { ...getEnv(), ...overrides };
}

