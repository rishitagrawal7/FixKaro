import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

let prismaClient: PrismaClient | null = null;

export function setCustomerFavoritesPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) {
    throw new Error('Prisma client not initialized for CustomerFavoritesController');
  }
  return prismaClient;
}

const serviceIdParamSchema = z.object({
  serviceId: z.string().uuid('Invalid service ID format')
});

export async function getFavoritesHandler(request: FastifyRequest, reply: FastifyReply) {
  const userId = (request as any).user?.userId;
  if (!userId) {
    return reply.status(401).send({ success: false, error: { code: 'UNAUTHORIZED', message: 'Authentication required' } });
  }

  const prisma = getPrisma();
  const favorites = await (prisma as any).customerFavorite.findMany({
    where: { customerId: userId },
    orderBy: { createdAt: 'desc' },
    select: { serviceId: true, createdAt: true }
  });

  return reply.status(200).send({
    success: true,
    data: favorites.map((f: any) => ({ serviceId: f.serviceId, createdAt: f.createdAt }))
  });
}

export async function addFavoriteHandler(request: FastifyRequest, reply: FastifyReply) {
  const userId = (request as any).user?.userId;
  if (!userId) {
    return reply.status(401).send({ success: false, error: { code: 'UNAUTHORIZED', message: 'Authentication required' } });
  }

  const parseResult = serviceIdParamSchema.safeParse(request.params);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', ') }
    });
  }

  const { serviceId } = parseResult.data;
  const prisma = getPrisma();

  const service = await prisma.service.findUnique({ where: { id: serviceId }, select: { id: true, isActive: true } });
  if (!service || !service.isActive) {
    return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Service not found' } });
  }

  await (prisma as any).customerFavorite.upsert({
    where: { customerId_serviceId: { customerId: userId, serviceId } },
    create: { customerId: userId, serviceId },
    update: {}
  });

  return reply.status(200).send({ success: true, data: { serviceId, saved: true } });
}

export async function removeFavoriteHandler(request: FastifyRequest, reply: FastifyReply) {
  const userId = (request as any).user?.userId;
  if (!userId) {
    return reply.status(401).send({ success: false, error: { code: 'UNAUTHORIZED', message: 'Authentication required' } });
  }

  const parseResult = serviceIdParamSchema.safeParse(request.params);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: parseResult.error.errors.map(e => e.message).join(', ') }
    });
  }

  const { serviceId } = parseResult.data;
  const prisma = getPrisma();

  await (prisma as any).customerFavorite.deleteMany({
    where: { customerId: userId, serviceId }
  });

  return reply.status(200).send({ success: true, data: { serviceId, saved: false } });
}
