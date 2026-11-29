import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import crypto from 'crypto';

// Shared permission helper
function isSuperOrAdmin(role: string) { return role === 'SUPER_ADMIN' || role === 'ADMIN'; }

export async function registerAdvancedAdminRoutes(fastify: FastifyInstance) {
  const prisma = (fastify as any).prisma;

  // ============================================================
  // WORKER TIER RULES
  // ============================================================
  fastify.get('/api/v1/admin/worker-tier-rules', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const rules = await prisma.workerTierRule.findMany({ orderBy: { minScore: 'asc' } });
      return reply.send({ success: true, data: rules });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/worker-tier-rules/:id', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { minScore, maxScore, minJobs, autoPromote, isActive, reason } = request.body;
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.workerTierRule.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Rule not found' });
      const updated = await prisma.workerTierRule.update({
        where: { id },
        data: { ...(minScore !== undefined && { minScore }), ...(maxScore !== undefined && { maxScore }), ...(minJobs !== undefined && { minJobs }), ...(autoPromote !== undefined && { autoPromote }), ...(isActive !== undefined && { isActive }) }
      });
      await prisma.auditLog.create({ data: { action: 'UPDATE_TIER_RULE', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'WorkerTierRule', entityId: id, oldValues: old, newValues: updated, reason } });
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Evaluate a worker's tier
  fastify.post('/api/v1/admin/workers/:workerId/evaluate-tier', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { workerId } = request.params;
      const worker = await prisma.workerProfile.findUnique({ where: { id: workerId } });
      if (!worker) return reply.status(404).send({ success: false, error: 'Worker not found' });
      const rules = await prisma.workerTierRule.findMany({ where: { isActive: true }, orderBy: { minScore: 'desc' } });
      const rating = Number(worker.averageRating || 0);
      const jobs = worker.completedJobsCount || 0;
      let newTier = 'BRONZE';
      for (const rule of rules) {
        if (rating >= Number(rule.minScore) && jobs >= rule.minJobs) { newTier = rule.tier; break; }
      }
      const oldTier = worker.tier;
      if (newTier !== oldTier) {
        await prisma.workerProfile.update({ where: { id: workerId }, data: { tier: newTier } });
        await prisma.auditLog.create({ data: { action: 'TIER_EVALUATED', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'WorkerProfile', entityId: workerId, oldValues: { tier: oldTier }, newValues: { tier: newTier }, reason: `Tier auto-evaluated. Rating: ${rating}, Jobs: ${jobs}` } });
      }
      return reply.send({ success: true, data: { workerId, oldTier, newTier, changed: newTier !== oldTier } });
    } catch (e: any) { rethrowIfPrismaError(e); return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // SLA POLICIES
  // ============================================================
  fastify.get('/api/v1/admin/sla-policies', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS', 'SUPPORT')] }, async (_req: any, reply: any) => {
    try {
      const policies = await prisma.slaPolicy.findMany({ orderBy: { createdAt: 'asc' } });
      return reply.send({ success: true, data: policies });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/sla-policies', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { name, category, firstResponseHours, resolutionHours, escalationHours } = request.body;
      if (!name || !category) return reply.status(400).send({ success: false, error: 'name and category are required' });
      const policy = await prisma.slaPolicy.create({ data: { name, category, firstResponseHours: firstResponseHours || 4, resolutionHours: resolutionHours || 24, escalationHours: escalationHours || 48, createdBy: request.user?.userId } });
      await prisma.auditLog.create({ data: { action: 'CREATE_SLA_POLICY', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'SlaPolicy', entityId: policy.id, newValues: policy, reason: 'New SLA policy created' } });
      return reply.status(201).send({ success: true, data: policy });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/sla-policies/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { name, category, firstResponseHours, resolutionHours, escalationHours, isActive, reason } = request.body;
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.slaPolicy.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Policy not found' });
      const updated = await prisma.slaPolicy.update({ where: { id }, data: { ...(name && { name }), ...(category && { category }), ...(firstResponseHours !== undefined && { firstResponseHours }), ...(resolutionHours !== undefined && { resolutionHours }), ...(escalationHours !== undefined && { escalationHours }), ...(isActive !== undefined && { isActive }) } });
      await prisma.auditLog.create({ data: { action: 'UPDATE_SLA_POLICY', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'SlaPolicy', entityId: id, oldValues: old, newValues: updated, reason } });
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // CSAT RESPONSES
  // ============================================================
  fastify.post('/api/v1/admin/tickets/:ticketId/csat', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { ticketId } = request.params;
      const { rating, comment } = request.body;
      if (!rating || rating < 1 || rating > 5) return reply.status(400).send({ success: false, error: 'rating must be 1-5' });
      const existing = await prisma.csatResponse.findUnique({ where: { ticketId } });
      if (existing) return reply.status(409).send({ success: false, error: 'CSAT already submitted for this ticket' });
      const csat = await prisma.csatResponse.create({ data: { ticketId, rating, comment } });
      return reply.status(201).send({ success: true, data: csat });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/csat', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'SUPPORT')] }, async (request: any, reply: any) => {
    try {
      const { page = '1', limit = '20' } = request.query as any;
      const skip = (parseInt(page) - 1) * parseInt(limit);
      const [items, total] = await Promise.all([
        prisma.csatResponse.findMany({ orderBy: { submittedAt: 'desc' }, skip, take: parseInt(limit) }),
        prisma.csatResponse.count()
      ]);
      return reply.send({ success: true, data: { items, total, page: parseInt(page), limit: parseInt(limit) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // NOTIFICATION PREFERENCES
  // ============================================================
  fastify.get('/api/v1/admin/notification-preferences', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId;
      let pref = await prisma.notificationPreference.findUnique({ where: { adminUserId } });
      if (!pref) { pref = await prisma.notificationPreference.create({ data: { adminUserId } }); }
      return reply.send({ success: true, data: pref });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/notification-preferences', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId;
      const { slaBreach, paymentFailed, lowRating, cashOverLimit, kycPending, refundPending, dailyDigest } = request.body;
      const pref = await prisma.notificationPreference.upsert({
        where: { adminUserId },
        update: { ...(slaBreach !== undefined && { slaBreach }), ...(paymentFailed !== undefined && { paymentFailed }), ...(lowRating !== undefined && { lowRating }), ...(cashOverLimit !== undefined && { cashOverLimit }), ...(kycPending !== undefined && { kycPending }), ...(refundPending !== undefined && { refundPending }), ...(dailyDigest !== undefined && { dailyDigest }) },
        create: { adminUserId }
      });
      return reply.send({ success: true, data: pref });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // DISPATCH AUTO-ASSIGN RULES
  // ============================================================
  fastify.get('/api/v1/admin/dispatch/auto-assign-rules', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const rules = await prisma.dispatchAutoAssignRule.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: rules });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/dispatch/auto-assign-rules', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { name, radiusKm, minRating, maxConcurrentJobs, skillMatchRequired, priorityCustomersFirst } = request.body;
      if (!name) return reply.status(400).send({ success: false, error: 'name is required' });
      const rule = await prisma.dispatchAutoAssignRule.create({ data: { name, radiusKm: radiusKm || 10, minRating: minRating || 0, maxConcurrentJobs: maxConcurrentJobs || 2, skillMatchRequired: skillMatchRequired !== false, priorityCustomersFirst: !!priorityCustomersFirst, createdBy: request.user?.userId } });
      await prisma.auditLog.create({ data: { action: 'CREATE_DISPATCH_RULE', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'DispatchAutoAssignRule', entityId: rule.id, newValues: rule, reason: 'Dispatch auto-assign rule created' } });
      return reply.status(201).send({ success: true, data: rule });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/dispatch/auto-assign-rules/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { name, radiusKm, minRating, maxConcurrentJobs, skillMatchRequired, priorityCustomersFirst, isActive, reason } = request.body;
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.dispatchAutoAssignRule.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Rule not found' });
      const updated = await prisma.dispatchAutoAssignRule.update({ where: { id }, data: { ...(name && { name }), ...(radiusKm !== undefined && { radiusKm }), ...(minRating !== undefined && { minRating }), ...(maxConcurrentJobs !== undefined && { maxConcurrentJobs }), ...(skillMatchRequired !== undefined && { skillMatchRequired }), ...(priorityCustomersFirst !== undefined && { priorityCustomersFirst }), ...(isActive !== undefined && { isActive }) } });
      await prisma.auditLog.create({ data: { action: 'UPDATE_DISPATCH_RULE', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'DispatchAutoAssignRule', entityId: id, oldValues: old, newValues: updated, reason } });
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.delete('/api/v1/admin/dispatch/auto-assign-rules/:id', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.dispatchAutoAssignRule.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Rule not found' });
      await prisma.dispatchAutoAssignRule.update({ where: { id }, data: { isActive: false } });
      await prisma.auditLog.create({ data: { action: 'DEACTIVATE_DISPATCH_RULE', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'DispatchAutoAssignRule', entityId: id, oldValues: old, reason } });
      return reply.send({ success: true, data: { id, deactivated: true } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Manual override log
  fastify.post('/api/v1/admin/dispatch/manual-override', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { bookingId, workerId, reason } = request.body;
      if (!bookingId || !workerId || !reason) return reply.status(400).send({ success: false, error: 'bookingId, workerId, reason required' });
      const log = await prisma.dispatchManualOverrideLog.create({ data: { bookingId, workerId, overriddenBy: request.user?.userId || 'admin', reason } });
      await prisma.auditLog.create({ data: { action: 'DISPATCH_MANUAL_OVERRIDE', actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'Booking', entityId: bookingId, newValues: { workerId }, reason } });
      return reply.status(201).send({ success: true, data: log });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/dispatch/manual-override-log', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { page = '1', limit = '20' } = request.query as any;
      const skip = (parseInt(page) - 1) * parseInt(limit);
      const [items, total] = await Promise.all([
        prisma.dispatchManualOverrideLog.findMany({ orderBy: { createdAt: 'desc' }, skip, take: parseInt(limit) }),
        prisma.dispatchManualOverrideLog.count()
      ]);
      return reply.send({ success: true, data: { items, total } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // No-show detection
  fastify.get('/api/v1/admin/dispatch/no-show-candidates', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const thirtyMinAgo = new Date(Date.now() - 30 * 60 * 1000);
      const candidates = await prisma.booking.findMany({
        where: { status: 'ASSIGNED', scheduledStartTime: { lt: thirtyMinAgo } },
        take: 50,
        orderBy: { scheduledStartTime: 'asc' },
        include: { workerProfile: { select: { id: true, fullName: true, phone: true } } }
      });
      return reply.send({ success: true, data: candidates.map((b: any) => ({ bookingId: b.id, bookingRef: b.bookingReference, scheduledStart: b.scheduledStartTime, worker: b.workerProfile, minutesLate: Math.floor((Date.now() - new Date(b.scheduledStartTime).getTime()) / 60000) })) });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Demand heatmap
  fastify.get('/api/v1/admin/dispatch/demand-heatmap', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { days = '7' } = request.query as any;
      const since = new Date(Date.now() - parseInt(days) * 24 * 60 * 60 * 1000);
      const bookings = await prisma.booking.findMany({ where: { createdAt: { gte: since } }, select: { serviceArea: true, scheduledStartTime: true } });
      const heatmap: Record<string, Record<number, number>> = {};
      for (const b of bookings) {
        const area = b.serviceArea || 'Unknown';
        const hour = new Date(b.scheduledStartTime || b.createdAt).getHours();
        if (!heatmap[area]) heatmap[area] = {};
        heatmap[area][hour] = (heatmap[area][hour] || 0) + 1;
      }
      return reply.send({ success: true, data: heatmap });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // TICKET AUTO-ASSIGN RULES
  // ============================================================
  fastify.get('/api/v1/admin/ticket-auto-assign-rules', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'SUPPORT')] }, async (_req: any, reply: any) => {
    try {
      const rules = await prisma.ticketAutoAssignRule.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: rules });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/ticket-auto-assign-rules', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { category, assignedToRole, assignedToUserId } = request.body;
      if (!category) return reply.status(400).send({ success: false, error: 'category is required' });
      const rule = await prisma.ticketAutoAssignRule.create({ data: { category, assignedToRole: assignedToRole || 'SUPPORT', assignedToUserId } });
      return reply.status(201).send({ success: true, data: rule });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // ADMIN CHANGELOG
  // ============================================================
  fastify.get('/api/v1/admin/changelog', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const entries = await prisma.adminChangelog.findMany({ orderBy: { publishedAt: 'desc' }, take: 20 });
      return reply.send({ success: true, data: entries });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/changelog', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { version, title, body } = request.body;
      if (!version || !title || !body) return reply.status(400).send({ success: false, error: 'version, title, body required' });
      const entry = await prisma.adminChangelog.create({ data: { version, title, body } });
      return reply.status(201).send({ success: true, data: entry });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // ONBOARDING CHECKLIST
  // ============================================================
  const DEFAULT_STEPS = ['setup_profile', 'configure_services', 'add_service_areas', 'configure_sla', 'review_pricing', 'test_booking', 'configure_notifications', 'go_live'];

  fastify.get('/api/v1/admin/onboarding-checklist', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId;
      const existing = await prisma.adminFirstRunChecklist.findMany({ where: { adminUserId } });
      const stepMap: Record<string, any> = {};
      for (const s of existing) { stepMap[s.step] = s; }
      const steps = DEFAULT_STEPS.map((step, i) => ({ step, label: step.replace(/_/g, ' ').replace(/\b\w/g, (c: string) => c.toUpperCase()), order: i + 1, completed: stepMap[step]?.completed || false, completedAt: stepMap[step]?.completedAt || null }));
      const totalDone = steps.filter(s => s.completed).length;
      return reply.send({ success: true, data: { steps, totalDone, totalSteps: DEFAULT_STEPS.length, progressPct: Math.round(totalDone / DEFAULT_STEPS.length * 100) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/onboarding-checklist/:step/complete', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { step } = request.params;
      const adminUserId = request.user?.userId;
      if (!DEFAULT_STEPS.includes(step)) return reply.status(400).send({ success: false, error: 'Unknown step' });
      const result = await prisma.adminFirstRunChecklist.upsert({ where: { adminUserId_step: { adminUserId, step } }, update: { completed: true, completedAt: new Date() }, create: { adminUserId, step, completed: true, completedAt: new Date() } });
      return reply.send({ success: true, data: result });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // ============================================================
  // ADMIN WALLET ADJUST (admin-side, with idempotency + approval)
  // ============================================================
  const ADMIN_WALLET_ADJUST_LIMIT_PAISE = 50000; // 500 INR - above needs approval

  fastify.post('/api/v1/admin/wallet/adjust', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { customerId, amountPaise, type, reason, idempotencyKey } = request.body;
      if (!customerId || !amountPaise || !type || !reason) return reply.status(400).send({ success: false, error: 'customerId, amountPaise, type, reason required' });
      if (!['CREDIT', 'DEBIT', 'PROMO_CREDIT', 'REFUND_TO_WALLET'].includes(type)) return reply.status(400).send({ success: false, error: 'Invalid type' });

      // Idempotency check
      if (idempotencyKey) {
        const existing = await prisma.customerWalletAdjustment.findFirst({ where: { idempotencyKey } });
        if (existing) return reply.send({ success: true, data: existing, idempotent: true });
      }

      const customer = await prisma.customerProfile.findUnique({ where: { id: customerId } });
      if (!customer) return reply.status(404).send({ success: false, error: 'Customer not found' });

      // Balance check for debits
      if ((type === 'DEBIT') && Number(customer.walletBalancePaise) < amountPaise) {
        return reply.status(400).send({ success: false, error: 'INSUFFICIENT_BALANCE', currentBalance: customer.walletBalancePaise });
      }

      // Approval check for large credits
      const role = request.user?.role?.toUpperCase();
      if (amountPaise > ADMIN_WALLET_ADJUST_LIMIT_PAISE && role !== 'SUPER_ADMIN') {
        return reply.status(403).send({ success: false, error: 'APPROVAL_REQUIRED', message: `Adjustments above ₹${ADMIN_WALLET_ADJUST_LIMIT_PAISE / 100} require SUPER_ADMIN approval`, limit: ADMIN_WALLET_ADJUST_LIMIT_PAISE });
      }

      const delta = type === 'DEBIT' ? -Math.abs(amountPaise) : Math.abs(amountPaise);
      const [adjustment] = await prisma.$transaction([
        prisma.customerWalletAdjustment.create({ data: { customerId, amountPaise, type, reason, createdBy: request.user?.userId, ...(idempotencyKey && { idempotencyKey }) } }),
        prisma.customerProfile.update({ where: { id: customerId }, data: { walletBalancePaise: { increment: delta } } })
      ]);

      await prisma.auditLog.create({ data: { action: `WALLET_${type}`, actorId: request.user?.userId, actorName: request.user?.name || 'Admin', entityType: 'CustomerProfile', entityId: customerId, oldValues: { walletBalancePaise: customer.walletBalancePaise }, newValues: { walletBalancePaise: Number(customer.walletBalancePaise) + delta }, reason } });

      return reply.status(201).send({ success: true, data: adjustment });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/wallet/:customerId/ledger', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE', 'SUPPORT')] }, async (request: any, reply: any) => {
    try {
      const { customerId } = request.params;
      const { page = '1', limit = '20', type } = request.query as any;
      const skip = (parseInt(page) - 1) * parseInt(limit);
      const where: any = { customerId };
      if (type) where.type = type;
      const [items, total, customer] = await Promise.all([
        prisma.customerWalletAdjustment.findMany({ where, orderBy: { createdAt: 'desc' }, skip, take: parseInt(limit) }),
        prisma.customerWalletAdjustment.count({ where }),
        prisma.customerProfile.findUnique({ where: { id: customerId }, select: { walletBalancePaise: true, fullName: true, user: { select: { phone: true } } } })
      ]);
      const customerData = customer ? { walletBalancePaise: Number(customer.walletBalancePaise), fullName: customer.fullName, phone: customer.user?.phone ?? null } : null;
      return reply.send({ success: true, data: { customer: customerData, items, total, page: parseInt(page), limit: parseInt(limit) } });
    } catch (e: any) { rethrowIfPrismaError(e); return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/wallet/ledger', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { page = '1', limit = '20', type, customerId } = request.query as any;
      const skip = (parseInt(page) - 1) * parseInt(limit);
      const where: any = {};
      if (type) where.type = type;
      if (customerId) where.customerId = customerId;
      const [items, total] = await Promise.all([
        prisma.customerWalletAdjustment.findMany({ where, orderBy: { createdAt: 'desc' }, skip, take: parseInt(limit) }),
        prisma.customerWalletAdjustment.count({ where })
      ]);
      return reply.send({ success: true, data: { items, total, page: parseInt(page), limit: parseInt(limit) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });
}
