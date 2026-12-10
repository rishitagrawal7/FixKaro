import { PrismaClient } from '@prisma/client';
import { assertSafeLocalDevEnvironment } from '../src/utils/dev-db-guard.js';

const prisma = new PrismaClient();

async function main() {
  assertSafeLocalDevEnvironment({
    allowedDbNames: ['fixkaro_test_b', 'fixkaro_test', 'fixkaro_ci', 'fixkaro_test_admin', 'fixkaro_test_load'],
  });
  console.log('Seeding FixKaro development data...');

  // 1. Service Categories with deterministic UUIDs
  const categoriesData = [
    {
      id: '10000000-0000-0000-0000-000000000001',
      name: 'Plumbing Services',
      slug: 'plumbing',
      description: 'Tap repair, pipe leakages, bathroom fitting, and drainage unblocking.',
      iconUrl: 'assets/categories/plumbing.jpg',
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '10000000-0000-0000-0000-000000000002',
      name: 'Electrical Services',
      slug: 'electrical',
      description: 'Fan installation, switchboard repair, MCB replacement, and wiring.',
      iconUrl: 'assets/categories/electrical.jpg',
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '10000000-0000-0000-0000-000000000003',
      name: 'AC Service & Repair',
      slug: 'ac',
      description: 'Expert split & window AC repair, deep foam jet cleaning, and gas leak fixing.',
      iconUrl: 'assets/categories/ac.jpg',
      isActive: true,
      sortOrder: 3,
    },
    {
      id: '10000000-0000-0000-0000-000000000004',
      name: 'Cleaning Services',
      slug: 'cleaning',
      description: 'Deep house cleaning, kitchen scrubbing, and bathroom sanitization.',
      iconUrl: 'assets/categories/cleaning.jpg',
      isActive: true,
      sortOrder: 4,
    },
    {
      id: '10000000-0000-0000-0000-000000000005',
      name: 'Carpentry Services',
      slug: 'carpentry',
      description: 'Furniture repair, door locks, hinges, and wooden woodwork installations.',
      iconUrl: 'assets/categories/carpentry.jpg',
      isActive: true,
      sortOrder: 5,
    },
    {
      id: '10000000-0000-0000-0000-000000000006',
      name: 'Painting Services',
      slug: 'painting',
      description: 'Interior wall painting, damp proofing, waterproofing, and texture finish.',
      iconUrl: 'assets/categories/painting.jpg',
      isActive: true,
      sortOrder: 6,
    },
    {
      id: '10000000-0000-0000-0000-000000000007',
      name: 'Pest Control Services',
      slug: 'pest',
      description: 'Herbal odorless pest control for cockroaches, termites, and bed bugs.',
      iconUrl: 'assets/categories/pest.jpg',
      isActive: true,
      sortOrder: 7,
    },
    {
      id: '10000000-0000-0000-0000-000000000008',
      name: 'Beauty at Home',
      slug: 'beauty',
      description: 'Facials, waxing, manicures & pedicures by trained beauticians.',
      iconUrl: 'assets/categories/beauty.jpg',
      isActive: true,
      sortOrder: 8,
    },
    {
      id: '10000000-0000-0000-0000-000000000009',
      name: 'Appliance Repair',
      slug: 'appliance',
      description: 'Diagnostics and repair for refrigerators, washing machines, and microwaves.',
      iconUrl: 'assets/categories/appliance.jpg',
      isActive: true,
      sortOrder: 9,
    },
    {
      id: '10000000-0000-0000-0000-000000000010',
      name: 'Home Tutor',
      slug: 'tutor',
      description: 'Verified 1-on-1 home tutors for K-12 academics and test preparation.',
      iconUrl: 'assets/categories/tutor.jpg',
      isActive: true,
      sortOrder: 10,
    },
  ];

  const categoryMap: Record<string, string> = {};
  for (const cat of categoriesData) {
    const existing = await prisma.serviceCategory.findFirst({
      where: { OR: [{ id: cat.id }, { slug: cat.slug }] },
      select: { id: true, slug: true }
    });
    if (existing) {
      categoryMap[cat.slug] = existing.id;
    } else {
      const created = await prisma.serviceCategory.create({
        data: {
          id: cat.id,
          name: cat.name,
          slug: cat.slug,
          description: cat.description,
          iconUrl: cat.iconUrl,
          sortOrder: cat.sortOrder,
          isActive: true
        }
      });
      categoryMap[cat.slug] = created.id;
    }
  }

  // 2. Services with deterministic UUIDs (Prices stored as Integer Minor Units - Paise)
  const servicesToSeed = [
    // AC Services
    {
      id: '20000000-0000-0000-0000-000000000009',
      categoryId: categoryMap['ac'] || '10000000-0000-0000-0000-000000000003',
      title: 'AC Power Saver Foam Jet Service',
      description: 'Deep foam cleaning of indoor & outdoor units for maximum cooling.',
      basePricePaise: BigInt(59900), // ₹599.00
      taxRateBasisPoints: 1800, // 18% GST
      durationMinutes: 60,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000010',
      categoryId: categoryMap['ac'] || '10000000-0000-0000-0000-000000000003',
      title: 'AC Gas Check & Top-Up',
      description: 'Refrigerant pressure check and leak inspection.',
      basePricePaise: BigInt(149900), // ₹1,499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000011',
      categoryId: categoryMap['ac'] || '10000000-0000-0000-0000-000000000003',
      title: 'AC Gas Refill & Leak Fix',
      description: 'Fluorocarbon refrigerant gas top-up, pressure test & copper brazing.',
      basePricePaise: BigInt(149900),
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 3,
    },
    {
      id: '20000000-0000-0000-0000-000000000012',
      categoryId: categoryMap['ac'] || '10000000-0000-0000-0000-000000000003',
      title: 'AC Installation & Uninstallation',
      description: 'Mounting outdoor unit with heavy-duty brackets and piping.',
      basePricePaise: BigInt(79900),
      taxRateBasisPoints: 1800,
      durationMinutes: 90,
      isActive: true,
      sortOrder: 4,
    },

    // Plumbing Services
    {
      id: '20000000-0000-0000-0000-000000000001',
      categoryId: categoryMap['plumbing'] || '10000000-0000-0000-0000-000000000001',
      title: 'Tap & Pipe Repair',
      description: 'Leak fixes, tap replacement, and pipe sealing.',
      basePricePaise: BigInt(29900), // ₹299.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      inclusions: 'Complete diagnosis\nLeakage fix\nPipe sealing',
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000002',
      categoryId: categoryMap['plumbing'] || '10000000-0000-0000-0000-000000000001',
      title: 'Toilet & Sanitary Ware Fitting',
      description: 'Western toilet commode, flush cistern repair, washbasin install.',
      basePricePaise: BigInt(34900), // ₹349.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      inclusions: 'Sanitary fitting\nFlush test\nWater pressure balance',
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000003',
      categoryId: categoryMap['plumbing'] || '10000000-0000-0000-0000-000000000001',
      title: 'Overhead Water Tank Cleaning',
      description: 'Multi-stage antibacterial cleaning & sediment slurry removal.',
      basePricePaise: BigInt(79900), // ₹799.00
      taxRateBasisPoints: 1800,
      durationMinutes: 90,
      isActive: true,
      sortOrder: 3,
    },
    {
      id: '20000000-0000-0000-0000-000000000004',
      categoryId: categoryMap['plumbing'] || '10000000-0000-0000-0000-000000000001',
      title: 'RO Water Purifier Service & Filter',
      description: 'Filter membrane replacement, TDS check & complete sanitization.',
      basePricePaise: BigInt(39900), // ₹399.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 4,
    },

    // Electrical Services
    {
      id: '20000000-0000-0000-0000-000000000005',
      categoryId: categoryMap['electrical'] || '10000000-0000-0000-0000-000000000002',
      title: 'Fan & Wiring Care',
      description: 'Ceiling fan mounting, switchboard check & wiring repairs.',
      basePricePaise: BigInt(34900), // ₹349.00
      taxRateBasisPoints: 1800,
      durationMinutes: 30,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000006',
      categoryId: categoryMap['electrical'] || '10000000-0000-0000-0000-000000000002',
      title: 'Switchboard & Socket Installation',
      description: 'Modular switch replacement, power socket installation for AC/Geyser.',
      basePricePaise: BigInt(19900), // ₹199.00
      taxRateBasisPoints: 1800,
      durationMinutes: 30,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000007',
      categoryId: categoryMap['electrical'] || '10000000-0000-0000-0000-000000000002',
      title: 'MCB & Distribution Board Repair',
      description: 'Main line tripping diagnostics, fuse replacement & MCB box fix.',
      basePricePaise: BigInt(44900), // ₹449.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 3,
    },
    {
      id: '20000000-0000-0000-0000-000000000008',
      categoryId: categoryMap['electrical'] || '10000000-0000-0000-0000-000000000002',
      title: 'Inverter & Battery Wiring',
      description: 'Home inverter setup, battery acid water top-up, wiring sync.',
      basePricePaise: BigInt(49900), // ₹499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 4,
    },

    // Cleaning Services
    {
      id: '20000000-0000-0000-0000-000000000013',
      categoryId: categoryMap['cleaning'] || '10000000-0000-0000-0000-000000000004',
      title: 'Deep Home Cleaning',
      description: 'Full kitchen, bathroom, living area scrubbing & sanitization.',
      basePricePaise: BigInt(59900), // ₹599.00
      taxRateBasisPoints: 1800,
      durationMinutes: 90,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000014',
      categoryId: categoryMap['cleaning'] || '10000000-0000-0000-0000-000000000004',
      title: 'Intensive Bathroom Cleaning',
      description: 'Tile descaling, hard water stain removal & sanitary disinfection.',
      basePricePaise: BigInt(39900), // ₹399.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000015',
      categoryId: categoryMap['cleaning'] || '10000000-0000-0000-0000-000000000004',
      title: 'Kitchen & Chimney Degreasing',
      description: 'Heavy grease scrub, chimney baffle filter cleaning & countertop polish.',
      basePricePaise: BigInt(69900), // ₹699.00
      taxRateBasisPoints: 1800,
      durationMinutes: 75,
      isActive: true,
      sortOrder: 3,
    },
    {
      id: '20000000-0000-0000-0000-000000000016',
      categoryId: categoryMap['cleaning'] || '10000000-0000-0000-0000-000000000004',
      title: 'Sofa & Carpet Shampooing',
      description: 'Wet extraction vacuuming, fabric stain removal & deodorization.',
      basePricePaise: BigInt(49900), // ₹499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 4,
    },

    // Carpentry Services
    {
      id: '20000000-0000-0000-0000-000000000017',
      categoryId: categoryMap['carpentry'] || '10000000-0000-0000-0000-000000000005',
      title: 'Wooden Furniture Repair',
      description: 'Door alignment, lock fitting, drawer & hinge repairs.',
      basePricePaise: BigInt(39900), // ₹399.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000018',
      categoryId: categoryMap['carpentry'] || '10000000-0000-0000-0000-000000000005',
      title: 'Door Lock & Latch Fitting',
      description: 'Mortise lock installation, cylinder replacement & digital lock fitting.',
      basePricePaise: BigInt(29900), // ₹299.00
      taxRateBasisPoints: 1800,
      durationMinutes: 30,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000019',
      categoryId: categoryMap['carpentry'] || '10000000-0000-0000-0000-000000000005',
      title: 'Wall Shelf & Curtain Rod Mounting',
      description: 'Heavy-duty wall drilling, mirror hanging & TV unit assembly.',
      basePricePaise: BigInt(24900), // ₹249.00
      taxRateBasisPoints: 1800,
      durationMinutes: 30,
      isActive: true,
      sortOrder: 3,
    },

    // Painting Services
    {
      id: '20000000-0000-0000-0000-000000000020',
      categoryId: categoryMap['painting'] || '10000000-0000-0000-0000-000000000006',
      title: 'Wall Painting & Touch-up',
      description: 'Interior wall painting, patch repair & moisture waterproofing.',
      basePricePaise: BigInt(79900), // ₹799.00
      taxRateBasisPoints: 1800,
      durationMinutes: 120,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000021',
      categoryId: categoryMap['painting'] || '10000000-0000-0000-0000-000000000006',
      title: 'Waterproofing & Damp Cure',
      description: 'Chemical wall crack injection, dampness sealing & wall putty cure.',
      basePricePaise: BigInt(99900), // ₹999.00
      taxRateBasisPoints: 1800,
      durationMinutes: 120,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000022',
      categoryId: categoryMap['painting'] || '10000000-0000-0000-0000-000000000006',
      title: 'Exterior Weatherproof Painting',
      description: 'UV & fungal resistant outdoor exterior coating with primer base.',
      basePricePaise: BigInt(149900), // ₹1,499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 180,
      isActive: true,
      sortOrder: 3,
    },

    // Pest Control Services
    {
      id: '20000000-0000-0000-0000-000000000023',
      categoryId: categoryMap['pest'] || '10000000-0000-0000-0000-000000000007',
      title: 'Full Home Pest Control',
      description: 'Odorless treatment for cockroaches, ants, termites & rodents.',
      basePricePaise: BigInt(69900), // ₹699.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000024',
      categoryId: categoryMap['pest'] || '10000000-0000-0000-0000-000000000007',
      title: 'Drill-and-Fill Termite Control',
      description: 'Subterranean termite chemical barrier injection along skirting walls.',
      basePricePaise: BigInt(129900), // ₹1,299.00
      taxRateBasisPoints: 1800,
      durationMinutes: 90,
      isActive: true,
      sortOrder: 2,
    },
    {
      id: '20000000-0000-0000-0000-000000000025',
      categoryId: categoryMap['pest'] || '10000000-0000-0000-0000-000000000007',
      title: 'Cockroach & Bed Bug Eradication',
      description: 'Herbal gel dotting inside kitchen cupboards & bed seam spraying.',
      basePricePaise: BigInt(49900), // ₹499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 3,
    },

    // Appliance Services
    {
      id: '20000000-0000-0000-0000-000000000029',
      categoryId: categoryMap['appliance'] || '10000000-0000-0000-0000-000000000009',
      title: 'Appliance Diagnostics & Repair',
      description: 'Expert inspection for refrigerators, washing machines & ovens.',
      basePricePaise: BigInt(39900), // ₹399.00
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true,
      sortOrder: 1,
    },
    {
      id: '20000000-0000-0000-0000-000000000030',
      categoryId: categoryMap['appliance'] || '10000000-0000-0000-0000-000000000009',
      title: 'Refrigerator Compressor & Cooling Fix',
      description: 'No-cooling diagnostics, thermostat replacement & gas top-up.',
      basePricePaise: BigInt(49900), // ₹499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 2,
    },

    // Home Tutor
    {
      id: '20000000-0000-0000-0000-000000000032',
      categoryId: categoryMap['tutor'] || '10000000-0000-0000-0000-000000000010',
      title: 'Home Tutor (K-12 & Test Prep)',
      description: 'Verified 1-on-1 home tutors for Maths, Science, English & Competitive Exams.',
      basePricePaise: BigInt(49900), // ₹499.00
      taxRateBasisPoints: 1800,
      durationMinutes: 60,
      isActive: true,
      sortOrder: 1,
    }
  ];

  for (const s of servicesToSeed) {
    await prisma.service.upsert({
      where: { categoryId_title: { categoryId: s.categoryId, title: s.title } },
      update: {},
      create: s
    });
  }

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
