import { FastifyInstance } from 'fastify';
import crypto from 'crypto';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';
import { getPlatformControls } from '../services/platform-control.service.js';

/** Same cash-in-hand limit that blocks a worker's new jobs. */
async function cashLimitPaise(prisma: any): Promise<bigint> {
  const limit = BigInt((await getPlatformControls(prisma)).cashInHandRiskLimitPaise ?? 500000);
  return limit > 0n ? limit : 500000n;
}

export async function registerB15AdminRoutes(fastify: FastifyInstance) {
  const prisma = (fastify as any).prisma;

  const writeAudit = async (req: any, action: string, entityType: string, entityId: string, oldValues: any, newValues: any, reason?: string) => {
    try {
      await prisma.auditLog.create({
        data: {
          action,
          actorId: req.user?.userId || 'system',
          actorName: req.user?.name || req.user?.fullName || 'Admin',
          entityType,
          entityId,
          oldValues: oldValues ?? undefined,
          newValues: newValues ?? undefined,
          reason: reason || null,
        },
      });
    } catch (_) {}
  };

  // =========================================================================
  // 1. NOTIFICATION BELL (aggregated alerts + per-user read state)
  // =========================================================================
  const buildBellAlerts = async () => {
    const alerts: any[] = [];
    const safe = async (fn: () => Promise<void>) => { try { await fn(); } catch (_) {} };

    await safe(async () => {
      const breaches = await prisma.booking.findMany({
        where: { status: { in: ['CONFIRMED', 'ASSIGNED', 'WORKER_EN_ROUTE', 'WORK_IN_PROGRESS'] }, scheduledEndTime: { lt: new Date() } },
        take: 10, orderBy: { scheduledEndTime: 'asc' },
      });
      for (const b of breaches) {
        alerts.push({ id: `BELL-SLA-${b.id}`, type: 'SLA_BREACH', severity: 'HIGH', title: `SLA Breach: ${b.bookingReference || b.id}`, message: 'Booking exceeded scheduled end time.', navSection: 'bookings', filter: { slaState: 'BREACHED' }, createdAt: b.scheduledEndTime || new Date() });
      }
    });

    await safe(async () => {
      const failed = await prisma.payment.findMany({ where: { status: 'FAILED' }, take: 10, orderBy: { createdAt: 'desc' } });
      for (const p of failed) {
        alerts.push({ id: `BELL-PMT-${p.id}`, type: 'PAYMENT_FAILED', severity: 'CRITICAL', title: `Payment Failed`, message: `Payment ${p.id} failed.`, navSection: 'payments', filter: { status: 'FAILED' }, createdAt: p.createdAt || new Date() });
      }
    });

    await safe(async () => {
      const lowRatings = await prisma.workerRating.findMany({ where: { rating: { lte: 2 } }, take: 10, orderBy: { createdAt: 'desc' } });
      for (const r of lowRatings) {
        alerts.push({ id: `BELL-RAT-${r.id}`, type: 'LOW_RATING', severity: 'MEDIUM', title: `Low Rating (${r.rating}★)`, message: `Worker ${r.workerId} received a low rating.`, navSection: 'reviews', filter: { maxRating: 2 }, createdAt: r.createdAt || new Date() });
      }
    });

    await safe(async () => {
      const overCash = await prisma.workerProfile.findMany({ where: { cashInHandPaise: { gte: await cashLimitPaise(prisma) } }, take: 10 });
      for (const w of overCash) {
        alerts.push({ id: `BELL-CASH-${w.id}`, type: 'CASH_OVER_LIMIT', severity: 'HIGH', title: `Cash Over Limit: ${w.fullName || w.id}`, message: 'Worker cash-in-hand exceeds limit.', navSection: 'cashCollection', filter: { workerId: w.id }, createdAt: new Date() });
      }
    });

    await safe(async () => {
      const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000);
      const pendingKyc = await prisma.workerKycDocument.findMany({ where: { status: 'PENDING', submittedAt: { lt: cutoff } }, take: 10 });
      for (const k of pendingKyc) {
        alerts.push({ id: `BELL-KYC-${k.id}`, type: 'KYC_PENDING_24H', severity: 'MEDIUM', title: 'KYC Pending >24h', message: `${k.documentType || 'Doc'} awaiting review.`, navSection: 'kyc', filter: { status: 'PENDING' }, createdAt: k.submittedAt || new Date() });
      }
    });

    await safe(async () => {
      const refunds = await prisma.paymentRefund.findMany({ where: { status: 'PENDING' }, take: 10 });
      for (const rf of refunds) {
        alerts.push({ id: `BELL-REF-${rf.id}`, type: 'REFUND_PENDING', severity: 'HIGH', title: 'Refund Pending Approval', message: `Refund ${rf.id} requires approval.`, navSection: 'payments', filter: { tab: 'refunds' }, createdAt: rf.createdAt || new Date() });
      }
    });

    await safe(async () => {
      const payouts = await prisma.workerPayout.findMany({ where: { status: 'PENDING' }, take: 10 });
      for (const po of payouts) {
        alerts.push({ id: `BELL-PAYOUT-${po.id}`, type: 'PAYOUT_PENDING', severity: 'MEDIUM', title: 'Payout Pending', message: `Payout ${po.id} awaiting release.`, navSection: 'payouts', filter: { status: 'PENDING' }, createdAt: po.createdAt || new Date() });
      }
    });

    return alerts;
  };

  fastify.get('/api/v1/admin/notifications/bell', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId || 'admin';
      const allAlerts = await buildBellAlerts();
      let readIds = new Set<string>();
      try {
        const reads = await prisma.adminNotificationRead.findMany({ where: { adminUserId } });
        readIds = new Set(reads.map((r: any) => r.alertId));
      } catch (_) {}
      const alerts = allAlerts.map((a) => ({ ...a, isRead: readIds.has(a.id) }));
      const unreadCount = alerts.filter((a) => !a.isRead).length;
      return reply.send({ success: true, data: { unreadCount, totalCount: alerts.length, alerts } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/notifications/bell/:alertId/read', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId || 'admin';
      const { alertId } = request.params;
      const row = await prisma.adminNotificationRead.upsert({
        where: { adminUserId_alertId: { adminUserId, alertId } },
        update: { readAt: new Date() },
        create: { adminUserId, alertId },
      });
      return reply.send({ success: true, data: row });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/notifications/bell/read-all', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const adminUserId = request.user?.userId || 'admin';
      const { alertIds } = (request.body || {}) as { alertIds?: string[] };
      const ids = alertIds && alertIds.length > 0 ? alertIds : (await buildBellAlerts()).map((a) => a.id);
      for (const alertId of ids) {
        await prisma.adminNotificationRead.upsert({
          where: { adminUserId_alertId: { adminUserId, alertId } },
          update: { readAt: new Date() },
          create: { adminUserId, alertId },
        });
      }
      return reply.send({ success: true, data: { markedCount: ids.length } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 2. SERVICE QUALITY OPS (photo/OTP requirements, checklist, proof review)
  // =========================================================================
  fastify.get('/api/v1/admin/quality-ops/configs', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const configs = await prisma.serviceQualityConfig.findMany({ orderBy: { updatedAt: 'desc' } });
      return reply.send({ success: true, data: configs });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.put('/api/v1/admin/quality-ops/configs/:serviceId', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { serviceId } = request.params;
      const { requirePrePhoto, requirePostPhoto, requireCustomerStartOtp, requireCustomerEndOtp, checklistItems, reason } = request.body || {};
      const old = await prisma.serviceQualityConfig.findUnique({ where: { serviceId } });
      const updated = await prisma.serviceQualityConfig.upsert({
        where: { serviceId },
        update: {
          ...(requirePrePhoto !== undefined && { requirePrePhoto }),
          ...(requirePostPhoto !== undefined && { requirePostPhoto }),
          ...(requireCustomerStartOtp !== undefined && { requireCustomerStartOtp }),
          ...(requireCustomerEndOtp !== undefined && { requireCustomerEndOtp }),
          ...(checklistItems !== undefined && { checklistItems }),
          updatedBy: request.user?.userId,
        },
        create: {
          serviceId,
          requirePrePhoto: requirePrePhoto ?? true,
          requirePostPhoto: requirePostPhoto ?? true,
          requireCustomerStartOtp: requireCustomerStartOtp ?? true,
          requireCustomerEndOtp: requireCustomerEndOtp ?? true,
          checklistItems: checklistItems ?? [],
          updatedBy: request.user?.userId,
        },
      });
      await writeAudit(request, 'UPDATE_SERVICE_QUALITY_CONFIG', 'ServiceQualityConfig', serviceId, old, updated, reason || 'Quality config updated');
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/quality-ops/proof-queue', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS', 'SUPPORT')] }, async (request: any, reply: any) => {
    try {
      const { status } = request.query as any;
      const where: any = {};
      if (status) where.status = status;
      const items = await prisma.bookingProofReview.findMany({ where, orderBy: { createdAt: 'desc' }, take: 50 });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/quality-ops/proof-queue/:bookingId/review', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { bookingId } = request.params;
      const { decision, reason } = request.body || {};
      if (!['APPROVED', 'REJECTED'].includes(decision)) return reply.status(400).send({ success: false, error: 'decision must be APPROVED or REJECTED' });
      if (decision === 'REJECTED' && !reason) return reply.status(400).send({ success: false, error: 'reason is required when rejecting proof' });
      const old = await prisma.bookingProofReview.findUnique({ where: { bookingId } });
      const updated = await prisma.bookingProofReview.upsert({
        where: { bookingId },
        update: { status: decision, reviewedBy: request.user?.userId, reviewedByName: request.user?.name || 'Admin', reason },
        create: { bookingId, status: decision, reviewedBy: request.user?.userId, reviewedByName: request.user?.name || 'Admin', reason },
      });
      await writeAudit(request, `PROOF_${decision}`, 'BookingProofReview', bookingId, old, updated, reason || 'Proof reviewed');
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 3. CANCELLATION & RESCHEDULE POLICY ENGINE
  // =========================================================================
  fastify.get('/api/v1/admin/cancellation-policies', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS', 'FINANCE')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.cancellationPolicy.findMany({ where: { isDeleted: false }, orderBy: { minHoursBeforeSlot: 'asc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/cancellation-policies', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { name, serviceId, minHoursBeforeSlot, maxHoursBeforeSlot, customerFeePct, workerCompPct, freeWindowMinutes, reasonCodes, effectiveFrom, reason } = request.body || {};
      if (!name) return reply.status(400).send({ success: false, error: 'name is required' });
      const created = await prisma.cancellationPolicy.create({
        data: {
          name, serviceId: serviceId || null,
          minHoursBeforeSlot: minHoursBeforeSlot ?? 0,
          maxHoursBeforeSlot: maxHoursBeforeSlot ?? null,
          customerFeePct: customerFeePct ?? 0,
          workerCompPct: workerCompPct ?? 0,
          freeWindowMinutes: freeWindowMinutes ?? 30,
          reasonCodes: reasonCodes ?? ['CUSTOMER_UNAVAILABLE', 'RESCHEDULE_NEEDED'],
          effectiveFrom: effectiveFrom ? new Date(effectiveFrom) : new Date(),
          createdBy: request.user?.userId,
        },
      });
      await writeAudit(request, 'CREATE_CANCELLATION_POLICY', 'CancellationPolicy', created.id, null, created, reason || 'Created cancellation policy (new bookings only)');
      return reply.status(201).send({ success: true, data: created });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.delete('/api/v1/admin/cancellation-policies/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.cancellationPolicy.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Policy not found' });
      const updated = await prisma.cancellationPolicy.update({ where: { id }, data: { isDeleted: true, isActive: false } });
      await writeAudit(request, 'SOFT_DELETE_CANCELLATION_POLICY', 'CancellationPolicy', id, old, updated, reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/cancellation-policies/simulate', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { bookingCreatedAt, bookingAmountPaise = 100000, hoursBeforeSlot = 1, serviceId } = request.body || {};
      const createdAt = bookingCreatedAt ? new Date(bookingCreatedAt) : new Date();
      const policies = await prisma.cancellationPolicy.findMany({ where: { isActive: true, isDeleted: false } });
      // Only policies whose effectiveFrom <= bookingCreatedAt apply to that booking!
      const eligible = policies.filter((p: any) => new Date(p.effectiveFrom) <= createdAt && (!p.serviceId || p.serviceId === serviceId));
      const matched = eligible.find((p: any) => hoursBeforeSlot >= p.minHoursBeforeSlot && (p.maxHoursBeforeSlot == null || hoursBeforeSlot <= p.maxHoursBeforeSlot)) || null;
      const feePct = matched ? Number(matched.customerFeePct) : 0;
      const compPct = matched ? Number(matched.workerCompPct) : 0;
      return reply.send({
        success: true,
        data: {
          appliesToBookingCreatedAt: createdAt,
          matchedPolicy: matched,
          customerFeePaise: Math.round(bookingAmountPaise * feePct / 100),
          workerCompensationPaise: Math.round(bookingAmountPaise * compPct / 100),
          appliesToNewBookingsOnly: true,
        },
      });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 4. SERVICE AREA OPERATIONS (surge, commission, capacity, pause, waitlist)
  // =========================================================================
  fastify.get('/api/v1/admin/service-areas-ops', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const areas = await prisma.serviceArea.findMany({ orderBy: { pincode: 'asc' } });
      return reply.send({ success: true, data: areas });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/service-areas-ops/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { isPaused, pauseReason, surgeMultiplier, commissionOverridePct, capacityPerSlot, polygonJson, reason } = request.body || {};
      if (isPaused === true && !pauseReason && !reason) return reply.status(400).send({ success: false, error: 'pauseReason is required when pausing an area' });
      const old = await prisma.serviceArea.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Service area not found' });
      const updated = await prisma.serviceArea.update({
        where: { id },
        data: {
          ...(isPaused !== undefined && { isPaused }),
          ...(pauseReason !== undefined && { pauseReason }),
          ...(surgeMultiplier !== undefined && { surgeMultiplier }),
          ...(commissionOverridePct !== undefined && { commissionOverridePct }),
          ...(capacityPerSlot !== undefined && { capacityPerSlot }),
          ...(polygonJson !== undefined && { polygonJson }),
        },
      });
      await writeAudit(request, 'UPDATE_SERVICE_AREA_OPS', 'ServiceArea', id, old, updated, reason || pauseReason || 'Area ops updated');
      return reply.send({ success: true, data: updated });
    } catch (e: any) { rethrowIfPrismaError(e); return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/service-areas-ops/check-booking-allowed', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { pincode } = request.body || {};
      if (!pincode) return reply.status(400).send({ success: false, error: 'pincode required' });
      const area = await prisma.serviceArea.findUnique({ where: { pincode } });
      if (!area) return reply.status(404).send({ success: false, error: 'AREA_NOT_SERVICEABLE' });
      if (area.isPaused || !area.isEnabled) {
        return reply.status(409).send({ success: false, error: 'AREA_PAUSED', message: area.pauseReason || 'Bookings paused in this area' });
      }
      return reply.send({ success: true, data: { allowed: true, area } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 5. PRICING TOOLS (bulk price change + margin guard + rollback token)
  // =========================================================================
  fastify.post('/api/v1/admin/pricing-tools/bulk-preview', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { name = 'Bulk Price Adjustment', adjustmentPct, serviceIds = [], minMarginPct = 15, reason } = request.body || {};
      if (adjustmentPct === undefined || !reason) return reply.status(400).send({ success: false, error: 'adjustmentPct and reason are required' });
      const services = await prisma.service.findMany({ where: serviceIds.length > 0 ? { id: { in: serviceIds } } : { isActive: true } });
      const blocked: any[] = [];
      const previewData = services.map((svc: any) => {
        const oldPaise = Number(svc.basePricePaise);
        const newPaise = Math.round(oldPaise * (1 + Number(adjustmentPct) / 100));
        const svcMinMargin = Number(svc.minMarginPct ?? minMarginPct);
        // Estimate effective margin after discount/drop: if adjustment drops price > (100 - svcMinMargin)% below base, block
        const effectiveMargin = 30 + Number(adjustmentPct); // baseline 30% margin + adjustment
        const isBlocked = effectiveMargin < svcMinMargin;
        if (isBlocked) blocked.push({ serviceId: svc.id, title: svc.title, effectiveMargin, requiredMinMargin: svcMinMargin });
        return { serviceId: svc.id, title: svc.title, oldPaise, newPaise, effectiveMargin, isBlocked };
      });
      if (blocked.length > 0) {
        return reply.status(422).send({ success: false, error: 'MARGIN_GUARD_BLOCKED', message: 'One or more services violate minimum margin guard', blocked });
      }
      const rollbackToken = 'rb_' + crypto.randomBytes(8).toString('hex');
      const batch = await prisma.pricingBulkChange.create({
        data: { name, adjustmentPct, serviceIds, previewData, rollbackToken, minMarginPct, status: 'PREVIEW', reason, createdBy: request.user?.userId },
      });
      return reply.status(201).send({ success: true, data: batch });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/pricing-tools/bulk-execute', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { rollbackToken, reason } = request.body || {};
      if (!rollbackToken) return reply.status(400).send({ success: false, error: 'rollbackToken is required' });
      const batch = await prisma.pricingBulkChange.findUnique({ where: { rollbackToken } });
      if (!batch) return reply.status(404).send({ success: false, error: 'Preview batch not found' });
      if (batch.status === 'EXECUTED') return reply.status(409).send({ success: false, error: 'Already executed' });
      const preview = (batch.previewData as any[]) || [];
      for (const row of preview) {
        await prisma.service.update({ where: { id: row.serviceId }, data: { basePricePaise: BigInt(row.newPaise) } });
      }
      const updated = await prisma.pricingBulkChange.update({ where: { id: batch.id }, data: { status: 'EXECUTED', executedAt: new Date() } });
      await writeAudit(request, 'BULK_PRICE_EXECUTE', 'PricingBulkChange', batch.id, { status: 'PREVIEW' }, { status: 'EXECUTED', count: preview.length }, reason || batch.reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/pricing-tools/services/:id/notes', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { competitorNotes, minMarginPct, reason } = request.body || {};
      const old = await prisma.service.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Service not found' });
      const updated = await prisma.service.update({
        where: { id },
        data: { ...(competitorNotes !== undefined && { competitorNotes }), ...(minMarginPct !== undefined && { minMarginPct }) },
      });
      await writeAudit(request, 'UPDATE_SERVICE_PRICING_NOTES', 'Service', id, { competitorNotes: old.competitorNotes }, { competitorNotes }, reason || 'Updated competitor notes');
      return reply.send({ success: true, data: { id: updated.id, competitorNotes: updated.competitorNotes, minMarginPct: updated.minMarginPct } });
    } catch (e: any) { rethrowIfPrismaError(e); return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 6. INVENTORY & PARTS (light)
  // =========================================================================
  fastify.get('/api/v1/admin/inventory-ops/parts', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const parts = await prisma.inventoryPart.findMany({ orderBy: { name: 'asc' } });
      return reply.send({ success: true, data: parts.map((p: any) => ({ ...p, costPricePaise: Number(p.costPricePaise || 0), sellingPricePaise: Number(p.sellingPricePaise || 0), isLowStock: (p.currentStock ?? 0) <= (p.minStockThreshold ?? 5) })) });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/inventory-ops/kit-issue', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { partId, workerId, qty, action = 'ISSUE', bookingId, chargedPaise = 0, notes } = request.body || {};
      if (!partId || !workerId || !qty) return reply.status(400).send({ success: false, error: 'partId, workerId, qty required' });
      const issue = await prisma.workerKitIssue.create({
        data: { partId, workerId, qty, action, bookingId: bookingId || null, chargedPaise: BigInt(chargedPaise), notes, issuedBy: request.user?.userId },
      });
      await writeAudit(request, `KIT_${action}`, 'WorkerKitIssue', issue.id, null, { partId, workerId, qty, chargedPaise }, notes || 'Kit stock movement');
      return reply.status(201).send({ success: true, data: { ...issue, chargedPaise: Number(issue.chargedPaise) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/inventory-ops/kit-issues', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.workerKitIssue.findMany({ orderBy: { createdAt: 'desc' }, take: 50 });
      return reply.send({ success: true, data: items.map((i: any) => ({ ...i, chargedPaise: Number(i.chargedPaise || 0) })) });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 7. VENDOR / PARTNER PAYMENTS (light)
  // =========================================================================
  fastify.get('/api/v1/admin/vendors', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.vendorPartner.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/vendors', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { name, category, phone, email, gstin, notes } = request.body || {};
      if (!name) return reply.status(400).send({ success: false, error: 'name is required' });
      const v = await prisma.vendorPartner.create({ data: { name, category: category || 'SUPPLIER', phone, email, gstin, notes } });
      return reply.status(201).send({ success: true, data: v });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/vendors/bills', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (_req: any, reply: any) => {
    try {
      const bills = await prisma.vendorBill.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: bills.map((b: any) => ({ ...b, amountPaise: Number(b.amountPaise) })) });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/vendors/bills', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { vendorId, billNumber, amountPaise, dueDate, notes } = request.body || {};
      if (!vendorId || !billNumber || !amountPaise) return reply.status(400).send({ success: false, error: 'vendorId, billNumber, amountPaise required' });
      const b = await prisma.vendorBill.create({ data: { vendorId, billNumber, amountPaise: BigInt(amountPaise), dueDate: dueDate ? new Date(dueDate) : null, notes, createdBy: request.user?.userId } });
      return reply.status(201).send({ success: true, data: { ...b, amountPaise: Number(b.amountPaise) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/vendors/bills/:id/pay', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      const old = await prisma.vendorBill.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Bill not found' });
      const updated = await prisma.vendorBill.update({ where: { id }, data: { status: 'PAID', paidAt: new Date() } });
      await writeAudit(request, 'VENDOR_BILL_PAID', 'VendorBill', id, old, { status: 'PAID' }, reason || 'Vendor bill marked paid');
      return reply.send({ success: true, data: { ...updated, amountPaise: Number(updated.amountPaise) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 8. EXPENSE & MARKETING TRACKER (light)
  // =========================================================================
  fastify.get('/api/v1/admin/marketing-expenses', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.marketingExpense.findMany({ orderBy: { createdAt: 'desc' } });
      const rows = items.map((m: any) => {
        const spend = Number(m.spendPaise || 0);
        const bookings = m.bookingsAttributed || 0;
        return { ...m, spendPaise: spend, costPerBookingPaise: bookings > 0 ? Math.round(spend / bookings) : 0 };
      });
      return reply.send({ success: true, data: rows });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/marketing-expenses', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'FINANCE')] }, async (request: any, reply: any) => {
    try {
      const { channel, campaignName, spendPaise, bookingsAttributed = 0, notes } = request.body || {};
      if (!channel || !campaignName || spendPaise === undefined) return reply.status(400).send({ success: false, error: 'channel, campaignName, spendPaise required' });
      const created = await prisma.marketingExpense.create({ data: { channel, campaignName, spendPaise: BigInt(spendPaise), bookingsAttributed, notes, createdBy: request.user?.userId } });
      return reply.status(201).send({ success: true, data: { ...created, spendPaise: Number(created.spendPaise) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 9. B2B / BULK ACCOUNTS (light)
  // =========================================================================
  fastify.get('/api/v1/admin/b2b-accounts', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.b2bAccount.findMany({ where: { isDeleted: false }, orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/b2b-accounts', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { companyName, accountType = 'CORPORATE', contactName, contactPhone, contactEmail, recurringSchedule, consolidatedInvoice = true, notes } = request.body || {};
      if (!companyName || !contactName || !contactPhone) return reply.status(400).send({ success: false, error: 'companyName, contactName, contactPhone required' });
      const acct = await prisma.b2bAccount.create({ data: { companyName, accountType, contactName, contactPhone, contactEmail, recurringSchedule, consolidatedInvoice, notes } });
      await writeAudit(request, 'CREATE_B2B_ACCOUNT', 'B2bAccount', acct.id, null, acct, 'B2B account created');
      return reply.status(201).send({ success: true, data: acct });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.delete('/api/v1/admin/b2b-accounts/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const old = await prisma.b2bAccount.findUnique({ where: { id } });
      if (!old) return reply.status(404).send({ success: false, error: 'Account not found' });
      const updated = await prisma.b2bAccount.update({ where: { id }, data: { isDeleted: true, status: 'ARCHIVED' } });
      await writeAudit(request, 'SOFT_DELETE_B2B_ACCOUNT', 'B2bAccount', id, old, updated, reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 10. LIVE OPS WALL (read-only)
  // =========================================================================
  fastify.get('/api/v1/admin/live-ops-wall', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const todayStart = new Date(); todayStart.setHours(0, 0, 0, 0);
      const bookings = await prisma.booking.findMany({ where: { createdAt: { gte: todayStart } }, select: { id: true, status: true, createdAt: true, scheduledEndTime: true } });
      const byStatus: Record<string, number> = {};
      let unassignedCount = 0;
      let oldestUnassignedMinutes = 0;
      let slaBreachCount = 0;
      const now = Date.now();
      for (const b of bookings) {
        byStatus[b.status] = (byStatus[b.status] || 0) + 1;
        if (b.status === 'PENDING' || b.status === 'CONFIRMED') {
          unassignedCount++;
          const mins = Math.floor((now - new Date(b.createdAt).getTime()) / 60000);
          if (mins > oldestUnassignedMinutes) oldestUnassignedMinutes = mins;
        }
        if (b.scheduledEndTime && new Date(b.scheduledEndTime).getTime() < now && !['COMPLETED', 'CANCELLED'].includes(b.status)) {
          slaBreachCount++;
        }
      }
      let workersOnline = 0;
      let cashAlertCount = 0;
      try {
        workersOnline = await prisma.workerProfile.count({ where: { isOnline: true } });
        cashAlertCount = await prisma.workerProfile.count({ where: { cashInHandPaise: { gte: await cashLimitPaise(prisma) } } });
      } catch (_) {}
      return reply.send({
        success: true,
        data: {
          todayTotal: bookings.length,
          byStatus,
          unassignedCount,
          oldestUnassignedMinutes,
          workersOnline,
          slaBreachCount,
          cashAlertCount,
          refreshedAt: new Date().toISOString(),
        },
      });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // 11. AUDIT & SAFETY EXTRAS (heatmap, suspicious activity alerts)
  // =========================================================================
  fastify.get('/api/v1/admin/audit-safety/heatmap', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (_req: any, reply: any) => {
    try {
      const since = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000);
      const logs = await prisma.auditLog.findMany({ where: { createdAt: { gte: since } }, select: { actorName: true, createdAt: true } });
      const heatmap: Record<string, Record<number, number>> = {};
      for (const l of logs) {
        const actor = l.actorName || 'Unknown';
        const hr = new Date(l.createdAt).getHours();
        if (!heatmap[actor]) heatmap[actor] = {};
        heatmap[actor][hr] = (heatmap[actor][hr] || 0) + 1;
      }
      return reply.send({ success: true, data: heatmap });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/audit-safety/suspicious-alerts', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.suspiciousActivityAlert.findMany({ orderBy: { createdAt: 'desc' }, take: 50 });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/audit-safety/suspicious-alerts/scan', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (_req: any, reply: any) => {
    try {
      const oneHourAgo = new Date(Date.now() - 60 * 60 * 1000);
      const fired: any[] = [];
      try {
        const exports = await prisma.dataExportLog.findMany({ where: { createdAt: { gte: oneHourAgo } } });
        const byActor: Record<string, number> = {};
        for (const e of exports) { byActor[e.actorId || 'unknown'] = (byActor[e.actorId || 'unknown'] || 0) + 1; }
        for (const [actorId, count] of Object.entries(byActor)) {
          if (count >= 5) {
            const alert = await prisma.suspiciousActivityAlert.create({
              data: { actorId, alertType: 'EXCESSIVE_EXPORTS', severity: 'HIGH', details: { countLastHour: count } },
            });
            fired.push(alert);
          }
        }
      } catch (_) {}
      try {
        const pii = await prisma.piiRevealLog.findMany({ where: { createdAt: { gte: oneHourAgo } } });
        const byActor: Record<string, number> = {};
        for (const p of pii) { byActor[p.actorId || 'unknown'] = (byActor[p.actorId || 'unknown'] || 0) + 1; }
        for (const [actorId, count] of Object.entries(byActor)) {
          if (count >= 10) {
            const alert = await prisma.suspiciousActivityAlert.create({
              data: { actorId, alertType: 'EXCESSIVE_PII_REVEALS', severity: 'CRITICAL', details: { countLastHour: count } },
            });
            fired.push(alert);
          }
        }
      } catch (_) {}
      return reply.send({ success: true, data: { scanned: true, firedCount: fired.length, fired } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/audit-safety/suspicious-alerts/:id/resolve', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { resolutionNotes } = request.body || {};
      if (!resolutionNotes) return reply.status(400).send({ success: false, error: 'resolutionNotes required' });
      const updated = await prisma.suspiciousActivityAlert.update({
        where: { id },
        data: { status: 'RESOLVED', resolvedBy: request.user?.userId, resolutionNotes, resolvedAt: new Date() },
      });
      await writeAudit(request, 'RESOLVE_SUSPICIOUS_ALERT', 'SuspiciousActivityAlert', id, { status: 'OPEN' }, { status: 'RESOLVED' }, resolutionNotes);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });
}
