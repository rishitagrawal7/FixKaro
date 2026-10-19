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

  const carpentryCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'carpentry-services' },
    update: {},
    create: {
      name: 'Carpentry Services',
      slug: 'carpentry-services',
      description: 'Furniture repair, door locks, hinges, and wooden woodwork installations.',
      iconUrl: 'https://assets.fixkaro.com/icons/carpentry.png',
      isActive: true
    }
  });

  const paintingCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'painting-services' },
    update: {},
    create: {
      name: 'Painting Services',
      slug: 'painting-services',
      description: 'Interior wall painting, damp proofing, waterproofing, and texture finish.',
      iconUrl: 'https://assets.fixkaro.com/icons/painting.png',
      isActive: true
    }
  });

  const pestCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'pest-control' },
    update: {},
    create: {
      name: 'Pest Control Services',
      slug: 'pest-control',
      description: 'Herbal odorless pest control for cockroaches, termites, and bed bugs.',
      iconUrl: 'https://assets.fixkaro.com/icons/pest.png',
      isActive: true
    }
  });

  const applianceCategory = await prisma.serviceCategory.upsert({
    where: { slug: 'appliance-repair' },
    update: {},
    create: {
      name: 'Appliance Repair',
      slug: 'appliance-repair',
      description: 'Diagnostics and repair for refrigerators, washing machines, and microwaves.',
      iconUrl: 'https://assets.fixkaro.com/icons/appliance.png',
      isActive: true
    }
  });

  // 2. Services (Prices stored as Integer Minor Units - Paise)
  await prisma.service.createMany({
    skipDuplicates: true,
    data: [
      // AC Services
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
        categoryId: acCategory.id,
        title: 'AC Service & Tune-up',
        description: 'High-pressure jet cleaning and performance optimization.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: acCategory.id,
        title: 'AC Gas Refill & Leak Fix',
        description: 'Fluorocarbon refrigerant gas top-up, pressure test & copper brazing.',
        basePricePaise: BigInt(149900),
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: acCategory.id,
        title: 'AC Installation & Uninstallation',
        description: 'Mounting outdoor unit with heavy-duty brackets and piping.',
        basePricePaise: BigInt(79900),
        taxRateBasisPoints: 1800,
        durationMinutes: 90,
        isActive: true
      },

      // Plumbing Services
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
        categoryId: plumbingCategory.id,
        title: 'Tap & Pipe Repair',
        description: 'Leak fixes, tap replacement, and pipe sealing.',
        basePricePaise: BigInt(29900), // ₹299.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },
      {
        categoryId: plumbingCategory.id,
        title: 'Toilet & Sanitary Ware Fitting',
        description: 'Western toilet commode, flush cistern repair, washbasin install.',
        basePricePaise: BigInt(34900), // ₹349.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: plumbingCategory.id,
        title: 'Overhead Water Tank Cleaning',
        description: 'Multi-stage antibacterial cleaning & sediment slurry removal.',
        basePricePaise: BigInt(79900), // ₹799.00
        taxRateBasisPoints: 1800,
        durationMinutes: 90,
        isActive: true
      },
      {
        categoryId: plumbingCategory.id,
        title: 'RO Water Purifier Service & Filter',
        description: 'Filter membrane replacement, TDS check & complete sanitization.',
        basePricePaise: BigInt(39900), // ₹399.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },

      // Electrical Services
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
        categoryId: electricalCategory.id,
        title: 'Fan & Wiring Care',
        description: 'Ceiling fan mounting, switchboard check & wiring repairs.',
        basePricePaise: BigInt(34900), // ₹349.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },
      {
        categoryId: electricalCategory.id,
        title: 'Switchboard & Socket Installation',
        description: 'Modular switch replacement, power socket installation for AC/Geyser.',
        basePricePaise: BigInt(19900), // ₹199.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },
      {
        categoryId: electricalCategory.id,
        title: 'MCB & Distribution Board Repair',
        description: 'Main line tripping diagnostics, fuse replacement & MCB box fix.',
        basePricePaise: BigInt(44900), // ₹449.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },
      {
        categoryId: electricalCategory.id,
        title: 'Inverter & Battery Wiring',
        description: 'Home inverter setup, battery acid water top-up, wiring sync.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },

      // Cleaning Services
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
        categoryId: cleaningCategory.id,
        title: 'Intensive Bathroom Cleaning',
        description: 'Tile descaling, hard water stain removal & sanitary disinfection.',
        basePricePaise: BigInt(39900), // ₹399.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },
      {
        categoryId: cleaningCategory.id,
        title: 'Kitchen & Chimney Degreasing',
        description: 'Heavy grease scrub, chimney baffle filter cleaning & countertop polish.',
        basePricePaise: BigInt(69900), // ₹699.00
        taxRateBasisPoints: 1800,
        durationMinutes: 75,
        isActive: true
      },
      {
        categoryId: cleaningCategory.id,
        title: 'Sofa & Carpet Shampooing',
        description: 'Wet extraction vacuuming, fabric stain removal & deodorization.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },

      // Carpentry Services
      {
        categoryId: carpentryCategory.id,
        title: 'Wooden Furniture Repair',
        description: 'Door alignment, lock fitting, drawer & hinge repairs.',
        basePricePaise: BigInt(39900), // ₹399.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: carpentryCategory.id,
        title: 'Door Lock & Latch Fitting',
        description: 'Mortise lock installation, cylinder replacement & digital lock fitting.',
        basePricePaise: BigInt(29900), // ₹299.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },
      {
        categoryId: carpentryCategory.id,
        title: 'Wall Shelf & Curtain Rod Mounting',
        description: 'Heavy-duty wall drilling, mirror hanging & TV unit assembly.',
        basePricePaise: BigInt(24900), // ₹249.00
        taxRateBasisPoints: 1800,
        durationMinutes: 30,
        isActive: true
      },

      // Painting Services
      {
        categoryId: paintingCategory.id,
        title: 'Wall Painting & Touch-up',
        description: 'Interior wall painting, patch repair & moisture waterproofing.',
        basePricePaise: BigInt(79900), // ₹799.00
        taxRateBasisPoints: 1800,
        durationMinutes: 120,
        isActive: true
      },
      {
        categoryId: paintingCategory.id,
        title: 'Waterproofing & Damp Cure',
        description: 'Chemical wall crack injection, dampness sealing & wall putty cure.',
        basePricePaise: BigInt(99900), // ₹999.00
        taxRateBasisPoints: 1800,
        durationMinutes: 120,
        isActive: true
      },
      {
        categoryId: paintingCategory.id,
        title: 'Exterior Weatherproof Painting',
        description: 'UV & fungal resistant outdoor exterior coating with primer base.',
        basePricePaise: BigInt(149900), // ₹1,499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 180,
        isActive: true
      },

      // Pest Control Services
      {
        categoryId: pestCategory.id,
        title: 'Full Home Pest Control',
        description: 'Odorless treatment for cockroaches, ants, termites & rodents.',
        basePricePaise: BigInt(69900), // ₹699.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },
      {
        categoryId: pestCategory.id,
        title: 'Drill-and-Fill Termite Control',
        description: 'Subterranean termite chemical barrier injection along skirting walls.',
        basePricePaise: BigInt(129900), // ₹1,299.00
        taxRateBasisPoints: 1800,
        durationMinutes: 90,
        isActive: true
      },
      {
        categoryId: pestCategory.id,
        title: 'Cockroach & Bed Bug Eradication',
        description: 'Herbal gel dotting inside kitchen cupboards & bed seam spraying.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },

      // Appliance Services
      {
        categoryId: applianceCategory.id,
        title: 'Appliance Diagnostics & Repair',
        description: 'Expert inspection for refrigerators, washing machines & ovens.',
        basePricePaise: BigInt(39900), // ₹399.00
        taxRateBasisPoints: 1800,
        durationMinutes: 45,
        isActive: true
      },
      {
        categoryId: applianceCategory.id,
        title: 'Refrigerator Compressor & Cooling Fix',
        description: 'No-cooling diagnostics, thermostat replacement & gas top-up.',
        basePricePaise: BigInt(49900), // ₹499.00
        taxRateBasisPoints: 1800,
        durationMinutes: 60,
        isActive: true
      },

      // Home Tutor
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
      { cityName: 'Mumbai', pincode: '400001', isServiceable: true },
      // Gwalior Pilot Pincodes (Madhya Pradesh)
      { cityName: 'Gwalior', pincode: '474001', areaName: 'Lashkar / City Central', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474002', areaName: 'Morar', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474003', areaName: 'Gwalior Fort / Khas', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474004', areaName: 'Thatipur', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474005', areaName: 'Maharaj Bada / Jayendraganj', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474006', areaName: 'Railway Colony / Station Road', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474009', areaName: 'City Center / University Road', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474011', areaName: 'Hazira / Industrial Area', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474012', areaName: 'Deen Dayal Nagar', isServiceable: true },
      { cityName: 'Gwalior', pincode: '474020', areaName: 'Maharajpur / Airport Zone', isServiceable: true }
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
