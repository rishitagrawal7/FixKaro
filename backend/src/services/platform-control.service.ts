import { PrismaClient } from '@prisma/client';

export interface PlatformControlData {
  id: string;
  version: number;
  bookingsEnabled: boolean;
  codEnabled: boolean;
  couponsEnabled: boolean;
  expressFeeEnabled: boolean;
  workerSignupEnabled: boolean;
  maintenanceMode: boolean;
  maintenanceMessage: string | null;
  commissionPercent: number;
  expressFeePaise: bigint;
  platformFeePaise: bigint;
  cancellationFeePaise: bigint;
  cashInHandRiskLimitPaise: bigint;
  refundApprovalLimitPaise: bigint;
  payoutAdjustmentLimitPaise: bigint;
  couponDiscountLimitPaise: bigint;
  updatedAt: Date;
  updatedBy: string | null;
}

export const DEFAULT_PLATFORM_CONTROLS: PlatformControlData = {
  id: '00000000-0000-0000-0000-000000000001',
  version: 1,
  bookingsEnabled: true,
  codEnabled: true,
  couponsEnabled: true,
  expressFeeEnabled: true,
  workerSignupEnabled: true,
  maintenanceMode: false,
  maintenanceMessage: null,
  commissionPercent: 20.0,
  expressFeePaise: BigInt(10000), // ₹100
  platformFeePaise: BigInt(4900),  // ₹49
  cancellationFeePaise: BigInt(9900), // ₹99
  cashInHandRiskLimitPaise: BigInt(500000), // ₹5,000
  refundApprovalLimitPaise: BigInt(200000), // ₹2,000
  payoutAdjustmentLimitPaise: BigInt(500000), // ₹5,000
  couponDiscountLimitPaise: BigInt(100000), // ₹1,000
  updatedAt: new Date(),
  updatedBy: 'SYSTEM_INIT',
};

// In-memory cache with 30s TTL
let cachedControls: PlatformControlData | null = null;
let lastCacheFetchTime = 0;
const CACHE_TTL_MS = 30000;

export function invalidateControlConfigCache() {
  cachedControls = null;
  lastCacheFetchTime = 0;
}

/**
 * Retrieves the authoritative platform controls from DB or memory cache.
 */
export async function getPlatformControls(prisma?: PrismaClient): Promise<PlatformControlData> {
  const now = Date.now();
  if (cachedControls && (now - lastCacheFetchTime) < CACHE_TTL_MS) {
    return cachedControls;
  }

  if (prisma && (prisma as any).platformControlConfig) {
    try {
      let config = await (prisma as any).platformControlConfig.findFirst({
        orderBy: { version: 'desc' },
      });

      if (!config) {
        // Auto-seed initial default config row if empty
        config = await (prisma as any).platformControlConfig.create({
          data: {
            ...DEFAULT_PLATFORM_CONTROLS,
            id: undefined, // Let DB generate UUID
          },
        });
      }

      cachedControls = {
        ...config,
        expressFeePaise: BigInt(config.expressFeePaise),
        platformFeePaise: BigInt(config.platformFeePaise),
        cancellationFeePaise: BigInt(config.cancellationFeePaise),
        cashInHandRiskLimitPaise: BigInt(config.cashInHandRiskLimitPaise),
        refundApprovalLimitPaise: BigInt(config.refundApprovalLimitPaise),
        payoutAdjustmentLimitPaise: BigInt(config.payoutAdjustmentLimitPaise),
        couponDiscountLimitPaise: BigInt(config.couponDiscountLimitPaise),
      };
      lastCacheFetchTime = now;
      return cachedControls!;
    } catch (_) {
      // Fallback if table not yet migrated
    }
  }

  return cachedControls || DEFAULT_PLATFORM_CONTROLS;
}

/**
 * Checks whether an admin user possesses the SUPER_ADMIN role.
 * Does NOT alter the UserRole enum; checks AdminUserRole -> Role mapping.
 */
let fallbackPrisma: PrismaClient | null = null;
function getPrismaClient(prisma?: any): any {
  if (prisma) return prisma;
  if (!fallbackPrisma) fallbackPrisma = new PrismaClient();
  return fallbackPrisma;
}

export async function isSuperAdmin(userId: string, prisma?: PrismaClient): Promise<boolean> {
  if (!userId) return false;
  try {
    const db = getPrismaClient(prisma);
    const adminUser = await db.adminUser.findFirst({
      where: { userId },
      include: {
        adminUserRoles: {
          include: { role: true },
        },
      },
    });

    if (!adminUser) return false;

    // Check if any assigned role is SUPER_ADMIN
    const roles: string[] = (adminUser.adminUserRoles || []).map((aur: any) =>
      (aur.role?.name || '').toUpperCase().trim()
    );

    // SUPER_ADMIN must come ONLY from AdminUser -> AdminUserRole -> Role.name === 'SUPER_ADMIN'
    return roles.includes('SUPER_ADMIN');
  } catch {
    return false;
  }
}
