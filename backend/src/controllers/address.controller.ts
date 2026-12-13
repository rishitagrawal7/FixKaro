import { watchDatabase } from '../utils/db-outage-guard.js';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

let prismaClient: PrismaClient | null = null;

export function setAddressPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(request?: FastifyRequest): PrismaClient {
  if (request && (request as any).server?.prisma) {
    return (request as any).server.prisma;
  }
  if (request && (request as any).prisma) {
    return (request as any).prisma;
  }
  if (prismaClient) {
    return prismaClient;
  }
  return watchDatabase(new PrismaClient());
}

const createAddressSchema = z.object({
  label: z.enum(['HOME', 'WORK', 'OTHER']).default('HOME'),
  houseFlat: z.string().min(1, 'House/Flat is required').max(255),
  streetArea: z.string().min(1, 'Street/Area is required').max(255),
  landmark: z.string().max(255).optional().nullable(),
  city: z.string().min(1, 'City is required').max(100),
  state: z.string().max(100).default('Delhi'),
  pincode: z.string().regex(/^\d{6}$/, 'Pincode must be a 6-digit Indian postal code'),
  latitude: z.number().min(-90).max(90).optional().nullable(),
  longitude: z.number().min(-180).max(180).optional().nullable(),
  isDefault: z.boolean().optional().default(false),
});

const updateAddressSchema = z.object({
  label: z.enum(['HOME', 'WORK', 'OTHER']).optional(),
  houseFlat: z.string().min(1).max(255).optional(),
  streetArea: z.string().min(1).max(255).optional(),
  landmark: z.string().max(255).optional().nullable(),
  city: z.string().min(1).max(100).optional(),
  state: z.string().max(100).optional(),
  pincode: z.string().regex(/^\d{6}$/, 'Pincode must be a 6-digit Indian postal code').optional(),
  latitude: z.number().min(-90).max(90).optional().nullable(),
  longitude: z.number().min(-180).max(180).optional().nullable(),
  isDefault: z.boolean().optional(),
});

export async function getCustomerAddressesHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId },
  });

  if (!customerProfile) {
    return reply.status(200).send({ success: true, data: [] });
  }

  const addresses = await prisma.address.findMany({
    where: {
      customerId: customerProfile.id,
      isArchived: false,
    },
    orderBy: [
      { isDefault: 'desc' },
      { createdAt: 'desc' },
    ],
  });

  return reply.status(200).send({
    success: true,
    data: addresses,
  });
}

export async function createAddressHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId },
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_PROFILE_NOT_FOUND', message: 'Customer profile not found.', requestId: request.id },
    });
  }

  const parseResult = createAddressSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'VALIDATION_ERROR',
        message: parseResult.error.errors[0]?.message || 'Invalid address input',
        requestId: request.id,
        details: parseResult.error.errors,
      },
    });
  }

  const body = parseResult.data;

  return await prisma.$transaction(async (tx) => {
    const existingCount = await tx.address.count({
      where: { customerId: customerProfile.id, isArchived: false },
    });

    const shouldBeDefault = body.isDefault || existingCount === 0;

    if (shouldBeDefault) {
      await tx.address.updateMany({
        where: { customerId: customerProfile.id },
        data: { isDefault: false },
      });
    }

    const newAddress = await tx.address.create({
      data: {
        customerId: customerProfile.id,
        label: body.label,
        houseFlat: body.houseFlat,
        streetArea: body.streetArea,
        landmark: body.landmark || null,
        city: body.city,
        state: body.state,
        pincode: body.pincode,
        latitude: body.latitude ?? null,
        longitude: body.longitude ?? null,
        isDefault: shouldBeDefault,
      },
    });

    return reply.status(201).send({
      success: true,
      message: 'Address created successfully.',
      data: newAddress,
    });
  });
}

export async function updateAddressHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma(request);

  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId },
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_PROFILE_NOT_FOUND', message: 'Customer profile not found.', requestId: request.id },
    });
  }

  const address = await prisma.address.findUnique({
    where: { id },
  });

  if (!address || address.isArchived) {
    return reply.status(404).send({
      success: false,
      error: { code: 'ADDRESS_NOT_FOUND', message: 'Address not found.', requestId: request.id },
    });
  }

  if (address.customerId !== customerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this address.', requestId: request.id },
    });
  }

  const parseResult = updateAddressSchema.safeParse(request.body);
  if (!parseResult.success) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'VALIDATION_ERROR',
        message: parseResult.error.errors[0]?.message || 'Invalid address input',
        requestId: request.id,
        details: parseResult.error.errors,
      },
    });
  }

  const body = parseResult.data;

  return await prisma.$transaction(async (tx) => {
    if (body.isDefault === true) {
      await tx.address.updateMany({
        where: { customerId: customerProfile.id },
        data: { isDefault: false },
      });
    } else if (body.isDefault === false && address.isDefault) {
      const another = await tx.address.findFirst({
        where: { customerId: customerProfile.id, isArchived: false, id: { not: id } },
        orderBy: { createdAt: 'desc' },
      });
      if (another) {
        await tx.address.update({
          where: { id: another.id },
          data: { isDefault: true },
        });
      }
    }

    const updated = await tx.address.update({
      where: { id },
      data: {
        ...(body.label ? { label: body.label } : {}),
        ...(body.houseFlat ? { houseFlat: body.houseFlat } : {}),
        ...(body.streetArea ? { streetArea: body.streetArea } : {}),
        ...(body.landmark !== undefined ? { landmark: body.landmark } : {}),
        ...(body.city ? { city: body.city } : {}),
        ...(body.state ? { state: body.state } : {}),
        ...(body.pincode ? { pincode: body.pincode } : {}),
        ...(body.latitude !== undefined ? { latitude: body.latitude } : {}),
        ...(body.longitude !== undefined ? { longitude: body.longitude } : {}),
        ...(body.isDefault !== undefined ? { isDefault: body.isDefault } : {}),
      },
    });

    return reply.status(200).send({
      success: true,
      message: 'Address updated successfully.',
      data: updated,
    });
  });
}

export async function deleteAddressHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma(request);

  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId },
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_PROFILE_NOT_FOUND', message: 'Customer profile not found.', requestId: request.id },
    });
  }

  const address = await prisma.address.findUnique({
    where: { id },
    include: { bookings: { select: { id: true } } },
  });

  if (!address || address.isArchived) {
    return reply.status(404).send({
      success: false,
      error: { code: 'ADDRESS_NOT_FOUND', message: 'Address not found.', requestId: request.id },
    });
  }

  if (address.customerId !== customerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this address.', requestId: request.id },
    });
  }

  return await prisma.$transaction(async (tx) => {
    // Preserve address if referenced by historical bookings
    if (address.bookings && address.bookings.length > 0) {
      await tx.address.update({
        where: { id },
        data: { isArchived: true, isDefault: false },
      });
    } else {
      await tx.address.delete({
        where: { id },
      });
    }

    // If deleted address was default, promote another address to default if any exists
    if (address.isDefault) {
      const remaining = await tx.address.findFirst({
        where: { customerId: customerProfile.id, isArchived: false },
        orderBy: { createdAt: 'desc' },
      });
      if (remaining) {
        await tx.address.update({
          where: { id: remaining.id },
          data: { isDefault: true },
        });
      }
    }

    return reply.status(200).send({
      success: true,
      message: 'Address removed successfully.',
    });
  });
}

export async function setDefaultAddressHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id } = request.params as { id: string };
  const prisma = getPrisma(request);

  const customerProfile = await prisma.customerProfile.findUnique({
    where: { userId: request.user!.userId },
  });

  if (!customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_PROFILE_NOT_FOUND', message: 'Customer profile not found.', requestId: request.id },
    });
  }

  const address = await prisma.address.findUnique({
    where: { id },
  });

  if (!address || address.isArchived) {
    return reply.status(404).send({
      success: false,
      error: { code: 'ADDRESS_NOT_FOUND', message: 'Address not found.', requestId: request.id },
    });
  }

  if (address.customerId !== customerProfile.id) {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'You do not own this address.', requestId: request.id },
    });
  }

  return await prisma.$transaction(async (tx) => {
    await tx.address.updateMany({
      where: { customerId: customerProfile.id },
      data: { isDefault: false },
    });

    const updated = await tx.address.update({
      where: { id },
      data: { isDefault: true },
    });

    return reply.status(200).send({
      success: true,
      message: 'Default address updated.',
      data: updated,
    });
  });
}
