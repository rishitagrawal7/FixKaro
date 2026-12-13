import { PrismaClient, UserRole, CouponType, CouponStatus } from '@prisma/client';
import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { hashPassword } from '../src/utils/crypto.js';
import { assertSafeLocalDevEnvironment } from '../src/utils/dev-db-guard.js';
import { setBusinessRulesPrismaClient, updateBusinessConfig, getBusinessConfig } from '../src/config/businessRules.config.js';
import { loadPilotConfig } from './pilot_config.js';

dotenv.config();

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const isDryRun = process.argv.includes('--dry-run');

// Every pilot value comes from one file: prisma/pilot_config.json (PILOT_CONFIG_PATH overrides the path).
// Confirm values in docs/PILOT_CONFIRM_SHEET.md before seeding.
const configPath = process.env.PILOT_CONFIG_PATH || path.join(__dirname, 'pilot_config.json');
const cfg = loadPilotConfig(configPath);
const GWALIOR_CITY = cfg.city;
const GWALIOR_PINCODES = cfg.pincodes;
const PILOT_CATEGORIES = cfg.categories;
const PILOT_SERVICES = cfg.services;
const PILOT_CONTROLS = cfg.platformControls;
const PILOT_EXPRESS_FEE_PAISE = PILOT_CONTROLS.expressFeePaise;
const PILOT_RULES = cfg.businessRules;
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
  console.log(`Config: ${configPath}`);
  console.log(`Express Fee: ${Number(PILOT_EXPRESS_FEE_PAISE) / 100} INR (${PILOT_EXPRESS_FEE_PAISE} paise)`);
  console.log(`Commission ${PILOT_CONTROLS.commissionPercent}% (worker share ${100 - PILOT_CONTROLS.commissionPercent}%), platform fee ₹${Number(PILOT_CONTROLS.platformFeePaise) / 100}, cancellation fee ₹${Number(PILOT_CONTROLS.cancellationFeePaise) / 100}, cash-in-hand limit ₹${Number(PILOT_CONTROLS.cashInHandRiskLimitPaise) / 100}`);
  console.log(`Arrival radius ${PILOT_RULES.arrivalRadiusMeters} m, minimum payout ₹${PILOT_RULES.minimumPayoutPaise / 100}`);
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

    // 2. Fees, commission and cash limit in PlatformControlConfig
    const controlData = {
      commissionPercent: PILOT_CONTROLS.commissionPercent,
      platformFeePaise: PILOT_CONTROLS.platformFeePaise,
      expressFeePaise: PILOT_CONTROLS.expressFeePaise,
      cancellationFeePaise: PILOT_CONTROLS.cancellationFeePaise,
      cashInHandRiskLimitPaise: PILOT_CONTROLS.cashInHandRiskLimitPaise,
      refundApprovalLimitPaise: PILOT_CONTROLS.refundApprovalLimitPaise,
    };
    const existingConfig = await prisma.platformControlConfig.findFirst({ orderBy: { version: 'desc' } });
    if (existingConfig) {
      await prisma.platformControlConfig.update({
        where: { id: existingConfig.id },
        data: { expressFeeEnabled: true, ...controlData, updatedBy: 'seed_gwalior_pilot' },
      });
    } else {
      await prisma.platformControlConfig.create({
        data: { expressFeeEnabled: true, ...controlData, updatedBy: 'seed_gwalior_pilot' },
      });
    }

    // 2b. Business rules (arrival radius, payouts, worker commission shown in the worker app)
    setBusinessRulesPrismaClient(prisma);
    const rules = await updateBusinessConfig(
      { ...PILOT_RULES, workerCommissionPercent: PILOT_CONTROLS.commissionPercent },
      'seed_gwalior_pilot',
    );
    if (!rules.success) throw new Error(`Business rules rejected: ${(rules.errors ?? []).join('; ')}`);
    const saved = await getBusinessConfig();
    if (saved.arrivalRadiusMeters !== PILOT_RULES.arrivalRadiusMeters) throw new Error('Business rules were not saved');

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
