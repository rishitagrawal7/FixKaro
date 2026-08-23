import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  console.log('Seeding FixKaro development data...');

  // 1. Service Categories
  const acCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'ac-service-repair' },
    update: {},
    create: {
      name: 'AC Service & Repair',
      slug: 'ac-service-repair',
      description: 'Expert split & window AC repair, deep foam jet cleaning, and gas leak fixing.',
      iconUrl: 'https://assets.fixkaro.com/icons/ac.png',
      isActive: true
    }
  });

  const plumbingCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'plumbing-services' },
    update: {},
    create: {
      name: 'Plumbing Services',
      slug: 'plumbing-services',
      description: 'Tap repair, pipe leakages, bathroom fitting, and drainage unblocking.',
      iconUrl: 'https://assets.fixkaro.com/icons/plumbing.png',
      isActive: true
    }
  });

  const electricalCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'electrical-services' },
    update: {},
    create: {
      name: 'Electrical Services',
      slug: 'electrical-services',
      description: 'Fan installation, switchboard repair, MCB replacement, and wiring.',
      iconUrl: 'https://assets.fixkaro.com/icons/electrical.png',
      isActive: true
    }
  });

  const cleaningCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'cleaning-services' },
    update: {},
    create: {
      name: 'Cleaning Services',
      slug: 'cleaning-services',
      description: 'Deep house cleaning, kitchen scrubbing, and bathroom sanitization.',
      iconUrl: 'https://assets.fixkaro.com/icons/cleaning.png',
      isActive: true
    }
  });

  const tutorCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'home-tutor' },
    update: {},
    create: {
      name: 'Home Tutor',
      slug: 'home-tutor',
      description: 'Verified 1-on-1 home tutors for K-12 academics and test preparation.',
      iconUrl: 'https://assets.fixkaro.com/icons/tutor.png',
      isActive: true
    }
  });

  // 2. Services (Prices stored as Integer Minor Units - Paise)
  await prisma.service.createMany({
    skipDuplicates: true,
    data: [
      {
        categoryId: acCategory.id,
        title: 'AC Power Saver Foam Jet Service',
        description: 'Deep foam cleaning of indoor & outdoor units for maximum cooling.',
 basePricePaise: BigInt(59900), // ₹599.00
        taxRateBasisPoints: 1800, // 18% GST
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: acCategory.id,
        title: 'AC Gas Check & Top-Up',
        description: 'Refrigerant pressure check and leak inspection.',
        basePricePaise: BigInt(149900), // ₹1,499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },
      {
        categoryId: plumbingCategory.id,
        title: 'Tap & Mixer Leak Repair',
        description: 'Quick repair or washer replacement for leaky taps.',
        basePricePaise: BigInt(19900), // ₹199.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },
      {
        categoryId: electricalCategory.id,
        title: 'Ceiling Fan Installation / Replacement',
        description: 'Safe mounting and wiring connection for ceiling fans.',
        basePricePaise: BigInt(24900), // ₹249.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },
      {
        categoryId: cleaningCategory.id,
        title: 'Deep Home Cleaning',
        description: 'Full kitchen, bathroom, living area scrubbing & sanitization.',
        basePricePaise: BigInt(59900), // ₹599.00
        taxRateBasisPoints: 1800,
        durationMinutes: 90,
        isActive: true
      },
      {
        categoryId: tutorCategory.id,
        title: 'Home Tutor (K-12 & Test Prep)',
        description: 'Verified 1-on-1 home tutors for Maths, Science, English & Competitive Exams.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      }
    ]
  });

  // 3. Serviceable PIN Codes
  await prisma.serviceArea.createMany({
    skipDuplicates: true,
    data: [
      { cityName: 'Delhi', pincode: '110001', isServiceable: true },
      { cityName: 'Delhi', pincode: '110017', isServiceable: true },
      { cityName: 'Bengaluru', pincode: '560001', isServiceable: true },
      { cityName: 'Bengaluru', pincode: '560038', isServiceable: true },
      { cityName: 'Mumbai', pincode: '400001', isServiceable: true }
    ]
  });

  console.log('FixKaro development seed complete!');
}

main()
  .catch((e) => {
    console.error('Seed error:', e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
