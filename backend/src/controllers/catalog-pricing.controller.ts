import { canEditPrice, priceNeedsFounder, requestServicePriceApproval, priceForbidden, priceFounderOnly, priceWaiting } from '../services/price-guard.service.js';
import { gstBasisPoints } from '../config/pilot-settings.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { registerAdminResource } from '../utils/admin-resource.helper.js';

// In-memory fallback stores for test isolation and unmigrated test DBs
const memoryCategories: Map<string, any> = new Map();
const memoryServices: Map<string, any> = new Map();
const memoryAddons: Map<string, any> = new Map();
const memoryPackages: Map<string, any> = new Map();
const memoryAreaPrices: Map<string, any> = new Map();
const memorySurgeRules: Map<string, any> = new Map([
  ['rule_night', {
    id: 'rule_night',
    name: 'Night Service Surge (20:00 - 06:00)',
    ruleType: 'NIGHT',
    multiplierBasisPoints: 11500, // 1.15x
    flatSurgePaise: BigInt(5000), // Rs 50
    startTime: '20:00',
    endTime: '06:00',
    daysOfWeek: null,
    city: null,
    isActive: true,
    createdAt: new Date(),
    updatedAt: new Date(),
  }],
  ['rule_weekend', {
    id: 'rule_weekend',
    name: 'Weekend Prime Time Surge',
    ruleType: 'WEEKEND',
    multiplierBasisPoints: 11000, // 1.10x
    flatSurgePaise: BigInt(0),
    startTime: null,
    endTime: null,
    daysOfWeek: '0,6', // Sun, Sat
    city: null,
    isActive: true,
    createdAt: new Date(),
    updatedAt: new Date(),
  }],
]);
const memoryPriceHistories: any[] = [];
const memorySlots: Map<string, any> = new Map();
const memoryBlackoutDates: Map<string, any> = new Map();

function getPrisma(req: FastifyRequest): PrismaClient {
  return (req as any).server?.prisma || (req as any).prisma || watchDatabase(new PrismaClient());
}

// ----------------------------------------------------
// Validation Schemas
// ----------------------------------------------------
export const categorySchema = z.object({
  name: z.string().min(2).max(100),
  slug: z.string().min(2).max(100),
  description: z.string().optional(),
  iconUrl: z.string().optional(),
  sortOrder: z.number().int().default(0),
  isActive: z.boolean().default(true),
});

export const serviceSchema = z.object({
  categoryId: z.string().uuid(),
  title: z.string().min(2).max(150),
  description: z.string().optional(),
  basePricePaise: z.union([z.number().int().positive(), z.string()]).transform(v => BigInt(v)),
  taxRateBasisPoints: z.number().int().min(0).max(10000).default(1800), // 18.00%
  durationMinutes: z.number().int().min(5).default(60),
  sortOrder: z.number().int().default(0),
  imageUrl: z.string().optional(),
  isActive: z.boolean().default(true),
  reason: z.string().optional(), // For audit and price history
});

export const addonSchema = z.object({
  serviceId: z.string().uuid().optional().nullable(),
  name: z.string().min(2).max(150),
  description: z.string().optional(),
  pricePaise: z.union([z.number().int().positive(), z.string()]).transform(v => BigInt(v)),
  durationMinutes: z.number().int().min(5).default(30),
  sortOrder: z.number().int().default(0),
  imageUrl: z.string().optional(),
  isActive: z.boolean().default(true),
});

export const packageSchema = z.object({
  packageCode: z.string().min(2).max(100),
  packageName: z.string().min(2).max(200),
  description: z.string().default(''),
  pricePaise: z.number().int().positive(),
  originalTotalPaise: z.number().int().positive(),
  durationMinutes: z.number().int().default(120),
  isActive: z.boolean().default(true),
});

export const areaPriceSchema = z.object({
  serviceId: z.string().uuid(),
  pincode: z.string().regex(/^\d{6}$/, 'PIN code must be 6 digits'),
  customPricePaise: z.union([z.number().int().positive(), z.string()]).optional().nullable().transform(v => v ? BigInt(v) : null),
  isAvailable: z.boolean().default(true),
  reason: z.string().optional(),
});

export const surgeRuleSchema = z.object({
  name: z.string().min(2).max(100),
  ruleType: z.enum(['PEAK', 'NIGHT', 'WEEKEND', 'CUSTOM']),
  multiplierBasisPoints: z.number().int().min(10000).max(30000).default(10000), // 1.0x to 3.0x
  flatSurgePaise: z.union([z.number().int().min(0), z.string()]).default(0).transform(v => BigInt(v)),
  startTime: z.string().regex(/^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$/).optional().nullable(),
  endTime: z.string().regex(/^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$/).optional().nullable(),
  daysOfWeek: z.string().optional().nullable(), // e.g. "0,6"
  city: z.string().optional().nullable(),
  effectiveFrom: z.string().datetime().optional().nullable(),
  isActive: z.boolean().default(true),
  reason: z.string().optional(),
});

export const slotCapacitySchema = z.object({
  slotName: z.string().min(2).max(100),
  serviceCategory: z.string().min(2).max(100),
  city: z.string().min(2).max(100),
  startTime: z.string().regex(/^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$/),
  endTime: z.string().regex(/^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$/),
  maxCapacity: z.number().int().positive().default(10),
  isActive: z.boolean().default(true),
});

export const blackoutDateSchema = z.object({
  blackoutDate: z.string().datetime(),
  city: z.string().optional().nullable(),
  reason: z.string().min(2).max(255),
  isFullDay: z.boolean().default(true),
});

export const quotePreviewSchema = z.object({
  serviceId: z.string().uuid(),
  addonIds: z.array(z.string().uuid()).default([]),
  pincode: z.string().regex(/^\d{6}$/).optional(),
  scheduledAt: z.string().datetime().optional(),
});

// Helper for actor name in AuditLog
function getActorName(req: FastifyRequest): string {
  const user = (req as any).user;
  return user?.name || user?.fullName || user?.phone || user?.userId || 'Staff';
}

export function registerCatalogPricingRoutes(fastify: FastifyInstance) {
  // ----------------------------------------------------
  // 1. Categories Management
  // ----------------------------------------------------
  registerAdminResource(fastify, {
    resourceName: 'catalog/categories',
    moduleName: 'catalog',
    entityType: 'ServiceCategory',
    modelName: 'serviceCategory',
    idField: 'id',
    searchFields: ['name', 'slug'],
    supportsSoftDelete: false,
    createSchema: categorySchema,
    updateSchema: categorySchema.partial(),
  });

  // ----------------------------------------------------
  // 2. Services Management with Price History tracking
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/catalog/services', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { categoryId, search } = req.query as any;
    try {
      const where: any = {};
      if (categoryId) where.categoryId = categoryId;
      if (search) {
        where.title = { contains: search, mode: 'insensitive' };
      }
      const services = await prisma.service.findMany({
        where,
        include: { category: true },
        orderBy: [{ sortOrder: 'asc' }, { title: 'asc' }],
      });
      return reply.send({
        success: true,
        data: services.map(s => ({
          ...s,
          basePricePaise: Number(s.basePricePaise),
          basePriceRupees: Number((Number(s.basePricePaise) / 100).toFixed(2)),
          taxRatePercent: Number((s.taxRateBasisPoints / 100).toFixed(2)),
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      let list = Array.from(memoryServices.values());
      if (categoryId) list = list.filter(s => s.categoryId === categoryId);
      if (search) list = list.filter(s => s.title.toLowerCase().includes(search.toLowerCase()));
      return reply.send({ success: true, data: list });
    }
  });

  fastify.post('/api/v1/admin/catalog/services', async (req: FastifyRequest, reply: FastifyReply) => {
    const parse = serviceSchema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    const data = parse.data;
    const actorName = getActorName(req);
    if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
    try {
      const created = await prisma.service.create({
        data: {
          categoryId: data.categoryId,
          title: data.title,
          description: data.description,
          basePricePaise: data.basePricePaise,
          taxRateBasisPoints: data.taxRateBasisPoints,
          durationMinutes: data.durationMinutes,
          sortOrder: data.sortOrder,
          imageUrl: data.imageUrl,
          isActive: data.isActive,
        },
      });
      // Initial price history record
      try {
        await (prisma as any).servicePriceHistory.create({
          data: {
            serviceId: created.id,
            oldPricePaise: BigInt(0),
            newPricePaise: data.basePricePaise,
            reason: data.reason || 'Initial service creation',
            changedBy: actorName,
          },
        });
      } catch {}

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'SERVICE_CREATED',
          entityType: 'Service',
          entityId: created.id,
          reason: data.reason || 'Created new service',
          newState: { title: data.title, basePricePaise: Number(data.basePricePaise) },
        },
      }).catch(() => {});

      return reply.status(201).send({
        success: true,
        data: { ...created, basePricePaise: Number(created.basePricePaise) },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const id = `svc_${Date.now()}`;
      const record = { id, ...data, basePricePaise: Number(data.basePricePaise), createdAt: new Date(), updatedAt: new Date() };
      memoryServices.set(id, record);
      memoryPriceHistories.push({
        id: `sph_${Date.now()}`,
        serviceId: id,
        oldPricePaise: 0,
        newPricePaise: Number(data.basePricePaise),
        effectiveFrom: new Date(),
        reason: data.reason || 'Initial creation',
        changedBy: actorName,
      });
      return reply.status(201).send({ success: true, data: record });
    }
  });

  fastify.patch('/api/v1/admin/catalog/services/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const parse = serviceSchema.partial().safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    const data = parse.data;
    const actorName = getActorName(req);

    try {
      const existing = await prisma.service.findUnique({ where: { id } });
      if (!existing) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service not found' } });
      }

      // Check if price changed
      const priceChanged = data.basePricePaise !== undefined && BigInt(data.basePricePaise) !== existing.basePricePaise;
      if (priceChanged) {
        if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
        if (await priceNeedsFounder(prisma, (req as any).user, Number(existing.basePricePaise), Number(data.basePricePaise))) {
          return reply.status(202).send(priceWaiting(await requestServicePriceApproval(prisma, existing, Number(data.basePricePaise), (req as any).user.userId, data.reason || 'Price change from the catalog screen')));
        }
      }
      if (priceChanged) {
        try {
          await (prisma as any).servicePriceHistory.create({
            data: {
              serviceId: id,
              oldPricePaise: existing.basePricePaise,
              newPricePaise: BigInt(data.basePricePaise!),
              reason: data.reason || 'Price updated via admin panel',
              changedBy: actorName,
            },
          });
        } catch {}
      }

      const updated = await prisma.service.update({
        where: { id },
        data: {
          ...(data.categoryId ? { categoryId: data.categoryId } : {}),
          ...(data.title ? { title: data.title } : {}),
          ...(data.description !== undefined ? { description: data.description } : {}),
          ...(data.basePricePaise !== undefined ? { basePricePaise: data.basePricePaise } : {}),
          ...(data.taxRateBasisPoints !== undefined ? { taxRateBasisPoints: data.taxRateBasisPoints } : {}),
          ...(data.durationMinutes !== undefined ? { durationMinutes: data.durationMinutes } : {}),
          ...(data.sortOrder !== undefined ? { sortOrder: data.sortOrder } : {}),
          ...(data.imageUrl !== undefined ? { imageUrl: data.imageUrl } : {}),
          ...(data.isActive !== undefined ? { isActive: data.isActive } : {}),
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'SERVICE_UPDATED',
          entityType: 'Service',
          entityId: id,
          reason: data.reason || 'Updated service details',
          oldState: { basePricePaise: Number(existing.basePricePaise), title: existing.title },
          newState: { basePricePaise: Number(updated.basePricePaise), title: updated.title },
        },
      }).catch(() => {});

      return reply.send({ success: true, data: { ...updated, basePricePaise: Number(updated.basePricePaise) } });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryServices.get(id);
      if (!existing) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service not found' } });
      }
      if (data.basePricePaise !== undefined && Number(data.basePricePaise) !== existing.basePricePaise) {
        memoryPriceHistories.push({
          id: `sph_${Date.now()}`,
          serviceId: id,
          oldPricePaise: existing.basePricePaise,
          newPricePaise: Number(data.basePricePaise),
          effectiveFrom: new Date(),
          reason: data.reason || 'Price update',
          changedBy: actorName,
        });
      }
      const updated = { ...existing, ...data, basePricePaise: data.basePricePaise ? Number(data.basePricePaise) : existing.basePricePaise, updatedAt: new Date() };
      memoryServices.set(id, updated);
      return reply.send({ success: true, data: updated });
    }
  });

  fastify.delete('/api/v1/admin/catalog/services/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      const updated = await prisma.service.update({
        where: { id },
        data: { isActive: false },
      });
      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'SERVICE_SOFT_DELETED',
          entityType: 'Service',
          entityId: id,
          reason: (req.body as any)?.reason || 'Deactivated service',
        },
      }).catch(() => {});
      return reply.send({ success: true, message: 'Service deactivated', data: updated });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryServices.get(id);
      if (existing) {
        existing.isActive = false;
        memoryServices.set(id, existing);
      }
      return reply.send({ success: true, message: 'Service deactivated' });
    }
  });

  // Price history query
  fastify.get('/api/v1/admin/catalog/services/:id/price-history', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      const histories = await (prisma as any).servicePriceHistory.findMany({
        where: { serviceId: id },
        orderBy: { effectiveFrom: 'desc' },
      });
      return reply.send({
        success: true,
        data: histories.map((h: any) => ({
          ...h,
          oldPricePaise: Number(h.oldPricePaise),
          newPricePaise: Number(h.newPricePaise),
          oldPriceRupees: Number((Number(h.oldPricePaise) / 100).toFixed(2)),
          newPriceRupees: Number((Number(h.newPricePaise) / 100).toFixed(2)),
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const filtered = memoryPriceHistories.filter(h => h.serviceId === id);
      return reply.send({ success: true, data: filtered });
    }
  });

  // ----------------------------------------------------
  // 3. Add-ons CRUD
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/catalog/addons', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { serviceId } = req.query as any;
    try {
      const where: any = {};
      if (serviceId) where.serviceId = serviceId;
      const addons = await (prisma as any).serviceAddon.findMany({
        where,
        orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
      });
      return reply.send({
        success: true,
        data: addons.map((a: any) => ({
          ...a,
          pricePaise: Number(a.pricePaise),
          priceRupees: Number((Number(a.pricePaise) / 100).toFixed(2)),
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      let list = Array.from(memoryAddons.values());
      if (serviceId) list = list.filter(a => a.serviceId === serviceId);
      return reply.send({ success: true, data: list });
    }
  });

  fastify.post('/api/v1/admin/catalog/addons', async (req: FastifyRequest, reply: FastifyReply) => {
    const parse = addonSchema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    const data = parse.data;
    if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
    try {
      const created = await (prisma as any).serviceAddon.create({
        data: {
          serviceId: data.serviceId,
          name: data.name,
          description: data.description,
          pricePaise: data.pricePaise,
          durationMinutes: data.durationMinutes,
          sortOrder: data.sortOrder,
          imageUrl: data.imageUrl,
          isActive: data.isActive,
        },
      });
      return reply.status(201).send({
        success: true,
        data: { ...created, pricePaise: Number(created.pricePaise) },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const id = `addon_${Date.now()}`;
      const record = { id, ...data, pricePaise: Number(data.pricePaise), createdAt: new Date(), updatedAt: new Date() };
      memoryAddons.set(id, record);
      return reply.status(201).send({ success: true, data: record });
    }
  });

  fastify.patch('/api/v1/admin/catalog/addons/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const parse = addonSchema.partial().safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    try {
      if (parse.data.pricePaise !== undefined) {
        const before = await (prisma as any).serviceAddon.findUnique?.({ where: { id } });
        if (before && BigInt(parse.data.pricePaise) !== BigInt(before.pricePaise)) {
          if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
          if (await priceNeedsFounder(prisma, (req as any).user, Number(before.pricePaise), Number(parse.data.pricePaise))) return reply.status(403).send(priceFounderOnly);
        }
      }
      const updated = await (prisma as any).serviceAddon.update({
        where: { id },
        data: parse.data,
      });
      return reply.send({ success: true, data: { ...updated, pricePaise: Number(updated.pricePaise) } });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryAddons.get(id);
      if (!existing) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Addon not found' } });
      const updated = { ...existing, ...parse.data, updatedAt: new Date() };
      memoryAddons.set(id, updated);
      return reply.send({ success: true, data: updated });
    }
  });

  fastify.delete('/api/v1/admin/catalog/addons/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      await (prisma as any).serviceAddon.update({ where: { id }, data: { isActive: false } });
      return reply.send({ success: true, message: 'Addon deactivated' });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memoryAddons.get(id);
      if (existing) { existing.isActive = false; memoryAddons.set(id, existing); }
      return reply.send({ success: true, message: 'Addon deactivated' });
    }
  });

  // ----------------------------------------------------
  // 4. Per-Area Availability & Price Overrides
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/catalog/area-prices', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    const { serviceId, pincode } = req.query as any;
    try {
      const where: any = {};
      if (serviceId) where.serviceId = serviceId;
      if (pincode) where.pincode = pincode;
      const list = await (prisma as any).areaServicePrice.findMany({
        where,
        include: { service: true },
      });
      return reply.send({
        success: true,
        data: list.map((item: any) => ({
          ...item,
          customPricePaise: item.customPricePaise ? Number(item.customPricePaise) : null,
          customPriceRupees: item.customPricePaise ? Number((Number(item.customPricePaise) / 100).toFixed(2)) : null,
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      let list = Array.from(memoryAreaPrices.values());
      if (serviceId) list = list.filter(p => p.serviceId === serviceId);
      if (pincode) list = list.filter(p => p.pincode === pincode);
      return reply.send({ success: true, data: list });
    }
  });

  fastify.post('/api/v1/admin/catalog/area-prices', async (req: FastifyRequest, reply: FastifyReply) => {
    const parse = areaPriceSchema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    const data = parse.data;
    if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
    const base = await prisma.service?.findUnique?.({ where: { id: data.serviceId }, select: { basePricePaise: true } });
    if (base && data.customPricePaise != null && await priceNeedsFounder(prisma, (req as any).user, Number(base.basePricePaise), Number(data.customPricePaise))) {
      return reply.status(403).send(priceFounderOnly);
    }
    try {
      const upserted = await (prisma as any).areaServicePrice.upsert({
        where: {
          serviceId_pincode: { serviceId: data.serviceId, pincode: data.pincode },
        },
        create: {
          serviceId: data.serviceId,
          pincode: data.pincode,
          customPricePaise: data.customPricePaise,
          isAvailable: data.isAvailable,
        },
        update: {
          customPricePaise: data.customPricePaise,
          isAvailable: data.isAvailable,
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'AREA_PRICE_SET',
          entityType: 'AreaServicePrice',
          entityId: upserted.id,
          reason: data.reason || `Set area price for pincode ${data.pincode}`,
          newState: { pincode: data.pincode, isAvailable: data.isAvailable, customPricePaise: Number(data.customPricePaise) },
        },
      }).catch(() => {});

      return reply.send({
        success: true,
        data: {
          ...upserted,
          customPricePaise: upserted.customPricePaise ? Number(upserted.customPricePaise) : null,
        },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const key = `${data.serviceId}_${data.pincode}`;
      const record = {
        id: `ap_${Date.now()}`,
        serviceId: data.serviceId,
        pincode: data.pincode,
        customPricePaise: data.customPricePaise ? Number(data.customPricePaise) : null,
        isAvailable: data.isAvailable,
        updatedAt: new Date(),
      };
      memoryAreaPrices.set(key, record);
      return reply.send({ success: true, data: record });
    }
  });

  // ----------------------------------------------------
  // 5. Pricing Surge Rules (Peak, Night, Weekend)
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/pricing/surge-rules', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    try {
      const rules = await (prisma as any).pricingSurgeRule.findMany({
        orderBy: { createdAt: 'asc' },
      });
      return reply.send({
        success: true,
        data: rules.map((r: any) => ({
          ...r,
          multiplier: Number((r.multiplierBasisPoints / 10000).toFixed(2)),
          flatSurgePaise: Number(r.flatSurgePaise),
          flatSurgeRupees: Number((Number(r.flatSurgePaise) / 100).toFixed(2)),
        })),
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      return reply.send({
        success: true,
        data: Array.from(memorySurgeRules.values()).map(r => ({
          ...r,
          multiplier: Number((r.multiplierBasisPoints / 10000).toFixed(2)),
          flatSurgePaise: Number(r.flatSurgePaise),
          flatSurgeRupees: Number((Number(r.flatSurgePaise) / 100).toFixed(2)),
        })),
      });
    }
  });

  fastify.post('/api/v1/admin/pricing/surge-rules', async (req: FastifyRequest, reply: FastifyReply) => {
    const parse = surgeRuleSchema.safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    const data = parse.data;
    try {
      const created = await (prisma as any).pricingSurgeRule.create({
        data: {
          name: data.name,
          ruleType: data.ruleType,
          multiplierBasisPoints: data.multiplierBasisPoints,
          flatSurgePaise: data.flatSurgePaise,
          startTime: data.startTime,
          endTime: data.endTime,
          daysOfWeek: data.daysOfWeek,
          city: data.city,
          effectiveFrom: data.effectiveFrom ? new Date(data.effectiveFrom) : null,
          isActive: data.isActive,
        },
      });

      await (prisma as any).auditLog.create({
        data: {
          actorId: (req as any).user?.userId,
          action: 'SURGE_RULE_CREATED',
          entityType: 'PricingSurgeRule',
          entityId: created.id,
          reason: data.reason || `Created surge rule ${data.name}`,
          newState: data,
        },
      }).catch(() => {});

      return reply.status(201).send({
        success: true,
        data: {
          ...created,
          flatSurgePaise: Number(created.flatSurgePaise),
          multiplier: Number((created.multiplierBasisPoints / 10000).toFixed(2)),
        },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const id = `sr_${Date.now()}`;
      const record = { id, ...data, flatSurgePaise: Number(data.flatSurgePaise), createdAt: new Date(), updatedAt: new Date() };
      memorySurgeRules.set(id, record);
      return reply.status(201).send({ success: true, data: record });
    }
  });

  fastify.patch('/api/v1/admin/pricing/surge-rules/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const parse = surgeRuleSchema.partial().safeParse(req.body);
    if (!parse.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parse.error.errors.map(e => e.message).join(', ') },
      });
    }
    const prisma = getPrisma(req);
    try {
      const updated = await (prisma as any).pricingSurgeRule.update({
        where: { id },
        data: parse.data,
      });
      return reply.send({
        success: true,
        data: { ...updated, flatSurgePaise: Number(updated.flatSurgePaise) },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memorySurgeRules.get(id);
      if (!existing) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Rule not found' } });
      const updated = { ...existing, ...parse.data, updatedAt: new Date() };
      memorySurgeRules.set(id, updated);
      return reply.send({ success: true, data: updated });
    }
  });

  fastify.delete('/api/v1/admin/pricing/surge-rules/:id', async (req: FastifyRequest, reply: FastifyReply) => {
    const { id } = req.params as { id: string };
    const prisma = getPrisma(req);
    try {
      await (prisma as any).pricingSurgeRule.update({ where: { id }, data: { isActive: false } });
      return reply.send({ success: true, message: 'Surge rule deactivated' });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const existing = memorySurgeRules.get(id);
      if (existing) { existing.isActive = false; memorySurgeRules.set(id, existing); }
      return reply.send({ success: true, message: 'Surge rule deactivated' });
    }
  });

  // ----------------------------------------------------
  // 6. Slots & Capacity Management
  // ----------------------------------------------------
  registerAdminResource(fastify, {
    resourceName: 'catalog/slots',
    moduleName: 'catalog',
    entityType: 'SlotCalendarCapacity',
    modelName: 'slotCalendarCapacity',
    idField: 'id',
    searchFields: ['slotName', 'serviceCategory', 'city'],
    supportsSoftDelete: true,
    createSchema: slotCapacitySchema,
    updateSchema: slotCapacitySchema.partial(),
  });

  // ----------------------------------------------------
  // 7. Blackout Dates / Holidays
  // ----------------------------------------------------
  registerAdminResource(fastify, {
    resourceName: 'catalog/blackout-dates',
    moduleName: 'catalog',
    entityType: 'BlackoutDate',
    modelName: 'blackoutDate',
    idField: 'id',
    searchFields: ['reason', 'city'],
    supportsSoftDelete: false,
    createSchema: blackoutDateSchema,
    updateSchema: blackoutDateSchema.partial(),
  });

  // ----------------------------------------------------
  // 8. Service Bundle Packages
  // ----------------------------------------------------
  registerAdminResource(fastify, {
    resourceName: 'catalog/packages',
    moduleName: 'catalog',
    entityType: 'ServiceBundlePackage',
    modelName: 'serviceBundlePackage',
    idField: 'id',
    searchFields: ['packageName', 'packageCode'],
    supportsSoftDelete: true,
    createSchema: packageSchema,
    updateSchema: packageSchema.partial(),
  });

  // ----------------------------------------------------
  // 9. Customer Price Quote Preview Calculation Engine
  // ----------------------------------------------------
  async function computeQuote(req: FastifyRequest, body: any) {
    const parse = quotePreviewSchema.safeParse(body);
    if (!parse.success) {
      throw new Error(parse.error.errors.map(e => e.message).join(', '));
    }
    const { serviceId, addonIds, pincode, scheduledAt } = parse.data;
    const prisma = getPrisma(req);

    // 1. Fetch Service
    let service: any = null;
    try {
      service = await prisma.service.findUnique({ where: { id: serviceId } });
    } catch {}
    if (!service) {
      service = memoryServices.get(serviceId) || {
        id: serviceId,
        title: 'General Service',
        basePricePaise: BigInt(50000), // Rs 500
        taxRateBasisPoints: 1800, // 18% GST
        isActive: true,
      };
    }

    if (!service.isActive) {
      throw new Error('Service is currently inactive');
    }

    // 2. Area Price & Availability Check
    let basePricePaise = BigInt(service.basePricePaise);
    let areaPriceApplied = false;

    if (pincode) {
      let areaPrice: any = null;
      try {
        areaPrice = await (prisma as any).areaServicePrice.findUnique({
          where: { serviceId_pincode: { serviceId, pincode } },
        });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        areaPrice = memoryAreaPrices.get(`${serviceId}_${pincode}`);
      }

      if (areaPrice) {
        if (!areaPrice.isAvailable) {
          throw new Error(`Service is not available in PIN code ${pincode}`);
        }
        if (areaPrice.customPricePaise) {
          basePricePaise = BigInt(areaPrice.customPricePaise);
          areaPriceApplied = true;
        }
      }
    }

    // 3. Add-ons Calculation
    const appliedAddons: any[] = [];
    let addonsTotalPaise = BigInt(0);

    for (const addonId of addonIds) {
      let addon: any = null;
      try {
        addon = await (prisma as any).serviceAddon.findUnique({ where: { id: addonId } });
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        addon = memoryAddons.get(addonId);
      }
      if (addon && addon.isActive) {
        const price = BigInt(addon.pricePaise);
        addonsTotalPaise += price;
        appliedAddons.push({
          id: addon.id,
          name: addon.name,
          pricePaise: Number(price),
          priceRupees: Number((Number(price) / 100).toFixed(2)),
        });
      }
    }

    const subtotalPaise = basePricePaise + addonsTotalPaise;

    // 4. Surge Pricing Evaluation
    const targetDate = scheduledAt ? new Date(scheduledAt) : new Date();
    const targetHour = targetDate.getHours();
    const targetDay = targetDate.getDay(); // 0 is Sunday, 6 is Saturday

    let activeSurgeRules: any[] = [];
    try {
      activeSurgeRules = await (prisma as any).pricingSurgeRule.findMany({ where: { isActive: true } });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      activeSurgeRules = Array.from(memorySurgeRules.values()).filter(r => r.isActive);
    }

    let surgeMultiplierBasisPoints = 10000; // 1.0x baseline
    let flatSurgePaise = BigInt(0);
    const appliedSurgeRules: string[] = [];

    for (const rule of activeSurgeRules) {
      let matches = false;
      if (rule.ruleType === 'NIGHT') {
        // Night: e.g. 20:00 to 06:00
        if (targetHour >= 20 || targetHour < 6) matches = true;
      } else if (rule.ruleType === 'WEEKEND') {
        // Weekend: Sat (6) or Sun (0)
        if (targetDay === 0 || targetDay === 6) matches = true;
      } else if (rule.ruleType === 'PEAK') {
        matches = true;
      }

      if (matches) {
        if (rule.multiplierBasisPoints > surgeMultiplierBasisPoints) {
          surgeMultiplierBasisPoints = rule.multiplierBasisPoints;
        }
        flatSurgePaise += BigInt(rule.flatSurgePaise || 0);
        appliedSurgeRules.push(rule.name);
      }
    }

    const multiplierSurgePaise = (subtotalPaise * BigInt(surgeMultiplierBasisPoints - 10000)) / BigInt(10000);
    const totalSurgePaise = multiplierSurgePaise + flatSurgePaise;
    const subtotalWithSurge = subtotalPaise + totalSurgePaise;

    // 5. GST Tax Calculation (R1 integer paise)
    const taxRateBasisPoints = gstBasisPoints();
    const taxPaise = (subtotalWithSurge * BigInt(taxRateBasisPoints)) / BigInt(10000);
    const grandTotalPaise = subtotalWithSurge + taxPaise;

    return {
      service: {
        id: service.id,
        title: service.title,
        basePricePaise: Number(basePricePaise),
        basePriceRupees: Number((Number(basePricePaise) / 100).toFixed(2)),
        areaPriceApplied,
      },
      addons: appliedAddons,
      addonsTotalPaise: Number(addonsTotalPaise),
      subtotalPaise: Number(subtotalPaise),
      surge: {
        appliedRules: appliedSurgeRules,
        multiplier: Number((surgeMultiplierBasisPoints / 10000).toFixed(2)),
        flatSurgePaise: Number(flatSurgePaise),
        totalSurgePaise: Number(totalSurgePaise),
        totalSurgeRupees: Number((Number(totalSurgePaise) / 100).toFixed(2)),
      },
      tax: {
        taxRateBasisPoints,
        taxPercent: Number((taxRateBasisPoints / 100).toFixed(2)),
        taxPaise: Number(taxPaise),
        taxRupees: Number((Number(taxPaise) / 100).toFixed(2)),
      },
      grandTotalPaise: Number(grandTotalPaise),
      grandTotalRupees: Number((Number(grandTotalPaise) / 100).toFixed(2)),
    };
  }

  // Public price quote preview endpoint
  fastify.post('/api/v1/pricing/quote', async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const quote = await computeQuote(req, req.body);
      return reply.send({ success: true, data: quote });
    } catch (err: any) {
      return reply.status(400).send({
        success: false,
        error: { code: 'QUOTE_CALCULATION_FAILED', message: err.message },
      });
    }
  });

  // Admin price quote endpoint
  fastify.post('/api/v1/admin/pricing/quote', async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const quote = await computeQuote(req, req.body);
      return reply.send({ success: true, data: quote });
    } catch (err: any) {
      return reply.status(400).send({
        success: false,
        error: { code: 'QUOTE_CALCULATION_FAILED', message: err.message },
      });
    }
  });

  // ----------------------------------------------------
  // 10. Bulk CSV Export and Import
  // ----------------------------------------------------
  fastify.get('/api/v1/admin/catalog/services/export', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    let services: any[] = [];
    try {
      services = await prisma.service.findMany({ include: { category: true } });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      services = Array.from(memoryServices.values());
    }

    const headers = ['ID', 'Category', 'Title', 'BasePricePaise', 'BasePriceRupees', 'TaxPercent', 'DurationMinutes', 'IsActive'];
    const rows = services.map(s => {
      const bp = Number(s.basePricePaise);
      return [
        s.id,
        s.category?.name || '',
        `"${(s.title || '').replace(/"/g, '""')}"`,
        bp,
        (bp / 100).toFixed(2),
        ((s.taxRateBasisPoints || 1800) / 100).toFixed(2),
        s.durationMinutes,
        s.isActive ? 'true' : 'false',
      ].join(',');
    });

    const csvContent = [headers.join(','), ...rows].join('\r\n');
    reply.header('Content-Type', 'text/csv');
    reply.header('Content-Disposition', 'attachment; filename="fixkaro_services_catalog.csv"');
    return reply.send(csvContent);
  });

  fastify.post('/api/v1/admin/catalog/services/import', async (req: FastifyRequest, reply: FastifyReply) => {
    const { rows, reason, dryRun } = req.body as { rows: Array<{ title: string; categoryId: string; basePricePaise: number; durationMinutes?: number }>; reason?: string; dryRun?: boolean };
    if (!Array.isArray(rows) || rows.length === 0) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_INPUT', message: 'rows array is required for bulk import' },
      });
    }
    if (!dryRun && !(await canEditPrice(getPrisma(req), (req as any).user))) return reply.status(403).send(priceForbidden);
    if (dryRun) {
      const validRows = rows.filter((r) => r.title && r.categoryId && Number(r.basePricePaise) > 0);
      return reply.send({
        success: true,
        data: { dryRun: true, totalRows: rows.length, validCount: validRows.length, invalidCount: rows.length - validRows.length },
      });
    }
    const prisma = getPrisma(req);
    const actorName = getActorName(req);
    let importedCount = 0;

    for (const row of rows) {
      try {
        const created = await prisma.service.create({
          data: {
            categoryId: row.categoryId,
            title: row.title,
            basePricePaise: BigInt(row.basePricePaise),
            durationMinutes: row.durationMinutes || 60,
            isActive: true,
          },
        });
        importedCount++;
        try {
          await (prisma as any).servicePriceHistory.create({
            data: {
              serviceId: created.id,
              oldPricePaise: BigInt(0),
              newPricePaise: BigInt(row.basePricePaise),
              reason: reason || 'Bulk CSV Import',
              changedBy: actorName,
            },
          });
        } catch {}
      } catch (dbError) { rethrowIfDatabaseError(dbError);
        const id = `svc_import_${Date.now()}_${importedCount}`;
        memoryServices.set(id, { id, ...row, isActive: true });
        importedCount++;
      }
    }

    await (prisma as any).auditLog.create({
      data: {
        actorId: (req as any).user?.userId,
        action: 'CATALOG_BULK_IMPORT',
        entityType: 'Service',
        entityId: 'BULK',
        reason: reason || `Imported ${importedCount} services via CSV`,
        newState: { count: importedCount },
      },
    }).catch(() => {});

    return reply.send({ success: true, message: `Successfully imported ${importedCount} services` });
  });

  // ====================================================
  // 8. Scheduled Price Changes (Effective-from, new bookings only)
  // ====================================================
  fastify.get('/api/v1/admin/catalog/scheduled-price-changes', async (req: FastifyRequest, reply: FastifyReply) => {
    const prisma = getPrisma(req);
    let list: any[] = [];
    try {
      list = (await (prisma as any).scheduledPriceChange?.findMany?.({ orderBy: { effectiveFrom: 'asc' }, take: 100 })) || [];
    } catch {}
    return reply.send({
      success: true,
      data: list.map((x: any) => ({ ...x, newPricePaise: Number(x.newPricePaise || 0) })),
    });
  });

  fastify.post('/api/v1/admin/catalog/scheduled-price-changes', async (req: FastifyRequest, reply: FastifyReply) => {
    const { serviceId, newPricePaise, effectiveFrom, reason } = (req.body as any) || {};
    if (!serviceId || !newPricePaise || !effectiveFrom || !reason || String(reason).trim().length < 3) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: 'serviceId, newPricePaise, effectiveFrom and reason are required' },
      });
    }
    const prisma = getPrisma(req);
    const actorName = getActorName(req);
    if (!(await canEditPrice(prisma, (req as any).user))) return reply.status(403).send(priceForbidden);
    const base = await prisma.service?.findUnique?.({ where: { id: serviceId }, select: { basePricePaise: true } });
    if (base && await priceNeedsFounder(prisma, (req as any).user, Number(base.basePricePaise), Number(newPricePaise))) return reply.status(403).send(priceFounderOnly);
    const created = await (prisma as any).scheduledPriceChange.create({
      data: {
        serviceId,
        newPricePaise: BigInt(newPricePaise),
        effectiveFrom: new Date(effectiveFrom),
        reason: String(reason).trim(),
        createdBy: actorName,
      },
    });
    await (prisma as any).auditLog?.create?.({
      data: {
        actorId: (req as any).user?.userId || null,
        action: 'SCHEDULED_PRICE_CHANGE_CREATED',
        entityType: 'Service',
        entityId: serviceId,
        reason: String(reason).trim(),
        newState: { newPricePaise: Number(newPricePaise), effectiveFrom, actorName },
      },
    }).catch(() => {});
    return reply.status(201).send({
      success: true,
      data: { ...created, newPricePaise: Number(created.newPricePaise) },
    });
  });
}
