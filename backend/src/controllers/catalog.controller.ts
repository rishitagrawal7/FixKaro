export const deterministicCategoryMap: Record<string, string> = {
  'plumbing': '10000000-0000-0000-0000-000000000001',
  'electrical': '10000000-0000-0000-0000-000000000002',
  'ac': '10000000-0000-0000-0000-000000000003',
  'cleaning': '10000000-0000-0000-0000-000000000004',
  'carpentry': '10000000-0000-0000-0000-000000000005',
  'painting': '10000000-0000-0000-0000-000000000006',
  'pest': '10000000-0000-0000-0000-000000000007',
  'beauty': '10000000-0000-0000-0000-000000000008',
  'appliance': '10000000-0000-0000-0000-000000000009',
  'tutor': '10000000-0000-0000-0000-000000000010',
};

export const deterministicServiceSlugMap: Record<string, string> = {
  'tap-pipe': '20000000-0000-0000-0000-000000000001',
  'toilet-sanitary-fitting': '20000000-0000-0000-0000-000000000002',
  'water-tank-cleaning': '20000000-0000-0000-0000-000000000003',
  'ro-water-purifier': '20000000-0000-0000-0000-000000000004',
  'fan-wiring': '20000000-0000-0000-0000-000000000005',
  'switchboard-socket-install': '20000000-0000-0000-0000-000000000006',
  'mcb-fuse-box-repair': '20000000-0000-0000-0000-000000000007',
  'inverter-install-repair': '20000000-0000-0000-0000-000000000008',
  'ac-service': '20000000-0000-0000-0000-000000000009',
  'ac-power-saver-foam-jet-service': '20000000-0000-0000-0000-000000000009',
  'ac-gas-check': '20000000-0000-0000-0000-000000000010',
  'ac-gas-check-top-up': '20000000-0000-0000-0000-000000000010',
  'ac-gas-leak-refill': '20000000-0000-0000-0000-000000000011',
  'ac-installation-uninstallation': '20000000-0000-0000-0000-000000000012',
  'deep-clean': '20000000-0000-0000-0000-000000000013',
  'bathroom-deep-scrubbing': '20000000-0000-0000-0000-000000000014',
  'kitchen-chimney-cleaning': '20000000-0000-0000-0000-000000000015',
  'sofa-carpet-shampooing': '20000000-0000-0000-0000-000000000016',
  'carpentry-fix': '20000000-0000-0000-0000-000000000017',
  'door-lock-fitting': '20000000-0000-0000-0000-000000000018',
  'shelf-curtain-mounting': '20000000-0000-0000-0000-000000000019',
  'home-painting': '20000000-0000-0000-0000-000000000020',
  'waterproofing-dampness-cure': '20000000-0000-0000-0000-000000000021',
  'exterior-weatherproof-painting': '20000000-0000-0000-0000-000000000022',
  'pest-control': '20000000-0000-0000-0000-000000000023',
  'termite-drilling-treatment': '20000000-0000-0000-0000-000000000024',
  'cockroach-bedbug-eradication': '20000000-0000-0000-0000-000000000025',
  'salon-home': '20000000-0000-0000-0000-000000000026',
  'bridal-party-makeover': '20000000-0000-0000-0000-000000000027',
  'hair-spa-keratin-care': '20000000-0000-0000-0000-000000000028',
  'fridge-washing': '20000000-0000-0000-0000-000000000029',
  'refrigerator-cooling-fix': '20000000-0000-0000-0000-000000000030',
  'washing-machine-service': '20000000-0000-0000-0000-000000000031',
  'home-tutor-academics': '20000000-0000-0000-0000-000000000032',
  'music-instrument-coaching': '20000000-0000-0000-0000-000000000033',
};

import { gstPercent } from '../config/pilot-settings.js';
import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { checkPreBookingServiceAvailability, isAreaBookable } from '../services/location-distance.service.js';

let prismaClient: PrismaClient | null = null;

export function setCatalogPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for CatalogController');
  }
  return prismaClient;
}

const getServicesQuerySchema = z.object({
  categoryId: z.string().min(1, 'Invalid categoryId format').optional(),
  pincode: z.string().regex(/^\d{6}$/, 'PIN code must be a valid 6-digit Indian postal code').optional()
});

const pincodeParamSchema = z.object({
  pincode: z.string().regex(/^\d{6}$/, 'PIN code must be a valid 6-digit Indian postal code')
});

const serviceIdParamSchema = z.object({
  id: z.string().min(1, 'Invalid service ID format')
});

function computeETag(data: any): string {
  const json = JSON.stringify(data);
  return `"${crypto.createHash('md5').update(json).digest('hex')}"`;
}

export async function getCategoriesHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const categories = await prisma.serviceCategory.findMany({
    where: { isActive: true },
    orderBy: { name: 'asc' },
    select: {
      id: true,
      name: true,
      slug: true,
      description: true,
      iconUrl: true
    }
  });

  const lastUpdated = categories.length > 0
    ? Math.max(...categories.map((c: any) => new Date(c.updatedAt || c.createdAt || 0).getTime()))
    : Date.now();
  const version = new Date(lastUpdated).toISOString();

  const responseBody = {
    success: true,
    data: categories,
    version,
    lastUpdated
  };

  // HTTP Caching & ETag (60s TTL)
  const etag = computeETag(responseBody);
  reply.header('Cache-Control', 'public, max-age=300, s-maxage=3600, stale-while-revalidate=86400');
  reply.header('ETag', etag);

  const ifNoneMatch = request.headers['if-none-match'];
  if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
    return reply.status(304).send();
  }

  return reply.status(200).send(responseBody);
}

/** Admin-written service content, as lists. */
function serviceContent(service: { inclusions: string | null; exclusions: string | null; visitingPolicy: string | null; faqsJson: string | null }) {
  const lines = (text: string | null) => (text ?? '').split('\n').map((l) => l.trim()).filter(Boolean);
  let faqs: { question: string; answer: string }[] = [];
  try {
    const parsed = JSON.parse(service.faqsJson ?? '[]');
    if (Array.isArray(parsed)) {
      faqs = parsed.filter((f: any) => typeof f?.question === 'string' && typeof f?.answer === 'string');
    }
  } catch { /* Badly formed FAQ text is simply not shown */ }
  return {
    inclusions: lines(service.inclusions),
    exclusions: lines(service.exclusions),
    visitingPolicy: service.visitingPolicy ?? null,
    faqs
  };
}

export async function getServicesHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = getServicesQuerySchema.safeParse(request.query);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  let { categoryId, pincode } = parseResult.data;
  const prisma = getPrisma();

  if (categoryId) {
    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(categoryId);
    if (!isUuid) {
      const mapped = deterministicCategoryMap[categoryId];
      if (mapped) {
        categoryId = mapped;
      } else {
        const cat = await prisma.serviceCategory.findUnique({ where: { slug: categoryId }, select: { id: true } });
        if (cat) {
          categoryId = cat.id;
        }
      }
    }
  }

  let zoneFiltered = false;
  let zoneCategoryIds: string[] | null = null;

  if (pincode) {
    const area = await (prisma as any).serviceArea.findUnique({ where: { pincode } });
    if (area && area.isServiceable && area.supportedCategoryIds) {
      const ids = (area.supportedCategoryIds as string)
        .split(',')
        .map((s: string) => s.trim())
        .filter(Boolean);
      if (ids.length > 0) {
        zoneCategoryIds = ids;
        zoneFiltered = true;
      }
    }
  }

  const services = await prisma.service.findMany({
    where: {
      isActive: true,
      ...(categoryId ? { categoryId } : {}),
      ...(zoneCategoryIds ? { categoryId: { in: zoneCategoryIds } } : {}),
    },
    include: {
      category: {
        select: {
          id: true,
          name: true,
          slug: true
        }
      },
      areaPrices: pincode ? { where: { pincode } } : false
    },
    orderBy: { title: 'asc' }
  });

  const formattedServices: any[] = [];
  for (const s of services) {
    const areaPrice = pincode && (s as any).areaPrices && (s as any).areaPrices[0];
    if (areaPrice && areaPrice.isAvailable === false) {
      continue; // Service unavailable in requested area
    }
    const effectivePricePaise = (areaPrice && areaPrice.customPricePaise !== null && areaPrice.customPricePaise !== undefined)
      ? Number(areaPrice.customPricePaise)
      : Number(s.basePricePaise);

    formattedServices.push({
      id: s.id,
      categoryId: s.categoryId,
      category: s.category,
      title: s.title,
      description: s.description,
      basePricePaise: effectivePricePaise,
      basePriceRupees: Number((effectivePricePaise / 100).toFixed(2)),
      taxRatePercent: gstPercent(),
      durationMinutes: s.durationMinutes,
      imageUrl: s.imageUrl || null,
      ...serviceContent(s)
    });
  }

  const seenKeys = new Set<string>();
  const uniqueServices = formattedServices.filter(s => {
    const key = `${s.categoryId}_${s.title.trim().toLowerCase()}`;
    if (seenKeys.has(key)) return false;
    seenKeys.add(key);
    return true;
  });

  const lastUpdated = services.length > 0
    ? Math.max(...services.map((s: any) => new Date(s.updatedAt || s.createdAt || 0).getTime()))
    : Date.now();
  const version = new Date(lastUpdated).toISOString();

  const responseBody = {
    success: true,
    data: uniqueServices,
    version,
    lastUpdated,
    zoneFiltered
  };

  // HTTP Caching & ETag (60s TTL)
  const etag = computeETag(responseBody);
  reply.header('Cache-Control', 'public, max-age=180, s-maxage=1800, stale-while-revalidate=86400');
  reply.header('ETag', etag);

  const ifNoneMatch = request.headers['if-none-match'];
  if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
    return reply.status(304).send();
  }

  return reply.status(200).send(responseBody);
}

export async function getServiceByIdHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = serviceIdParamSchema.safeParse(request.params);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { id } = parseResult.data;
  const prisma = getPrisma();

  const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
  let effectiveId = id;
  if (!isUuid && deterministicServiceSlugMap[id]) {
    effectiveId = deterministicServiceSlugMap[id];
  }

  let service = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(effectiveId)
    ? await prisma.service.findUnique({
        where: { id: effectiveId },
        include: {
          category: {
            select: {
              id: true,
              name: true,
              slug: true
            }
          }
        }
      })
    : null;

  if (!service && !isUuid) {
    service = await prisma.service.findFirst({
      where: {
        isActive: true,
        OR: [
          { title: { equals: id.replace(/-/g, ' '), mode: 'insensitive' } },
          { title: { contains: id.replace(/-/g, ' '), mode: 'insensitive' } }
        ]
      },
      include: {
        category: {
          select: {
            id: true,
            name: true,
            slug: true
          }
        }
      }
    });
  }

  if (!service || !service.isActive) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Service with ID ${id} not found`,
        requestId: request.id
      }
    });
  }

  const basePricePaiseNum = Number(service.basePricePaise);

  return reply.status(200).send({
    success: true,
    data: {
      id: service.id,
      categoryId: service.categoryId,
      category: service.category,
      title: service.title,
      description: service.description,
      basePricePaise: basePricePaiseNum,
      basePriceRupees: Number((basePricePaiseNum / 100).toFixed(2)),
      taxRatePercent: gstPercent(),
      durationMinutes: service.durationMinutes,
      ...serviceContent(service),
      reviews: []
    }
  });
}

export async function getServiceAreaByPincodeHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = pincodeParamSchema.safeParse(request.params);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const { pincode } = parseResult.data;
  const prisma = getPrisma();

  const area = await prisma.serviceArea.findUnique({
    where: { pincode }
  });

  if (!area) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `PIN code ${pincode} is not currently serviceable`,
        requestId: request.id
      }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      pincode: area.pincode,
      cityName: area.cityName,
      isServiceable: isAreaBookable(area)
    }
  });
}

const checkEligibilitySchema = z.object({
  serviceId: z.string().optional(),
  categorySlug: z.string().optional(),
  pincode: z.string().optional(),
  city: z.string().optional(),
  latitude: z.number().min(-90).max(90).optional(),
  longitude: z.number().min(-180).max(180).optional(),
});

export async function checkPreBookingEligibilityHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = checkEligibilitySchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_INPUT',
        message: parseResult.error.errors.map(e => e.message).join(', '),
        requestId: request.id
      }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();
  const result = await checkPreBookingServiceAvailability(prisma, parseResult.data);

  return reply.status(200).send({
    success: true,
    data: result
  });
}
