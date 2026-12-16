import { watchDatabase } from '../utils/db-outage-guard.js';
import { FastifyRequest, FastifyReply } from 'fastify';
import { UserRole, PrismaClient } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { verifyJwt } from '../utils/crypto.js';
import { sessionIsLive } from '../services/session.service.js';
import { getEffectivePermissions, hasPermission, ALL_ROLES, checkIsSuperAdmin } from '../utils/rbac.helper.js';

let fallbackPrisma: PrismaClient | null = null;
function getFallbackPrisma(): PrismaClient {
  if (!fallbackPrisma) {
    fallbackPrisma = watchDatabase(new PrismaClient());
  }
  return fallbackPrisma;
}

declare module 'fastify' {
  interface FastifyRequest {
    user?: {
      userId: string;
      role: UserRole | string;
      isSuperAdmin?: boolean;
      fullName?: string;
      permissions?: Set<string>;
      /** The sign-in this token belongs to (customer and professional apps) */
      sessionId?: string;
      clientKind?: 'app' | 'web';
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
  if (token === 'adm_console_direct_session' || token === 'ADMIN_DEV_SESSION') {
    if (env.NODE_ENV === 'production' || process.env.NODE_ENV === 'production') {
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
        role: 'SUPER_ADMIN',
        isSuperAdmin: true,
        fullName: 'Super Admin (Direct)'
      };
      return;
    }
    request.user = {
      userId: '00000000-0000-0000-0000-000000000000',
      role: 'SUPER_ADMIN',
      isSuperAdmin: true,
      fullName: 'Super Admin (Default)'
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
    const role = ((payload.role as string) || '').toUpperCase();
    const validRoles: string[] = [
      ...Object.values(UserRole),
      ...ALL_ROLES
    ];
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
    const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();

    let effectiveRole = role;
    let dbUserRole: string | null = null;
    if (prisma?.user?.findUnique) {
      const dbUser = await prisma.user.findUnique({
        where: { id: userId },
        select: { id: true, role: true, isActive: true }
      }).catch(() => null);
      dbUserRole = dbUser?.role || null;
      if (dbUser && dbUser.isActive === false) {
        return reply.status(401).send({
          success: false,
          error: {
            code: 'ACCOUNT_DISABLED',
            message: 'Your account has been deactivated. Please contact an administrator.',
            requestId: request.id
          }
        });
      }
      if (dbUser && dbUser.role !== 'ADMIN' && dbUser.role !== 'STAFF' && (payload as any).isSuperAdmin === true) {
        effectiveRole = dbUser.role;
      }
      // For staff/admin tokens, resolve live role from AdminUser -> AdminUserRole so role changes/revocations take effect immediately
      if (
        ['ADMIN', 'SUPER_ADMIN', 'STAFF', 'OPS', 'FINANCE', 'SUPPORT', 'CONTENT'].includes(effectiveRole) &&
        (prisma as any).adminUser?.findFirst
      ) {
        const adminUser = await (prisma as any).adminUser.findFirst({
          where: { userId },
          include: {
            adminUserRoles: {
              include: { role: true }
            }
          }
        }).catch(() => null);
        if (adminUser && (!adminUser.userId || adminUser.userId === userId) && (dbUser?.role === 'STAFF' || dbUser?.role === 'ADMIN')) {
          const assignedRoles = (adminUser.adminUserRoles || [])
            .map((aur: any) => (aur.role?.name || '').toUpperCase().replace(/^STAFFROLE_/, '').trim())
            .filter(Boolean);
          const presetRole = assignedRoles.find((r: string) => (ALL_ROLES as readonly string[]).includes(r));
          if (presetRole) {
            effectiveRole = presetRole;
          } else if (dbUser?.role === 'STAFF') {
            effectiveRole = 'STAFF';
          }
        }
      }
    }

    const canBeSuper = ['ADMIN', 'SUPER_ADMIN'].includes(effectiveRole) && (!dbUserRole || ['ADMIN', 'STAFF'].includes(dbUserRole));
    const isSuper = canBeSuper && (
      (payload as any).isSuperAdmin === true ||
      ((payload as any).isSuperAdmin !== false && (effectiveRole === 'SUPER_ADMIN' || await checkIsSuperAdmin({ userId, role: effectiveRole }, prisma)))
    );

    // A token that names its session dies with that session (signed out, revoked, or replaced)
    const sid = typeof (payload as any).sid === 'string' ? ((payload as any).sid as string) : undefined;
    let live = true;
    if (sid && prisma?.refreshToken?.findFirst) {
      try {
        live = await sessionIsLive(prisma, sid);
      } catch {
        // A database hiccup is not "signed out": say so, without the error text
        return reply.status(503).send({
          success: false,
          error: { code: 'SERVICE_UNAVAILABLE', message: 'Please try again in a moment.', requestId: request.id }
        });
      }
    }
    if (!live) {
      return reply.status(401).send({
        success: false,
        error: { code: 'SESSION_ENDED', message: 'This session has ended. Please sign in again.', requestId: request.id }
      });
    }

    request.user = {
      userId,
      role: effectiveRole as any,
      isSuperAdmin: isSuper,
      fullName: (payload as any).name || (payload as any).fullName || undefined,
      sessionId: sid,
      clientKind: (payload as any).ck === 'web' ? 'web' : sid ? 'app' : undefined,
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

    const userRole = (request.user.role || '').toUpperCase();
    if (userRole === 'SUPER_ADMIN' || request.user.isSuperAdmin) return;
    if (userRole === 'ADMIN' && (allowedRoles.includes('ADMIN') || allowedRoles.includes('STAFF'))) return;
    if (allowedRoles.map(r => r.toUpperCase()).includes(userRole)) return;
    if ((userRole === 'OPS' || userRole === 'FINANCE' || userRole === 'SUPPORT' || userRole === 'CONTENT') && allowedRoles.includes('STAFF')) return;

    return reply.status(403).send({
      success: false,
      error: {
        code: 'FORBIDDEN',
        message: `Access denied. Requires one of roles: ${allowedRoles.join(', ')}`,
        requestId: request.id
      }
    });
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

    const role = (request.user.role || '').toUpperCase();
    // Super Admin role bypasses permission checks
    if (role === 'SUPER_ADMIN' || request.user.isSuperAdmin) {
      return;
    }

    const prisma = (request as any).server?.prisma || (request as any).prisma || getFallbackPrisma();
    let customPerms: string[] = [];
    let dbRolePerms: string[] = [];

    if (prisma && (prisma as any).adminUser?.findFirst) {
      try {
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
          customPerms = adminUser.customPermissions || [];
          for (const aur of adminUser.adminUserRoles || []) {
            for (const rp of aur.role?.rolePermissions || []) {
              if (rp.permission?.code) dbRolePerms.push(rp.permission.code);
            }
          }
        }
      } catch (_) {}
    }

    const effective = getEffectivePermissions(role, customPerms);
    for (const p of dbRolePerms) {
      effective.add(p);
    }
    request.user.permissions = effective;

    if (hasPermission(effective, permissionCode)) {
      return;
    }

    return reply.status(403).send({
      success: false,
      error: {
        code: 'INSUFFICIENT_PERMISSIONS',
        message: `Access denied. Account lacks required permission: ${permissionCode}`,
        requestId: request.id
      }
    });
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
