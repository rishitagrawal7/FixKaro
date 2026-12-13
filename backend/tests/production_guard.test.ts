import { afterEach, describe, expect, it, vi } from 'vitest';
import { productionProblems, assertProductionSafe, MSG91_REQUIRED } from '../src/utils/production-guard.js';
import { getEnv, resetEnvForTesting, setEnvForTesting } from '../src/config/env.js';
import { Msg91SmsProvider, getSmsProvider } from '../src/services/sms.service.js';

const good = () => ({
  DEV_SKIP_OTP: false,
  CORS_ORIGINS: 'https://fixkaro.example',
  JWT_SECRET: 'a-strong-production-secret-of-over-32-characters',
  DATA_ENCRYPTION_KEY: Buffer.alloc(32, 7).toString('base64'),
  TRUST_PROXY: '1',
  RAZORPAY_KEY_ID: 'rzp_live_x',
  RAZORPAY_KEY_SECRET: 'live-secret',
  RAZORPAY_WEBHOOK_SECRET: 'live-hook',
  PAYMENT_GATEWAY_PROVIDER: 'razorpay',
  DATABASE_URL: 'postgresql://app@db.example.com:5432/fixkaro?sslmode=require',
  SMS_PROVIDER: 'production',
  SMS_ADAPTER: 'msg91',
  SMS_API_KEY: 'authkey',
  SMS_TEMPLATE_ID: 'tmpl',
  SMS_SENDER_ID: 'FIXKRO',
  SMS_DLT_ENTITY_ID: '1101',
  SMS_DLT_TEMPLATE_ID: '1107',
});

describe('Production startup guard', () => {
  it('starts with a complete configuration', () => {
    expect(productionProblems(good())).toEqual([]);
  });

  const cases: [string, Record<string, unknown>, RegExp][] = [
    ['DEV_SKIP_OTP', { DEV_SKIP_OTP: true }, /DEV_SKIP_OTP/],
    ['YouPI configured', { YOUPI_MERCHANT_KEY: 'k' }, /YouPI/],
    ['YouPI URL', { YOUPI_BASE_URL: 'https://youpi.example' }, /YouPI/],
    ['stand-in SMS gateway', { SMS_ADAPTER: 'gateway', SMS_GATEWAY_URL: 'http://sms-stub:8025/send' }, /stand-in/],
    ['development SMS', { SMS_PROVIDER: 'dev' }, /SMS_PROVIDER/],
    ['test database', { DATABASE_URL: 'postgresql://a@db:5432/fixkaro_test_b?sslmode=require' }, /test database/],
    ['CI database', { DATABASE_URL: 'postgresql://a@db:5432/fixkaro_ci?sslmode=require' }, /test database/],
    ['missing encryption key', { DATA_ENCRYPTION_KEY: undefined }, /DATA_ENCRYPTION_KEY/],
    ['short encryption key', { DATA_ENCRYPTION_KEY: Buffer.alloc(16, 7).toString('base64') }, /DATA_ENCRYPTION_KEY/],
    ['missing JWT secret', { JWT_SECRET: undefined }, /JWT_SECRET/],
    ['development JWT secret', { JWT_SECRET: 'super_secret_development_key_change_me_32_chars' }, /JWT_SECRET/],
    ['CORS wildcard', { CORS_ORIGINS: '*' }, /wildcard/],
    ['wildcard in a CORS list', { CORS_ORIGINS: 'https://a.example, *' }, /wildcard/],
    ['database without TLS', { DATABASE_URL: 'postgresql://a@db:5432/fixkaro' }, /TLS/],
    ['database with TLS disabled', { DATABASE_URL: 'postgresql://a@db:5432/fixkaro?sslmode=disable' }, /TLS/],
    ['plain http SMS API', { SMS_API_URL: 'http://control.msg91.com/api/v5/flow' }, /https/],
    ...MSG91_REQUIRED.map((name) => [`missing ${name}`, { [name]: '' }, new RegExp(name)] as [string, Record<string, unknown>, RegExp]),
  ];

  it.each(cases)('refuses to start: %s', (_name, change, message) => {
    expect(() => assertProductionSafe({ ...good(), ...change })).toThrow(message);
  });

  it('staging may use the stand-in gateway, but nothing else is relaxed', () => {
    const staging = { ...good(), DEPLOY_ENV: 'staging', SMS_ADAPTER: 'gateway', SMS_GATEWAY_URL: 'http://sms-stub:8025/send' };
    expect(productionProblems(staging)).toEqual([]);
    expect(productionProblems({ ...staging, DATA_ENCRYPTION_KEY: '' }).join()).toMatch(/DATA_ENCRYPTION_KEY/);
  });

  it('the environment loader itself refuses, listing every problem and no values', () => {
    const saved = { ...process.env };
    try {
      resetEnvForTesting();
      Object.assign(process.env, { NODE_ENV: 'production', JWT_SECRET: 'short-secret-value-123', CORS_ORIGINS: '*', DATABASE_URL: 'postgresql://u:example-password@db:5432/fixkaro' });
      delete process.env.DATA_ENCRYPTION_KEY;
      let message = '';
      try { getEnv(); } catch (error) { message = (error as Error).message; }
      expect(message).toMatch(/JWT_SECRET/);
      expect(message).toMatch(/DATA_ENCRYPTION_KEY/);
      expect(message).toMatch(/wildcard/);
      expect(message).not.toContain('example-password');
      expect(message).not.toContain('short-secret-value-123');
    } finally {
      process.env = saved;
      resetEnvForTesting();
    }
  });
});

describe('MSG91 adapter (mocked HTTP, no SMS is ever sent)', () => {
  afterEach(() => {
    vi.unstubAllGlobals();
    resetEnvForTesting();
  });

  const use = () => setEnvForTesting({ SMS_PROVIDER: 'production', SMS_ADAPTER: 'msg91', SMS_API_KEY: 'test-authkey', SMS_TEMPLATE_ID: 'tmpl-1', SMS_OTP_VARIABLE: 'OTP', SMS_API_URL: undefined } as any);
  const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), { status });

  it('posts the documented Flow request', async () => {
    use();
    const fetchMock = vi.fn(async (_url: string, _init: RequestInit) => reply(200, { type: 'success', message: 'req-1' }));
    vi.stubGlobal('fetch', fetchMock);
    expect(getSmsProvider()).toBeInstanceOf(Msg91SmsProvider);
    expect(await getSmsProvider().sendOtp('+919876543210', '482913')).toBe(true);
    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toBe('https://control.msg91.com/api/v5/flow');
    expect(init.method).toBe('POST');
    expect((init.headers as Record<string, string>).authkey).toBe('test-authkey');
    expect(JSON.parse(String(init.body))).toEqual({ template_id: 'tmpl-1', short_url: '0', recipients: [{ mobiles: '919876543210', OTP: '482913' }] });
  });

  it('an error answer is a failure, even with HTTP 200, and is not retried', async () => {
    use();
    const fetchMock = vi.fn(async () => reply(200, { type: 'error', message: 'template not found' }));
    vi.stubGlobal('fetch', fetchMock);
    expect(await new Msg91SmsProvider().sendOtp('+919876543210', '1')).toBe(false);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('retries once on a server error or no answer, then reports failure', async () => {
    use();
    const fetchMock = vi.fn().mockRejectedValueOnce(new Error('timeout')).mockResolvedValueOnce(reply(503, {}));
    vi.stubGlobal('fetch', fetchMock);
    expect(await new Msg91SmsProvider().sendOtp('+919876543210', '1')).toBe(false);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });
});
