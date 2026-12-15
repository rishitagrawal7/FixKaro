/**
 * The one check that decides whether a production server may start. Every problem is reported at once.
 * DEPLOY_ENV=staging is a staging server: it runs as production but may use the stand-in SMS gateway.
 * Messages name settings, never their values.
 */
import { parseDataKey } from './data-encryption.js';

type Env = Record<string, any>;

const KNOWN_DEV_JWTS = [
  'super_secret_development_key_change_me_32_chars',
  'super_secret_change_me_in_production_min_32_chars',
  'fixkaro-super-secret-jwt-key-2026',
  'secret',
  'changeme',
];

/** Required when SMS goes through MSG91. DLT values are what you registered; MSG91 holds them on the template. */
export const MSG91_REQUIRED = ['SMS_API_KEY', 'SMS_TEMPLATE_ID', 'SMS_SENDER_ID', 'SMS_DLT_ENTITY_ID', 'SMS_DLT_TEMPLATE_ID'] as const;

const VPA = /^[a-z0-9._-]{2,256}@[a-z][a-z0-9.-]{1,64}$/i;

/** What is missing before YouPI may take real money. Also re-checked at run time by the YouPI service. */
export function youpiPilotProblems(env: Env): string[] {
  const problems: string[] = [];
  const refuse = (bad: boolean, message: string) => { if (bad) problems.push(message); };
  refuse(env.YOUPI_PILOT_ACK !== true && env.YOUPI_PILOT_ACK !== 'true', 'YouPI is configured but YOUPI_PILOT_ACK is not true.');
  for (const name of ['YOUPI_BASE_URL', 'YOUPI_MERCHANT_ID', 'YOUPI_MERCHANT_KEY', 'YOUPI_WEBHOOK_SECRET']) {
    refuse(!String(env[name] ?? '').trim(), `${name} is required for the YouPI pilot.`);
  }
  refuse(!!env.YOUPI_BASE_URL && !String(env.YOUPI_BASE_URL).startsWith('https://'), 'YOUPI_BASE_URL must be https.');
  refuse(!!env.YOUPI_WEBHOOK_SECRET && String(env.YOUPI_WEBHOOK_SECRET).length < 32, 'YOUPI_WEBHOOK_SECRET must be at least 32 characters.');
  refuse(!VPA.test(String(env.YOUPI_MERCHANT_VPA ?? '')), 'YOUPI_MERCHANT_VPA (the YouPI merchant UPI ID) is required, like name@bank.');
  const perBooking = Number(env.YOUPI_MAX_PAISE ?? 100000);
  const daily = Number(env.YOUPI_DAILY_CAP_PAISE ?? 2000000);
  refuse(!Number.isInteger(perBooking) || perBooking <= 0, 'YOUPI_MAX_PAISE (YouPI per-booking cap) must be a positive whole number.');
  refuse(!Number.isInteger(daily) || daily < perBooking, 'YOUPI_DAILY_CAP_PAISE (YouPI daily cap) must be a whole number, at least the per-booking cap.');
  return problems;
}

export function productionProblems(env: Env): string[] {
  const problems: string[] = [];
  const refuse = (bad: boolean, message: string) => { if (bad) problems.push(message); };
  const staging = env.DEPLOY_ENV === 'staging';

  refuse(env.DEV_SKIP_OTP === true || env.DEV_SKIP_OTP === 'true', 'DEV_SKIP_OTP=true is strictly forbidden in production.');

  const cors: string = env.CORS_ORIGINS || env.CORS_ORIGIN || '';
  refuse(!cors || cors.split(',').some((o) => o.trim() === '*'),
    'CORS_ORIGIN / CORS_ORIGINS must not be wildcard (*) in production. Set it to your allowed origin(s).');

  const jwt: string = env.JWT_SECRET ?? '';
  refuse(KNOWN_DEV_JWTS.includes(jwt) || jwt.toLowerCase().includes('change_me') || jwt.length < 32,
    'JWT_SECRET is still set to the development default or lacks sufficient length (min 32 chars). Set a strong production secret.');

  refuse(!parseDataKey(env.DATA_ENCRYPTION_KEY),
    'DATA_ENCRYPTION_KEY is missing or not 32 bytes (base64 or 64 hex characters). It encrypts bank account numbers; see docs/DATA_ENCRYPTION.md.');
  refuse(!!env.DATA_ENCRYPTION_KEY_PREVIOUS && !parseDataKey(env.DATA_ENCRYPTION_KEY_PREVIOUS), 'DATA_ENCRYPTION_KEY_PREVIOUS is not 32 bytes.');

  refuse(env.TRUST_PROXY === 'true',
    'TRUST_PROXY=true is unsafe in production because it blindly trusts all upstream headers. Specify trusted proxy CIDRs/IPs (e.g. "10.0.0.0/8,172.16.0.0/12") or hop count (e.g. "1"), or "false".');

  refuse(env.RAZORPAY_KEY_ID === 'rzp_test_dev_key_id', 'RAZORPAY_KEY_ID is still set to the development default.');
  refuse(env.RAZORPAY_KEY_SECRET === 'rzp_test_dev_key_secret_32_chars', 'RAZORPAY_KEY_SECRET is still set to the development default.');
  refuse(env.RAZORPAY_WEBHOOK_SECRET === 'rzp_webhook_secret_dev_32_chars', 'RAZORPAY_WEBHOOK_SECRET is still set to the development default.');
  refuse(env.PAYMENT_GATEWAY_PROVIDER === 'dev', 'PAYMENT_GATEWAY_PROVIDER=dev is a mock mechanism and must never be used in production.');
  // YouPI is all or nothing: any of its settings means the whole capped-pilot set is required.
  // The admin flag is checked on every request instead of here, so that the kill switch can never stop a restart.
  const youpi = ['YOUPI_BASE_URL', 'YOUPI_MERCHANT_ID', 'YOUPI_MERCHANT_KEY', 'YOUPI_WEBHOOK_SECRET', 'YOUPI_MERCHANT_VPA'].some((name) => !!env[name])
    || env.YOUPI_PILOT_ACK === true || env.YOUPI_PILOT_ACK === 'true';
  if (youpi) problems.push(...youpiPilotProblems(env));

  refuse(!staging && (env.ADMIN_UNSAVED_TOOLS === true || env.ADMIN_UNSAVED_TOOLS === 'true'), 'ADMIN_UNSAVED_TOOLS opens tools that lose data; remove it on production.');
  refuse(!!env.STORAGE_API_BASE, 'STORAGE_API_BASE points storage at a test stand-in; remove it.');

  const url: string = env.DATABASE_URL ?? '';
  let database = '';
  let sslmode = '';
  let ssl = '';
  try {
    const parsed = new URL(url);
    database = parsed.pathname.replace(/^\//, '').toLowerCase();
    sslmode = (parsed.searchParams.get('sslmode') ?? '').toLowerCase();
    ssl = (parsed.searchParams.get('ssl') ?? '').toLowerCase();
  } catch {
    problems.push('DATABASE_URL is not a valid connection string.');
  }
  refuse(url.includes('localhost:5432/fixkaro_db'), 'DATABASE_URL is set to local default. Configure production PostgreSQL connection string.');
  refuse(/(^|_)test(_|$)|_ci$/.test(database), 'DATABASE_URL names a test database, which production must never use.');
  refuse(!['require', 'verify-ca', 'verify-full'].includes(sslmode) && ssl !== 'true',
    'DATABASE_URL must configure TLS/SSL (e.g. ?sslmode=require or ?sslmode=verify-full). Plaintext connections are prohibited in production.');

  // SMS
  refuse(env.SMS_PROVIDER !== 'production', 'SMS_PROVIDER=dev_test/dev is a test-only mechanism and must never be used in production.');
  if (env.SMS_PROVIDER === 'production') {
    refuse(!staging && env.SMS_ADAPTER !== 'msg91',
      'SMS_ADAPTER=gateway is the stand-in SMS gateway, for local and staging only. Set SMS_ADAPTER=msg91.');
    if (env.SMS_ADAPTER === 'msg91') {
      for (const name of MSG91_REQUIRED) refuse(!String(env[name] ?? '').trim(), `${name} is required when SMS_ADAPTER=msg91.`);
      refuse(!!env.SMS_API_URL && !String(env.SMS_API_URL).startsWith('https://'), 'SMS_API_URL must be https.');
    } else {
      refuse(!env.SMS_GATEWAY_URL, 'SMS_GATEWAY_URL is required when SMS_PROVIDER=production.');
      refuse(!env.SMS_API_KEY, 'SMS_API_KEY is required when SMS_PROVIDER=production.');
    }
  }
  return problems;
}

export function assertProductionSafe(env: Env): void {
  const problems = productionProblems(env);
  if (problems.length) throw new Error(`Refusing to start:\n${problems.map((p) => `[PRODUCTION] ${p}`).join('\n')}`);
}
