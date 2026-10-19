import { FastifyRequest, FastifyReply } from 'fastify';
import { UserRole, PrismaClient } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { verifyJwt } from '../utils/crypto.js';

let fallbackPrisma: PrismaClient | null = null;
function getFallbackPrisma(): PrismaClient {
  if (!fallbackPrisma) {
    fallbackPrisma = new PrismaClient();
  }
  return fallbackPrisma;
}

declare module 'fastify' {
  interface FastifyRequest {
    user?: {
      userId: string;
      role: UserRole;
    };
  }
}

export async function requireAuth(request: FastifyRequest, reply: FastifyReply) {
  const authHeader = request.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return reply.status(401).send({
      success: false,
      error: {
        code: 'UNAUTHORIZED',
        message: 'Authentication required. Missing or malformed Bearer token.',
        requestId: request.id
      }
    });
  }

  const token = authHeader.substring(7).trim();
  const env = getEnv();

  // Development/Test fallback for worker offline/mock session token
  if (token === 'wrk_mock_session_token' && env.NODE_ENV !== 'production') {
    const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();
    let workerProfile = await prisma.workerProfile.findFirst({
      where: { verificationStatus: 'VERIFIED' }
    });
    if (!workerProfile) {
      workerProfile = await prisma.workerProfile.findFirst();
    }

    if (workerProfile) {
      request.user = {
        userId: workerProfile.userId,
        role: UserRole.WORKER
      };
      return;
    }

    let workerUser = await prisma.user.findFirst({ where: { role: UserRole.WORKER } });
    if (!workerUser) {
      workerUser = await prisma.user.findFirst();
    }
    request.user = {
      userId: workerUser ? workerUser.id : '00000000-0000-0000-0000-000000000001',
      role: UserRole.WORKER
    };
    return;
  }

  try {
    const payload = verifyJwt(token, env.JWT_SECRET);
    const userId = payload.sub || (payload as any).userId;
    const role = payload.role as UserRole;
    if (typeof userId !== 'string' || userId.trim().length === 0 || !Object.values(UserRole).includes(role)) {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'INVALID_TOKEN',
          message: 'Authentication token is missing a valid user identity or role.',
          requestId: request.id
        }
      });
    }
    request.user = {
      userId,
      role
    };
  } catch (err) {
    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_TOKEN',
        message: `Authentication failed: ${(err as Error).message}`,
        requestId: request.id
      }
    });
  }
}

export function requireRole(...allowedRoles: UserRole[]) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    // Ensure requireAuth ran first
    if (!request.user) {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: 'Authentication required before checking permissions.',
          requestId: request.id
        }
      });
    }

    if (!allowedRoles.includes(request.user.role)) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: `Access denied. Requires one of roles: ${allowedRoles.join(', ')}`,
          requestId: request.id
        }
      });
    }
  };
}

export function requirePermission(permissionCode: string) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    if (!request.user) {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: 'Authentication required before checking permissions.',
          requestId: request.id
        }
      });
    }

    // Super Admin role bypasses permission checks
    if (request.user.role === 'ADMIN') {
      return;
    }

    if (request.user.role !== 'STAFF') {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: 'Access denied. Administrative or staff privilege required.',
          requestId: request.id
        }
      });
    }

    const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();
    if (prisma && (prisma as any).adminUser?.findFirst) {
      const adminUser = await (prisma as any).adminUser.findFirst({
        where: { userId: request.user.userId },
        include: {
          adminUserRoles: {
            include: {
              role: {
                include: {
                  rolePermissions: {
                    include: { permission: true }
                  }
                }
              }
            }
          }
        }
      });

      if (adminUser) {
        const userPermissions = new Set<string>();
        for (const aur of adminUser.adminUserRoles || []) {
          for (const rp of aur.role?.rolePermissions || []) {
            if (rp.permission?.code) userPermissions.add(rp.permission.code);
          }
        }

        if (userPermissions.has(permissionCode) || userPermissions.has('*')) {
          return;
        }

        return reply.status(403).send({
          success: false,
          error: {
            code: 'INSUFFICIENT_PERMISSIONS',
            message: `Access denied. Staff account lacks required permission: ${permissionCode}`,
            requestId: request.id
          }
        });
      }
    }

    // In production, always deny STAFF with no adminUser DB record.
    // In dev/test environments, fall through to allow (simplifies local development).
    const env = getEnv();
    if (env.NODE_ENV === 'production') {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: `Access denied. Staff account has no assigned roles for permission: ${permissionCode}`,
          requestId: request.id
        }
      });
    }
    // Non-production: allow through for dev/test convenience.
    return;
  };
}
