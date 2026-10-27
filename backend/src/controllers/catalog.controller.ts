import crypto from 'node:crypto';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { checkPreBookingServiceAvailability } from '../services/location-distance.service.js';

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
  categoryId: z.string().uuid('Invalid categoryId format').optional(),
  pincode: z.string().regex(/^\d{6}$/, 'PIN code must be a valid 6-digit Indian postal code').optional()
});

const pincodeParamSchema = z.object({
  pincode: z.string().regex(/^\d{6}$/, 'PIN code must be a valid 6-digit Indian postal code')
});

const serviceIdParamSchema = z.object({
  id: z.string().uuid('Invalid service ID format')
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

  const responseBody = {
    success: true,
    data: categories
  };

  // HTTP Caching & ETag (Task 3)
  const etag = computeETag(responseBody);
  reply.header('Cache-Control', 'public, max-age=300, s-maxage=3600, stale-while-revalidate=86400');
  reply.header('ETag', etag);

  const ifNoneMatch = request.headers['if-none-match'];
  if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
    return reply.status(304).send();
  }

  return reply.status(200).send(responseBody);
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

  const { categoryId, pincode } = parseResult.data;
  const prisma = getPrisma();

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
      }
    },
    orderBy: { title: 'asc' }
  });

  const formattedServices = services.map(s => {
    const basePricePaiseNum = Number(s.basePricePaise);
    return {
      id: s.id,
      categoryId: s.categoryId,
      category: s.category,
      title: s.title,
      description: s.description,
      basePricePaise: basePricePaiseNum,
      basePriceRupees: Number((basePricePaiseNum / 100).toFixed(2)),
      taxRatePercent: Number((s.taxRateBasisPoints / 100).toFixed(2)),
      durationMinutes: s.durationMinutes,
      rating: null
    };
  });

  const seenKeys = new Set<string>();
  const uniqueServices = formattedServices.filter(s => {
    const key = `${s.categoryId}_${s.title.trim().toLowerCase()}`;
    if (seenKeys.has(key)) return false;
    seenKeys.add(key);
    return true;
  });

  const responseBody = {
    success: true,
    data: uniqueServices,
    zoneFiltered
  };

  // HTTP Caching & ETag (Task 3)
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

  const service = await prisma.service.findUnique({
    where: { id },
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

  const inclusions: string[] = service.inclusions
    ? service.inclusions.split('\n').map((l: string) => l.trim()).filter(Boolean)
    : [];
  const exclusions: string[] = service.exclusions
    ? service.exclusions.split('\n').map((l: string) => l.trim()).filter(Boolean)
    : [];
  const visitingPolicy: string | null = service.visitingPolicy ?? null;

  let faqs: { question: string; answer: string }[] = [];
  if (service.faqsJson) {
    try {
      const parsed = JSON.parse(service.faqsJson);
      if (Array.isArray(parsed)) {
        faqs = parsed.filter(
          (item: any) => item && typeof item.question === 'string' && typeof item.answer === 'string'
        );
      }
    } catch (_) {}
  }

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
      taxRatePercent: Number((service.taxRateBasisPoints / 100).toFixed(2)),
      durationMinutes: service.durationMinutes,
      inclusions,
      exclusions,
      visitingPolicy,
      faqs,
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
      isServiceable: area.isServiceable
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
