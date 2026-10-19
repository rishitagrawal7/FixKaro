import { PrismaClient } from '@prisma/client';
import { KNOWN_FLAG_KEYS } from '../controllers/admin.controller.js';

/**
 * Checks if a feature flag or emergency killswitch is enabled.
 * Server-authoritative: queries PostgreSQL `feature_flags` table first,
 * falls back to KNOWN_FLAG_KEYS defaultEnabled if not found in database.
 */
export async function isFeatureEnabled(
  prisma: PrismaClient,
  flagKey: string
): Promise<boolean> {
  try {
    const flag = await (prisma as any).featureFlag.findUnique({
      where: { key: flagKey }
    });
    if (flag != null) {
      return Boolean(flag.enabled);
    }
  } catch {
    // If table doesn't exist or DB issue, fall back to code default
  }

  const known = KNOWN_FLAG_KEYS.find(k => k.key === flagKey);
  return known ? known.defaultEnabled : true;
}

/**
 * Checks if platform is in maintenance mode or if a specific emergency killswitch is triggered.
 */
export async function checkOperationalGate(
  prisma: PrismaClient,
  operation: 'BOOKINGS' | 'PAYMENTS' | 'COUPONS' | 'CHAT'
): Promise<{ allowed: boolean; reason?: string; code?: string }> {
  // 1. Check Maintenance Mode
  const envMaintenance = process.env.MAINTENANCE_MODE === 'true';
  const inMaintenance = envMaintenance || await isFeatureEnabled(prisma, 'maintenance_mode');
  if (inMaintenance) {
    let msg = 'Platform is currently undergoing maintenance. Please try again shortly.';
    try {
      const flag = await (prisma as any).featureFlag.findUnique({ where: { key: 'maintenance_mode' } });
      if (flag?.metadata && typeof flag.metadata === 'object') {
        const customMsg = (flag.metadata as any).maintenanceMessage;
        if (customMsg) msg = customMsg;
      }
    } catch {}
    return {
      allowed: false,
      code: 'MAINTENANCE_MODE_ACTIVE',
      reason: msg
    };
  }

  // 2. Operation-specific feature flags and emergency killswitches
  if (operation === 'BOOKINGS') {
    // Check environment-level kill switch first (instant halt without DB query)
    const envKillSwitch = process.env.KILL_SWITCH_ACTIVE === 'true' ||
      process.env.BOOKING_KILL_SWITCH === 'true' ||
      process.env.EMERGENCY_DISABLE_BOOKINGS === 'true';

    const newBookingsEnabled = await isFeatureEnabled(prisma, 'new_bookings_enabled');
    const emergencyBookingDisabled = await isFeatureEnabled(prisma, 'emergency_disable_bookings');
    if (envKillSwitch || !newBookingsEnabled || emergencyBookingDisabled) {
      return {
        allowed: false,
        code: 'BOOKINGS_SUSPENDED',
        reason: 'New bookings are temporarily suspended for scheduled updates or high demand. Existing bookings remain unaffected.'
      };
    }
  } else if (operation === 'PAYMENTS') {
    const onlinePaymentsEnabled = await isFeatureEnabled(prisma, 'online_payments_enabled');
    const emergencyPaymentsDisabled = await isFeatureEnabled(prisma, 'emergency_disable_payments');
    if (!onlinePaymentsEnabled || emergencyPaymentsDisabled) {
      return {
        allowed: false,
        code: 'PAYMENTS_SUSPENDED',
        reason: 'Online payments are temporarily paused. Cash or alternative arrangements may apply.'
      };
    }
  } else if (operation === 'COUPONS') {
    const couponsEnabled = await isFeatureEnabled(prisma, 'coupons_enabled');
    const emergencyCouponsDisabled = await isFeatureEnabled(prisma, 'emergency_disable_coupons');
    if (!couponsEnabled || emergencyCouponsDisabled) {
      return {
        allowed: false,
        code: 'COUPONS_SUSPENDED',
        reason: 'Promotional coupons are temporarily unavailable.'
      };
    }
  }

  return { allowed: true };
}
