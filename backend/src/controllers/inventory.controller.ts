import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';

let prismaClient: PrismaClient | null = null;

export function setInventoryPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) throw new Error('Prisma client not initialized for InventoryController');
  return prismaClient;
}

export async function getInventoryDashboardHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;

  const parts = await prisma.inventoryPart.findMany();
  const totalParts = parts.length;
  const inStock = parts.filter((p: any) => p.currentStock > p.minStockThreshold).length;
  const lowStock = parts.filter((p: any) => p.currentStock > 0 && p.currentStock <= p.minStockThreshold).length;
  const outOfStock = parts.filter((p: any) => p.currentStock === 0).length;
  const totalValuePaise = parts.reduce((sum: any, p: any) => sum + Number(p.costPricePaise) * p.currentStock, 0);

  return reply.status(200).send({
    success: true,
    data: { totalParts, inStock, lowStock, outOfStock, totalValuePaise }
  });
}

export async function getInventoryPartsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const query = (request.query as any) || {};

  const where: any = {};
  if (query.category) where.category = query.category;
  if (query.search) {
    where.OR = [
      { name: { contains: query.search, mode: 'insensitive' } },
      { sku: { contains: query.search, mode: 'insensitive' } },
      { brand: { contains: query.search, mode: 'insensitive' } },
    ];
  }

  const parts = await prisma.inventoryPart.findMany({ where, orderBy: { name: 'asc' } });

  return reply.status(200).send({
    success: true,
    data: parts.map((p: any) => ({
      ...p,
      costPricePaise: p.costPricePaise.toString(),
      sellingPricePaise: p.sellingPricePaise.toString(),
    }))
  });
}

export async function createInventoryPartHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const body = (request.body as any) || {};
  const { sku, name, category, brand, unit, costPricePaise, sellingPricePaise, minStockThreshold, currentStock, supplierInfo } = body;

  if (!sku || !name || !category) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'sku, name, and category are required.', requestId: request.id }
    });
  }

  const existing = await prisma.inventoryPart.findUnique({ where: { sku } });
  if (existing) {
    return reply.status(400).send({
      success: false,
      error: { code: 'SKU_EXISTS', message: 'A part with this SKU already exists.', requestId: request.id }
    });
  }

  const initStock = Number(currentStock || 0);

  const part = await prisma.inventoryPart.create({
    data: {
      sku,
      name,
      category,
      brand: brand || 'Generic',
      unit: unit || 'pcs',
      costPricePaise: BigInt(costPricePaise || 0),
      sellingPricePaise: BigInt(sellingPricePaise || 0),
      minStockThreshold: Number(minStockThreshold || 5),
      currentStock: initStock,
      supplierInfo: supplierInfo || null,
    }
  });

  if (initStock > 0) {
    await prisma.inventoryLedger.create({
      data: {
        partId: part.id,
        quantityChange: initStock,
        beforeQty: 0,
        afterQty: initStock,
        movementType: 'IN',
        actorId: request.user!.userId,
        reason: 'Initial stock setup',
      }
    });
  }

  return reply.status(201).send({
    success: true,
    data: {
      ...part,
      costPricePaise: part.costPricePaise.toString(),
      sellingPricePaise: part.sellingPricePaise.toString(),
    }
  });
}

export async function adjustStockHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: partId } = request.params as { id: string };
  const prisma = getPrisma() as any;
  const body = (request.body as any) || {};
  const { quantityChange, movementType, reason } = body;

  if (quantityChange == null || !movementType || !reason) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'quantityChange, movementType, and reason are required.', requestId: request.id }
    });
  }

  const part = await prisma.inventoryPart.findUnique({ where: { id: partId } });
  if (!part) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Inventory part not found.', requestId: request.id }
    });
  }

  const delta = Number(quantityChange);
  const beforeQty = part.currentStock;
  const afterQty = beforeQty + delta;

  if (afterQty < 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'NEGATIVE_STOCK_NOT_ALLOWED', message: `Stock cannot drop below 0. Current: ${beforeQty}, Requested Change: ${delta}.`, requestId: request.id }
    });
  }

  const updatedPart = await prisma.inventoryPart.update({
    where: { id: partId },
    data: { currentStock: afterQty }
  });

  await prisma.inventoryLedger.create({
    data: { partId, quantityChange: delta, beforeQty, afterQty, movementType, actorId: request.user!.userId, reason }
  });

  return reply.status(200).send({
    success: true,
    data: {
      ...updatedPart,
      costPricePaise: updatedPart.costPricePaise.toString(),
      sellingPricePaise: updatedPart.sellingPricePaise.toString(),
    }
  });
}

export async function getInventoryLedgerHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { partId } = request.query as { partId?: string };

  const where: any = {};
  if (partId) where.partId = partId;

  const ledger = await prisma.inventoryLedger.findMany({
    where,
    include: { part: true },
    orderBy: { createdAt: 'desc' },
    take: 100,
  });

  return reply.status(200).send({
    success: true,
    data: ledger.map((l: any) => ({
      ...l,
      partName: l.part?.name,
      partSku: l.part?.sku,
    }))
  });
}

export async function recordJobMaterialUsageHandler(request: FastifyRequest, reply: FastifyReply) {
  if (request.user?.role !== 'WORKER' && request.user?.role !== 'ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Worker role required.', requestId: request.id }
    });
  }

  const prisma = getPrisma() as any;
  const body = (request.body as any) || {};
  const { bookingId, partId, quantity } = body;
  const workerUserId = request.user!.userId;

  if (!bookingId || !partId || !quantity) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'bookingId, partId, and quantity are required.', requestId: request.id }
    });
  }

  const booking = await prisma.booking.findUnique({ where: { id: bookingId } });
  if (!booking) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Booking not found.', requestId: request.id }
    });
  }

  const allowedStatuses = ['ASSIGNED', 'WORKER_EN_ROUTE', 'WORKER_ARRIVED', 'WORK_IN_PROGRESS'];
  if (!allowedStatuses.includes(booking.status)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'TERMINAL_JOB_STATE', message: `Cannot record materials for booking in ${booking.status} status.`, requestId: request.id }
    });
  }

  if (request.user!.role === 'WORKER' && (prisma as any).auditLog) {
    const assignmentLog = await prisma.auditLog.findFirst({
      where: {
        entityId: bookingId,
        action: { in: ['WORKER_ACCEPTED_JOB', 'ADMIN_WORKER_ASSIGNED', 'WORKER_DISPATCH_ASSIGNED', 'WORKER_REASSIGNED'] }
      },
      orderBy: { createdAt: 'desc' }
    });
    const assignedWorkerId = assignmentLog?.actorId || (assignmentLog?.newState as any)?.workerUserId;
    if (!assignedWorkerId || assignedWorkerId !== workerUserId) {
      return reply.status(403).send({
        success: false,
        error: { code: 'FORBIDDEN', message: 'You are not the assigned worker for this booking.', requestId: request.id }
      });
    }
  }

  const qty = Number(quantity);
  if (isNaN(qty) || qty <= 0) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'Quantity must be a positive number.', requestId: request.id }
    });
  }

  try {
    const result = await prisma.$transaction(async (tx: any) => {
      const part = await tx.inventoryPart.findUnique({ where: { id: partId } });
      if (!part) {
        throw new Error('PART_NOT_FOUND');
      }

      if (part.currentStock < qty) {
        throw new Error('INSUFFICIENT_STOCK');
      }

      const beforeQty = part.currentStock;
      const afterQty = beforeQty - qty;

      await tx.inventoryPart.update({ where: { id: partId }, data: { currentStock: afterQty } });

      const jobMaterial = await tx.jobMaterial.create({
        data: {
          bookingId,
          workerId: workerUserId,
          partId,
          quantity: qty,
          unitCostPaise: part.costPricePaise,
          unitPricePaise: part.sellingPricePaise,
          status: 'DEDUCTED',
        }
      });

      await tx.inventoryLedger.create({
        data: {
          partId,
          quantityChange: -qty,
          beforeQty,
          afterQty,
          movementType: 'JOB_USAGE',
          bookingId,
          actorId: workerUserId,
          reason: `Material used on job ${bookingId}`,
        }
      });

      return { jobMaterial, beforeQty, afterQty };
    });

    return reply.status(201).send({
      success: true,
      data: {
        ...result.jobMaterial,
        unitCostPaise: result.jobMaterial.unitCostPaise.toString(),
        unitPricePaise: result.jobMaterial.unitPricePaise.toString(),
      }
    });
  } catch (err: any) {
    if (err.message === 'PART_NOT_FOUND') {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: 'Inventory part not found.', requestId: request.id }
      });
    }
    if (err.message === 'INSUFFICIENT_STOCK') {
      return reply.status(400).send({
        success: false,
        error: { code: 'INSUFFICIENT_STOCK', message: 'Insufficient stock available for requested quantity.', requestId: request.id }
      });
    }
    throw err;
  }
}
