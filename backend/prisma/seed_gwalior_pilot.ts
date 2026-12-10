import { PrismaClient, UserRole, CouponType, CouponStatus } from '@prisma/client';
import dotenv from 'dotenv';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { hashPassword } from '../src/utils/crypto.js';
import { assertSafeLocalDevEnvironment } from '../src/utils/dev-db-guard.js';

dotenv.config();

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const isDryRun = process.argv.includes('--dry-run');

// PILOT PLACEHOLDERS — overridable via backend/prisma/pilot_config.json without editing code
const DEFAULT_PILOT_CONFIG = {
  city: { name: 'Gwalior', state: 'Madhya Pradesh', isEnabled: true },
  expressFeePaise: 10000,
  pincodes: [
    { pincode: '474001', areaName: 'Lashkar / Phool Bagh', isExpressSupported: true },
    { pincode: '474002', areaName: 'City Centre / Patel Nagar', isExpressSupported: true },
    { pincode: '474003', areaName: 'Morar', isExpressSupported: true },
    { pincode: '474004', areaName: 'Thatipur', isExpressSupported: true },
    { pincode: '474005', areaName: 'Hazira / Birla Nagar', isExpressSupported: false },
    { pincode: '474006', areaName: 'DD Nagar / Maharajpura', isExpressSupported: false },
    { pincode: '474009', areaName: 'Bahodapur', isExpressSupported: false },
    { pincode: '474011', areaName: 'Jhansi Road / University Road', isExpressSupported: true },
  ],
  categories: [
    { name: 'AC Service & Repair', slug: 'ac', description: 'Split & window AC service, jet wash, and gas refill.', sortOrder: 1 },
    { name: 'Plumbing Services', slug: 'plumbing', description: 'Tap, pipe, flush tank, and drainage repairs.', sortOrder: 2 },
    { name: 'Electrical Services', slug: 'electrical', description: 'Fan, switchboard, MCB, and wiring repairs.', sortOrder: 3 },
    { name: 'Appliance Repair', slug: 'appliance', description: 'Washing machine, fridge, and RO purifier repair.', sortOrder: 4 },
  ],
  services: [
    { categorySlug: 'ac', title: 'AC Foam-Jet Service', basePricePaise: 59900, durationMinutes: 60 },
    { categorySlug: 'ac', title: 'AC Gas Refill & Leak Check', basePricePaise: 249900, durationMinutes: 90 },
    { categorySlug: 'plumbing', title: 'Tap & Mixer Repair', basePricePaise: 19900, durationMinutes: 45 },
    { categorySlug: 'plumbing', title: 'Washbasin & Sink Unblocking', basePricePaise: 29900, durationMinutes: 45 },
    { categorySlug: 'electrical', title: 'Ceiling Fan Installation / Repair', basePricePaise: 24900, durationMinutes: 45 },
    { categorySlug: 'electrical', title: 'MCB & Switchboard Repair', basePricePaise: 19900, durationMinutes: 45 },
    { categorySlug: 'appliance', title: 'RO Water Purifier Service', basePricePaise: 44900, durationMinutes: 60 },
    { categorySlug: 'appliance', title: 'Washing Machine Checkup', basePricePaise: 34900, durationMinutes: 60 },
  ],
  coupon: {
    code: 'GWALIOR50',
    title: 'Gwalior Launch ₹50 Off',
    description: 'Flat ₹50 off on first Gwalior pilot booking above ₹299',
    type: 'FLAT',
    valuePaise: 5000,
    maxDiscountPaise: 5000,
    minOrderPaise: 29900,
    perUserLimit: 1,
    firstOrderOnly: true,
  },
};

function loadPilotConfig() {
  const configPath = process.env.PILOT_CONFIG_PATH || path.join(__dirname, 'pilot_config.json');
  if (fs.existsSync(configPath)) {
    const raw = JSON.parse(fs.readFileSync(configPath, 'utf8'));
    return {
      city: raw.city ?? DEFAULT_PILOT_CONFIG.city,
      expressFeePaise: BigInt(raw.expressFeePaise ?? DEFAULT_PILOT_CONFIG.expressFeePaise),
      pincodes: raw.pincodes ?? DEFAULT_PILOT_CONFIG.pincodes,
      categories: raw.categories ?? DEFAULT_PILOT_CONFIG.categories,
      services: (raw.services ?? DEFAULT_PILOT_CONFIG.services).map((s: any) => ({
        ...s,
        basePricePaise: BigInt(s.basePricePaise),
      })),
      coupon: raw.coupon ?? DEFAULT_PILOT_CONFIG.coupon,
      configSource: configPath,
    };
  }
  return {
    ...DEFAULT_PILOT_CONFIG,
    expressFeePaise: BigInt(DEFAULT_PILOT_CONFIG.expressFeePaise),
    services: DEFAULT_PILOT_CONFIG.services.map(s => ({ ...s, basePricePaise: BigInt(s.basePricePaise) })),
    configSource: 'built-in defaults',
  };
}

const cfg = loadPilotConfig();
const GWALIOR_CITY = cfg.city;
const GWALIOR_PINCODES = cfg.pincodes;
const PILOT_CATEGORIES = cfg.categories;
const PILOT_SERVICES = cfg.services;
const PILOT_EXPRESS_FEE_PAISE = cfg.expressFeePaise;
const PILOT_COUPON = {
  ...cfg.coupon,
  type: cfg.coupon.type === 'PERCENT' ? CouponType.PERCENT : CouponType.FLAT,
  status: CouponStatus.ACTIVE,
};

async function main() {
  if (!isDryRun) {
    assertSafeLocalDevEnvironment({
      allowedDbNames: ['fixkaro_test_b', 'fixkaro_test', 'fixkaro_ci', 'fixkaro_test_admin', 'fixkaro_test_load'],
    });
  }
  const adminPhone = process.env.PILOT_ADMIN_PHONE?.trim();
  const adminEmail = process.env.PILOT_ADMIN_EMAIL?.trim();
  const adminPassword = process.env.PILOT_ADMIN_PASSWORD?.trim();

  if (!isDryRun && (!adminPhone || !adminPassword || adminPassword.length < 10)) {
    throw new Error(
      'PILOT_ADMIN_PHONE and PILOT_ADMIN_PASSWORD (min 10 chars) env vars are required (no hardcoded passwords).'
    );
  }

  console.log(`=== FixKaro Gwalior Pilot Seed (${isDryRun ? 'DRY RUN — NO DB WRITES' : 'LIVE LOCAL WRITE'}) ===`);
  console.log(`City: ${GWALIOR_CITY.name}, ${GWALIOR_CITY.state}`);
  console.log(`Pincodes (${GWALIOR_PINCODES.length}): ${GWALIOR_PINCODES.map(p => `${p.pincode}${p.isExpressSupported ? '[express]' : ''}`).join(', ')}`);
  console.log(`Express Fee: ${Number(PILOT_EXPRESS_FEE_PAISE) / 100} INR (${PILOT_EXPRESS_FEE_PAISE} paise)`);
  console.log(`Categories (${PILOT_CATEGORIES.length}): ${PILOT_CATEGORIES.map(c => c.slug).join(', ')}`);
  console.log(`Services (${PILOT_SERVICES.length}, unique on categoryId+title):`);
  for (const s of PILOT_SERVICES) {
    console.log(`  - [${s.categorySlug}] ${s.title}: ₹${Number(s.basePricePaise) / 100} (${s.durationMinutes}m)`);
  }
  console.log(`Coupon: ${PILOT_COUPON.code} (FLAT ₹${PILOT_COUPON.valuePaise / 100}, minOrder ₹${PILOT_COUPON.minOrderPaise / 100})`);
  console.log(`Admin Account (from env): phone=${adminPhone || '<unset: set PILOT_ADMIN_PHONE>'}, email=${adminEmail || '<unset>'}, password=${adminPassword ? '***SET***' : '<unset: set PILOT_ADMIN_PASSWORD>'}`);

  if (isDryRun) {
    console.log('Dry-run complete. Zero database mutations performed.');
    return;
  }

  const prisma = new PrismaClient();
  try {
    // 1. City & Service Areas (474xxx)
    const city = await prisma.serviceCity.upsert({
      where: { name: GWALIOR_CITY.name },
      update: { state: GWALIOR_CITY.state, isEnabled: true },
      create: GWALIOR_CITY,
    });

    for (const area of GWALIOR_PINCODES) {
      await prisma.serviceArea.upsert({
        where: { pincode: area.pincode },
        update: {
          cityId: city.id,
          cityName: GWALIOR_CITY.name,
          areaName: area.areaName,
          isEnabled: true,
          isServiceable: true,
          isExpressSupported: area.isExpressSupported,
        },
        create: {
          cityId: city.id,
          cityName: GWALIOR_CITY.name,
          pincode: area.pincode,
          areaName: area.areaName,
          isEnabled: true,
          isServiceable: true,
          isExpressSupported: area.isExpressSupported,
        },
      });
    }

    // 2. Express Fee in PlatformControlConfig
    const existingConfig = await prisma.platformControlConfig.findFirst({ orderBy: { version: 'desc' } });
    if (existingConfig) {
      await prisma.platformControlConfig.update({
        where: { id: existingConfig.id },
        data: { expressFeeEnabled: true, expressFeePaise: PILOT_EXPRESS_FEE_PAISE },
      });
    } else {
      await prisma.platformControlConfig.create({
        data: { expressFeeEnabled: true, expressFeePaise: PILOT_EXPRESS_FEE_PAISE, updatedBy: 'seed_gwalior_pilot' },
      });
    }

    // 3. Categories & Services (idempotent via unique categoryId+title)
    const categoryIdBySlug = new Map<string, string>();
    for (const cat of PILOT_CATEGORIES) {
      const saved = await prisma.serviceCategory.upsert({
        where: { slug: cat.slug },
        update: { name: cat.name, description: cat.description, sortOrder: cat.sortOrder, isActive: true },
        create: { ...cat, isActive: true },
      });
      categoryIdBySlug.set(cat.slug, saved.id);
    }

    for (const srv of PILOT_SERVICES) {
      const categoryId = categoryIdBySlug.get(srv.categorySlug)!;
      await prisma.service.upsert({
        where: { categoryId_title: { categoryId, title: srv.title } },
        update: {
          basePricePaise: srv.basePricePaise,
          durationMinutes: srv.durationMinutes,
          isActive: true,
          isArchived: false,
        },
        create: {
          categoryId,
          title: srv.title,
          basePricePaise: srv.basePricePaise,
          durationMinutes: srv.durationMinutes,
          isActive: true,
        },
      });
    }

    // 4. Test Coupon
    await prisma.coupon.upsert({
      where: { code: PILOT_COUPON.code },
      update: {
        title: PILOT_COUPON.title,
        description: PILOT_COUPON.description,
        valuePaise: PILOT_COUPON.valuePaise,
        maxDiscountPaise: PILOT_COUPON.maxDiscountPaise,
        minOrderPaise: PILOT_COUPON.minOrderPaise,
        status: CouponStatus.ACTIVE,
      },
      create: PILOT_COUPON,
    });

    // 5. Admin Account from env vars
    const passwordHash = hashPassword(adminPassword!);
    const adminUser = await prisma.user.upsert({
      where: { phone: adminPhone! },
      update: {
        role: UserRole.ADMIN,
        isActive: true,
        ...(adminEmail ? { email: adminEmail } : {}),
      },
      create: {
        phone: adminPhone!,
        email: adminEmail || null,
        role: UserRole.ADMIN,
        isActive: true,
      },
    });

    await prisma.adminUser.upsert({
      where: { userId: adminUser.id },
      update: {
        passwordHash,
        passwordResetRequired: false,
        failedLoginAttempts: 0,
        lockedUntil: null,
      },
      create: {
        userId: adminUser.id,
        fullName: 'Gwalior Pilot Admin',
        department: 'Operations',
        passwordHash,
        passwordResetRequired: false,
      },
    });

    console.log('Gwalior pilot seed applied successfully (idempotent).');
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error('Seed failed:', err.message);
  process.exit(1);
});
