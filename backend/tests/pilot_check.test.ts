import { describe, it, expect } from 'vitest';
import path from 'node:path';
import { loadPilotConfig } from '../prisma/pilot_config.js';
import { evaluatePilot, type Snapshot } from '../scripts/pilot_check.js';
import { KNOWN_FLAG_KEYS } from '../src/controllers/admin.controller.js';

const cfg = loadPilotConfig(path.join(__dirname, '..', 'prisma', 'pilot_config.json'));

const seeded = (): Snapshot => ({
  flags: [],
  controls: { ...cfg.platformControls, bookingsEnabled: true, maintenanceMode: false },
  areas: cfg.pincodes.map((p) => ({ pincode: p.pincode, isEnabled: true, isServiceable: true, isExpressSupported: p.isExpressSupported })),
  services: cfg.services.map((s) => ({ title: s.title, basePricePaise: s.basePricePaise, isActive: true })),
  coupon: { valuePaise: cfg.coupon.valuePaise, status: 'ACTIVE' },
  arrivalRadiusMeters: cfg.businessRules.arrivalRadiusMeters,
  adminCount: 1,
});

const failed = (db: Snapshot) => evaluatePilot(cfg, db, KNOWN_FLAG_KEYS).filter((c) => !c.ok);

describe('pilot_check', () => {
  it('passes a correctly seeded database', () => {
    expect(failed(seeded())).toEqual([]);
  });

  it('fails when a switch is in the wrong position', () => {
    const db = seeded();
    db.flags = [{ key: 'admin_module_loyalty', enabled: true }, { key: 'new_bookings_enabled', enabled: false }];
    db.controls!.maintenanceMode = true;
    const [flags] = failed(db);
    expect(flags.name).toBe('flags');
    expect(flags.detail).toMatch(/admin_module_loyalty is ON/);
    expect(flags.detail).toMatch(/new_bookings_enabled is OFF/);
    expect(flags.detail).toMatch(/maintenance mode is ON/);
  });

  it('fails when seeded data differs from the config file', () => {
    const db = seeded();
    db.controls!.cashInHandRiskLimitPaise = 1n;
    db.areas.pop();
    db.services[0].basePricePaise += 100n;
    db.coupon = null;
    db.adminCount = 0;
    expect(failed(db).map((c) => c.name)).toEqual([
      'seed: fees and limits', 'seed: pincodes', 'seed: services', 'seed: coupon', 'seed: admin account',
    ]);
  });

  it('fails an unseeded database', () => {
    const empty: Snapshot = { flags: [], controls: null, areas: [], services: [], coupon: null, arrivalRadiusMeters: null, adminCount: 0 };
    expect(failed(empty).length).toBe(5);
  });
});
