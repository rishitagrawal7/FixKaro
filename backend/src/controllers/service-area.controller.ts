import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { isAreaBookable } from '../services/location-distance.service.js';

let prismaClient: PrismaClient | null = null;

export function setServiceAreaPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) throw new Error('Prisma client not initialized for ServiceAreaController');
  return prismaClient;
}

export async function checkPincodeCoverageHandler(request: FastifyRequest, reply: FastifyReply) {
  const { pincode } = request.query as { pincode?: string };
  const prisma = getPrisma() as any;

  if (!pincode || pincode.trim().length === 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'pincode query parameter is required.', requestId: request.id }
    });
  }

  const cleanPincode = pincode.trim();
  const area = await prisma.serviceArea.findUnique({
    where: { pincode: cleanPincode },
    include: { city: true }
  });

  if (!isAreaBookable(area) || (area.city && !area.city.isEnabled)) {
    return reply.status(200).send({
      success: true,
      data: { isServed: false, pincode: cleanPincode, message: 'FixKaro service is coming soon to your pincode!' }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      isServed: true,
      pincode: cleanPincode,
      areaName: area.areaName,
      cityName: area.city?.name ?? area.cityName,
      state: area.city?.state ?? '',
      supportedCategoryIds: area.supportedCategoryIds ? area.supportedCategoryIds.split(',') : [],
    }
  });
}

export async function getAdminCitiesHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;

  const cities = await prisma.serviceCity.findMany({ include: { areas: true }, orderBy: { name: 'asc' } });

  return reply.status(200).send({
    success: true,
    data: cities.map((c: any) => ({
      ...c,
      areaCount: c.areas.length,
      activeAreaCount: c.areas.filter((a: any) => a.isEnabled).length,
    }))
  });
}

export async function createAdminCityHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { name, state } = (request.body as any) || {};

  if (!name || !state) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'name and state are required.', requestId: request.id }
    });
  }

  const existing = await prisma.serviceCity.findUnique({ where: { name } });
  if (existing) {
    return reply.status(400).send({
      success: false,
      error: { code: 'CITY_EXISTS', message: 'Operating city already exists.', requestId: request.id }
    });
  }

  const city = await prisma.serviceCity.create({ data: { name, state, isEnabled: true } });
  return reply.status(201).send({ success: true, data: city });
}

export async function updateAdminCityHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma() as any;
  const { isEnabled } = (request.body as any) || {};

  const city = await prisma.serviceCity.update({ where: { id }, data: { isEnabled: isEnabled !== false } });
  return reply.status(200).send({ success: true, data: city });
}

export async function getAdminServiceAreasHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { cityId } = request.query as { cityId?: string };

  const where: any = {};
  if (cityId) where.cityId = cityId;

  const areas = await prisma.serviceArea.findMany({ where, include: { city: true }, orderBy: { pincode: 'asc' } });

  return reply.status(200).send({
    success: true,
    data: areas.map((a: any) => ({
      ...a,
      isActive: a.isEnabled !== false && a.isServiceable !== false,
      cityName: a.city?.name || a.cityName
    }))
  });
}

export async function createAdminServiceAreaHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { cityId, pincode, areaName, supportedCategoryIds, isEnabled, isActive } = (request.body as any) || {};

  if (!pincode || !areaName) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'pincode and areaName are required.', requestId: request.id }
    });
  }

  const existing = await prisma.serviceArea.findUnique({ where: { pincode } });
  if (existing) {
    return reply.status(400).send({
      success: false,
      error: { code: 'PINCODE_EXISTS', message: 'Service area with this pincode already exists.', requestId: request.id }
    });
  }

  const activeVal = isEnabled !== undefined ? isEnabled : (isActive !== undefined ? isActive : true);

  const area = await prisma.serviceArea.create({
    data: {
      cityId: cityId || null,
      pincode,
      areaName,
      supportedCategoryIds: Array.isArray(supportedCategoryIds) ? supportedCategoryIds.join(',') : (supportedCategoryIds || null),
      isEnabled: activeVal !== false,
      isServiceable: activeVal !== false,
    }
  });

  if (typeof prisma.auditLog?.create === 'function') {
    await prisma.auditLog.create({
      data: {
        actorId: request.user?.userId || null,
        action: 'ADMIN_SERVICE_AREA_CREATED',
        entityType: 'ServiceArea',
        entityId: area.id,
        newState: { pincode, areaName, isEnabled: area.isEnabled, isServiceable: area.isServiceable }
      }
    }).catch(() => {});
  }

  return reply.status(201).send({
    success: true,
    data: {
      ...area,
      isActive: area.isEnabled !== false && area.isServiceable !== false
    }
  });
}

export async function updateAdminServiceAreaHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma() as any;
  const { isEnabled, isActive, supportedCategoryIds, areaName } = (request.body as any) || {};

  const data: any = {};
  const activeVal = isEnabled !== undefined ? isEnabled : isActive;
  if (activeVal !== undefined) {
    data.isEnabled = activeVal !== false;
    data.isServiceable = activeVal !== false;
  }
  if (areaName !== undefined) data.areaName = areaName;
  if (supportedCategoryIds !== undefined) {
    data.supportedCategoryIds = Array.isArray(supportedCategoryIds) ? supportedCategoryIds.join(',') : supportedCategoryIds;
  }

  const area = await prisma.serviceArea.update({ where: { id }, data });
  return reply.status(200).send({
    success: true,
    data: {
      ...area,
      isActive: area.isEnabled !== false && area.isServiceable !== false
    }
  });
}
