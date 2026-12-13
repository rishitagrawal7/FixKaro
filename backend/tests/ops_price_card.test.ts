import { describe, expect, it } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { loadPilotConfig } from '../prisma/pilot_config.js';

const root = path.join(__dirname, '..', '..');
const cfg = loadPilotConfig(path.join(root, 'backend', 'prisma', 'pilot_config.json'));
const card = fs.readFileSync(path.join(root, 'docs', 'ops', 'PRICE_CARD_AND_FAQ.md'), 'utf8');
const rupees = (paise: number) => {
  const value = paise / 100;
  return `₹${value.toLocaleString('en-US', { minimumFractionDigits: Number.isInteger(value) ? 0 : 2, maximumFractionDigits: 2 })}`;
};

describe('Printed price card (docs/ops/PRICE_CARD_AND_FAQ.md)', () => {
  it('matches pilot_config.json, with 18% GST as the database adds it', () => {
    for (const service of cfg.services) {
      const base = Number(service.basePricePaise);
      expect(card).toContain(`| ${service.title} | ${rupees(base)} | ${rupees((base * 18) / 100)} | **${rupees((base * 118) / 100)}** |`);
    }
    for (const area of cfg.pincodes) expect(card).toContain(area.pincode);
    expect(card).toContain(cfg.coupon.code);
    expect(card).toContain(rupees(Number(cfg.platformControls.cancellationFeePaise)));
    expect(card).toContain(rupees(Number(cfg.platformControls.expressFeePaise)));
  });

  it('the GST rate it prints is the one the schema gives seeded services', () => {
    const schema = fs.readFileSync(path.join(root, 'backend', 'prisma', 'schema.prisma'), 'utf8');
    expect(schema).toMatch(/taxRateBasisPoints\s+Int\s+@default\(1800\)/);
  });
});
