import { describe, it, expect } from 'vitest';
import {
  getBusinessConfig,
  updateBusinessConfig,
  validateBusinessConfig,
  DEFAULT_BUSINESS_CONFIG,
} from '../src/config/businessRules.config.js';

describe('Worker Production Hardening & Business Rules Unit Tests', () => {
  it('1. Returns default business rules when unconfigured', async () => {
    const config = await getBusinessConfig();
    expect(config.workerCommissionPercent).toBe(20);
    expect(config.travelAllowancePerKmPaise).toBe(800);
    expect(config.minimumPayoutPaise).toBe(50000); // ₹500
    expect(config.maxDailyPayoutsPerWorker).toBe(3);
  });

  it('2. Validates business rule boundary constraints correctly', () => {
    // Valid partial
    const valid = validateBusinessConfig({
      workerCommissionPercent: 15,
      travelAllowancePerKmPaise: 1000,
      minimumPayoutPaise: 25000,
    });
    expect(valid.valid).toBe(true);
    expect(valid.errors.length).toBe(0);

    // Negative commission
    const invalidNegative = validateBusinessConfig({ workerCommissionPercent: -5 });
    expect(invalidNegative.valid).toBe(false);
    expect(invalidNegative.errors[0]).toContain('between 0 and 100');

    // Commission > 100%
    const invalidOver100 = validateBusinessConfig({ workerCommissionPercent: 105 });
    expect(invalidOver100.valid).toBe(false);

    // Negative travel allowance
    const invalidTravel = validateBusinessConfig({ travelAllowancePerKmPaise: -100 });
    expect(invalidTravel.valid).toBe(false);
    expect(invalidTravel.errors[0]).toContain('non-negative');

    // Invalid max daily payouts
    const invalidPayouts = validateBusinessConfig({ maxDailyPayoutsPerWorker: 0 });
    expect(invalidPayouts.valid).toBe(false);
    expect(invalidPayouts.errors[0]).toContain('at least 1');
  });

  it('3. Updates and persists business config changes safely', async () => {
    const updated = await updateBusinessConfig(
      {
        workerCommissionPercent: 18,
        travelAllowancePerKmPaise: 950,
      },
      'admin-audit-user-1'
    );

    expect(updated.success).toBe(true);
    expect(updated.config.workerCommissionPercent).toBe(18);
    expect(updated.config.travelAllowancePerKmPaise).toBe(950);

    // Subsequent retrieval reflects updated values
    const current = await getBusinessConfig();
    expect(current.workerCommissionPercent).toBe(18);
    expect(current.travelAllowancePerKmPaise).toBe(950);

    // Revert back to defaults for clean test state
    await updateBusinessConfig(DEFAULT_BUSINESS_CONFIG, 'admin-audit-user-1');
  });
});
