import { PrismaClient } from '@prisma/client';

export async function autoSeedCatalog(prisma: PrismaClient) {
  try {
    const categories = [
      { id: '10000000-0000-0000-0000-000000000001', slug: 'plumbing', name: 'Plumbing', iconUrl: 'assets/categories/plumbing.jpg', sortOrder: 1 },
      { id: '10000000-0000-0000-0000-000000000002', slug: 'electrical', name: 'Electrical', iconUrl: 'assets/categories/electrical.jpg', sortOrder: 2 },
      { id: '10000000-0000-0000-0000-000000000003', slug: 'ac', name: 'AC & Appliances', iconUrl: 'assets/categories/ac.jpg', sortOrder: 3 },
      { id: '10000000-0000-0000-0000-000000000004', slug: 'cleaning', name: 'Cleaning', iconUrl: 'assets/categories/cleaning.jpg', sortOrder: 4 },
      { id: '10000000-0000-0000-0000-000000000005', slug: 'carpentry', name: 'Carpentry', iconUrl: 'assets/categories/carpentry.jpg', sortOrder: 5 },
      { id: '10000000-0000-0000-0000-000000000006', slug: 'painting', name: 'Painting', iconUrl: 'assets/categories/painting.jpg', sortOrder: 6 },
      { id: '10000000-0000-0000-0000-000000000007', slug: 'pest', name: 'Pest Control', iconUrl: 'assets/categories/pest.jpg', sortOrder: 7 },
      { id: '10000000-0000-0000-0000-000000000008', slug: 'beauty', name: 'Beauty at Home', iconUrl: 'assets/categories/beauty.jpg', sortOrder: 8 },
      { id: '10000000-0000-0000-0000-000000000009', slug: 'appliance', name: 'Appliance Repair', iconUrl: 'assets/categories/appliance.jpg', sortOrder: 9 },
      { id: '10000000-0000-0000-0000-000000000010', slug: 'tutor', name: 'Home Tutor', iconUrl: 'assets/categories/tutor.jpg', sortOrder: 10 },
    ];

    // Insert categories ONLY if slug is missing; NEVER update existing category rows
    for (const cat of categories) {
      const existing = await prisma.serviceCategory.findUnique({
        where: { slug: cat.slug },
        select: { id: true }
      });
      if (!existing) {
        await prisma.serviceCategory.create({
          data: {
            id: cat.id,
            slug: cat.slug,
            name: cat.name,
            iconUrl: cat.iconUrl,
            sortOrder: cat.sortOrder,
            isActive: true,
          }
        });
      }
    }

    // Insert starter services ONLY if category has no services; NEVER overwrite existing prices or titles
    const plumbingCat = await prisma.serviceCategory.findUnique({ where: { slug: 'plumbing' } });
    if (plumbingCat) {
      const serviceCount = await prisma.service.count({ where: { categoryId: plumbingCat.id } });
      if (serviceCount === 0) {
        await prisma.service.createMany({
          data: [
            {
              categoryId: plumbingCat.id,
              title: 'Tap & Pipe Repair',
              description: 'Leak fixes, tap replacement, and pipe sealing',
              basePricePaise: BigInt(29900),
              durationMinutes: 45,
              inclusions: 'Complete diagnosis; Leakage fix; Pipe sealing',
              isActive: true,
              sortOrder: 1,
            },
            {
              categoryId: plumbingCat.id,
              title: 'Toilet & Sanitary Ware Fitting',
              description: 'Western toilet commode, flush cistern repair, washbasin install',
              basePricePaise: BigInt(34900),
              durationMinutes: 60,
              inclusions: 'Sanitary fitting; Flush test; Water pressure balance',
              isActive: true,
              sortOrder: 2,
            }
          ],
          skipDuplicates: true
        });
      }
    }
  } catch (err) {
    console.warn('[CatalogAutoSeed] Non-blocking warning during auto-seed check:', err);
  }
}
