import { PrismaClient, UserRole, CouponType, CouponStatus } from '@prisma/client';
import dotenv from 'dotenv';
import { hashPassword } from '../src/utils/crypto.js';

dotenv.config();

const isDryRun = process.argv.includes('--dry-run');

const GWALIOR_CITY = {
  name: 'Gwalior',
  state: 'Madhya Pradesh',
  isEnabled: true,
};

const GWALIOR_PINCODES = [
  { pincode: '474001', areaName: 'Lashkar / Phool Bagh', isExpressSupported: true },
  { pincode: '474002', areaName: 'City Centre / Patel Nagar', isExpressSupported: true },
  { pincode: '474003', areaName: 'Morar', isExpressSupported: true },
  { pincode: '474004', areaName: 'Thatipur', isExpressSupported: true },
  { pincode: '474005', areaName: 'Hazira / Birla Nagar', isExpressSupported: false },
  { pincode: '474006', areaName: 'DD Nagar / Maharajpura', isExpressSupported: false },
  { pincode: '474009', areaName: 'Bahodapur', isExpressSupported: false },
  { pincode: '474011', areaName: 'Jhansi Road / University Road', isExpressSupported: true },
];

const PILOT_CATEGORIES = [
  { name: 'AC Service & Repair', slug: 'ac', description: 'Split & window AC service, jet wash, and gas refill.', sortOrder: 1 },
  { name: 'Plumbing Services', slug: 'plumbing', description: 'Tap, pipe, flush tank, and drainage repairs.', sortOrder: 2 },
  { name: 'Electrical Services', slug: 'electrical', description: 'Fan, switchboard, MCB, and wiring repairs.', sortOrder: 3 },
  { name: 'Appliance Repair', slug: 'appliance', description: 'Washing machine, fridge, and RO purifier repair.', sortOrder: 4 },
];

const PILOT_SERVICES = [
  { categorySlug: 'ac', title: 'AC Foam-Jet Service', basePricePaise: 59900n, durationMinutes: 60 },
  { categorySlug: 'ac', title: 'AC Gas Refill & Leak Check', basePricePaise: 249900n, durationMinutes: 90 },
  { categorySlug: 'plumbing', title: 'Tap & Mixer Repair', basePricePaise: 19900n, durationMinutes: 45 },
  { categorySlug: 'plumbing', title: 'Washbasin & Sink Unblocking', basePricePaise: 29900n, durationMinutes: 45 },
  { categorySlug: 'electrical', title: 'Ceiling Fan Installation / Repair', basePricePaise: 24900n, durationMinutes: 45 },
  { categorySlug: 'electrical', title: 'MCB & Switchboard Repair', basePricePaise: 19900n, durationMinutes: 45 },
  { categorySlug: 'appliance', title: 'RO Water Purifier Service', basePricePaise: 44900n, durationMinutes: 60 },
  { categorySlug: 'appliance', title: 'Washing Machine Checkup', basePricePaise: 34900n, durationMinutes: 60 },
];

const PILOT_EXPRESS_FEE_PAISE = 10000n; // ₹100 express fee

const PILOT_COUPON = {
  code: 'GWALIOR50',
  title: 'Gwalior Launch ₹50 Off',
  description: 'Flat ₹50 off on first Gwalior pilot booking above ₹299',
  type: CouponType.FLAT,
  valuePaise: 5000,
  maxDiscountPaise: 5000,
  minOrderPaise: 29900,
  perUserLimit: 1,
  firstOrderOnly: true,
  status: CouponStatus.ACTIVE,
};

async function main() {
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
