import { PrismaClient } from '@prisma/client';

let prismaClient: PrismaClient | null = null;

export function setBusinessRulesPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    prismaClient = new PrismaClient();
  }
  return prismaClient;
}

export interface BusinessConfig {
  workerCommissionPercent: number; // e.g. 20 (0 - 100)
  travelAllowancePerKmPaise: number; // e.g. 800 (₹8 per km in paise)
  minimumPayoutPaise: number; // e.g. 50000 (₹500 in paise)
  maxDailyPayoutsPerWorker: number; // e.g. 3
  rateLimitOtpWindowMs: number; // e.g. 60000
  rateLimitMaxOtpAttempts: number; // e.g. 5
  // Performance Bonus Engine
  bonusTargetCompletedJobs: number; // e.g. 20 jobs
  bonusRewardPaise: number; // e.g. 150000 (₹1500 in paise)
  bonusMinRating: number; // e.g. 4.5
  bonusMinReliability: number; // e.g. 90
  // Earnings Advance
  advanceMaxPercent: number; // e.g. 50 (up to 50% of completed pending earnings)
  advanceProcessingFeePaise: number; // e.g. 2000 (₹20 platform processing fee)
  // Customer Tips
  maxCustomerTipPaise: number; // e.g. 100000 (₹1000 max tip per booking)
  arrivalRadiusMeters: number; // e.g. 300
  poorGpsAccuracyThresholdMeters: number; // e.g. 150
}

export const DEFAULT_BUSINESS_CONFIG: BusinessConfig = {
  workerCommissionPercent: 20,
  travelAllowancePerKmPaise: 800, // ₹8 per km
  minimumPayoutPaise: 50000, // ₹500
  maxDailyPayoutsPerWorker: 3,
  rateLimitOtpWindowMs: 60000,
  rateLimitMaxOtpAttempts: 5,
  bonusTargetCompletedJobs: 20,
  bonusRewardPaise: 150000, // ₹1,500
  bonusMinRating: 4.5,
  bonusMinReliability: 90,
  advanceMaxPercent: 50,
  advanceProcessingFeePaise: 2000, // ₹20
  maxCustomerTipPaise: 100000, // ₹1,000
  arrivalRadiusMeters: 300,
  poorGpsAccuracyThresholdMeters: 150,
};

let inMemoryConfig: BusinessConfig = { ...DEFAULT_BUSINESS_CONFIG };

export function validateBusinessConfig(config: Partial<BusinessConfig>): { valid: boolean; errors: string[] } {
  const errors: string[] = [];

  if (config.workerCommissionPercent !== undefined) {
    if (typeof config.workerCommissionPercent !== 'number' || config.workerCommissionPercent < 0 || config.workerCommissionPercent > 100) {
      errors.push('workerCommissionPercent must be a number between 0 and 100.');
    }
  }

  if (config.travelAllowancePerKmPaise !== undefined) {
    if (typeof config.travelAllowancePerKmPaise !== 'number' || config.travelAllowancePerKmPaise < 0) {
      errors.push('travelAllowancePerKmPaise must be a non-negative number.');
    }
  }

  if (config.minimumPayoutPaise !== undefined) {
    if (typeof config.minimumPayoutPaise !== 'number' || config.minimumPayoutPaise < 0) {
      errors.push('minimumPayoutPaise must be a non-negative number.');
    }
  }

  if (config.maxDailyPayoutsPerWorker !== undefined) {
    if (typeof config.maxDailyPayoutsPerWorker !== 'number' || config.maxDailyPayoutsPerWorker < 1) {
      errors.push('maxDailyPayoutsPerWorker must be at least 1.');
    }
  }

  return { valid: errors.length === 0, errors };
}

export async function getBusinessConfig(): Promise<BusinessConfig> {
  const prisma = getPrisma();
  if ((prisma as any).featureFlag?.findUnique) {
    try {
      const dbConfig = await (prisma as any).featureFlag.findUnique({
        where: { key: 'business_config_settings' },
      });
      if (dbConfig?.metadata) {
        return {
          ...DEFAULT_BUSINESS_CONFIG,
          ...(dbConfig.metadata as Record<string, any>),
        };
      }
    } catch {
      // Fallback to in-memory on db offline
    }
  }
  return { ...inMemoryConfig };
}

export async function updateBusinessConfig(
  newConfig: Partial<BusinessConfig>,
  updatedBy: string
): Promise<{ success: boolean; config: BusinessConfig; errors?: string[] }> {
  const validation = validateBusinessConfig(newConfig);
  if (!validation.valid) {
    return { success: false, config: { ...inMemoryConfig }, errors: validation.errors };
  }

  const currentConfig = await getBusinessConfig();
  const merged = { ...currentConfig, ...newConfig };
  inMemoryConfig = merged;

  const isValidUuid = (val?: string) =>
    typeof val === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(val);
  const safeUpdatedBy = isValidUuid(updatedBy) ? updatedBy : null;

  const prisma = getPrisma();
  if ((prisma as any).featureFlag?.upsert) {
    try {
      await (prisma as any).featureFlag.upsert({
        where: { key: 'business_config_settings' },
        update: {
          metadata: merged as any,
          updatedBy: safeUpdatedBy,
        },
        create: {
          key: 'business_config_settings',
          label: 'Platform Business Rules Configuration',
          category: 'BUSINESS_CONFIG',
          description: 'Configurable commission, travel allowances, and payout thresholds',
          enabled: true,
          metadata: merged as any,
          updatedBy: safeUpdatedBy,
        },
      });

      if (prisma.auditLog?.create) {
        await prisma.auditLog.create({
          data: {
            actorId: safeUpdatedBy,
            action: 'BUSINESS_CONFIG_UPDATED',
            entityType: 'BusinessConfig',
            entityId: 'business_config_settings',
            oldState: currentConfig as any,
            newState: merged as any,
          },
        }).catch(() => {});
      }
    } catch {
      // Memory store already holds the validated updated values
    }
  }

  return { success: true, config: merged };
}
