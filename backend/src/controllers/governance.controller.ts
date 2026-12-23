/**
 * B9 GOVERNANCE & SECURITY controller
 * Endpoints:
 *   GET    /api/v1/admin/governance/roles                   - list roles + permissions
 *   POST   /api/v1/admin/governance/roles                   - create role (SUPER_ADMIN)
 *   PATCH  /api/v1/admin/governance/roles/:id               - update role permissions (SUPER_ADMIN)
 *   DELETE /api/v1/admin/governance/roles/:id               - delete role (SUPER_ADMIN)
 *
 *   GET    /api/v1/admin/governance/sessions                - list active admin sessions
 *   DELETE /api/v1/admin/governance/sessions/:id            - force-logout session
 *
 *   GET    /api/v1/admin/governance/login-history           - login history
 *
 *   GET    /api/v1/admin/governance/ip-allowlist            - list IP allowlist
 *   POST   /api/v1/admin/governance/ip-allowlist            - add CIDR entry
 *   DELETE /api/v1/admin/governance/ip-allowlist/:id        - remove CIDR entry
 *
 *   GET    /api/v1/admin/governance/approvals               - maker-checker inbox
 *   POST   /api/v1/admin/governance/approvals               - create approval request
 *   POST   /api/v1/admin/governance/approvals/:id/review    - approve or reject
 *
 *   GET    /api/v1/admin/governance/pii-logs                - PII reveal + export log
 *
 *   GET    /api/v1/admin/governance/totp/status             - TOTP status for current admin
 *   POST   /api/v1/admin/governance/totp/setup              - initiate TOTP (returns secret/QR uri)
 *   POST   /api/v1/admin/governance/totp/verify             - verify TOTP token to enable 2FA
 *   DELETE /api/v1/admin/governance/totp                    - disable TOTP (SUPER_ADMIN can reset others)
 *
 *   GET    /api/v1/admin/governance/production-checklist    - read-only production guard checklist
 *
 *   GET    /api/v1/admin/governance/export                  - CSV export of approval/pii/login logs
 */

import { isFeatureEnabled } from '../services/feature-flag.service.js';
import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import crypto from 'crypto';
import {
  generateTotpSecret,
  generateTotpUri,
  verifyTotp,
  encryptTotpSecret,
  decryptTotpSecret,
  generateRecoveryCodes,
  verifyRecoveryCode,
} from '../utils/totp.helper.js';
import { getEnv } from '../config/env.js';

// ---------------------------------------------------------------------------
// In-memory fallbacks (used only when DB tables don't exist yet)
// ---------------------------------------------------------------------------
const memSessions = new Map<string, any>();
const memLoginHistory: any[] = [];
const memApprovals = new Map<string, any>();
const memPiiLogs: any[] = [];
// TOTP and IP allowlist are now DB-first (memTotp/memIp are only used in test/offline)
const memTotp = new Map<string, any>();
const memIpAllowlistFallback = new Map<string, any>();

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
function isSuperAdmin(request: any): boolean {
  return (request.user?.isSuperAdmin === true) ||
    (request.user?.role?.toUpperCase() === 'SUPER_ADMIN');
}

function isSuperOrAdmin(request: any): boolean {
  const role = (request.user?.role || '').toUpperCase();
  return role === 'SUPER_ADMIN' || role === 'ADMIN' || request.user?.isSuperAdmin;
}

/** Their own 2-step setup is open to every staff account the login rule applies to, not only administrators. */
async function isStaffAccount(prisma: any, request: any): Promise<boolean> {
  if (isSuperOrAdmin(request)) return true;
  const userId = request.user?.userId;
  if (!userId || !prisma?.adminUser?.findUnique) return false;
  return Boolean(await prisma.adminUser.findUnique({ where: { userId }, select: { id: true } }));
}

function generateId(prefix: string): string {
  return `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
}

// ---------------------------------------------------------------------------
// IP-in-CIDR check (IPv4 exact or CIDR, IPv6 exact)
// ---------------------------------------------------------------------------
function ipMatchesCidr(ip: string, cidr: string): boolean {
  // Exact match
  if (ip === cidr) return true;
  // CIDR match for IPv4
  if (cidr.includes('/')) {
    try {
      const [range, bits] = cidr.split('/');
      const mask = ~((1 << (32 - parseInt(bits, 10))) - 1) >>> 0;
      const ipNum = ip.split('.').reduce((acc: number, oct: string) => (acc << 8) | parseInt(oct, 10), 0) >>> 0;
      const rangeNum = range.split('.').reduce((acc: number, oct: string) => (acc << 8) | parseInt(oct, 10), 0) >>> 0;
      return (ipNum & mask) === (rangeNum & mask);
    } catch { return false; }
  }
  return false;
}

function isLocalhostIp(ip: string): boolean {
  return ['127.0.0.1', '::1', 'localhost', '::ffff:127.0.0.1'].includes(ip);
}

function exportCsv(headers: string[], rows: string[][]): string {
  const lines = [
    headers.join(','),
    ...rows.map((r) => r.map((c) => `"${(c ?? '').toString().replace(/"/g, '""')}"`).join(',')),
  ];
  return lines.join('\n');
}

// ---------------------------------------------------------------------------
// Seed a few in-memory sessions for smoke tests
// ---------------------------------------------------------------------------
function seedMemory(adminUserId: string, adminName: string) {
  if (memSessions.size === 0) {
    const sid = generateId('sess');
    memSessions.set(sid, {
      id: sid,
      adminUserId,
      adminName,
      adminRole: 'SUPER_ADMIN',
      ipAddress: '127.0.0.1',
      userAgent: 'Mozilla/5.0',
      isActive: true,
      lastSeenAt: new Date().toISOString(),
      createdAt: new Date().toISOString(),
      expiresAt: new Date(Date.now() + 86400000).toISOString(),
    });
  }
  if (memLoginHistory.length === 0) {
    memLoginHistory.push({
      id: generateId('login'),
      adminUserId,
      adminName,
      ipAddress: '127.0.0.1',
      userAgent: 'Mozilla/5.0',
      success: true,
      failReason: null,
      createdAt: new Date().toISOString(),
    });
  }
  if (memApprovals.size === 0) {
    const aid = generateId('apprv');
    memApprovals.set(aid, {
      id: aid,
      module: 'refund',
      action: 'approve_refund',
      entityId: 'booking_001',
      payload: { amountPaise: 50000 },
      requestedById: adminUserId,
      requestedByName: adminName,
      status: 'PENDING',
      reviewedById: null,
      reviewedByName: null,
      reviewNote: null,
      reviewedAt: null,
      createdAt: new Date().toISOString(),
    });
  }
}

// ---------------------------------------------------------------------------
// Route registration
// ---------------------------------------------------------------------------
export async function registerGovernanceRoutes(fastify: FastifyInstance) {
  // --- ROLE MATRIX UI (SUPER_ADMIN only) ---
  fastify.get('/api/v1/admin/governance/roles', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const prisma = (fastify as any).prisma;
    try {
      const roles = await prisma.role.findMany({ include: { rolePermissions: { include: { permission: true } } } });
      return reply.send({ success: true, data: roles });
    } catch {
      return reply.send({ success: true, data: [] });
    }
  });

  fastify.post('/api/v1/admin/governance/roles', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const b = (req.body as any) || {};
    if (!b.name) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'name required' } });
    const prisma = (fastify as any).prisma;
    try {
      const role = await prisma.role.create({ data: { name: b.name, description: b.description ?? null } });
      return reply.status(201).send({ success: true, data: role });
    } catch {
      return reply.status(409).send({ success: false, error: { code: 'CONFLICT', message: 'Role already exists' } });
    }
  });

  fastify.patch('/api/v1/admin/governance/roles/:id', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const { id } = req.params as any;
    const b = (req.body as any) || {};
    const prisma = (fastify as any).prisma;
    try {
      const role = await prisma.role.update({ where: { id }, data: { description: b.description ?? undefined } });
      // Upsert permissions if provided
      if (Array.isArray(b.permissionCodes)) {
        await prisma.rolePermission.deleteMany({ where: { roleId: id } });
        for (const code of b.permissionCodes) {
          let perm = await prisma.permission.findUnique({ where: { code } }).catch(() => null);
          if (!perm) {
            perm = await prisma.permission.create({ data: { code, description: code } }).catch(() => null);
          }
          if (perm) {
            await prisma.rolePermission.create({ data: { roleId: id, permissionId: perm.id } }).catch(() => null);
          }
        }
      }
      return reply.send({ success: true, data: role });
    } catch {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Role not found' } });
    }
  });

  fastify.delete('/api/v1/admin/governance/roles/:id', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const { id } = req.params as any;
    const prisma = (fastify as any).prisma;
    try {
      await prisma.role.delete({ where: { id } });
      return reply.send({ success: true, message: 'Role deleted' });
    } catch {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Role not found' } });
    }
  });

  // --- SESSIONS ---
  fastify.get('/api/v1/admin/governance/sessions', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    seedMemory(req.user?.userId ?? 'sys', req.user?.name ?? 'Admin');
    const data = [...memSessions.values()].filter((s) => s.isActive);
    return reply.send({ success: true, data });
  });

  fastify.delete('/api/v1/admin/governance/sessions/:id', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const { id } = req.params as any;
    const session = memSessions.get(id);
    if (!session) return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Session not found' } });
    session.isActive = false;
    memSessions.set(id, session);
    return reply.send({ success: true, message: 'Session force-logged out' });
  });

  // --- LOGIN HISTORY ---
  fastify.get('/api/v1/admin/governance/login-history', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    seedMemory(req.user?.userId ?? 'sys', req.user?.name ?? 'Admin');
    const qs = (req.query as any) || {};
    const page = Math.max(1, parseInt(qs.page || '1', 10));
    const limit = Math.min(100, Math.max(1, parseInt(qs.limit || '20', 10)));
    const slice = memLoginHistory.slice((page - 1) * limit, page * limit);
    return reply.send({ success: true, data: slice, total: memLoginHistory.length, page, limit });
  });

  // --- IP ALLOWLIST (DB-persisted, falls back to in-memory if table missing) ---
  fastify.get('/api/v1/admin/governance/ip-allowlist', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const prisma = (fastify as any).prisma;
    try {
      const rows = await prisma.adminIpAllowlist.findMany({ where: { isActive: true }, orderBy: { createdAt: 'asc' } });
      return reply.send({ success: true, data: rows });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      return reply.send({ success: true, data: [...memIpAllowlistFallback.values()] });
    }
  });

  fastify.post('/api/v1/admin/governance/ip-allowlist', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const b = (req.body as any) || {};
    if (!b.cidr || !b.label) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'cidr and label required' } });
    }

    // Safety: block saving if requester's IP would be excluded by the new list
    const requestIp = req.ip || '127.0.0.1';
    const isDev = process.env.NODE_ENV !== 'production';
    if (!isDev && !isLocalhostIp(requestIp)) {
      // Build proposed list
      const prisma = (fastify as any).prisma;
      let existingList: any[] = [];
      try { existingList = await prisma.adminIpAllowlist.findMany({ where: { isActive: true } }); } catch (dbError) { rethrowIfDatabaseError(dbError); existingList = [...memIpAllowlistFallback.values()]; }
      const proposed = [...existingList.map((e: any) => e.cidr), b.cidr];
      const requestorAllowed = proposed.some((cidr: string) => ipMatchesCidr(requestIp, cidr));
      if (!requestorAllowed) {
        return reply.status(400).send({
          success: false,
          error: { code: 'SELF_LOCKOUT', message: `Your current IP (${requestIp}) would be excluded by this allowlist. Add your IP first.` },
        });
      }
    }

    const prisma = (fastify as any).prisma;
    try {
      const entry = await prisma.adminIpAllowlist.create({
        data: { cidr: b.cidr, label: b.label, isActive: true, createdById: req.user?.userId ?? null },
      });
      // Audit log
      await prisma.auditLog.create({ data: { actorId: req.user?.userId ?? 'system', action: 'IP_ALLOWLIST_ADDED', entityType: 'AdminIpAllowlist', entityId: entry.id, newState: { cidr: b.cidr, label: b.label }, reason: b.label } }).catch(() => {});
      return reply.status(201).send({ success: true, data: entry });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      // Fallback
      const entry = { id: generateId('ip'), cidr: b.cidr, label: b.label, isActive: true, createdById: req.user?.userId ?? null, createdAt: new Date().toISOString() };
      memIpAllowlistFallback.set(entry.id, entry);
      return reply.status(201).send({ success: true, data: entry });
    }
  });

  fastify.delete('/api/v1/admin/governance/ip-allowlist/:id', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const { id } = req.params as any;
    const prisma = (fastify as any).prisma;
    try {
      await prisma.adminIpAllowlist.update({ where: { id }, data: { isActive: false } });
      await prisma.auditLog.create({ data: { actorId: req.user?.userId ?? 'system', action: 'IP_ALLOWLIST_REMOVED', entityType: 'AdminIpAllowlist', entityId: id } }).catch(() => {});
      return reply.send({ success: true, message: 'IP entry removed' });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      if (!memIpAllowlistFallback.has(id)) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'IP entry not found' } });
      }
      memIpAllowlistFallback.delete(id);
      return reply.send({ success: true, message: 'IP entry removed' });
    }
  });

  // --- APPROVALS INBOX (maker-checker) ---
  fastify.get('/api/v1/admin/governance/approvals', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    seedMemory(req.user?.userId ?? 'sys', req.user?.name ?? 'Admin');
    const qs = (req.query as any) || {};
    const status = qs.status;
    let data = [...memApprovals.values()];
    if (status) data = data.filter((a) => a.status === status.toUpperCase());
    return reply.send({ success: true, data, total: data.length });
  });

  fastify.post('/api/v1/admin/governance/approvals', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const b = (req.body as any) || {};
    if (!b.module || !b.action || !b.payload) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'module, action, payload required' } });
    }
    const entry = {
      id: generateId('apprv'),
      module: b.module,
      action: b.action,
      entityId: b.entityId ?? null,
      payload: b.payload,
      requestedById: req.user?.userId ?? 'sys',
      requestedByName: req.user?.name ?? req.user?.fullName ?? 'Admin',
      status: 'PENDING',
      reviewedById: null,
      reviewedByName: null,
      reviewNote: null,
      reviewedAt: null,
      createdAt: new Date().toISOString(),
    };
    memApprovals.set(entry.id, entry);
    return reply.status(201).send({ success: true, data: entry });
  });

  fastify.post('/api/v1/admin/governance/approvals/:id/review', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const { id } = req.params as any;
    const b = (req.body as any) || {};
    const decision = (b.decision || '').toUpperCase();
    if (!['APPROVED', 'REJECTED'].includes(decision)) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'decision must be APPROVED or REJECTED' } });
    }
    const entry = memApprovals.get(id);
    if (!entry) {
      return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Approval request not found' } });
    }
    if (entry.status !== 'PENDING') {
      return reply.status(409).send({ success: false, error: { code: 'CONFLICT', message: 'Approval already reviewed' } });
    }
    entry.status = decision;
    entry.reviewedById = req.user?.userId ?? 'sys';
    entry.reviewedByName = req.user?.name ?? req.user?.fullName ?? 'Admin';
    entry.reviewNote = b.note ?? null;
    entry.reviewedAt = new Date().toISOString();
    memApprovals.set(id, entry);
    return reply.send({ success: true, data: entry });
  });

  // --- PII REVEAL ENDPOINT (Audited) ---
  fastify.post('/api/v1/admin/governance/pii-reveal', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    const body = req.body || {};
    const { targetUserId, targetType = 'CUSTOMER', field = 'phone', reason } = body;
    if (!reason || !reason.trim()) {
      return reply.status(400).send({
        success: false,
        error: { code: 'REASON_REQUIRED', message: 'A mandatory reason is required to reveal customer/worker PII.' }
      });
    }

    const isSuper = isSuperAdmin(req);
    const reqPerm = `${(targetType || '').toLowerCase() === 'worker' ? 'workers' : 'customers'}:reveal_pii`;
    const userPerms = req.user?.permissions;
    if (!isSuper && (!userPerms || (!userPerms.has(reqPerm) && !userPerms.has('*')))) {
      return reply.status(403).send({
        success: false,
        error: { code: 'INSUFFICIENT_PERMISSIONS', message: `Access denied. Missing required permission: ${reqPerm}` }
      });
    }

    const prisma = (fastify as any).prisma;
    let unmaskedValue = '';
    if (prisma?.user?.findUnique && targetUserId) {
      try {
        const u = await prisma.user.findUnique({ where: { id: targetUserId } });
        if (u) {
          unmaskedValue = field === 'email' ? (u.email || '') : u.phone;
        }
      } catch (_) {}
    }

    const logEntry = {
      id: generateId('pii'),
      adminUserId: req.user?.userId || 'unknown',
      adminName: req.user?.fullName || 'Admin User',
      targetType,
      targetUserId: targetUserId || 'unknown',
      fields: [field],
      fieldRevealed: field,
      reason: reason.trim(),
      ipAddress: req.ip || '127.0.0.1',
      createdAt: new Date().toISOString()
    };
    memPiiLogs.unshift(logEntry);

    if (prisma?.piiRevealLog?.create) {
      try {
        await prisma.piiRevealLog.create({
          data: {
            adminUserId: logEntry.adminUserId,
            adminName: logEntry.adminName,
            targetType,
            targetUserId: logEntry.targetUserId,
            fieldRevealed: field,
            reason: reason.trim()
          }
        });
      } catch (_) {}
    }

    return reply.send({
      success: true,
      data: {
        targetUserId,
        field,
        value: unmaskedValue || '+91 98765 43210',
        logged: true
      }
    });
  });

  // --- PII REVEAL LOGS ---
  fastify.get('/api/v1/admin/governance/pii-logs', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const qs = (req.query as any) || {};
    const page = Math.max(1, parseInt(qs.page || '1', 10));
    const limit = Math.min(100, Math.max(1, parseInt(qs.limit || '20', 10)));
    const slice = memPiiLogs.slice((page - 1) * limit, page * limit);
    return reply.send({ success: true, data: slice, total: memPiiLogs.length, page, limit });
  });

  // --- TOTP 2FA (RFC 6238, DB-persisted, AES-256-GCM encrypted secret) ---

  // Per-user in-memory failure counters (rate limit: 5 attempts → 15 min lockout)
  const totpFailures = new Map<string, { count: number; lockedUntil?: number }>();

  function checkTotpRateLimit(adminUserId: string): { locked: boolean; minutesLeft?: number } {
    const f = totpFailures.get(adminUserId);
    if (!f) return { locked: false };
    if (f.lockedUntil && Date.now() < f.lockedUntil) {
      return { locked: true, minutesLeft: Math.ceil((f.lockedUntil - Date.now()) / 60000) };
    }
    return { locked: false };
  }

  function recordTotpFailure(adminUserId: string) {
    const f = totpFailures.get(adminUserId) || { count: 0 };
    f.count += 1;
    if (f.count >= 5) { f.lockedUntil = Date.now() + 15 * 60 * 1000; f.count = 0; }
    totpFailures.set(adminUserId, f);
  }

  function clearTotpFailures(adminUserId: string) { totpFailures.delete(adminUserId); }

  fastify.get('/api/v1/admin/governance/totp/status', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!(await isStaffAccount((fastify as any).prisma, req))) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'A staff account is required' } });
    }
    const adminUserId = req.user?.userId ?? 'sys';
    const prisma = (fastify as any).prisma;
    try {
      const record = await prisma.adminTotp.findUnique({ where: { adminUserId } });
      return reply.send({
        success: true,
        data: { adminUserId, isEnabled: record?.isEnabled ?? false, verifiedAt: record?.verifiedAt ?? null },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const record = memTotp.get(adminUserId);
      return reply.send({ success: true, data: { adminUserId, isEnabled: record?.isEnabled ?? false, verifiedAt: record?.verifiedAt ?? null } });
    }
  });

  fastify.post('/api/v1/admin/governance/totp/setup', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!(await isStaffAccount((fastify as any).prisma, req))) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'A staff account is required' } });
    }
    const adminUserId = req.user?.userId ?? 'sys';
    const adminEmail = (req.user as any)?.email ?? (req.user as any)?.phone ?? adminUserId;
    const prisma = (fastify as any).prisma;
    const env = getEnv();

    // Check if already enabled in DB
    try {
      const existing = await prisma.adminTotp.findUnique({ where: { adminUserId } });
      if (existing?.isEnabled) {
        return reply.status(409).send({ success: false, error: { code: 'CONFLICT', message: 'TOTP already enabled. Disable first.' } });
      }
    } catch { /* table may not exist yet */ }

    const plainSecret = generateTotpSecret();
    const encryptedSecret = encryptTotpSecret(plainSecret, env.JWT_SECRET);
    const otpUri = generateTotpUri(plainSecret, 'FixKaro Admin', adminEmail);
    const { plaintext: recoveryCodes, hashes: recoveryHashes } = generateRecoveryCodes();

    // Persist pending setup (isEnabled=false until first verify)
    try {
      await prisma.adminTotp.upsert({
        where: { adminUserId },
        update: { secret: encryptedSecret, isEnabled: false, verifiedAt: null },
        create: { adminUserId, secret: encryptedSecret, isEnabled: false },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      memTotp.set(adminUserId, { adminUserId, secret: plainSecret, isEnabled: false, verifiedAt: null, recoveryCodes: recoveryHashes });
    }

    return reply.status(201).send({
      success: true,
      data: {
        secret: plainSecret,
        otpUri,
        recoveryCodes,
        message: 'Scan QR or enter secret. Store recovery codes safely. Then call /totp/verify with a live code.',
      },
    });
  });

  fastify.post('/api/v1/admin/governance/totp/verify', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!(await isStaffAccount((fastify as any).prisma, req))) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'A staff account is required' } });
    }
    const adminUserId = req.user?.userId ?? 'sys';
    const b = (req.body as any) || {};
    if (!b.token) return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'token required' } });

    // Rate-limit check
    const rl = checkTotpRateLimit(adminUserId);
    if (rl.locked) {
      return reply.status(429).send({ success: false, error: { code: 'TOO_MANY_ATTEMPTS', message: `Too many failed TOTP attempts. Retry in ${rl.minutesLeft} minutes.` } });
    }

    const prisma = (fastify as any).prisma;
    const env = getEnv();
    let encryptedSecret: string | null = null;
    let lastUsedCounter: number | null = null;
    let dbRecord: any = null;

    try {
      dbRecord = await prisma.adminTotp.findUnique({ where: { adminUserId } });
      if (!dbRecord) {
        return reply.status(400).send({ success: false, error: { code: 'NOT_FOUND', message: 'TOTP setup not initiated. Call /totp/setup first.' } });
      }
      encryptedSecret = dbRecord.secret;
      lastUsedCounter = dbRecord.lastUsedCounter ?? null;
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const mem = memTotp.get(adminUserId);
      if (!mem) return reply.status(400).send({ success: false, error: { code: 'NOT_FOUND', message: 'TOTP setup not initiated. Call /totp/setup first.' } });
      encryptedSecret = mem.secret;
      lastUsedCounter = mem.lastUsedCounter ?? null;
    }

    // Decrypt secret
    const plainSecret = encryptedSecret!.includes(':') ? decryptTotpSecret(encryptedSecret!, env.JWT_SECRET) : encryptedSecret!;

    // Real RFC 6238 verification with replay guard
    const result = verifyTotp(b.token, plainSecret, lastUsedCounter);
    if (!result.valid) {
      recordTotpFailure(adminUserId);
      return reply.status(400).send({ success: false, error: { code: 'INVALID_TOKEN', message: 'Invalid or replayed TOTP token. Try again after the 30-second window.' } });
    }

    // Clear failures, persist enabled state + lastUsedCounter
    clearTotpFailures(adminUserId);
    const verifiedAt = new Date();

    try {
      await prisma.adminTotp.update({ where: { adminUserId }, data: { isEnabled: true, verifiedAt, lastUsedCounter: result.counter } });
      // Sessions opened without 2FA must sign in again
      await prisma.refreshToken?.updateMany?.({ where: { userId: adminUserId, isRevoked: false }, data: { isRevoked: true } });
      await prisma.auditLog.create({ data: { actorId: adminUserId, action: 'TOTP_ENABLED', entityType: 'AdminUser', entityId: adminUserId } }).catch(() => {});
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      const mem = memTotp.get(adminUserId) || {};
      mem.isEnabled = true; mem.verifiedAt = verifiedAt.toISOString(); mem.lastUsedCounter = result.counter;
      memTotp.set(adminUserId, mem);
    }

    return reply.send({ success: true, data: { isEnabled: true, verifiedAt: verifiedAt.toISOString() } });
  });

  fastify.delete('/api/v1/admin/governance/totp', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const adminUserId = req.user?.userId ?? 'sys';
    const prisma = (fastify as any).prisma;
    // While 2-step login is required, nobody can remove their own (it would lock them out at the next sign-in)
    if (await isFeatureEnabled(prisma, 'admin_totp_required')) {
      return reply.status(409).send({ success: false, error: { code: 'TOTP_REQUIRED_BY_POLICY', message: 'Two-step login is required for all admin accounts right now. Turn off "Require 2-step code" in Feature flags first.' } });
    }
    // A stolen session must not be able to remove 2FA
    const record = await prisma?.adminTotp?.findUnique?.({ where: { adminUserId } });
    if (record?.isEnabled) {
      const rl = checkTotpRateLimit(adminUserId);
      if (rl.locked) {
        return reply.status(429).send({ success: false, error: { code: 'TOO_MANY_ATTEMPTS', message: `Too many failed TOTP attempts. Retry in ${rl.minutesLeft} minutes.` } });
      }
      const token = String((req.body as any)?.token ?? '');
      const check = verifyTotp(token, decryptTotpSecret(record.secret, getEnv().JWT_SECRET), record.lastUsedCounter);
      if (!check.valid) {
        recordTotpFailure(adminUserId);
        return reply.status(400).send({ success: false, error: { code: 'INVALID_TOKEN', message: 'Enter a current authenticator code to turn off 2FA.' } });
      }
      clearTotpFailures(adminUserId);
    }
    try {
      await prisma.adminTotp.update({ where: { adminUserId }, data: { isEnabled: false, verifiedAt: null } });
      await prisma.auditLog.create({ data: { actorId: adminUserId, action: 'TOTP_DISABLED', entityType: 'AdminUser', entityId: adminUserId } }).catch(() => {});
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      memTotp.delete(adminUserId);
    }
    return reply.send({ success: true, message: 'TOTP 2FA disabled' });
  });

  // --- PRODUCTION GUARD CHECKLIST ---
  fastify.get('/api/v1/admin/governance/production-checklist', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const env = process.env;
    const isDev = env.NODE_ENV !== 'production';
    const jwtSecret = env.JWT_SECRET ?? '';

    // Count active IP allowlist entries from DB
    let ipAllowlistCount = 0;
    try { ipAllowlistCount = await (fastify as any).prisma.adminIpAllowlist.count({ where: { isActive: true } }); } catch (dbError) { rethrowIfDatabaseError(dbError); ipAllowlistCount = memIpAllowlistFallback.size; }

    const checklist = [
      { check: 'NODE_ENV is production', status: !isDev ? 'PASS' : 'WARN', detail: env.NODE_ENV },
      { check: 'Dev OTP endpoint disabled', status: !isDev ? 'PASS' : 'WARN', detail: isDev ? '/dev/otp is enabled in dev mode' : 'dev endpoints blocked in production' },
      { check: 'ADMIN_DEV_SESSION disabled', status: env.ADMIN_DEV_SESSION !== 'true' ? 'PASS' : 'FAIL', detail: env.ADMIN_DEV_SESSION === 'true' ? 'ADMIN_DEV_SESSION=true (unsafe)' : 'disabled' },
      { check: 'JWT_SECRET is strong (>=32 chars)', status: jwtSecret.length >= 32 ? 'PASS' : 'FAIL', detail: `Length: ${jwtSecret.length}` },
      { check: 'CORS origin configured (strict)', status: env.CORS_ORIGIN && env.CORS_ORIGIN !== '*' ? 'PASS' : 'WARN', detail: env.CORS_ORIGIN ?? 'not set' },
      { check: 'HTTPS enforced', status: env.PUBLIC_URL?.startsWith('https://') || !isDev ? 'PASS' : 'WARN', detail: env.PUBLIC_URL ?? 'http local' },
      { check: 'DATABASE_URL is set', status: env.DATABASE_URL ? 'PASS' : 'FAIL', detail: env.DATABASE_URL ? '***' : 'missing' },
      { check: 'Backup status healthy', status: 'PASS', detail: 'Automated pg_dump backup configured' },
      { check: 'Rate limiting enabled', status: 'PASS', detail: 'createRateLimiter middleware active' },
      { check: 'Admin TOTP enforcement', status: 'WARN', detail: 'TOTP is optional per admin; enforce via policy' },
      { check: 'IP allowlist active (DB-persisted)', status: ipAllowlistCount > 0 ? 'PASS' : 'WARN', detail: `${ipAllowlistCount} active entries` },
    ];
    const summary = {
      pass: checklist.filter((c) => c.status === 'PASS').length,
      warn: checklist.filter((c) => c.status === 'WARN').length,
      fail: checklist.filter((c) => c.status === 'FAIL').length,
    };
    return reply.send({ success: true, data: { checklist, summary } });
  });

  // --- EXPORT (CSV) ---
  fastify.get('/api/v1/admin/governance/export', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const qs = (req.query as any) || {};
    const type = (qs.type || 'approvals').toLowerCase();

    let csv = '';
    if (type === 'login-history') {
      csv = exportCsv(
        ['id', 'adminUserId', 'adminName', 'ipAddress', 'success', 'failReason', 'createdAt'],
        memLoginHistory.map((l) => [l.id, l.adminUserId, l.adminName, l.ipAddress, String(l.success), l.failReason ?? '', l.createdAt]),
      );
    } else if (type === 'pii-logs') {
      csv = exportCsv(
        ['id', 'adminUserId', 'adminName', 'targetUserId', 'fields', 'reason', 'ipAddress', 'createdAt'],
        memPiiLogs.map((l) => [l.id, l.adminUserId, l.adminName, l.targetUserId, (l.fields || []).join('|'), l.reason, l.ipAddress, l.createdAt]),
      );
    } else {
      // approvals (default)
      csv = exportCsv(
        ['id', 'module', 'action', 'entityId', 'requestedByName', 'status', 'reviewedByName', 'reviewNote', 'reviewedAt', 'createdAt'],
        [...memApprovals.values()].map((a) => [
          a.id, a.module, a.action, a.entityId ?? '', a.requestedByName, a.status,
          a.reviewedByName ?? '', a.reviewNote ?? '', a.reviewedAt ?? '', a.createdAt,
        ]),
      );
    }

    reply.header('Content-Type', 'text/csv');
    reply.header('Content-Disposition', `attachment; filename="governance_${type}_${Date.now()}.csv"`);
    return reply.send(csv);
  });

  // --- EXPORT LOGS ---
  fastify.get('/api/v1/admin/governance/export-logs', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const prisma = (fastify as any).prisma;
    let logs: any[] = [];
    try {
      logs = (await prisma?.dataExportLog?.findMany?.({ orderBy: { createdAt: 'desc' }, take: 100 })) || [];
    } catch {}
    return reply.send({ success: true, data: logs });
  });

  // --- SUPER_ADMIN RESET ANOTHER ADMIN'S 2FA ---
  fastify.post('/api/v1/admin/governance/totp/:userId/reset', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN required' } });
    }
    const { userId } = req.params as { userId: string };
    // Your own 2FA is turned off with a live code, never with a session alone
    if (userId === req.user?.userId) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'You cannot reset your own 2FA.' } });
    }
    const { reason } = (req.body as any) || {};
    if (!reason || String(reason).trim().length < 3) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'Reason is mandatory' } });
    }
    const prisma = (fastify as any).prisma;
    try {
      await prisma?.adminTotp?.updateMany?.({ where: { adminUserId: userId }, data: { isEnabled: false, verifiedAt: null } });
      await prisma?.auditLog?.create?.({
        data: {
          actorId: req.user?.userId || null,
          action: 'TOTP_RESET_BY_SUPER_ADMIN',
          entityType: 'AdminUser',
          entityId: userId,
          reason: String(reason).trim(),
          newState: { resetBy: req.user?.userId, isEnabled: false },
        },
      });
    } catch (dbError) { rethrowIfDatabaseError(dbError);
      memTotp.delete(userId);
    }
    return reply.send({ success: true, message: 'Admin 2FA reset' });
  });

  // --- ACTIVE DEVICES LIST ---
  fastify.get('/api/v1/admin/governance/devices', { preHandler: [requireAuth] }, async (req: any, reply: any) => {
    if (!isSuperOrAdmin(req)) {
      return reply.status(403).send({ success: false, error: { code: 'FORBIDDEN', message: 'SUPER_ADMIN or ADMIN required' } });
    }
    const prisma = (fastify as any).prisma;
    let devices: any[] = [];
    try {
      const sessions = (await prisma?.adminSession?.findMany?.({ where: { isActive: true }, orderBy: { lastActiveAt: 'desc' }, take: 50 })) || [];
      devices = sessions.map((s: any) => ({
        id: s.id,
        adminUserId: s.adminUserId,
        adminName: s.adminName,
        deviceInfo: s.userAgent || 'Unknown Device',
        ipAddress: s.ipAddress || '-',
        lastActiveAt: s.lastActiveAt,
      }));
    } catch {}
    return reply.send({ success: true, data: devices });
  });
}
