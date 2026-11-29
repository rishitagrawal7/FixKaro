/**
 * Role-Based Access Control (RBAC) Constants, Presets, and Helper Functions
 */

export const RBAC_MODULES = [
  'dashboard',
  'bookings',
  'dispatch',
  'workers',
  'kyc',
  'customers',
  'services',
  'pricing',
  'coupons',
  'payments',
  'payouts',
  'cash_collection',
  'refunds',
  'reviews',
  'notifications',
  'banners',
  'content',
  'app_config',
  'support',
  'disputes',
  'settings',
  'controls',
  'staff',
  'roles',
  'audit_logs',
  'reports'
] as const;

export type RbacModule = typeof RBAC_MODULES[number];

export const RBAC_ACTIONS = [
  'view',
  'create',
  'edit',
  'delete',
  'approve',
  'publish',
  'export',
  'reveal_pii'
] as const;

export type RbacAction = typeof RBAC_ACTIONS[number];

export const ALL_ROLES = [
  'SUPER_ADMIN',
  'ADMIN',
  'FINANCE',
  'OPS',
  'SUPPORT',
  'CONTENT'
] as const;

export type RoleName = typeof ALL_ROLES[number];

// ---------------------------------------------------------------------------
// Role Preset Definitions
// ---------------------------------------------------------------------------
export function getPresetPermissions(role: string): string[] {
  const normalized = (role || '').toUpperCase().trim();
  const perms = new Set<string>();

  if (normalized === 'SUPER_ADMIN') {
    perms.add('*');
    for (const m of RBAC_MODULES) {
      for (const a of RBAC_ACTIONS) {
        perms.add(`${m}:${a}`);
      }
    }
    // Also include legacy codes
    perms.add('roles:view');
    perms.add('bookings:assign');
    perms.add('bookings:manage');
    perms.add('workers:kyc');
    perms.add('workers:payouts');
    perms.add('workers:manage');
    perms.add('customers:manage');
    perms.add('services:manage');
    perms.add('payments:refund');
    perms.add('staff:manage');
    perms.add('audit:view');
    perms.add('config:manage');
    return Array.from(perms);
  }

  if (normalized === 'ADMIN') {
    for (const m of RBAC_MODULES) {
      // ADMIN has all modules EXCEPT roles, controls, and fee updates in settings
      if (m === 'roles' || m === 'controls') continue;
      for (const a of RBAC_ACTIONS) {
        if (m === 'settings' && (a === 'edit' || a === 'delete')) continue;
        perms.add(`${m}:${a}`);
      }
    }
    perms.add('roles:view');
    perms.add('bookings:assign');
    perms.add('bookings:manage');
    perms.add('workers:kyc');
    perms.add('workers:payouts');
    perms.add('workers:manage');
    perms.add('customers:manage');
    perms.add('services:manage');
    perms.add('payments:refund');
    perms.add('staff:manage');
    perms.add('audit:view');
    perms.add('config:manage');
    return Array.from(perms);
  }

  if (normalized === 'FINANCE') {
    // Money modules + reports + dashboard:view + audit_logs:view
    const moneyMods = ['payments', 'payouts', 'cash_collection', 'refunds', 'pricing', 'coupons'];
    for (const m of moneyMods) {
      for (const a of RBAC_ACTIONS) {
        perms.add(`${m}:${a}`);
      }
    }
    for (const a of RBAC_ACTIONS) {
      perms.add(`reports:${a}`);
    }
    perms.add('dashboard:view');
    perms.add('audit_logs:view');
    perms.add('payments:refund');
    perms.add('workers:payouts');
    perms.add('settings:view');
    perms.add('audit:view');
    return Array.from(perms);
  }

  if (normalized === 'OPS') {
    // Operations: bookings, dispatch, workers, customers, kyc (no money edit)
    const opsFullMods = ['bookings', 'dispatch', 'workers', 'customers', 'kyc'];
    for (const m of opsFullMods) {
      for (const a of RBAC_ACTIONS) {
        perms.add(`${m}:${a}`);
      }
    }
    // Read-only on: dashboard, support, disputes, reviews, notifications, reports
    perms.add('dashboard:view');
    for (const a of RBAC_ACTIONS) {
      perms.add(`support:${a}`);
      perms.add(`disputes:${a}`);
    }
    perms.add('reviews:view');
    perms.add('notifications:view');
    perms.add('reports:view');
    perms.add('services:view');
    perms.add('settings:view');

    perms.add('roles:view');
    perms.add('bookings:assign');
    perms.add('bookings:manage');
    perms.add('workers:kyc');
    perms.add('workers:manage');
    perms.add('customers:manage');
    return Array.from(perms);
  }

  if (normalized === 'SUPPORT') {
    // Support: support, disputes, customer view, refund request
    for (const a of RBAC_ACTIONS) {
      perms.add(`support:${a}`);
      perms.add(`disputes:${a}`);
    }
    perms.add('customers:view');
    perms.add('customers:reveal_pii');
    perms.add('bookings:view');
    perms.add('reviews:view');
    perms.add('refunds:view');
    perms.add('refunds:create');
    perms.add('dashboard:view');
    return Array.from(perms);
  }

  if (normalized === 'CONTENT') {
    // Content: banners, notifications, app config, services text, content manager
    for (const a of RBAC_ACTIONS) {
      perms.add(`banners:${a}`);
      perms.add(`notifications:${a}`);
      perms.add(`app_config:${a}`);
      perms.add(`content:${a}`);
    }
    perms.add('services:view');
    perms.add('services:create');
    perms.add('services:edit');
    perms.add('dashboard:view');
    perms.add('config:manage');
    perms.add('services:manage');
    return Array.from(perms);
  }

  if (normalized === 'STAFF') {
    // STAFF (OPS alias): full communications + notifications management, bookings view, workers view
    for (const a of RBAC_ACTIONS) {
      perms.add(`notifications:${a}`);
      perms.add(`communications:${a}`);
      perms.add(`banners:${a}`);
      perms.add(`support:${a}`);
      perms.add(`disputes:${a}`);
      perms.add(`reviews:${a}`);
    }
    perms.add('bookings:view');
    perms.add('bookings:assign');
    perms.add('bookings:manage');
    perms.add('workers:view');
    perms.add('customers:view');
    perms.add('dashboard:view');
    perms.add('audit:view');
    perms.add('audit_logs:view');
    perms.add('reports:view');
    perms.add('services:view');
    perms.add('settings:view');
    return Array.from(perms);
  }

  return [];
}

/**
 * Returns the effective set of permissions by merging preset permissions and user overrides.
 */
export function getEffectivePermissions(role: string, customPermissions: string[] = []): Set<string> {
  const base = getPresetPermissions(role);
  const effective = new Set<string>(base);
  for (const cp of customPermissions) {
    if (cp.startsWith('-')) {
      effective.delete(cp.slice(1));
    } else {
      effective.add(cp);
    }
  }
  return effective;
}

/**
 * Checks whether user permissions satisfy the requested permission code.
 */
export function hasPermission(userPerms: Set<string>, requestedPerm: string): boolean {
  if (userPerms.has('*')) return true;
  if (userPerms.has(requestedPerm)) return true;

  const [mod, act] = requestedPerm.split(':');
  if (mod && userPerms.has(`${mod}:*`)) return true;

  // Legacy mappings
  if (userPerms.has('payments:refund') && (requestedPerm === 'refunds:create' || requestedPerm === 'refunds:approve' || requestedPerm === 'payments:refund')) return true;
  if (userPerms.has('services:manage') && requestedPerm.startsWith('services:')) return true;
  if (userPerms.has('bookings:manage') && requestedPerm.startsWith('bookings:')) return true;
  if (userPerms.has('workers:manage') && requestedPerm.startsWith('workers:') && requestedPerm !== 'workers:payouts') return true;
  if (userPerms.has('customers:manage') && requestedPerm.startsWith('customers:')) return true;
  if (userPerms.has('staff:manage') && requestedPerm.startsWith('staff:')) return true;

  if (requestedPerm === 'bookings:assign' && (userPerms.has('bookings:edit') || userPerms.has('dispatch:edit'))) return true;
  if (requestedPerm === 'bookings:manage' && userPerms.has('bookings:edit')) return true;
  if (requestedPerm === 'workers:kyc' && (userPerms.has('kyc:approve') || userPerms.has('kyc:edit'))) return true;
  if (requestedPerm === 'workers:payouts' && (userPerms.has('payouts:edit') || userPerms.has('payouts:approve'))) return true;
  if (requestedPerm === 'workers:manage' && userPerms.has('workers:edit')) return true;
  if (requestedPerm === 'customers:manage' && userPerms.has('customers:edit')) return true;
  if (requestedPerm === 'services:manage' && (userPerms.has('services:create') || userPerms.has('services:edit'))) return true;
  if (requestedPerm === 'payments:refund' && (userPerms.has('refunds:create') || userPerms.has('refunds:approve'))) return true;
  if (requestedPerm === 'staff:manage' && (userPerms.has('staff:edit') || userPerms.has('staff:create'))) return true;
  if (requestedPerm === 'audit:view' && userPerms.has('audit_logs:view')) return true;
  if (requestedPerm === 'config:manage' && (userPerms.has('app_config:edit') || userPerms.has('controls:edit') || userPerms.has('content:edit') || userPerms.has('content:publish'))) return true;
  if (requestedPerm === 'config:view' && (userPerms.has('app_config:view') || userPerms.has('controls:view') || userPerms.has('config:manage') || userPerms.has('content:view'))) return true;
  if (requestedPerm.startsWith('content:')) {
    if (userPerms.has('config:manage')) return true;
    if (requestedPerm === 'content:view' && (userPerms.has('app_config:view') || userPerms.has('banners:view'))) return true;
    if (requestedPerm === 'content:create' && (userPerms.has('app_config:create') || userPerms.has('banners:create'))) return true;
    if (requestedPerm === 'content:edit' && (userPerms.has('app_config:edit') || userPerms.has('banners:edit'))) return true;
    if (requestedPerm === 'content:publish' && (userPerms.has('app_config:publish') || userPerms.has('banners:publish'))) return true;
  }

  return false;
}

/**
 * PII Masking Utilities
 */
export function maskPhone(phone: string): string {
  if (!phone) return '';
  const digits = phone.replace(/[^\d]/g, '');
  if (digits.length < 10) return '***';
  const start = phone.startsWith('+91') ? '+91 ' : '';
  const lastFour = digits.slice(-4);
  const firstTwo = digits.slice(-10, -8);
  return `${start}${firstTwo}****${lastFour}`;
}

export function maskEmail(email: string | null | undefined): string {
  if (!email || !email.includes('@')) return '';
  const [user, domain] = email.split('@');
  if (user.length <= 2) return `*@${domain}`;
  return `${user[0]}***${user[user.length - 1]}@${domain}`;
}

/**
 * Single Authoritative Super-Admin Check
 * Resolves super-admin status from:
 * 1. Token claims (isSuperAdmin === true || role === 'SUPER_ADMIN')
 * 2. Database AdminUser -> AdminUserRole -> Role.name === 'SUPER_ADMIN'
 * 3. Default founder / root admin without assigned custom roles
 */
export async function checkIsSuperAdmin(
  user: { userId?: string; id?: string; role?: string; isSuperAdmin?: boolean; phone?: string } | null | undefined,
  prisma?: any
): Promise<boolean> {
  if (!user) return false;
  if (user.role && user.role.toUpperCase() !== 'ADMIN' && user.role.toUpperCase() !== 'SUPER_ADMIN') {
    return false;
  }
  if (user.isSuperAdmin === true || (typeof user.role === 'string' && user.role.toUpperCase() === 'SUPER_ADMIN')) {
    return true;
  }
  const userId = user.userId || user.id;
  if (!userId) return false;

  try {
    if (!prisma) return false;

    // Check Rishit's founder phone directly if user table exists
    if (prisma.user?.findUnique) {
      const u = await prisma.user.findUnique({
        where: { id: userId },
        select: { role: true, phone: true }
      }).catch(() => null);
      if (u) {
        const cleanPhone = (u.phone || '').replace(/[^\d+]/g, '');
        if (cleanPhone === '+919109048346' || cleanPhone === '9109048346') {
          return true;
        }
      }
    }

    if (!prisma.adminUser?.findFirst) {
      return user.role === 'ADMIN' || user.role === 'SUPER_ADMIN';
    }
    const adminUser = await prisma.adminUser.findFirst({
      where: { userId },
      include: {
        user: { select: { role: true, phone: true } },
        adminUserRoles: {
          include: { role: true },
        },
      },
    }).catch(() => null);

    if (!adminUser) {
      // If user has role ADMIN and no AdminUser record, they are default founder / admin
      if (prisma.user?.findUnique) {
        const u = await prisma.user.findUnique({ where: { id: userId }, select: { role: true } }).catch(() => null);
        if (u?.role === 'ADMIN' || user.role === 'ADMIN') return true;
      }
      return false;
    }

    const p = (adminUser.user?.phone || '').replace(/[^\d+]/g, '');
    if (p === '+919109048346' || p === '9109048346') {
      return true;
    }

    const roleNames: string[] = (adminUser.adminUserRoles || []).map((aur: any) =>
      (aur.role?.name || '').toUpperCase().trim()
    );

    if (roleNames.includes('SUPER_ADMIN')) {
      return true;
    }

    // Root founder / default admin without custom role assignment.
    // NOTE: This intentional escalation path means an ADMIN-role user with
    // zero AdminUserRole rows is treated as SUPER_ADMIN (bootstrap/root-admin).
    // A deactivated admin is already rejected before this point by requireAuth.
    // Any ADMIN who should NOT be SUPER_ADMIN must have at least one AdminUserRole
    // assigned (even a non-SUPER_ADMIN role) so roleNames.length > 0 here.
    if ((adminUser.user?.role === 'ADMIN' || user.role === 'ADMIN') && roleNames.length === 0) {
      return true;
    }

    return false;
  } catch {
    return false;
  }
}

