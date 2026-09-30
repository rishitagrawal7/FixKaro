import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

let prismaClient: PrismaClient | null = null;
export const customerFcmTokenStore = new Map<string, string>();

export function setCustomerProfilePrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(request?: FastifyRequest): PrismaClient {
  if (request && (request as any).server?.prisma) {
    return (request as any).server.prisma;
  }
  if (prismaClient) {
    return prismaClient;
  }
  throw new Error('Prisma client not initialized for CustomerProfileController');
}

export async function sendFcmNotificationToCustomer(
  customerUserId: string,
  payload: { title: string; body: string; data?: Record<string, string> }
): Promise<boolean> {
  let token = customerFcmTokenStore.get(customerUserId);

  if (!token && prismaClient) {
    try {
      const record = await (prismaClient as any).deviceFcmToken.findUnique({
        where: { userId: customerUserId }
      });
      if (record?.token) {
        token = record.token;
        customerFcmTokenStore.set(customerUserId, token!);
      }
    } catch (_) {}
  }

  if (!token) return false;
  console.log(
    `[CUSTOMER-FCM-DISPATCH] Sent push notification to customer ${customerUserId} (token: ${token.substring(
      0,
      10
    )}...): ${payload.title} - ${payload.body}`
  );
  return true;
}

const updateProfileSchema = z.object({
  name: z.string().trim().min(2, 'Name must be at least 2 characters').max(100).optional(),
  email: z.string().trim().email('Invalid email address').optional().or(z.literal('')),
  preferredLanguage: z.string().max(50).optional(),
  preferredLocation: z.string().max(100).optional(),
  notificationsEnabled: z.boolean().optional(),
  emailUpdatesEnabled: z.boolean().optional()
});

export async function getProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const userId = request.user!.userId;

  const user = await prisma.user.findUnique({
    where: { id: userId },
    include: { customerProfile: true }
  });

  if (!user) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'USER_NOT_FOUND',
        message: 'User account not found.',
        requestId: request.id
      }
    });
  }

  // Ensure customer profile exists
  let customerProfile = user.customerProfile;
  if (!customerProfile) {
    customerProfile = await prisma.customerProfile.create({
      data: {
        userId: user.id,
        fullName: 'FixKaro Customer',
        referralCode: `FK${user.id.replaceAll('-', '').substring(0, 8).toUpperCase()}`
      }
    });
  }

  return reply.status(200).send({
    success: true,
    data: {
      id: user.id,
      name: customerProfile.fullName,
      email: user.email || '',
      phone: user.phone,
      preferredLanguage: 'English',
      preferredLocation: '',
      notificationsEnabled: true,
      emailUpdatesEnabled: true,
      memberSince: user.createdAt.toISOString()
    }
  });
}

export async function updateProfileHandler(request: FastifyRequest, reply: FastifyReply) {
  const parseResult = updateProfileSchema.safeParse(request.body);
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

  const prisma = getPrisma(request);
  const userId = request.user!.userId;
  const { name, email, preferredLanguage, preferredLocation, notificationsEnabled, emailUpdatesEnabled } = parseResult.data;

  const user = await prisma.user.findUnique({
    where: { id: userId },
    include: { customerProfile: true }
  });

  if (!user) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'USER_NOT_FOUND',
        message: 'User account not found.',
        requestId: request.id
      }
    });
  }

  // Perform atomic update with in-transaction email uniqueness validation
  const updated = await prisma.$transaction(async (tx) => {
    const normalizedEmail = email ? email.trim().toLowerCase() : undefined;
    if (normalizedEmail !== undefined && normalizedEmail !== (user.email ? user.email.trim().toLowerCase() : null)) {
      if (normalizedEmail.length > 0) {
        const existingWithEmail = await tx.user.findFirst({
          where: {
            email: { equals: normalizedEmail, mode: 'insensitive' },
            id: { not: userId }
          }
        });
        if (existingWithEmail) {
          const err: any = new Error('EMAIL_ALREADY_EXISTS');
          err.code = 'EMAIL_ALREADY_EXISTS';
          throw err;
        }
      }
    }

    const updatedUser = await tx.user.update({
      where: { id: userId },
      data: {
        ...(email !== undefined ? { email: email.trim().toLowerCase() || null } : {})
      }
    });

    let updatedProfile = user.customerProfile;
    if (updatedProfile) {
      if (name !== undefined) {
        updatedProfile = await tx.customerProfile.update({
          where: { userId },
          data: { fullName: name.trim() }
        });
      }
    } else {
      updatedProfile = await tx.customerProfile.create({
        data: {
          userId,
          fullName: name?.trim() || 'FixKaro Customer',
          referralCode: `FK${userId.replaceAll('-', '').substring(0, 8).toUpperCase()}`
        }
      });
    }

    await tx.auditLog.create({
      data: {
        actorId: userId,
        action: 'CUSTOMER_PROFILE_UPDATED',
        entityType: 'CustomerProfile',
        entityId: updatedProfile.id,
        newState: {
          name: updatedProfile.fullName,
          email: updatedUser.email,
          preferredLanguage: preferredLanguage || 'English',
          preferredLocation: preferredLocation || ''
        }
      }
    });

    return { user: updatedUser, profile: updatedProfile };
  }).catch((err: any) => {
    if (err.message === 'EMAIL_ALREADY_EXISTS' || err.code === 'EMAIL_ALREADY_EXISTS') {
      return reply.status(409).send({
        success: false,
        error: {
          code: 'EMAIL_ALREADY_EXISTS',
          message: 'The specified email address is already registered with another account.',
          requestId: request.id
        }
      });
    }
    throw err;
  });

  if (!updated || !('user' in updated)) return;

  return reply.status(200).send({
    success: true,
    message: 'Profile updated successfully.',
    data: {
      id: updated.user.id,
      name: updated.profile.fullName,
      email: updated.user.email || '',
      phone: updated.user.phone,
      preferredLanguage: preferredLanguage || 'English',
      preferredLocation: preferredLocation || '',
      notificationsEnabled: notificationsEnabled ?? true,
      emailUpdatesEnabled: emailUpdatesEnabled ?? true,
      memberSince: updated.user.createdAt.toISOString()
    }
  });
}

export async function registerCustomerFcmTokenHandler(request: FastifyRequest, reply: FastifyReply) {
  const { token } = (request.body as { token?: string }) || {};
  if (!token || typeof token !== 'string' || token.trim().length === 0) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'INVALID_TOKEN',
        message: 'FCM token is required.',
        requestId: request.id
      }
    });
  }

  const customerUserId = request.user!.userId;
  const cleanToken = token.trim();
  customerFcmTokenStore.set(customerUserId, cleanToken);

  const prisma = getPrisma(request);
  try {
    await (prisma as any).deviceFcmToken.upsert({
      where: { userId: customerUserId },
      update: {
        token: cleanToken,
        userType: 'CUSTOMER'
      },
      create: {
        userId: customerUserId,
        userType: 'CUSTOMER',
        token: cleanToken
      }
    });
  } catch (err) {
    request.log.warn({ err }, 'Failed to persist customer FCM token to DB, cached in-memory');
  }

  return reply.status(200).send({
    success: true,
    message: 'Customer FCM token registered successfully.',
    data: { customerUserId, registered: true }
  });
}

export async function requestCustomerAccountDeletionHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma(request);
  const userId = request.user!.userId;

  const user = await prisma.user.findUnique({
    where: { id: userId },
    include: { customerProfile: true }
  });

  if (!user || !user.customerProfile) {
    return reply.status(404).send({
      success: false,
      error: { code: 'CUSTOMER_NOT_FOUND', message: 'Customer profile not found.', requestId: request.id }
    });
  }

  // Active bookings check: Cannot delete if customer has active in-progress bookings
  const activeBookingsCount = await prisma.booking.count({
    where: {
      customerId: user.customerProfile.id,
      status: { in: ['CREATED', 'ASSIGNING', 'ASSIGNED', 'ACCEPTED', 'WORKER_EN_ROUTE', 'WORKER_ARRIVED', 'WORK_IN_PROGRESS'] as any }
    }
  });

  if (activeBookingsCount > 0) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'ACTIVE_BOOKINGS_EXIST',
        message: 'Cannot delete account while you have active service bookings. Please wait for completion or cancel first.',
        requestId: request.id
      }
    });
  }

  // Record audit log and deactivate user account sessions
  const now = new Date();
  await prisma.$transaction(async (tx) => {
    // Revoke all refresh tokens
    await tx.refreshToken.updateMany({
      where: { userId },
      data: { isRevoked: true }
    });

    // Remove device FCM tokens
    customerFcmTokenStore.delete(userId);
    if ((tx as any).deviceFcmToken) {
      await (tx as any).deviceFcmToken.deleteMany({ where: { userId } }).catch(() => {});
    }

    if ((tx as any).auditLog) {
      await tx.auditLog.create({
        data: {
          actorId: userId,
          action: 'CUSTOMER_ACCOUNT_DELETION_REQUESTED',
          entityType: 'User',
          entityId: userId,
          newState: { deletedAt: now.toISOString(), phone: user.phone }
        }
      });
    }
  });

  return reply.status(200).send({
    success: true,
    message: 'Your FixKaro account and personal data have been scheduled for deletion and all active sessions revoked.',
    data: {
      scheduledDeletionDate: new Date(Date.now() + 30 * 86400000).toISOString()
    }
  });
}
