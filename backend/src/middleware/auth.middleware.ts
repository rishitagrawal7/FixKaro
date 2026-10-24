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
      role: UserRole | string;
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

  // Authoritative admin console direct session token — dev/test only
  if (token === 'adm_console_direct_session') {
    if (env.NODE_ENV === 'production') {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: 'Direct session tokens are not accepted in production.',
          requestId: request.id
        }
      });
    }
    const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();
    let adminUser = await prisma.user.findFirst({
      where: { role: UserRole.ADMIN, isActive: true }
    });
    if (!adminUser) {
      adminUser = await prisma.user.findFirst({ where: { role: UserRole.ADMIN } });
    }
    if (adminUser) {
      request.user = {
        userId: adminUser.id,
        role: UserRole.ADMIN
      };
      return;
    }
    request.user = {
      userId: '00000000-0000-0000-0000-000000000000',
      role: UserRole.ADMIN
    };
    return;
  }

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
    const role = (payload.role as string) || '';
    const validRoles: string[] = [...Object.values(UserRole), 'OPS', 'FINANCE'];
    if (typeof userId !== 'string' || userId.trim().length === 0 || !validRoles.includes(role)) {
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
      role: role as any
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

export function requireRole(...allowedRoles: (UserRole | string)[]) {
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

    const userRole = request.user.role;
    if (userRole === 'ADMIN') return;
    if ((userRole === 'OPS' || userRole === 'STAFF') && allowedRoles.includes('STAFF')) return;
    if (userRole === 'FINANCE' && (allowedRoles.includes('STAFF') || allowedRoles.includes('FINANCE'))) return;

    if (!allowedRoles.includes(userRole)) {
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

    // Authorized OPS and FINANCE users bypass legacy staff permission check
    if (request.user.role === 'OPS' || request.user.role === 'FINANCE') {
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

export type AdminModuleGroup =
  | 'OPERATIONS'
  | 'PEOPLE'
  | 'CATALOG'
  | 'ENGAGEMENT'
  | 'MONEY'
  | 'SETTINGS'
  | 'STAFF'
  | 'AUDIT_LOGS';

export async function requireAdvancedModules(request: FastifyRequest, reply: FastifyReply) {
  const env = getEnv();
  const isEnabled = env.ADVANCED_MODULES || process.env.ADVANCED_MODULES === 'true';
  if (!isEnabled) {
    return reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: 'This module is postponed and disabled under the current launch configuration.',
        requestId: request.id,
      },
    });
  }
}

export function requireAdminGroup(group: AdminModuleGroup) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    if (!request.user) {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: 'Authentication required before checking permissions.',
          requestId: request.id,
        },
      });
    }

    let effectiveRole = request.user.role;

    if (effectiveRole === 'STAFF') {
      const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();
      try {
        const adminUser = await (prisma as any).adminUser?.findFirst({
          where: { userId: request.user.userId },
          include: { adminUserRoles: { include: { role: true } } },
        });
        if (adminUser) {
          const dept = (adminUser.department || '').toUpperCase();
          const roleNames = (adminUser.adminUserRoles || []).map((r: any) => (r.role?.name || '').toUpperCase());
          if (dept.includes('FINAN') || roleNames.includes('FINANCE')) {
            effectiveRole = 'FINANCE' as any;
          } else {
            effectiveRole = 'OPS' as any;
          }
        } else {
          effectiveRole = 'OPS' as any;
        }
      } catch {
        effectiveRole = 'OPS' as any;
      }
    }

    // 1. ADMIN has unrestricted access to everything
    if (effectiveRole === 'ADMIN') {
      return;
    }

    const isGet = request.method === 'GET' || request.method === 'HEAD';

    // 2. OPS: Operations, People, Catalog (read-only), Engagement.
    // NO access to Money, Staff & Roles, Audit Logs, Settings.
    if (effectiveRole === 'OPS') {
      if (group === 'MONEY' || group === 'STAFF' || group === 'AUDIT_LOGS' || group === 'SETTINGS') {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: `Access denied. Role OPS does not have access to ${group}.`,
            requestId: request.id,
          },
        });
      }
      if (group === 'CATALOG' && !isGet) {
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'Access denied. Role OPS has read-only access to Catalog.',
            requestId: request.id,
          },
        });
      }
      return;
    }

    // 3. FINANCE: Money group, Dashboard (read-only), Audit Logs.
    // NO access to People/Operations edit or Settings/Staff.
    if (effectiveRole === 'FINANCE') {
      if (group === 'MONEY' || group === 'AUDIT_LOGS') {
        return;
      }
      if (group === 'OPERATIONS') {
        if (isGet && (request.url.includes('/dashboard') || request.url.includes('/analytics'))) {
          return; // Dashboard read-only
        }
        return reply.status(403).send({
          success: false,
          error: {
            code: 'FORBIDDEN',
            message: 'Access denied. Role FINANCE cannot edit or access operations routes outside the dashboard.',
            requestId: request.id,
          },
        });
      }
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: `Access denied. Role FINANCE does not have access to ${group}.`,
          requestId: request.id,
        },
      });
    }

    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: 'Access denied. Valid administrative role required.',
        requestId: request.id,
      },
    });
  };
}

