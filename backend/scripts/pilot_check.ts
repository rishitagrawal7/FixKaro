// Read-only pilot readiness check: health, flags and seeded data against prisma/pilot_config.json.
// Run through scripts/dev/pilot_check.ps1 (which also checks migrations).
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import { PrismaClient } from '@prisma/client';
import { loadPilotConfig, type PilotConfig } from '../prisma/pilot_config.js';
import { KNOWN_FLAG_KEYS } from '../src/controllers/admin.controller.js';

export interface Check { name: string; ok: boolean; detail: string }

export interface Snapshot {
  flags: { key: string; enabled: boolean }[];
  controls: Record<string, any> | null;
  areas: { pincode: string; isEnabled: boolean; isServiceable: boolean; isExpressSupported: boolean }[];
  services: { title: string; basePricePaise: bigint; isActive: boolean }[];
  coupon: { valuePaise: number; status: string } | null;
  arrivalRadiusMeters: number | null;
  adminCount: number;
}

const check = (name: string, problems: string[], good: string): Check => ({
  name,
  ok: problems.length === 0,
  detail: problems.length === 0 ? good : problems.slice(0, 6).join('; '),
});

/** Pure comparison, so it can be tested without a database. */
export function evaluatePilot(cfg: PilotConfig, db: Snapshot, defaults: { key: string; defaultEnabled: boolean }[]): Check[] {
  const stored = new Map(db.flags.map((f) => [f.key, f.enabled]));
  const flagProblems = defaults.flatMap(({ key, defaultEnabled }) => {
    const enabled = stored.get(key) ?? defaultEnabled;
    const mustBeOff = key.startsWith('admin_module_') || key.startsWith('emergency_') || key === 'maintenance_mode' || key === 'payment_youpi_enabled';
    if (mustBeOff) return enabled ? [`${key} is ON`] : [];
    return key === 'new_bookings_enabled' && !enabled ? ['new_bookings_enabled is OFF'] : [];
  });

  const c = db.controls;
  if (c?.maintenanceMode) flagProblems.push('maintenance mode is ON');
  if (c && c.bookingsEnabled === false) flagProblems.push('bookings are switched OFF');

  const controlProblems = !c
    ? ['no platform settings row: run the pilot seed']
    : Object.entries(cfg.platformControls)
        .filter(([key, want]) => String(c[key]) !== String(want))
        .map(([key, want]) => `${key} is ${c[key]}, config says ${want}`);
  if (db.arrivalRadiusMeters !== cfg.businessRules.arrivalRadiusMeters) {
    controlProblems.push(`arrival radius is ${db.arrivalRadiusMeters ?? 'not saved'}, config says ${cfg.businessRules.arrivalRadiusMeters}`);
  }

  const areas = new Map(db.areas.map((a) => [a.pincode, a]));
  const areaProblems = cfg.pincodes.flatMap((p) => {
    const a = areas.get(p.pincode);
    if (!a || !a.isEnabled || !a.isServiceable) return [`${p.pincode} is not serviceable`];
    return a.isExpressSupported !== p.isExpressSupported ? [`${p.pincode} express setting differs`] : [];
  });

  const serviceProblems = cfg.services.flatMap((s) => {
    const rows = db.services.filter((r) => r.title === s.title && r.isActive);
    if (!rows.length) return [`"${s.title}" is missing or inactive`];
    return rows.some((r) => r.basePricePaise === s.basePricePaise) ? [] : [`"${s.title}" price differs`];
  });

  const couponProblems = !db.coupon || db.coupon.status !== 'ACTIVE'
    ? [`${cfg.coupon.code} is missing or not active`]
    : db.coupon.valuePaise !== cfg.coupon.valuePaise ? [`${cfg.coupon.code} value differs`] : [];

  return [
    check('flags', flagProblems, 'non-pilot and emergency switches are OFF, bookings are ON'),
    check('seed: fees and limits', controlProblems, 'match pilot_config.json'),
    check('seed: pincodes', areaProblems, `${cfg.pincodes.length} serviceable`),
    check('seed: services', serviceProblems, `${cfg.services.length} active at config prices`),
    check('seed: coupon', couponProblems, `${cfg.coupon.code} active`),
    check('seed: admin account', db.adminCount > 0 ? [] : ['no active admin user'], `${db.adminCount} active`),
  ];
}

async function snapshot(prisma: PrismaClient, cfg: PilotConfig): Promise<Snapshot> {
  const rules = await prisma.featureFlag.findUnique({ where: { key: 'business_config_settings' } });
  return {
    flags: await prisma.featureFlag.findMany({ select: { key: true, enabled: true } }),
    controls: await prisma.platformControlConfig.findFirst({ orderBy: { version: 'desc' } }),
    areas: await prisma.serviceArea.findMany({ where: { pincode: { in: cfg.pincodes.map((p) => p.pincode) } } }),
    services: await prisma.service.findMany({
      where: { title: { in: cfg.services.map((s) => s.title) } },
      select: { title: true, basePricePaise: true, isActive: true },
    }),
    coupon: await prisma.coupon.findUnique({ where: { code: cfg.coupon.code }, select: { valuePaise: true, status: true } }) as Snapshot['coupon'],
    arrivalRadiusMeters: (rules?.metadata as { arrivalRadiusMeters?: number } | null)?.arrivalRadiusMeters ?? null,
    adminCount: await prisma.user.count({ where: { role: 'ADMIN', isActive: true } }),
  };
}

async function main(): Promise<void> {
  dotenv.config();
  const here = path.dirname(fileURLToPath(import.meta.url));
  const baseUrl = (process.env.PILOT_CHECK_URL || 'http://localhost:3000').replace(/\/$/, '');
  const results: Check[] = [];

  for (const route of ['/health', '/ready']) {
    let status = 'no answer (is the backend running?)';
    try {
      const res = await fetch(`${baseUrl}${route}`, { signal: AbortSignal.timeout(10000) });
      status = `HTTP ${res.status}`;
    } catch { /* keep "no answer" */ }
    results.push({ name: `health ${route}`, ok: status === 'HTTP 200', detail: status });
  }

  const prisma = new PrismaClient();
  try {
    const cfg = loadPilotConfig(process.env.PILOT_CONFIG_PATH || path.join(here, '..', 'prisma', 'pilot_config.json'));
    results.push(...evaluatePilot(cfg, await snapshot(prisma, cfg), KNOWN_FLAG_KEYS));
  } catch (err) {
    results.push({ name: 'database', ok: false, detail: String((err as Error).message).split('\n').filter(Boolean).pop() ?? 'error' });
  } finally {
    await prisma.$disconnect();
  }

  for (const r of results) console.log(`${r.ok ? 'PASS' : 'FAIL'}  ${r.name} - ${r.detail}`);
  process.exit(results.every((r) => r.ok) ? 0 : 1);
}

if (process.argv[1] && process.argv[1].endsWith('pilot_check.ts')) void main();
