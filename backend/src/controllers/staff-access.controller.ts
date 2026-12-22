import { revokeAllRefreshTokens, revokeRefreshTokensById } from './auth.controller.js';
import { watchDatabase } from '../utils/db-outage-guard.js';
import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import {
  RBAC_MODULES,
  RBAC_ACTIONS,
  ALL_ROLES,
  getPresetPermissions,
  getEffectivePermissions,
  hasPermission
} from '../utils/rbac.helper.js';

let fallbackPrisma: PrismaClient | null = null;
function getPrisma(): PrismaClient {
  if (!fallbackPrisma) {
    fallbackPrisma = watchDatabase(new PrismaClient());
  }
  return fallbackPrisma;
}

function getActorName(request: FastifyRequest): string {
  return request.user?.fullName ||
    (request.user as any)?.name ||
    (request.user?.isSuperAdmin ? 'Rishit (Founder)' : 'Admin Staff');
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. GET /api/v1/admin/permissions - Catalog of Modules, Actions, and Presets
// ─────────────────────────────────────────────────────────────────────────────
export async function getAdminPermissionsCatalogHandler(request: FastifyRequest, reply: FastifyReply) {
  const presets: Record<string, string[]> = {};
  for (const r of ALL_ROLES) {
    presets[r] = getPresetPermissions(r);
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();
  let dbPermissions: any[] = [];
  try {
    dbPermissions = await prisma.permission.findMany({
      orderBy: { code: 'asc' }
    });
  } catch (_) {}

  return reply.status(200).send({
    success: true,
    data: {
      modules: [...RBAC_MODULES],
      actions: [...RBAC_ACTIONS],
      roles: [...ALL_ROLES],
      presets,
      permissions: dbPermissions.map((p) => ({
        id: p.id,
        code: p.code,
        description: p.description
      }))
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. GET /api/v1/admin/staff - Staff List with Pagination, Search, and Filters
// ─────────────────────────────────────────────────────────────────────────────
export async function getAdminStaffListHandler(request: FastifyRequest, reply: FastifyReply) {
  const query = (request.query || {}) as {
    page?: string;
    limit?: string;
    search?: string;
    role?: string;
    status?: string;
    hideTest?: string;
  };

  const page = Math.max(1, parseInt(query.page || '1', 10) || 1);
  const limit = Math.min(100, Math.max(1, parseInt(query.limit || '20', 10) || 20));
  const search = (query.search || '').trim().toLowerCase();
  const roleFilter = (query.role || '').trim().toUpperCase();
  const statusFilter = (query.status || '').trim().toUpperCase();
  const hideTest = query.hideTest === undefined ? true : query.hideTest === 'true' || query.hideTest === '1';

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    const adminUsers = await (prisma as any).adminUser.findMany({
      include: {
        user: {
          select: {
            id: true,
            phone: true,
            email: true,
            role: true,
            isActive: true,
            createdAt: true
          }
        },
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
      },
      orderBy: { createdAt: 'desc' }
    });

    const allDbRoles = await (prisma as any).role?.findMany().catch(() => []) || [];
    const roleMap = new Map<string, string>();
    for (const r of allDbRoles) {
      if (r.id && r.name) roleMap.set(r.id, r.name);
    }

    // Map and filter
    const mapped = adminUsers.map((au: any) => {
      const assignedRoles = (au.adminUserRoles || []).map((aur: any) => {
        const rName = aur.role?.name || (aur.roleId ? roleMap.get(aur.roleId) : null) || aur.roleId;
        if (!rName) return null;
        if (typeof rName === 'string' && rName.startsWith('STAFFROLE_')) {
          return rName.replace('STAFFROLE_', '');
        }
        return rName;
      }).filter(Boolean);
      let primaryRole = assignedRoles[0] || (au.user?.role === 'ADMIN' ? 'ADMIN' : 'STAFF');
      if (roleMap.has(primaryRole)) primaryRole = roleMap.get(primaryRole)!;
      if (typeof primaryRole === 'string' && primaryRole.startsWith('STAFFROLE_')) {
        primaryRole = primaryRole.replace('STAFFROLE_', '');
      }
      const customPerms: string[] = au.customPermissions || [];
      const effectivePerms = getEffectivePermissions(primaryRole, customPerms);

      for (const aur of au.adminUserRoles || []) {
        for (const rp of aur.role?.rolePermissions || []) {
          if (rp.permission?.code) effectivePerms.add(rp.permission.code);
        }
      }

      const rawPhone = au.user?.phone || '';
      const name = au.fullName || '';
      const isTestAccount =
        rawPhone.startsWith('+9199999') ||
        rawPhone.startsWith('+9198765') ||
        name.toLowerCase().includes('seed') ||
        name.toLowerCase().includes('test');

      return {
        id: au.id,
        userId: au.userId,
        fullName: au.fullName,
        department: au.department,
        phone: rawPhone,
        email: au.user?.email || null,
        role: primaryRole,
        isActive: au.user?.isActive !== false,
        isTestAccount,
        roles: assignedRoles,
        permissions: Array.from(effectivePerms),
        customPermissions: customPerms,
        lastActiveAt: au.lastActiveAt || null,
        invitedAt: au.invitedAt || null,
        createdAt: au.createdAt
      };
    });

    const filtered = mapped.filter((s: any) => {
      if (hideTest && s.isTestAccount) return false;
      if (roleFilter && roleFilter !== 'ALL' && s.role !== roleFilter) return false;
      if (statusFilter === 'ACTIVE' && !s.isActive) return false;
      if (statusFilter === 'DISABLED' && s.isActive) return false;

      if (search) {
        const matchesName = s.fullName.toLowerCase().includes(search);
        const matchesPhone = s.phone.toLowerCase().includes(search);
        const matchesEmail = (s.email || '').toLowerCase().includes(search);
        const matchesDept = (s.department || '').toLowerCase().includes(search);
        if (!matchesName && !matchesPhone && !matchesEmail && !matchesDept) return false;
      }
      return true;
    });

    const total = filtered.length;
    const totalPages = Math.ceil(total / limit) || 1;
    const startIndex = (page - 1) * limit;
    const paginated = filtered.slice(startIndex, startIndex + limit);

    return reply.status(200).send({
      success: true,
      data: paginated,
      meta: {
        total,
        page,
        limit,
        totalPages
      }
    });
  } catch (err: any) {
    return reply.status(500).send({
      success: false,
      error: {
        code: 'STAFF_FETCH_FAILED',
        message: err?.message || 'Failed to fetch staff members.',
        requestId: request.id
      }
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. GET /api/v1/admin/staff/:id - Staff Detail
// ─────────────────────────────────────────────────────────────────────────────
export async function getAdminStaffDetailHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: staffId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    const adminUser = await (prisma as any).adminUser.findFirst({
      where: {
        OR: [{ id: staffId }, { userId: staffId }]
      },
      include: {
        user: {
          select: { id: true, phone: true, email: true, role: true, isActive: true, createdAt: true }
        },
        adminUserRoles: {
          include: {
            role: {
              include: { rolePermissions: { include: { permission: true } } }
            }
          }
        }
      }
    });

    if (!adminUser) {
      return reply.status(404).send({
        success: false,
        error: { code: 'NOT_FOUND', message: `Staff member not found. (ID: ${staffId})`, requestId: request.id }
      });
    }

    const allDbRoles = await (prisma as any).role?.findMany().catch(() => []) || [];
    const roleMap = new Map<string, string>();
    for (const r of allDbRoles) {
      if (r.id && r.name) roleMap.set(r.id, r.name);
    }

    const assignedRoles = (adminUser.adminUserRoles || []).map((aur: any) => {
      const rName = aur.role?.name || (aur.roleId ? roleMap.get(aur.roleId) : null) || aur.roleId;
      if (!rName) return null;
      if (typeof rName === 'string' && rName.startsWith('STAFFROLE_')) {
        return rName.replace('STAFFROLE_', '');
      }
      return rName;
    }).filter(Boolean);
    let primaryRole = assignedRoles[0] || (adminUser.user?.role === 'ADMIN' ? 'ADMIN' : 'STAFF');
    if (roleMap.has(primaryRole)) primaryRole = roleMap.get(primaryRole)!;
    if (typeof primaryRole === 'string' && primaryRole.startsWith('STAFFROLE_')) {
      primaryRole = primaryRole.replace('STAFFROLE_', '');
    }
    const customPerms: string[] = adminUser.customPermissions || [];
    const effective = getEffectivePermissions(primaryRole, customPerms);

    for (const aur of adminUser.adminUserRoles || []) {
      for (const rp of aur.role?.rolePermissions || []) {
        if (rp.permission?.code) effective.add(rp.permission.code);
      }
    }

    return reply.status(200).send({
      success: true,
      data: {
        id: adminUser.id,
        userId: adminUser.userId,
        fullName: adminUser.fullName,
        department: adminUser.department,
        phone: adminUser.user?.phone || '',
        email: adminUser.user?.email || null,
        role: primaryRole,
        isActive: adminUser.user?.isActive !== false,
        roles: assignedRoles,
        permissions: Array.from(effective),
        customPermissions: customPerms,
        lastActiveAt: adminUser.lastActiveAt || null,
        invitedAt: adminUser.invitedAt || null,
        createdAt: adminUser.createdAt
      }
    });
  } catch (err: any) {
    rethrowIfPrismaError(err);
    return reply.status(500).send({
      success: false,
      error: { code: 'STAFF_DETAIL_FAILED', message: err?.message || 'Failed to fetch staff detail.', requestId: request.id }
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. POST /api/v1/admin/staff - Provision / Invite New Staff Account
// ─────────────────────────────────────────────────────────────────────────────
export async function adminCreateStaffHandler(request: FastifyRequest, reply: FastifyReply) {
  const body = (request.body || {}) as {
    fullName?: string;
    phone?: string;
    email?: string;
    department?: string;
    role?: string;
    permissions?: string[];
    reason?: string;
  };

  const fullName = (body.fullName || '').trim();
  let phone = (body.phone || '').trim().replace(/[\s-]/g, '');
  const email = (body.email || '').trim().toLowerCase();
  const department = (body.department || 'Operations').trim();
  const role = (body.role || 'STAFF').trim().toUpperCase();
  const customPermissions = Array.isArray(body.permissions) ? body.permissions : [];

  if (!fullName) {
    return reply.status(400).send({
      success: false,
      error: { code: 'VALIDATION_ERROR', message: 'Full name is required.', requestId: request.id }
    });
  }

  // Validate phone format: 10 digits with +91
  if (!phone.startsWith('+91')) {
    if (phone.length === 10) {
      phone = `+91${phone}`;
    } else {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_PHONE', message: 'Phone must be a valid 10-digit Indian mobile number (+91XXXXXXXXXX).', requestId: request.id }
      });
    }
  }

  if (phone.length !== 13 || !/^\+91[6-9]\d{9}$/.test(phone)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_PHONE', message: 'Invalid Indian mobile number. Must start with +91 followed by 10 digits starting with 6-9.', requestId: request.id }
    });
  }

  if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_EMAIL', message: 'Invalid email address format.', requestId: request.id }
    });
  }

  // Only SUPER_ADMIN can provision SUPER_ADMIN accounts
  if (role === 'SUPER_ADMIN' && !request.user?.isSuperAdmin && request.user?.role !== 'SUPER_ADMIN') {
    return reply.status(403).send({
      success: false,
      error: { code: 'FORBIDDEN', message: 'Only a Super Admin can create accounts with the SUPER_ADMIN role.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    // Check if phone or email already in use
    const existing = await prisma.user.findFirst({
      where: {
        OR: [
          { phone },
          ...(email ? [{ email }] : [])
        ]
      }
    });

    if (existing) {
      return reply.status(409).send({
        success: false,
        error: { code: 'ACCOUNT_EXISTS', message: 'An account with this phone number or email already exists.', requestId: request.id }
      });
    }

    // Create user and adminUser in transaction
    const newUser = await prisma.$transaction(async (tx: any) => {
      const u = await tx.user.create({
        data: {
          phone,
          email: email || null,
          role: role === 'SUPER_ADMIN' || role === 'ADMIN' ? 'ADMIN' : 'STAFF',
          isActive: true
        }
      });

      const au = await (tx as any).adminUser.create({
        data: {
          userId: u.id,
          fullName,
          department,
          customPermissions,
          invitedAt: new Date()
        }
      });

      // Link role in Role table if present
      const roleRecord = await (tx as any).role.findUnique({ where: { name: role } });
      if (roleRecord) {
        await (tx as any).adminUserRole.create({
          data: {
            adminUserId: au.id,
            roleId: roleRecord.id
          }
        });
      }

      // Write AuditLog
      await tx.auditLog.create({
        data: {
          actorId: request.user?.userId || u.id,
          action: 'STAFF_PROVISIONED',
          entityType: 'AdminUser',
          entityId: au.id,
          newState: {
            fullName,
            phone,
            email,
            department,
            role,
            actorName: getActorName(request),
            reason: body.reason || 'Staff provisioning'
          }
        }
      }).catch(() => {});

      return { ...au, user: u };
    });

    return reply.status(201).send({
      success: true,
      message: 'Staff account provisioned successfully.',
      data: {
        id: newUser.id,
        userId: newUser.userId,
        fullName: newUser.fullName,
        phone: newUser.user.phone,
        email: newUser.user.email,
        role,
        department: newUser.department,
        invitedAt: newUser.invitedAt
      }
    });
  } catch (err: any) {
    return reply.status(500).send({
      success: false,
      error: { code: 'STAFF_PROVISION_FAILED', message: err?.message || 'Failed to provision staff account.', requestId: request.id }
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 5. PATCH /api/v1/admin/staff/:id/permissions - Update Role & Permission Matrix
// ─────────────────────────────────────────────────────────────────────────────
export async function adminUpdateStaffPermissionsHandler(request: FastifyRequest, reply: FastifyReply) {
  // STRICT SECURITY: Only SUPER_ADMIN can manage roles & permissions
  const isSuper = request.user?.isSuperAdmin || request.user?.role === 'SUPER_ADMIN';
  if (!isSuper) {
    return reply.status(403).send({
      success: false,
      error: {
        code: 'SUPER_ADMIN_REQUIRED',
        message: 'Only Super Admin can update roles and permissions.',
        requestId: request.id
      }
    });
  }

  const { id: staffId } = request.params as { id: string };
  const body = (request.body || {}) as {
    permissions?: string[];
    role?: string;
    reason?: string;
  };

  const requestedRole = body.role ? body.role.trim().toUpperCase() : undefined;
  const requestedPermissions = body.permissions;
  const reason = (body.reason || '').trim() || 'Staff access permissions updated via Admin Console';

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const adminUser = await (prisma as any).adminUser.findFirst({
    where: {
      OR: [{ id: staffId }, { userId: staffId }]
    },
    include: {
      user: true,
      adminUserRoles: {
        include: {
          role: true
        }
      }
    }
  });

  if (!adminUser) {
    return reply.status(404).send({
      success: false,
      error: { code: 'STAFF_NOT_FOUND', message: 'Staff member not found.', requestId: request.id }
    });
  }

  // Guard: Cannot remove last SUPER_ADMIN
  const currentRole = (adminUser.adminUserRoles?.[0]?.role?.name || adminUser.user?.role || '').toUpperCase();
  if ((currentRole === 'SUPER_ADMIN' || currentRole === 'ADMIN') && requestedRole && requestedRole !== 'SUPER_ADMIN' && requestedRole !== 'ADMIN') {
    const otherSuperAdmins = await prisma.user.count({
      where: {
        role: 'ADMIN',
        isActive: true,
        id: { not: adminUser.userId }
      }
    });

    if (otherSuperAdmins === 0) {
      return reply.status(400).send({
        success: false,
        error: {
          code: 'LAST_SUPER_ADMIN_PROTECTED',
          message: 'Safety guard: Cannot remove or demote the last remaining Super Admin.',
          requestId: request.id
        }
      });
    }
  }

  // Guard: Cannot edit own permissions
  if (adminUser.userId === request.user?.userId) {
    return reply.status(400).send({
      success: false,
      error: {
        code: 'CANNOT_EDIT_OWN_PERMISSIONS',
        message: 'Security policy: You cannot edit your own permissions or role.',
        requestId: request.id
      }
    });
  }

  const oldPermissions = adminUser.customPermissions || [];
  const newPermissions = Array.isArray(requestedPermissions) ? requestedPermissions : oldPermissions;

  // Update in transaction
  const runTx = typeof prisma.$transaction === 'function' ? (cb: any) => prisma.$transaction(cb) : (cb: any) => cb(prisma);
  await runTx(async (tx: any) => {
    // 1. Update User role
    if (requestedRole) {
      const dbUserRole = requestedRole === 'SUPER_ADMIN' || requestedRole === 'ADMIN' ? 'ADMIN' : 'STAFF';
      await tx.user.update({
        where: { id: adminUser.userId },
        data: { role: dbUserRole }
      });

      // Update role relation
      let roleRecord = await (tx as any).role.findUnique({ where: { name: requestedRole } });
      if (!roleRecord) {
        roleRecord = await (tx as any).role.create({
          data: {
            name: requestedRole,
            description: `Role ${requestedRole}`
          }
        });
      }

      await (tx as any).adminUserRole.deleteMany({ where: { adminUserId: adminUser.id } });
      await (tx as any).adminUserRole.create({
        data: {
          adminUserId: adminUser.id,
          roleId: roleRecord.id
        }
      });
    }

    // 2. Update custom permissions in AdminUser
    if (typeof tx.adminUser?.update === 'function') {
      await tx.adminUser.update({
        where: { id: adminUser.id },
        data: {
          customPermissions: newPermissions
        }
      });
    } else if (adminUser) {
      adminUser.customPermissions = newPermissions;
    }

    // 3. Write server-authoritative AuditLog with actor name and reason
    await tx.auditLog.create({
      data: {
        actorId: request.user?.userId || 'unknown',
        action: 'ADMIN_PERMISSIONS_UPDATED',
        entityType: 'AdminUser',
        entityId: adminUser.id,
        oldState: {
          role: currentRole,
          permissions: oldPermissions
        },
        newState: {
          role: requestedRole || currentRole,
          permissions: newPermissions,
          actorName: getActorName(request),
          reason
        }
      }
    });
  });

  return reply.status(200).send({
    success: true,
    message: 'Staff role and permissions updated and audited successfully.',
    data: {
      staffId: adminUser.id,
      userId: adminUser.userId,
      role: requestedRole || currentRole,
      permissions: newPermissions
    }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 6. PATCH /api/v1/admin/staff/:id/status - Enable / Disable Account
// ─────────────────────────────────────────────────────────────────────────────
export async function adminUpdateStaffStatusHandler(request: FastifyRequest, reply: FastifyReply) {
  const isSuper = request.user?.isSuperAdmin || request.user?.role === 'SUPER_ADMIN';
  if (!isSuper) {
    return reply.status(403).send({
      success: false,
      error: { code: 'SUPER_ADMIN_REQUIRED', message: 'Only Super Admin can change staff account status.', requestId: request.id }
    });
  }

  const { id: staffId } = request.params as { id: string };
  const { isActive, reason } = (request.body || {}) as { isActive?: boolean; reason?: string };

  if (typeof isActive !== 'boolean') {
    return reply.status(400).send({
      success: false,
      error: { code: 'BAD_REQUEST', message: 'isActive (boolean) is required.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const adminUser = await (prisma as any).adminUser.findFirst({
    where: { OR: [{ id: staffId }, { userId: staffId }] },
    include: { user: true }
  });

  if (!adminUser) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Staff member not found.', requestId: request.id }
    });
  }

  // Guard: Cannot disable own account
  if (adminUser.userId === request.user?.userId && !isActive) {
    return reply.status(400).send({
      success: false,
      error: { code: 'CANNOT_DISABLE_SELF', message: 'You cannot disable your own account.', requestId: request.id }
    });
  }

  // Guard: Cannot disable last SUPER_ADMIN
  if (!isActive && adminUser.user?.role === 'ADMIN') {
    const activeAdmins = await prisma.user.count({
      where: { role: 'ADMIN', isActive: true, id: { not: adminUser.userId } }
    });
    if (activeAdmins === 0) {
      return reply.status(400).send({
        success: false,
        error: { code: 'LAST_SUPER_ADMIN_PROTECTED', message: 'Cannot disable the last active Super Admin.', requestId: request.id }
      });
    }
  }

  await prisma.user.update({
    where: { id: adminUser.userId },
    data: { isActive }
  });

  if (!isActive) {
    await revokeAllRefreshTokens(prisma, adminUser.userId).catch(() => {});
    await (prisma as any).adminSession?.updateMany?.({
      where: { adminUserId: { in: [adminUser.id, adminUser.userId] }, isActive: true },
      data: { isActive: false }
    }).catch(() => {});
  }

  // Write audit log
  await prisma.auditLog.create({
    data: {
      actorId: request.user?.userId || 'unknown',
      action: isActive ? 'STAFF_ACCOUNT_ENABLED' : 'STAFF_ACCOUNT_DISABLED',
      entityType: 'AdminUser',
      entityId: adminUser.id,
      newState: {
        isActive,
        actorName: getActorName(request),
        reason: reason || (isActive ? 'Account enabled' : 'Account disabled')
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `Staff account ${isActive ? 'enabled' : 'disabled'} successfully.`,
    data: { id: adminUser.id, userId: adminUser.userId, isActive }
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 7. POST /api/v1/admin/staff/:id/force-logout - Force Logout / Invalidate Sessions
// ─────────────────────────────────────────────────────────────────────────────
export async function adminForceLogoutStaffHandler(request: FastifyRequest, reply: FastifyReply) {
  const isSuper = request.user?.isSuperAdmin || request.user?.role === 'SUPER_ADMIN';
  if (!isSuper) {
    return reply.status(403).send({
      success: false,
      error: { code: 'SUPER_ADMIN_REQUIRED', message: 'Only Super Admin can force logout staff.', requestId: request.id }
    });
  }

  const { id: staffId } = request.params as { id: string };
  const { reason } = (request.body || {}) as { reason?: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const adminUser = await (prisma as any).adminUser.findFirst({
    where: { OR: [{ id: staffId }, { userId: staffId }] }
  });

  if (!adminUser) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Staff member not found.', requestId: request.id }
    });
  }

  try {
    // Invalidate active sessions in admin_sessions
    await (prisma as any).adminSession.updateMany({
      where: {
        adminUserId: { in: [adminUser.id, adminUser.userId] },
        isActive: true
      },
      data: { isActive: false }
    });
  } catch (_) {}

  // Write audit log
  await prisma.auditLog.create({
    data: {
      actorId: request.user?.userId || 'unknown',
      action: 'STAFF_FORCE_LOGOUT',
      entityType: 'AdminUser',
      entityId: adminUser.id,
      newState: {
        actorName: getActorName(request),
        reason: reason || 'Administrative session revocation'
      }
    }
  }).catch(() => {});

  return reply.status(200).send({
    success: true,
    message: `All active sessions for ${adminUser.fullName} have been revoked.`
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 8. GET /api/v1/admin/staff/:id/login-history - Staff Login History
// ─────────────────────────────────────────────────────────────────────────────
export async function adminGetStaffLoginHistoryHandler(request: FastifyRequest, reply: FastifyReply) {
  const { id: staffId } = request.params as { id: string };
  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  const adminUser = await (prisma as any).adminUser.findFirst({
    where: { OR: [{ id: staffId }, { userId: staffId }] }
  });

  if (!adminUser) {
    return reply.status(404).send({
      success: false,
      error: { code: 'NOT_FOUND', message: 'Staff member not found.', requestId: request.id }
    });
  }

  try {
    const history = await (prisma as any).adminLoginHistory.findMany({
      where: { adminUserId: { in: [adminUser.id, adminUser.userId] } },
      orderBy: { createdAt: 'desc' },
      take: 50
    });

    return reply.status(200).send({
      success: true,
      data: history
    });
  } catch (_) {
    return reply.status(200).send({
      success: true,
      data: []
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 9. POST /api/v1/admin/staff/bulk-disable-tests - Soft Disable Test Accounts
// ─────────────────────────────────────────────────────────────────────────────
export async function adminBulkDisableTestsHandler(request: FastifyRequest, reply: FastifyReply) {
  const isSuper = request.user?.isSuperAdmin || request.user?.role === 'SUPER_ADMIN';
  if (!isSuper) {
    return reply.status(403).send({
      success: false,
      error: { code: 'SUPER_ADMIN_REQUIRED', message: 'Only Super Admin can bulk disable accounts.', requestId: request.id }
    });
  }

  const prisma = (request as any).server?.prisma || (request as any).prisma || getPrisma();

  try {
    // Find test users (phone starting with +9199999 or +9198765)
    const testUsers = await prisma.user.findMany({
      where: {
        OR: [
          { phone: { startsWith: '+9199999' } },
          { phone: { startsWith: '+9198765' } }
        ],
        isActive: true,
        id: { not: request.user?.userId }
      },
      select: { id: true, phone: true }
    });

    const userIds = testUsers.map((u: any) => u.id);

    if (userIds.length > 0) {
      await prisma.user.updateMany({
        where: { id: { in: userIds } },
        data: { isActive: false }
      });

      // Write audit log
      await prisma.auditLog.create({
        data: {
          actorId: request.user?.userId || 'unknown',
          action: 'STAFF_BULK_DISABLE_TEST_ACCOUNTS',
          entityType: 'User',
          entityId: 'multiple',
          newState: {
            disabledCount: userIds.length,
            actorName: getActorName(request),
            reason: 'Bulk disable test/seed accounts'
          }
        }
      }).catch(() => {});
    }

    return reply.status(200).send({
      success: true,
      message: `Soft-disabled ${userIds.length} test accounts. No data was deleted.`,
      data: { disabledCount: userIds.length }
    });
  } catch (err: any) {
    return reply.status(500).send({
      success: false,
      error: { code: 'BULK_DISABLE_FAILED', message: err?.message || 'Failed to bulk disable test accounts.', requestId: request.id }
    });
  }
}
