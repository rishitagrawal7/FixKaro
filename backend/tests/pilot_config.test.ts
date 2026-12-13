import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { loadPilotConfig, validatePilotConfig } from '../prisma/pilot_config.js';

const realPath = path.join(__dirname, '..', 'prisma', 'pilot_config.json');
const real = () => JSON.parse(fs.readFileSync(realPath, 'utf8'));

describe('Gwalior pilot config (prisma/pilot_config.json)', () => {
  it('the committed file is valid and holds every value the seed writes', () => {
    expect(validatePilotConfig(real())).toEqual([]);
    const cfg = loadPilotConfig(realPath);
    expect(cfg.pincodes.length).toBeGreaterThan(0);
    expect(cfg.services.every((s) => typeof s.basePricePaise === 'bigint')).toBe(true);
    expect(typeof cfg.platformControls.cashInHandRiskLimitPaise).toBe('bigint');
    expect(cfg.businessRules.arrivalRadiusMeters).toBeGreaterThanOrEqual(50);
  });

  it('refuses bad values instead of seeding them', () => {
    const bad = real();
    bad.pincodes.push({ ...bad.pincodes[0] });
    bad.services[0].basePricePaise = 599.5;
    bad.services[1].categorySlug = 'nope';
    bad.platformControls.commissionPercent = 80;
    bad.businessRules.arrivalRadiusMeters = 10;
    delete bad.platformControls.cancellationFeePaise;
    bad.platformControls.platformFeePaise = 490000; // an extra zero or two
    const errors = validatePilotConfig(bad).join('\n');
    expect(errors).toMatch(/listed twice/);
    expect(errors).toMatch(/basePricePaise/);
    expect(errors).toMatch(/unknown category nope/);
    expect(errors).toMatch(/commissionPercent/);
    expect(errors).toMatch(/arrivalRadiusMeters/);
    expect(errors).toMatch(/cancellationFeePaise/);
    expect(errors).toMatch(/platformFeePaise must be whole paise, at most/);
  });

  it('has no built-in fallback: a missing file or section stops the seed', () => {
    expect(() => loadPilotConfig(path.join(os.tmpdir(), 'no_such_pilot_config.json'))).toThrow(/not found/);
    const partial = real();
    delete partial.businessRules;
    const file = path.join(os.tmpdir(), `pilot_partial_${process.pid}.json`);
    fs.writeFileSync(file, JSON.stringify(partial));
    try {
      expect(() => loadPilotConfig(file)).toThrow(/problem/);
    } finally {
      fs.unlinkSync(file);
    }
  });
});
