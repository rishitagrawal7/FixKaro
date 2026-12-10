import { getEnv } from '../config/env.js';

export interface SmsProvider {
  sendOtp(phone: string, otp: string): Promise<boolean>;
}

export class DevSmsProvider implements SmsProvider {
  // Safe test store for vitest test assertions without exposing OTP in API responses
  private static testOtpStore: Map<string, string> = new Map();

  async sendOtp(phone: string, otp: string): Promise<boolean> {
    const env = getEnv();
    if (env.NODE_ENV === 'test') {
      DevSmsProvider.testOtpStore.set(phone, otp);
    }
    // In dev mode, we do NOT expose OTP in response or log OTP in normal production logs
    return true;
  }

  static getTestOtp(phone: string): string | undefined {
    return DevSmsProvider.testOtpStore.get(phone);
  }

  static clearTestStore() {
    DevSmsProvider.testOtpStore.clear();
  }
}

/**
 * TEST-ONLY SMS provider for local/staging smoke testing.
 *
 * Enabled ONLY when SMS_PROVIDER=dev_test.
 * MUST NEVER be used in NODE_ENV=production (enforced in env.ts and dev.routes.ts).
 *
 * Stores the most recent plaintext OTP per phone number in-memory.
 * Retrievable via GET /dev/otp?phone=... (dev-only endpoint, blocked in production).
 * The OTP is still stored HASHED in the database and verified through the normal flow.
 * Expiry, attempt limits, and hash verification are fully preserved.
 */
export class DevTestSmsProvider implements SmsProvider {
  // In-memory store: phone → most recent plaintext OTP
  // Reset on server restart — not a persistent store
  private static otpStore: Map<string, string> = new Map();

  async sendOtp(phone: string, otp: string): Promise<boolean> {
    DevTestSmsProvider.otpStore.set(phone, otp);
    return true;
  }

  /**
   * Retrieve the most recently generated OTP for a phone number.
   * Returns undefined if no OTP was generated in this server session.
   * Only callable from the dev-only route — never from production code.
   */
  static getOtp(phone: string): string | undefined {
    return DevTestSmsProvider.otpStore.get(phone);
  }

  static removeOtp(phone: string): void {
    DevTestSmsProvider.otpStore.delete(phone);
  }

  static clearStore(): void {
    DevTestSmsProvider.otpStore.clear();
  }
}

export class ProductionSmsProvider implements SmsProvider {
  async sendOtp(phone: string, otp: string): Promise<boolean> {
    const gatewayUrl = process.env.SMS_GATEWAY_URL;
    const apiKey = process.env.SMS_API_KEY;
    const senderId = process.env.SMS_SENDER_ID || 'FIXKRO';
    // Must match the DLT-approved template word for word
    const template = process.env.SMS_OTP_TEMPLATE?.includes('{otp}')
      ? process.env.SMS_OTP_TEMPLATE
      : 'Your FixKaro verification code is {otp}. Valid for 5 minutes. Do not share it with anyone.';

    if (!gatewayUrl || !apiKey) {
      throw new Error('[SMS_PROVIDER_ERROR] Production SMS gateway URL or API key is not configured.');
    }

    const maxRetries = 2;
    for (let attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        const response = await fetch(gatewayUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${apiKey}`,
            'X-Api-Key': apiKey
          },
          body: JSON.stringify({
            to: phone,
            sender: senderId,
            message: template.replace('{otp}', otp),
            // India's telecom (DLT) rules: operators drop SMS without a registered template
            ...(process.env.SMS_DLT_ENTITY_ID ? { entityId: process.env.SMS_DLT_ENTITY_ID } : {}),
            ...(process.env.SMS_DLT_TEMPLATE_ID ? { templateId: process.env.SMS_DLT_TEMPLATE_ID } : {})
          }),
          signal: AbortSignal.timeout(5000)
        });

        if (response.ok) {
          return true;
        }
      } catch {
        if (attempt === maxRetries) return false;
      }
    }
    return false;
  }
}

export function getSmsProvider(): SmsProvider {
  const env = getEnv();
  if (env.SMS_PROVIDER === 'production') {
    return new ProductionSmsProvider();
  }
  if (env.SMS_PROVIDER === 'dev_test') {
    return new DevTestSmsProvider();
  }
  return new DevSmsProvider();
}

/**
 * Unified test OTP retrieval helper.
 *
 * Works regardless of which dev provider is active:
 * - SMS_PROVIDER=dev (NODE_ENV=test): reads from DevSmsProvider.testOtpStore
 * - SMS_PROVIDER=dev_test: reads from DevTestSmsProvider.otpStore
 *
 * Use this in tests instead of DevSmsProvider.getTestOtp() directly.
 */
export function getTestOtp(phone: string): string | undefined {
  return DevTestSmsProvider.getOtp(phone) ?? DevSmsProvider.getTestOtp(phone);
}
