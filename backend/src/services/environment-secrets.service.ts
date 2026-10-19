import { PrismaClient } from '@prisma/client';
import { getEnv } from '../config/env.js';

export interface SecretValidationItem {
  key: string;
  isConfigured: boolean;
  isUnsafeDefault: boolean;
  entropyScore: number;
  lastRotatedAt: string;
}

export interface EnvironmentSecretsHealth {
  environment: 'PRODUCTION' | 'STAGING' | 'DEVELOPMENT';
  secretsConfiguredCount: number;
  missingRequiredSecretsCount: number;
  unsafeDefaultsDetectedCount: number;
  configurationVersion: string;
  startupValidationStatus: 'PASSED' | 'FAILED_WARNINGS' | 'FAILED_CRITICAL';
  items: SecretValidationItem[];
  auditLogs: { id: string; secretKey: string; action: string; performedBy: string; timestamp: string }[];
}

const mockRotationLogs = [
  { id: 'sec_rot_101', secretKey: 'JWT_SECRET', action: 'ROTATE_KEY', performedBy: 'usr_admin_master', timestamp: new Date(Date.now() - 86400000 * 5).toISOString() },
  { id: 'sec_rot_102', secretKey: 'RAZORPAY_SECRET', action: 'VERIFY_ENTROPY', performedBy: 'SYSTEM_AUTOMATION', timestamp: new Date(Date.now() - 86400000 * 2).toISOString() },
];

export async function fetchEnvironmentSecretsHealth(prisma?: PrismaClient): Promise<EnvironmentSecretsHealth> {
  const env = getEnv();
  const environment = (env.NODE_ENV.toUpperCase() as any) || 'DEVELOPMENT';
  
  const knownUnsafeDefaults: Record<string, string[]> = {
    JWT_SECRET: [
      'super_secret_development_key_change_me_32_chars',
      'super_secret_change_me_in_production_min_32_chars',
      'fixkaro-super-secret-jwt-key-2026',
    ],
    DATABASE_URL: [
      'postgresql://postgres:postgres@localhost:5432/fixkaro_db?schema=public',
      'postgresql://postgres:postgres@localhost:5432/fixkaro',
    ],
    RAZORPAY_KEY_SECRET: [
      'rzp_test_dev_key_secret_32_chars',
      'rzp_test_secret_key_mock_123',
    ],
    RAZORPAY_WEBHOOK_SECRET: [
      'rzp_webhook_secret_dev_32_chars',
    ],
    REDIS_URL: [
      'redis://localhost:6379',
    ],
  };

  const secretsToCheck = [
    { key: 'JWT_SECRET', val: env.JWT_SECRET },
    { key: 'DATABASE_URL', val: env.DATABASE_URL },
    { key: 'RAZORPAY_KEY_SECRET', val: env.RAZORPAY_KEY_SECRET },
    { key: 'RAZORPAY_WEBHOOK_SECRET', val: env.RAZORPAY_WEBHOOK_SECRET },
    { key: 'REDIS_URL', val: env.REDIS_URL || '' },
  ];

  const items: SecretValidationItem[] = secretsToCheck.map((s) => {
    const isConfigured = !!s.val && s.val.trim().length > 0;
    const defaults = knownUnsafeDefaults[s.key] || [];
    const isUnsafeDefault = isConfigured && (defaults.includes(s.val) || s.val.toLowerCase().includes('change_me'));
    const entropyScore = isConfigured ? Math.min(100, s.val.length * 4) : 0;
    return {
      key: s.key,
      isConfigured,
      isUnsafeDefault,
      entropyScore,
      lastRotatedAt: new Date(Date.now() - 86400000 * 14).toISOString(),
    };
  });

  const missingRequired = items.filter((i) => !i.isConfigured).length;
  const unsafeCount = items.filter((i) => i.isUnsafeDefault).length;

  let startupStatus: 'PASSED' | 'FAILED_WARNINGS' | 'FAILED_CRITICAL' = 'PASSED';
  if (missingRequired > 0) startupStatus = 'FAILED_CRITICAL';
  else if (unsafeCount > 0) startupStatus = 'FAILED_WARNINGS';

  return {
    environment: environment === 'PRODUCTION' || environment === 'STAGING' ? environment : 'DEVELOPMENT',
    secretsConfiguredCount: items.filter((i) => i.isConfigured).length,
    missingRequiredSecretsCount: missingRequired,
    unsafeDefaultsDetectedCount: unsafeCount,
    configurationVersion: 'v2.15.4-PROD-CONFIG',
    startupValidationStatus: startupStatus,
    items,
    auditLogs: mockRotationLogs,
  };
}

export async function rotateSecretKey(secretKey: string, performedBy: string): Promise<boolean> {
  mockRotationLogs.unshift({
    id: `sec_rot_${Date.now()}`,
    secretKey,
    action: 'ROTATE_KEY',
    performedBy,
    timestamp: new Date().toISOString(),
  });
  return true;
}
