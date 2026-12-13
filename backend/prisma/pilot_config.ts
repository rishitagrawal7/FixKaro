// Loads and checks the Gwalior pilot settings from one JSON file (prisma/pilot_config.json).
// There are no built-in fallbacks: a missing or wrong value stops the seed instead of
// silently seeding a placeholder.
import fs from 'node:fs';

export interface PilotConfig {
  city: { name: string; state: string; isEnabled: boolean };
  pincodes: { pincode: string; areaName: string; isExpressSupported: boolean }[];
  categories: { name: string; slug: string; description: string; sortOrder: number }[];
  services: { categorySlug: string; title: string; basePricePaise: bigint; durationMinutes: number }[];
  coupon: {
    code: string; title: string; description: string; type: 'FLAT' | 'PERCENT';
    valuePaise: number; maxDiscountPaise: number; minOrderPaise: number; perUserLimit: number; firstOrderOnly: boolean;
  };
  platformControls: {
    commissionPercent: number; platformFeePaise: bigint; expressFeePaise: bigint; cancellationFeePaise: bigint;
    cashInHandRiskLimitPaise: bigint; refundApprovalLimitPaise: bigint;
  };
  businessRules: {
    arrivalRadiusMeters: number; poorGpsAccuracyThresholdMeters: number; travelAllowancePerKmPaise: number;
    minimumPayoutPaise: number; maxDailyPayoutsPerWorker: number;
  };
}

const isInt = (v: unknown, min = 0) => Number.isInteger(v) && (v as number) >= min;

/** Returns every problem found; an empty list means the config can be seeded. */
export function validatePilotConfig(raw: any): string[] {
  const errors: string[] = [];
  const need = (ok: boolean, msg: string) => { if (!ok) errors.push(msg); };
  if (!raw || typeof raw !== 'object') return ['config is not a JSON object'];

  need(typeof raw.city?.name === 'string' && raw.city.name.length > 0, 'city.name is required');
  need(typeof raw.city?.state === 'string' && raw.city.state.length > 0, 'city.state is required');

  const pins = Array.isArray(raw.pincodes) ? raw.pincodes : [];
  need(pins.length > 0, 'at least one pincode is required');
  const seenPins = new Set<string>();
  for (const p of pins) {
    need(/^[1-9][0-9]{5}$/.test(String(p?.pincode)), `pincode ${p?.pincode} is not a 6-digit Indian PIN`);
    need(!seenPins.has(p?.pincode), `pincode ${p?.pincode} is listed twice`);
    need(typeof p?.isExpressSupported === 'boolean', `pincode ${p?.pincode}: isExpressSupported must be true or false`);
    seenPins.add(p?.pincode);
  }

  const cats = Array.isArray(raw.categories) ? raw.categories : [];
  need(cats.length > 0, 'at least one category is required');
  const slugs = new Set(cats.map((c: any) => c?.slug));
  const services = Array.isArray(raw.services) ? raw.services : [];
  need(services.length > 0, 'at least one service is required');
  for (const s of services) {
    need(slugs.has(s?.categorySlug), `service "${s?.title}": unknown category ${s?.categorySlug}`);
    need(isInt(s?.basePricePaise, 100), `service "${s?.title}": basePricePaise must be a whole number of paise, at least 100`);
    need(isInt(s?.durationMinutes, 5), `service "${s?.title}": durationMinutes must be at least 5`);
  }

  const c = raw.coupon;
  need(typeof c?.code === 'string' && /^[A-Z0-9]{3,20}$/.test(c.code), 'coupon.code must be 3-20 capital letters or digits');
  need(c?.type === 'FLAT' || c?.type === 'PERCENT', 'coupon.type must be FLAT or PERCENT');
  need(isInt(c?.valuePaise, 1) && isInt(c?.maxDiscountPaise, 1) && isInt(c?.minOrderPaise), 'coupon amounts must be whole paise');
  if (c?.type === 'FLAT') need(c.valuePaise < c.minOrderPaise, 'coupon.valuePaise must be below minOrderPaise');

  const pc = raw.platformControls;
  need(typeof pc?.commissionPercent === 'number' && pc.commissionPercent >= 0 && pc.commissionPercent <= 50,
    'platformControls.commissionPercent must be between 0 and 50');
  for (const k of ['platformFeePaise', 'expressFeePaise', 'cancellationFeePaise', 'cashInHandRiskLimitPaise', 'refundApprovalLimitPaise']) {
    need(isInt(pc?.[k]), `platformControls.${k} must be whole paise`);
  }
  need(isInt(pc?.cashInHandRiskLimitPaise, 10000), 'platformControls.cashInHandRiskLimitPaise must be at least 10000 (Rs 100)');

  const br = raw.businessRules;
  need(isInt(br?.arrivalRadiusMeters, 50) && br.arrivalRadiusMeters <= 2000, 'businessRules.arrivalRadiusMeters must be 50-2000');
  for (const k of ['poorGpsAccuracyThresholdMeters', 'travelAllowancePerKmPaise', 'minimumPayoutPaise']) {
    need(isInt(br?.[k]), `businessRules.${k} must be a whole number`);
  }
  need(isInt(br?.maxDailyPayoutsPerWorker, 1), 'businessRules.maxDailyPayoutsPerWorker must be at least 1');
  return errors;
}

export function loadPilotConfig(configPath: string): PilotConfig {
  if (!fs.existsSync(configPath)) throw new Error(`Pilot config not found: ${configPath}`);
  const raw = JSON.parse(fs.readFileSync(configPath, 'utf8'));
  const errors = validatePilotConfig(raw);
  if (errors.length) throw new Error(`Pilot config has ${errors.length} problem(s):\n- ${errors.join('\n- ')}`);
  const pc = raw.platformControls;
  return {
    city: raw.city,
    pincodes: raw.pincodes,
    categories: raw.categories,
    services: raw.services.map((s: any) => ({ ...s, basePricePaise: BigInt(s.basePricePaise) })),
    coupon: raw.coupon,
    platformControls: {
      commissionPercent: pc.commissionPercent,
      platformFeePaise: BigInt(pc.platformFeePaise),
      expressFeePaise: BigInt(pc.expressFeePaise),
      cancellationFeePaise: BigInt(pc.cancellationFeePaise),
      cashInHandRiskLimitPaise: BigInt(pc.cashInHandRiskLimitPaise),
      refundApprovalLimitPaise: BigInt(pc.refundApprovalLimitPaise),
    },
    businessRules: raw.businessRules,
  };
}
