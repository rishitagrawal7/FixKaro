import {
  PrismaClient,
  UserRole,
  VerificationStatus,
  BookingStatus,
  KycDocumentType,
  KycStatus,
} from '@prisma/client';
import dotenv from 'dotenv';
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

dotenv.config();

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const DEMO_ADMIN = {
  phone: '+919999000001',
  email: 'admin@fixkaro.local',
  password: process.env.DEMO_ADMIN_PASSWORD || 'DemoAdmin#2026',
};

const DEMO_WORKER = {
  phone: '+919999000002',
  fullName: 'Ramesh Sharma',
  city: 'Gwalior',
  pincode: '474001',
};

const DEMO_CUSTOMERS = [
  {
    phone: '+919999000003',
    fullName: 'Priya Verma',
    referralCode: 'DEMO_PRIYA_01',
    address: {
      label: 'HOME',
      houseFlat: '14-B, Shinde Ki Chhawani',
      streetArea: 'Phool Bagh, Lashkar',
      landmark: 'Near Moti Mahal',
      city: 'Gwalior',
      state: 'Madhya Pradesh',
      pincode: '474001',
      latitude: 26.2124,
      longitude: 78.1772,
    },
  },
  {
    phone: '+919999000004',
    fullName: 'Amit Gupta',
    referralCode: 'DEMO_AMIT_02',
    address: {
      label: 'HOME',
      houseFlat: '204, Patel Nagar',
      streetArea: 'City Centre',
      landmark: 'Near DB Mall',
      city: 'Gwalior',
      state: 'Madhya Pradesh',
      pincode: '474002',
      latitude: 26.2089,
      longitude: 78.1986,
    },
  },
];

function assertSafeLocalDb() {
  if (process.env.NODE_ENV === 'production') {
    throw new Error('SAFETY GUARD: seed_demo.ts cannot run in production mode.');
  }
  const dbUrl = process.env.DATABASE_URL || '';
  const parsed = new URL(dbUrl.replace(/^postgresql:\/\//i, 'http://'));
  const dbName = parsed.pathname.replace(/^\//, '').split('?')[0].toLowerCase();
  if (dbName !== 'fixkaro_test_b') {
    throw new Error(
      `SAFETY GUARD: Refusing to seed DB "${dbName}". Demo seed is restricted to local dev DB "fixkaro_test_b".`
    );
  }
}

async function main() {
  assertSafeLocalDb();

  // 1. Run idempotent Gwalior pilot seed first (cities, pincodes, categories, services, coupon, admin)
  const pilotSeedPath = path.join(__dirname, 'seed_gwalior_pilot.ts');
  const tsxBin = path.resolve(__dirname, '../node_modules/tsx/dist/cli.mjs');
  execFileSync(process.execPath, [tsxBin, pilotSeedPath], {
    stdio: 'inherit',
    env: {
      ...process.env,
      PILOT_ADMIN_PHONE: DEMO_ADMIN.phone,
      PILOT_ADMIN_EMAIL: DEMO_ADMIN.email,
      PILOT_ADMIN_PASSWORD: DEMO_ADMIN.password,
    },
  });

  const prisma = new PrismaClient();
  try {
    // 2. Approved, KYC-verified, online-ready Worker with Gwalior service areas
    const workerUser = await prisma.user.upsert({
      where: { phone: DEMO_WORKER.phone },
      update: { role: UserRole.WORKER, isActive: true },
      create: { phone: DEMO_WORKER.phone, role: UserRole.WORKER, isActive: true },
    });

    const workerProfile = await prisma.workerProfile.upsert({
      where: { userId: workerUser.id },
      update: {
        fullName: DEMO_WORKER.fullName,
        city: DEMO_WORKER.city,
        pincode: DEMO_WORKER.pincode,
        selectedServices: ['ac', 'plumbing', 'electrical'],
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true,
        accountStatus: 'ACTIVE',
        currentLat: 26.2183,
        currentLng: 78.1828,
        ratingAvg: 4.85,
        totalJobs: 24,
        tier: 'GOLD',
        headline: 'Senior AC & Plumbing Technician',
        yearsExperience: 6,
        languages: ['Hindi', 'English'],
        skillTags: ['Split AC', 'Tap & Pipe', 'Wiring & MCB'],
        isTestAccount: true,
      },
      create: {
        userId: workerUser.id,
        fullName: DEMO_WORKER.fullName,
        city: DEMO_WORKER.city,
        pincode: DEMO_WORKER.pincode,
        selectedServices: ['ac', 'plumbing', 'electrical'],
        verificationStatus: VerificationStatus.VERIFIED,
        isOnline: true,
        accountStatus: 'ACTIVE',
        currentLat: 26.2183,
        currentLng: 78.1828,
        ratingAvg: 4.85,
        totalJobs: 24,
        tier: 'GOLD',
        headline: 'Senior AC & Plumbing Technician',
        yearsExperience: 6,
        languages: ['Hindi', 'English'],
        skillTags: ['Split AC', 'Tap & Pipe', 'Wiring & MCB'],
        isTestAccount: true,
      },
    });

    const workerAreas = [
      { pincode: '474001', areaName: 'Lashkar / Phool Bagh' },
      { pincode: '474002', areaName: 'City Centre / Patel Nagar' },
      { pincode: '474003', areaName: 'Morar' },
      { pincode: '474004', areaName: 'Thatipur' },
    ];
    for (const area of workerAreas) {
      await prisma.workerServiceAreaRecord.upsert({
        where: { workerId_pincode: { workerId: workerUser.id, pincode: area.pincode } },
        update: { city: 'Gwalior', areaName: area.areaName, isActive: true },
        create: {
          workerId: workerUser.id,
          city: 'Gwalior',
          areaName: area.areaName,
          pincode: area.pincode,
          isActive: true,
        },
      });
    }

    const existingKyc = await prisma.workerKycDocument.findFirst({
      where: { workerId: workerUser.id, documentType: KycDocumentType.AADHAAR },
    });
    if (existingKyc) {
      await prisma.workerKycDocument.update({
        where: { id: existingKyc.id },
        data: { status: KycStatus.APPROVED, reviewedAt: new Date() },
      });
    } else {
      await prisma.workerKycDocument.create({
        data: {
          workerId: workerUser.id,
          documentType: KycDocumentType.AADHAAR,
          documentNumber: 'DEMO-AADHAAR-0001',
          documentUrl: 'https://example.invalid/demo-kyc-aadhaar.png',
          status: KycStatus.APPROVED,
          reviewedAt: new Date(),
        },
      });
    }

    // 3. Two Customers with Gwalior addresses
    const customerRecords: Array<{
      profileId: string;
      addressId: string;
      phone: string;
    }> = [];

    for (const c of DEMO_CUSTOMERS) {
      const custUser = await prisma.user.upsert({
        where: { phone: c.phone },
        update: { role: UserRole.CUSTOMER, isActive: true },
        create: { phone: c.phone, role: UserRole.CUSTOMER, isActive: true },
      });

      const custProfile = await prisma.customerProfile.upsert({
        where: { userId: custUser.id },
        update: {
          fullName: c.fullName,
          isBlocked: false,
          isTestAccount: true,
        },
        create: {
          userId: custUser.id,
          fullName: c.fullName,
          referralCode: c.referralCode,
          isBlocked: false,
          isTestAccount: true,
        },
      });

      let addr = await prisma.address.findFirst({
        where: { customerId: custProfile.id, pincode: c.address.pincode, isArchived: false },
      });
      if (!addr) {
        addr = await prisma.address.create({
          data: {
            customerId: custProfile.id,
            ...c.address,
            isDefault: true,
          },
        });
      }
      if (custProfile.defaultAddressId !== addr.id) {
        await prisma.customerProfile.update({
          where: { id: custProfile.id },
          data: { defaultAddressId: addr.id },
        });
      }

      customerRecords.push({
        profileId: custProfile.id,
        addressId: addr.id,
        phone: c.phone,
      });
    }

    // 4. Sample Bookings across different statuses
    const services = await prisma.service.findMany({
      where: { isActive: true, isArchived: false },
      take: 4,
      orderBy: { title: 'asc' },
    });

    if (services.length > 0) {
      const now = Date.now();
      const hour = 60 * 60 * 1000;
      const sampleBookings = [
        {
          ref: 'FK-DEMO-1001',
          customerIdx: 0,
          status: BookingStatus.CONFIRMED,
          workerId: null as string | null,
          startOffsetMs: 2 * hour,
          service: services[0],
        },
        {
          ref: 'FK-DEMO-1002',
          customerIdx: 0,
          status: BookingStatus.ASSIGNED,
          workerId: workerProfile.id,
          startOffsetMs: 4 * hour,
          service: services[1 % services.length],
        },
        {
          ref: 'FK-DEMO-1003',
          customerIdx: 1,
          status: BookingStatus.WORK_IN_PROGRESS,
          workerId: workerProfile.id,
          startOffsetMs: -1 * hour,
          service: services[2 % services.length],
        },
        {
          ref: 'FK-DEMO-1004',
          customerIdx: 1,
          status: BookingStatus.COMPLETED,
          workerId: workerProfile.id,
          startOffsetMs: -24 * hour,
          service: services[3 % services.length],
        },
      ];

      for (const b of sampleBookings) {
        const cust = customerRecords[b.customerIdx];
        const start = new Date(now + b.startOffsetMs);
        const end = new Date(start.getTime() + b.service.durationMinutes * 60 * 1000);
        const subtotal = b.service.basePricePaise;
        const platformFee = BigInt(4900);
        const total = subtotal + platformFee;

        const existing = await prisma.booking.findUnique({
          where: { bookingReference: b.ref },
        });

        if (existing) {
          await prisma.booking.update({
            where: { id: existing.id },
            data: {
              status: b.status,
              workerId: b.workerId,
              scheduledStartTime: start,
              scheduledEndTime: end,
              isTestBooking: true,
            },
          });
        } else {
          await prisma.booking.create({
            data: {
              bookingReference: b.ref,
              customerId: cust.profileId,
              addressId: cust.addressId,
              status: b.status,
              workerId: b.workerId,
              scheduledStartTime: start,
              scheduledEndTime: end,
              subtotalPaise: subtotal,
              platformFeePaise: platformFee,
              totalPaise: total,
              isTestBooking: true,
              bookingItems: {
                create: [
                  {
                    serviceId: b.service.id,
                    unitPricePaise: subtotal,
                    quantity: 1,
                  },
                ],
              },
            },
          });
        }
      }
    }

    // 5. Clear stale OTP / rate-limit rows for demo phones so login works immediately
    const demoPhones = [DEMO_ADMIN.phone, DEMO_WORKER.phone, ...DEMO_CUSTOMERS.map((c) => c.phone)];
    await prisma.otpVerification.deleteMany({
      where: { phone: { in: demoPhones } },
    });
    await prisma.rateLimitRecord.deleteMany({
      where: {
        OR: demoPhones.map((p) => ({ key: { contains: p } })),
      },
    });

    console.log('Demo seed complete (1 admin, 1 approved worker, 2 customers, 4 sample bookings).');
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error('Demo seed failed:', err.message);
  process.exit(1);
});
