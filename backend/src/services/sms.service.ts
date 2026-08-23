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

export class ProductionSmsProvider implements SmsProvider {
  async sendOtp(_phone: string, _otp: string): Promise<boolean> {
    // Placeholder for real DLT / SMS Gateway integration in Step 3+
    throw new Error('Production SMS Provider not configured yet');
  }
}

export function getSmsProvider(): SmsProvider {
  const env = getEnv();
  if (env.SMS_PROVIDER === 'production') {
    return new ProductionSmsProvider();
  }
  return new DevSmsProvider();
}
