import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';

export async function enforceBookingRules(
  prisma: any,
  opts: { appId?: string; scheduledStartTime?: Date | string; subtotalRupees?: number }
): Promise<{ allowed: boolean; code?: string; message?: string }> {
  try {
    const appId = opts.appId || 'CUSTOMER_APP';
    const rows: any[] = await prisma.$queryRaw`
      SELECT * FROM booking_rule WHERE app_id=${appId} AND is_active=true LIMIT 1
    `;
    const rule = rows?.[0];
    if (!rule) return { allowed: true };

    const minOrder = Number(rule.min_order_value ?? 0);
    if (opts.subtotalRupees !== undefined && minOrder > 0 && opts.subtotalRupees < minOrder) {
      return { allowed: false, code: 'MIN_ORDER_NOT_MET', message: `Minimum order value is Rs ${minOrder}` };
    }
    if (opts.scheduledStartTime) {
      const start = new Date(opts.scheduledStartTime);
      const now = new Date();
      const leadMins = Number(rule.lead_time_minutes ?? 0);
      if (leadMins > 0 && start.getTime() - now.getTime() < leadMins * 60000) {
        return { allowed: false, code: 'LEAD_TIME_NOT_MET', message: `Bookings require at least ${leadMins} minutes lead time` };
      }
      const maxDays = Number(rule.max_advance_days ?? 30);
      if (maxDays > 0 && start.getTime() - now.getTime() > maxDays * 86400000) {
        return { allowed: false, code: 'MAX_ADVANCE_EXCEEDED', message: `Cannot book more than ${maxDays} days in advance` };
      }
    }
    return { allowed: true };
  } catch (_) {
    return { allowed: true };
  }
}

export async function enforcePaymentRules(
  prisma: any,
  opts: { appId?: string; areaId?: string; paymentMethod: string; amountRupees: number }
): Promise<{ allowed: boolean; code?: string; message?: string }> {
  try {
    const appId = opts.appId || 'CUSTOMER_APP';
    const rows: any[] = await prisma.$queryRaw`
      SELECT * FROM payment_rule WHERE app_id=${appId} AND is_active=true ORDER BY area_id NULLS LAST LIMIT 1
    `;
    const rule = rows?.[0];
    if (!rule) return { allowed: true };

    const methods: string[] = Array.isArray(rule.enabled_methods) ? rule.enabled_methods : ['COD', 'UPI', 'CARD'];
    const method = (opts.paymentMethod || '').toUpperCase();
    if (method && !methods.map((m) => m.toUpperCase()).includes(method)) {
      return { allowed: false, code: 'PAYMENT_METHOD_DISABLED', message: `Payment method ${method} is disabled` };
    }
    if (method === 'COD') {
      const codMin = Number(rule.cod_min_amount ?? 0);
      const codMax = Number(rule.cod_max_amount ?? 100000);
      if (opts.amountRupees < codMin || opts.amountRupees > codMax) {
        return { allowed: false, code: 'COD_LIMIT_EXCEEDED', message: `COD allowed between Rs ${codMin} and Rs ${codMax}` };
      }
    }
    return { allowed: true };
  } catch (_) {
    return { allowed: true };
  }
}

export async function getActiveJobOfferPolicy(prisma: any): Promise<{
  offerExpirySeconds: number;
  offerMode: string;
  maxConcurrentJobs: number;
  rejectionPenaltyPoints: number;
  reasonCatalog: string[];
}> {
  try {
    const rows: any[] = await prisma.$queryRaw`SELECT * FROM job_offer_config WHERE id='default' LIMIT 1`;
    const r = rows?.[0];
    if (r) {
      return {
        offerExpirySeconds: Number(r.offer_expiry_seconds ?? 90),
        offerMode: String(r.offer_mode ?? 'SEQUENTIAL'),
        maxConcurrentJobs: Number(r.max_concurrent_jobs ?? 2),
        rejectionPenaltyPoints: Number(r.rejection_penalty_points ?? 1),
        reasonCatalog: Array.isArray(r.reason_catalog) ? r.reason_catalog : ['Too far', 'Already busy', 'Wrong service'],
      };
    }
  } catch (_) {}
  return {
    offerExpirySeconds: 90,
    offerMode: 'SEQUENTIAL',
    maxConcurrentJobs: 2,
    rejectionPenaltyPoints: 1,
    reasonCatalog: ['Too far', 'Already busy', 'Wrong service'],
  };
}

export async function registerB17AppControlExtendedRoutes(fastify: FastifyInstance) {
  const prisma = (fastify as any).prisma;

  const audit = async (req: any, action: string, entityType: string, entityId: string, oldV: any, newV: any, reason?: string) => {
    try {
      await prisma.auditLog.create({
        data: {
          action,
          actorId: req.user?.userId || 'system',
          actorName: req.user?.name || req.user?.fullName || 'Admin',
          entityType,
          entityId,
          oldValues: oldV ?? undefined,
          newValues: newV ?? undefined,
          reason: reason || null,
        }
      });
    } catch (_) {}
  };

  // ── 1. PAYMENT RULES ─────────────────────────────────────────────────────
  fastify.get('/api/v1/admin/payment-rules', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM payment_rule WHERE is_active = true ORDER BY created_at DESC`;
    return reply.send({ success: true, data: rows });
  });

  fastify.put('/api/v1/admin/payment-rules', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { appId = 'CUSTOMER_APP', areaId, enabledMethods, codMinAmount, codMaxAmount,
      advancePct, tipOptions, feeLabel, paymentRetryMax, payAfterServiceEnabled, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const aId = areaId ?? null;
    const old: any = await prisma.$queryRaw`
      SELECT * FROM payment_rule WHERE app_id=${appId} AND (area_id=${aId} OR (area_id IS NULL AND ${aId}::text IS NULL)) LIMIT 1
    `;
    const result = await prisma.$executeRaw`
      INSERT INTO payment_rule (id, app_id, area_id, enabled_methods, cod_min_amount, cod_max_amount, advance_pct, tip_options, fee_label, payment_retry_max, pay_after_service_enabled, effective_from, created_by, updated_at)
      VALUES (gen_random_uuid()::text, ${appId}, ${aId}, ${enabledMethods ?? ['COD','UPI','CARD']}, ${codMinAmount ?? 0}, ${codMaxAmount ?? 100000}, ${advancePct ?? 0}, ${tipOptions ?? [0,10,20,50]}, ${feeLabel ?? 'Platform Fee'}, ${paymentRetryMax ?? 3}, ${payAfterServiceEnabled ?? false}, NOW(), ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (app_id, area_id) DO UPDATE SET enabled_methods=${enabledMethods ?? ['COD','UPI','CARD']}, cod_min_amount=${codMinAmount ?? 0}, cod_max_amount=${codMaxAmount ?? 100000}, advance_pct=${advancePct ?? 0}, tip_options=${tipOptions ?? [0,10,20,50]}, fee_label=${feeLabel ?? 'Platform Fee'}, payment_retry_max=${paymentRetryMax ?? 3}, pay_after_service_enabled=${payAfterServiceEnabled ?? false}, effective_from=NOW(), created_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_PAYMENT_RULE', 'payment_rule', appId, old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true, data: { affected: result } });
  });

  fastify.get('/api/v1/public/payment-rules/:appId', async (req: any, reply) => {
    const rows = await prisma.$queryRaw`
      SELECT * FROM payment_rule WHERE app_id=${req.params.appId} AND is_active=true ORDER BY area_id NULLS FIRST
    `;
    reply.header('Cache-Control', 'public, max-age=300');
    reply.header('ETag', `"pr-${req.params.appId}"`);
    return reply.send({ success: true, data: rows });
  });

  // ── 2. BOOKING RULES ─────────────────────────────────────────────────────
  fastify.get('/api/v1/admin/booking-rules', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM booking_rule WHERE is_active = true ORDER BY app_id`;
    return reply.send({ success: true, data: rows });
  });

  fastify.put('/api/v1/admin/booking-rules', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { appId = 'CUSTOMER_APP', leadTimeMinutes, sameDayCutoffTime, maxAdvanceDays,
      maxBookingsPerCustomerPerDay, minOrderValue, slotLengthMinutes, slotVisibilityHours,
      serviceabilityMessage, rescheduleMax, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM booking_rule WHERE app_id=${appId} LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO booking_rule (id, app_id, lead_time_minutes, same_day_cutoff_time, max_advance_days, max_bookings_per_customer_per_day, min_order_value, slot_length_minutes, slot_visibility_hours, serviceability_message, reschedule_max, effective_from, created_by, updated_at)
      VALUES (gen_random_uuid()::text, ${appId}, ${leadTimeMinutes ?? 60}, ${sameDayCutoffTime ?? '14:00'}, ${maxAdvanceDays ?? 30}, ${maxBookingsPerCustomerPerDay ?? 3}, ${minOrderValue ?? 0}, ${slotLengthMinutes ?? 60}, ${slotVisibilityHours ?? 24}, ${serviceabilityMessage ?? 'Sorry, we do not serve this area yet.'}, ${rescheduleMax ?? 2}, NOW(), ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (app_id) DO UPDATE SET lead_time_minutes=${leadTimeMinutes ?? 60}, same_day_cutoff_time=${sameDayCutoffTime ?? '14:00'}, max_advance_days=${maxAdvanceDays ?? 30}, max_bookings_per_customer_per_day=${maxBookingsPerCustomerPerDay ?? 3}, min_order_value=${minOrderValue ?? 0}, slot_length_minutes=${slotLengthMinutes ?? 60}, slot_visibility_hours=${slotVisibilityHours ?? 24}, serviceability_message=${serviceabilityMessage ?? 'Sorry, we do not serve this area yet.'}, reschedule_max=${rescheduleMax ?? 2}, effective_from=NOW(), created_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_BOOKING_RULE', 'booking_rule', appId, old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true, data: { appId } });
  });

  fastify.get('/api/v1/public/booking-rules/:appId', async (req: any, reply) => {
    const rows: any = await prisma.$queryRaw`SELECT * FROM booking_rule WHERE app_id=${req.params.appId} AND is_active=true LIMIT 1`;
    reply.header('Cache-Control', 'public, max-age=300');
    reply.header('ETag', `"br-${req.params.appId}"`);
    return reply.send({ success: true, data: rows?.[0] ?? {} });
  });

  // ── 3. FEATURE FLAGS WITH ROLLOUT ────────────────────────────────────────
  fastify.get('/api/v1/admin/feature-flag-rollouts', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM feature_flag_rollout ORDER BY flag_key`;
    return reply.send({ success: true, data: rows });
  });

  fastify.put('/api/v1/admin/feature-flag-rollouts/:flagKey', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { flagKey } = req.params;
    const { appId = 'CUSTOMER_APP', rolloutPct, minAppVersion, maxAppVersion, targetAreas,
      targetCohorts, killSwitchVersions, scheduledOnAt, scheduledOffAt, isEnabled, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM feature_flag_rollout WHERE flag_key=${flagKey} AND app_id=${appId} LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO feature_flag_rollout (id, flag_key, app_id, rollout_pct, min_app_version, max_app_version, target_areas, target_cohorts, kill_switch_versions, scheduled_on_at, scheduled_off_at, is_enabled, reason, created_by, updated_at)
      VALUES (gen_random_uuid()::text, ${flagKey}, ${appId}, ${rolloutPct ?? 0}, ${minAppVersion ?? null}, ${maxAppVersion ?? null}, ${targetAreas ?? []}, ${targetCohorts ?? []}, ${killSwitchVersions ?? []}, ${scheduledOnAt ?? null}, ${scheduledOffAt ?? null}, ${isEnabled ?? false}, ${reason}, ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (flag_key, app_id) DO UPDATE SET rollout_pct=${rolloutPct ?? 0}, min_app_version=${minAppVersion ?? null}, max_app_version=${maxAppVersion ?? null}, target_areas=${targetAreas ?? []}, target_cohorts=${targetCohorts ?? []}, kill_switch_versions=${killSwitchVersions ?? []}, scheduled_on_at=${scheduledOnAt ?? null}, scheduled_off_at=${scheduledOffAt ?? null}, is_enabled=${isEnabled ?? false}, reason=${reason}, created_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_FLAG_ROLLOUT', 'feature_flag_rollout', `${flagKey}:${appId}`, old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true, data: { flagKey, appId } });
  });

  fastify.get('/api/v1/public/feature-flags/evaluate', async (req: any, reply) => {
    const { appId = 'CUSTOMER_APP', userId, appVersion, area, cohort } = req.query as any;
    const rows = await prisma.$queryRaw`
      SELECT * FROM feature_flag_rollout WHERE app_id=${appId} AND is_enabled=true
    `;
    const now = new Date();
    const result: Record<string, boolean> = {};
    for (const r of (rows as any[]) || []) {
      let enabled = true;
      if (r.scheduled_on_at && now < new Date(r.scheduled_on_at)) enabled = false;
      if (r.scheduled_off_at && now > new Date(r.scheduled_off_at)) enabled = false;
      if (appVersion && r.kill_switch_versions?.includes(appVersion)) enabled = false;
      if (r.target_areas?.length > 0 && (!area || !r.target_areas.includes(area))) enabled = false;
      if (r.target_cohorts?.length > 0 && (!cohort || !r.target_cohorts.includes(cohort))) enabled = false;
      const pct = Number(r.rollout_pct ?? 100);
      if (enabled && userId && pct < 100) {
        let h = 0;
        const s = `${userId}:${r.flag_key}`;
        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 100;
        enabled = h < pct;
      }
      result[r.flag_key] = enabled;
    }
    reply.header('Cache-Control', 'private, max-age=60');
    return reply.send({ success: true, data: result });
  });

  // ── 4. TRUST DISPLAY RULES ───────────────────────────────────────────────
  fastify.get('/api/v1/admin/trust-display-rules', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM trust_display_rule WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? null });
  });

  fastify.put('/api/v1/admin/trust-display-rules', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { showPhoto, showRating, showJobCount, showBadges, showKycVerified,
      minRatingToDisplay, minJobsToShowCount, badgeRules, reviewDisplayRules, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM trust_display_rule WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO trust_display_rule (id, show_photo, show_rating, show_job_count, show_badges, show_kyc_verified, min_rating_to_display, min_jobs_to_show_count, badge_rules, review_display_rules, updated_at)
      VALUES ('default', ${showPhoto ?? true}, ${showRating ?? true}, ${showJobCount ?? true}, ${showBadges ?? true}, ${showKycVerified ?? true}, ${minRatingToDisplay ?? 3.0}, ${minJobsToShowCount ?? 5}, ${JSON.stringify(badgeRules ?? {})}, ${JSON.stringify(reviewDisplayRules ?? {})}, NOW())
      ON CONFLICT (id) DO UPDATE SET show_photo=${showPhoto ?? true}, show_rating=${showRating ?? true}, show_job_count=${showJobCount ?? true}, show_badges=${showBadges ?? true}, show_kyc_verified=${showKycVerified ?? true}, min_rating_to_display=${minRatingToDisplay ?? 3.0}, min_jobs_to_show_count=${minJobsToShowCount ?? 5}, badge_rules=${JSON.stringify(badgeRules ?? {})}, review_display_rules=${JSON.stringify(reviewDisplayRules ?? {})}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_TRUST_DISPLAY', 'trust_display_rule', 'default', old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/public/trust-display-rules', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM trust_display_rule WHERE id='default' LIMIT 1`;
    reply.header('Cache-Control', 'public, max-age=300');
    return reply.send({ success: true, data: row?.[0] ?? { show_photo: true, show_rating: true, show_job_count: true, show_badges: true, show_kyc_verified: true, min_rating_to_display: 3.0 } });
  });

  // ── 5. JOB OFFER ENGINE ──────────────────────────────────────────────────
  fastify.get('/api/v1/admin/job-offer-config', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM job_offer_config WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? {} });
  });

  fastify.put('/api/v1/admin/job-offer-config', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { offerExpirySeconds, offerMode, maxConcurrentJobs, rejectionPenaltyPoints,
      tierVisibility, reasonCatalog, sequentialWaitSeconds, broadcastRadiusKm, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM job_offer_config WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO job_offer_config (id, offer_expiry_seconds, offer_mode, max_concurrent_jobs, rejection_penalty_points, tier_visibility, reason_catalog, sequential_wait_seconds, broadcast_radius_km, updated_at)
      VALUES ('default', ${offerExpirySeconds ?? 90}, ${offerMode ?? 'SEQUENTIAL'}, ${maxConcurrentJobs ?? 2}, ${rejectionPenaltyPoints ?? 1}, ${JSON.stringify(tierVisibility ?? {})}, ${reasonCatalog ?? ['Too far','Already busy','Wrong service']}, ${sequentialWaitSeconds ?? 30}, ${broadcastRadiusKm ?? 5.0}, NOW())
      ON CONFLICT (id) DO UPDATE SET offer_expiry_seconds=${offerExpirySeconds ?? 90}, offer_mode=${offerMode ?? 'SEQUENTIAL'}, max_concurrent_jobs=${maxConcurrentJobs ?? 2}, rejection_penalty_points=${rejectionPenaltyPoints ?? 1}, tier_visibility=${JSON.stringify(tierVisibility ?? {})}, reason_catalog=${reasonCatalog ?? ['Too far','Already busy','Wrong service']}, sequential_wait_seconds=${sequentialWaitSeconds ?? 30}, broadcast_radius_km=${broadcastRadiusKm ?? 5.0}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_JOB_OFFER_CONFIG', 'job_offer_config', 'default', old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/public/job-offer-config', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT offer_expiry_seconds, offer_mode, max_concurrent_jobs, rejection_penalty_points, tier_visibility, reason_catalog, sequential_wait_seconds, broadcast_radius_km FROM job_offer_config WHERE id='default' LIMIT 1`;
    reply.header('Cache-Control', 'public, max-age=120');
    return reply.send({ success: true, data: row?.[0] ?? { offer_expiry_seconds: 90, offer_mode: 'SEQUENTIAL', max_concurrent_jobs: 2 } });
  });

  // ── 6. EARNINGS / WITHDRAWALS ────────────────────────────────────────────
  fastify.get('/api/v1/admin/payout-schedule-config', {
    preHandler: [requireAuth, requirePermission('payouts:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM payout_schedule_config WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? {} });
  });

  fastify.put('/api/v1/admin/payout-schedule-config', {
    preHandler: [requireAuth, requirePermission('payouts:edit')]
  }, async (req: any, reply) => {
    const { schedule, minPayout, bankChangeCoolingDays, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM payout_schedule_config WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO payout_schedule_config (id, schedule, min_payout, bank_change_cooling_days, updated_at)
      VALUES ('default', ${schedule ?? 'WEEKLY'}, ${minPayout ?? 100}, ${bankChangeCoolingDays ?? 7}, NOW())
      ON CONFLICT (id) DO UPDATE SET schedule=${schedule ?? 'WEEKLY'}, min_payout=${minPayout ?? 100}, bank_change_cooling_days=${bankChangeCoolingDays ?? 7}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_PAYOUT_CONFIG', 'payout_schedule_config', 'default', old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/admin/withdrawals', {
    preHandler: [requireAuth, requirePermission('payouts:view')]
  }, async (req: any, reply) => {
    const { status, page = '1', limit = '20' } = req.query as any;
    const lim = parseInt(limit);
    const off = (parseInt(page) - 1) * lim;
    const rows = status
      ? await prisma.$queryRaw`SELECT * FROM withdrawal_request WHERE status=${status} ORDER BY created_at DESC LIMIT ${lim} OFFSET ${off}`
      : await prisma.$queryRaw`SELECT * FROM withdrawal_request ORDER BY created_at DESC LIMIT ${lim} OFFSET ${off}`;
    const cnt: any = status
      ? await prisma.$queryRaw`SELECT COUNT(*) FROM withdrawal_request WHERE status=${status}`
      : await prisma.$queryRaw`SELECT COUNT(*) FROM withdrawal_request`;
    return reply.send({ success: true, data: rows, total: Number(cnt?.[0]?.count ?? 0) });
  });

  fastify.post('/api/v1/admin/withdrawals/:id/review', {
    preHandler: [requireAuth, requirePermission('payouts:approve')]
  }, async (req: any, reply) => {
    const { action, note, reason, idempotencyKey } = req.body as any;
    const idemKey = idempotencyKey || req.headers?.['x-idempotency-key'];
    if (!['APPROVE','REJECT','HOLD'].includes(action)) return reply.status(400).send({ success: false, message: 'invalid action' });
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM withdrawal_request WHERE id=${req.params.id} LIMIT 1`;
    if (!old?.[0]) return reply.status(404).send({ success: false, message: 'not found' });
    const statusMap: any = { APPROVE: 'APPROVED', REJECT: 'REJECTED', HOLD: 'ON_HOLD' };
    const targetStatus = statusMap[action];
    if (old[0].status && old[0].status !== 'PENDING') {
      if (old[0].status === targetStatus || (idemKey && old[0].idempotency_key === idemKey)) {
        return reply.send({ success: true, idempotent: true, data: old[0] });
      }
      return reply.status(409).send({ success: false, message: `Withdrawal already ${old[0].status}` });
    }
    await prisma.$executeRaw`
      UPDATE withdrawal_request SET status=${targetStatus}, reviewed_by=${req.user?.name || 'Admin'}, review_note=${note ?? ''}, reviewed_at=NOW(), updated_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, `WITHDRAWAL_${action}`, 'withdrawal_request', req.params.id, old[0], { status: targetStatus, idempotencyKey: idemKey }, reason);
    return reply.send({ success: true, idempotent: false, data: { id: req.params.id, status: targetStatus } });
  });

  fastify.get('/api/v1/admin/bank-change-requests', {
    preHandler: [requireAuth, requirePermission('payouts:view')]
  }, async (_req: any, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM bank_change_request ORDER BY created_at DESC LIMIT 50`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/bank-change-requests/:id/review', {
    preHandler: [requireAuth, requirePermission('payouts:approve')]
  }, async (req: any, reply) => {
    const { action, note, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM bank_change_request WHERE id=${req.params.id} LIMIT 1`;
    if (!old?.[0]) return reply.status(404).send({ success: false, message: 'not found' });
    const cfg: any = await prisma.$queryRaw`SELECT * FROM payout_schedule_config WHERE id='default' LIMIT 1`;
    const coolingDays = cfg?.[0]?.bank_change_cooling_days ?? 7;
    const coolingExpires = new Date(Date.now() + coolingDays * 86400000);
    const status = action === 'APPROVE' ? 'APPROVED' : 'REJECTED';
    const exp = action === 'APPROVE' ? coolingExpires : null;
    await prisma.$executeRaw`
      UPDATE bank_change_request SET status=${status}, reviewed_by=${req.user?.name || 'Admin'}, review_note=${note ?? ''}, reviewed_at=NOW(), cooling_expires_at=${exp}, updated_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, `BANK_CHANGE_${action}`, 'bank_change_request', req.params.id, old[0], { status }, reason);
    return reply.send({ success: true, data: { coolingExpiresAt: exp } });
  });

  // ── 7. WORKER SAFETY ─────────────────────────────────────────────────────
  fastify.get('/api/v1/admin/worker-safety-config', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM worker_safety_config WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? {} });
  });

  fastify.put('/api/v1/admin/worker-safety-config', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { geofenceCheckinRadiusMeters, selfieCheckinRequired, mockLocationBlock, sosNumbers, sosMessage, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM worker_safety_config WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO worker_safety_config (id, geofence_checkin_radius_meters, selfie_checkin_required, mock_location_block, sos_numbers, sos_message, updated_at)
      VALUES ('default', ${geofenceCheckinRadiusMeters ?? 300}, ${selfieCheckinRequired ?? false}, ${mockLocationBlock ?? true}, ${sosNumbers ?? ['112']}, ${sosMessage ?? 'SOS: Worker needs help'}, NOW())
      ON CONFLICT (id) DO UPDATE SET geofence_checkin_radius_meters=${geofenceCheckinRadiusMeters ?? 300}, selfie_checkin_required=${selfieCheckinRequired ?? false}, mock_location_block=${mockLocationBlock ?? true}, sos_numbers=${sosNumbers ?? ['112']}, sos_message=${sosMessage ?? 'SOS: Worker needs help'}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_WORKER_SAFETY', 'worker_safety_config', 'default', old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/public/worker-safety-config', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT geofence_checkin_radius_meters, selfie_checkin_required, mock_location_block, sos_numbers, sos_message FROM worker_safety_config WHERE id='default' LIMIT 1`;
    reply.header('Cache-Control', 'public, max-age=120');
    return reply.send({ success: true, data: row?.[0] ?? { geofence_checkin_radius_meters: 300, selfie_checkin_required: false, mock_location_block: true, sos_numbers: ['112'] } });
  });

  fastify.get('/api/v1/admin/mock-location-flags', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM worker_mock_location_flag WHERE resolved=false ORDER BY detected_at DESC LIMIT 50`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/mock-location-flags/:id/resolve', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    await prisma.$executeRaw`
      UPDATE worker_mock_location_flag SET resolved=true, resolved_by=${req.user?.name || 'Admin'}, resolved_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, 'RESOLVE_MOCK_FLAG', 'worker_mock_location_flag', req.params.id, null, { resolved: true });
    return reply.send({ success: true });
  });

  // ── 8. WORKER CONTENT ────────────────────────────────────────────────────
  fastify.get('/api/v1/admin/worker-announcements', {
    preHandler: [requireAuth, requirePermission('content:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM worker_announcement ORDER BY created_at DESC LIMIT 50`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/worker-announcements', {
    preHandler: [requireAuth, requirePermission('content:edit')]
  }, async (req: any, reply) => {
    const { title, body, targetTiers, targetAreas, expiresAt } = req.body as any;
    if (!title || !body) return reply.status(400).send({ success: false, message: 'title and body required' });
    const id: any = await prisma.$queryRaw`
      INSERT INTO worker_announcement (id, title, body, target_tiers, target_areas, expires_at, published_at, created_by)
      VALUES (gen_random_uuid()::text, ${title}, ${body}, ${targetTiers ?? []}, ${targetAreas ?? []}, ${expiresAt ?? null}, NOW(), ${req.user?.name || 'Admin'}) RETURNING id
    `;
    await audit(req, 'CREATE_WORKER_ANNOUNCEMENT', 'worker_announcement', id?.[0]?.id ?? 'new', null, req.body);
    return reply.status(201).send({ success: true, data: { id: id?.[0]?.id } });
  });

  fastify.patch('/api/v1/admin/worker-announcements/:id', {
    preHandler: [requireAuth, requirePermission('content:edit')]
  }, async (req: any, reply) => {
    const { isActive } = req.body as any;
    await prisma.$executeRaw`UPDATE worker_announcement SET is_active=${isActive}, updated_at=NOW() WHERE id=${req.params.id}`;
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/admin/worker-training-videos', {
    preHandler: [requireAuth, requirePermission('content:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM worker_training_video WHERE is_active=true ORDER BY sort_order`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/worker-training-videos', {
    preHandler: [requireAuth, requirePermission('content:edit')]
  }, async (req: any, reply) => {
    const { title, url, thumbnailUrl, serviceIds, requiredBeforeFirstJob, sortOrder } = req.body as any;
    if (!title || !url) return reply.status(400).send({ success: false, message: 'title and url required' });
    const id: any = await prisma.$queryRaw`
      INSERT INTO worker_training_video (id, title, url, thumbnail_url, service_ids, required_before_first_job, sort_order, created_by)
      VALUES (gen_random_uuid()::text, ${title}, ${url}, ${thumbnailUrl ?? null}, ${serviceIds ?? []}, ${requiredBeforeFirstJob ?? false}, ${sortOrder ?? 0}, ${req.user?.name || 'Admin'}) RETURNING id
    `;
    await audit(req, 'CREATE_WORKER_VIDEO', 'worker_training_video', id?.[0]?.id ?? 'new', null, req.body);
    return reply.status(201).send({ success: true, data: { id: id?.[0]?.id } });
  });

  fastify.get('/api/v1/admin/worker-sops', {
    preHandler: [requireAuth, requirePermission('content:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM worker_sop WHERE is_active=true ORDER BY sort_order`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/worker-sops', {
    preHandler: [requireAuth, requirePermission('content:edit')]
  }, async (req: any, reply) => {
    const { title, content, serviceIds, sortOrder } = req.body as any;
    if (!title || !content) return reply.status(400).send({ success: false, message: 'title and content required' });
    const id: any = await prisma.$queryRaw`
      INSERT INTO worker_sop (id, title, content, service_ids, sort_order, created_by)
      VALUES (gen_random_uuid()::text, ${title}, ${content}, ${serviceIds ?? []}, ${sortOrder ?? 0}, ${req.user?.name || 'Admin'}) RETURNING id
    `;
    await audit(req, 'CREATE_WORKER_SOP', 'worker_sop', id?.[0]?.id ?? 'new', null, req.body);
    return reply.status(201).send({ success: true, data: { id: id?.[0]?.id } });
  });

  fastify.get('/api/v1/admin/worker-faqs', {
    preHandler: [requireAuth, requirePermission('content:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM worker_faq WHERE is_active=true ORDER BY category, sort_order`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/worker-faqs', {
    preHandler: [requireAuth, requirePermission('content:edit')]
  }, async (req: any, reply) => {
    const { question, answer, category, sortOrder } = req.body as any;
    if (!question || !answer) return reply.status(400).send({ success: false, message: 'question and answer required' });
    const id: any = await prisma.$queryRaw`
      INSERT INTO worker_faq (id, question, answer, category, sort_order, created_by)
      VALUES (gen_random_uuid()::text, ${question}, ${answer}, ${category ?? 'GENERAL'}, ${sortOrder ?? 0}, ${req.user?.name || 'Admin'}) RETURNING id
    `;
    await audit(req, 'CREATE_WORKER_FAQ', 'worker_faq', id?.[0]?.id ?? 'new', null, req.body);
    return reply.status(201).send({ success: true, data: { id: id?.[0]?.id } });
  });

  fastify.get('/api/v1/public/worker-content', async (_req, reply) => {
    const [announcements, videos, sops, faqs] = await Promise.all([
      prisma.$queryRaw`SELECT id, title, body, target_tiers, target_areas, expires_at FROM worker_announcement WHERE is_active=true AND (expires_at IS NULL OR expires_at > NOW()) ORDER BY created_at DESC LIMIT 20`,
      prisma.$queryRaw`SELECT id, title, url, thumbnail_url, service_ids, required_before_first_job, sort_order FROM worker_training_video WHERE is_active=true ORDER BY sort_order`,
      prisma.$queryRaw`SELECT id, title, content, service_ids, sort_order FROM worker_sop WHERE is_active=true ORDER BY sort_order`,
      prisma.$queryRaw`SELECT id, question, answer, category, sort_order FROM worker_faq WHERE is_active=true ORDER BY category, sort_order`,
    ]);
    reply.header('Cache-Control', 'public, max-age=300');
    return reply.send({ success: true, data: { announcements, videos, sops, faqs } });
  });

  // ── 9. INTEGRATION HEALTH ────────────────────────────────────────────────
  fastify.get('/api/v1/admin/integration-health', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM integration_health ORDER BY display_name`;
    return reply.send({ success: true, data: rows });
  });

  fastify.patch('/api/v1/admin/integration-health/:key', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { maskedKey, status, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    await prisma.$executeRaw`
      UPDATE integration_health SET masked_key=COALESCE(${maskedKey ?? null}, masked_key), status=COALESCE(${status ?? null}, status), updated_at=NOW() WHERE integration_key=${req.params.key}
    `;
    await audit(req, 'UPDATE_INTEGRATION_HEALTH', 'integration_health', req.params.key, null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/integration-health/:key/test-send', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const result = `Test send at ${new Date().toISOString()} - OK (simulated)`;
    await prisma.$executeRaw`
      UPDATE integration_health SET test_send_last_at=NOW(), test_send_result=${result}, last_success_at=NOW(), status='HEALTHY', updated_at=NOW() WHERE integration_key=${req.params.key}
    `;
    await audit(req, 'INTEGRATION_TEST_SEND', 'integration_health', req.params.key, null, { result });
    return reply.send({ success: true, data: { result } });
  });

  // ── 10. SCHEDULER JOBS ───────────────────────────────────────────────────
  fastify.get('/api/v1/admin/scheduler-jobs', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const rows = await prisma.$queryRaw`SELECT * FROM scheduler_job ORDER BY name`;
    return reply.send({ success: true, data: rows });
  });

  fastify.post('/api/v1/admin/scheduler-jobs/:id/run-now', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    await prisma.$executeRaw`
      UPDATE scheduler_job SET run_now_requested=true, last_run_at=NOW(), last_status='TRIGGERED', updated_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, 'SCHEDULER_RUN_NOW', 'scheduler_job', req.params.id, null, { runNow: true });
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/scheduler-jobs/:id/retry', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    await prisma.$executeRaw`
      UPDATE scheduler_job SET failure_count=0, last_failure_reason=NULL, run_now_requested=true, dead_letter_count=0, updated_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, 'SCHEDULER_RETRY', 'scheduler_job', req.params.id, null, { retried: true });
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/scheduler-jobs', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { name, cronExpression } = req.body as any;
    if (!name) return reply.status(400).send({ success: false, message: 'name required' });
    const id: any = await prisma.$queryRaw`
      INSERT INTO scheduler_job (id, name, cron_expression) VALUES (gen_random_uuid()::text, ${name}, ${cronExpression ?? null}) ON CONFLICT (name) DO UPDATE SET cron_expression=${cronExpression ?? null}, updated_at=NOW() RETURNING id
    `;
    return reply.status(201).send({ success: true, data: { id: id?.[0]?.id } });
  });

  // ── 11. CONFIG LIFECYCLE ─────────────────────────────────────────────────
  const ensureConfigLifecycleTable = async () => {
    await prisma.$executeRawUnsafe(`
      CREATE TABLE IF NOT EXISTS config_lifecycle (
        id TEXT PRIMARY KEY,
        config_key TEXT UNIQUE NOT NULL,
        draft_values TEXT,
        published_values TEXT,
        version INT DEFAULT 0,
        status TEXT DEFAULT 'DRAFT',
        scheduled_publish_at TEXT,
        approve_required BOOLEAN DEFAULT FALSE,
        approved_by TEXT,
        created_by TEXT,
        updated_at TIMESTAMPTZ DEFAULT NOW()
      )
    `);
  };

  fastify.get('/api/v1/admin/config-lifecycle', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (req: any, reply) => {
    await ensureConfigLifecycleTable();
    const { configKey } = req.query as any;
    const rows = configKey
      ? await prisma.$queryRaw`SELECT * FROM config_lifecycle WHERE config_key=${configKey} ORDER BY updated_at DESC LIMIT 50`
      : await prisma.$queryRaw`SELECT * FROM config_lifecycle ORDER BY updated_at DESC LIMIT 50`;
    return reply.send({ success: true, data: rows });
  });

  fastify.put('/api/v1/admin/config-lifecycle/:configKey/draft', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { configKey } = req.params;
    const { draftValues, scheduledPublishAt, approveRequired } = (req.body as any) || {};
    if (!draftValues || typeof draftValues !== 'object') {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: 'draftValues object is required' } });
    }
    await ensureConfigLifecycleTable();
    await prisma.$executeRaw`
      INSERT INTO config_lifecycle (id, config_key, draft_values, status, scheduled_publish_at, approve_required, created_by, updated_at)
      VALUES (gen_random_uuid()::text, ${configKey}, ${JSON.stringify(draftValues)}, 'DRAFT', ${scheduledPublishAt ?? null}, ${approveRequired ?? false}, ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (config_key) DO UPDATE SET draft_values=${JSON.stringify(draftValues)}, status='DRAFT', scheduled_publish_at=${scheduledPublishAt ?? null}, approve_required=${approveRequired ?? false}, created_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/config-lifecycle/:configKey/publish', {
    preHandler: [requireAuth, requirePermission('app_config:publish')]
  }, async (req: any, reply) => {
    const { configKey } = req.params;
    const { reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const cfg: any = await prisma.$queryRaw`SELECT * FROM config_lifecycle WHERE config_key=${configKey} LIMIT 1`;
    if (!cfg?.[0]) return reply.status(404).send({ success: false, message: 'not found' });
    if (cfg[0].approve_required && !cfg[0].approved_by) return reply.status(403).send({ success: false, message: 'approval required before publish' });
    const newVersion = (cfg[0].version ?? 0) + 1;
    const rollbackToken = `rb-${configKey}-v${cfg[0].version ?? 0}`;
    await prisma.$executeRaw`
      INSERT INTO config_lifecycle_history (id, config_key, version, values_snapshot, published_by, publish_reason, created_at)
      VALUES (gen_random_uuid()::text, ${configKey}, ${cfg[0].version}, ${JSON.stringify(cfg[0].published_values ?? {})}, ${req.user?.name || 'Admin'}, ${reason}, NOW())
    `;
    await prisma.$executeRaw`
      UPDATE config_lifecycle SET published_values=draft_values, status='PUBLISHED', version=${newVersion}, rollback_token=${rollbackToken}, publish_reason=${reason}, published_by=${req.user?.name || 'Admin'}, published_at=NOW(), updated_at=NOW() WHERE config_key=${configKey}
    `;
    await audit(req, 'PUBLISH_CONFIG', 'config_lifecycle', configKey, { version: cfg[0].version }, { version: newVersion }, reason);
    return reply.send({ success: true, data: { version: newVersion, rollbackToken } });
  });

  fastify.post('/api/v1/admin/config-lifecycle/:configKey/rollback', {
    preHandler: [requireAuth, requireRole('SUPER_ADMIN')]
  }, async (req: any, reply) => {
    const { configKey } = req.params;
    const { rollbackToken, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const cfg: any = await prisma.$queryRaw`SELECT * FROM config_lifecycle WHERE config_key=${configKey} LIMIT 1`;
    if (!cfg?.[0] || cfg[0].rollback_token !== rollbackToken) return reply.status(400).send({ success: false, message: 'invalid rollback token' });
    const hist: any = await prisma.$queryRaw`
      SELECT * FROM config_lifecycle_history WHERE config_key=${configKey} ORDER BY version DESC LIMIT 1
    `;
    if (!hist?.[0]) return reply.status(400).send({ success: false, message: 'no history to rollback to' });
    await prisma.$executeRaw`
      UPDATE config_lifecycle SET published_values=${JSON.stringify(hist[0].values_snapshot)}, draft_values=${JSON.stringify(hist[0].values_snapshot)}, status='PUBLISHED', version=${hist[0].version}, updated_at=NOW() WHERE config_key=${configKey}
    `;
    await audit(req, 'ROLLBACK_CONFIG', 'config_lifecycle', configKey, { current: cfg[0].published_values }, { rolledBackTo: hist[0].version }, reason);
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/config-lifecycle/:configKey/approve', {
    preHandler: [requireAuth, requirePermission('app_config:approve')]
  }, async (req: any, reply) => {
    const { configKey } = req.params;
    await prisma.$executeRaw`
      UPDATE config_lifecycle SET approved_by=${req.user?.name || 'Admin'}, approved_at=NOW(), updated_at=NOW() WHERE config_key=${configKey}
    `;
    await audit(req, 'APPROVE_CONFIG', 'config_lifecycle', configKey, null, { approved: true });
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/admin/config-lifecycle/:configKey/history', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (req: any, reply) => {
    const rows = await prisma.$queryRaw`
      SELECT * FROM config_lifecycle_history WHERE config_key=${req.params.configKey} ORDER BY version DESC LIMIT 20
    `;
    return reply.send({ success: true, data: rows });
  });

  // ── 12. DISCOVERY CONTROL & CMS ROBOTS ───────────────────────────────────
  fastify.get('/api/v1/admin/discovery-control', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM discovery_control WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? {} });
  });

  fastify.put('/api/v1/admin/discovery-control', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { popularSearches, trendingSearches, synonyms, featuredServiceIds,
      recommendedServiceIds, sortRules, areaVisibility, categoryOrder, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM discovery_control WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO discovery_control (id, popular_searches, trending_searches, synonyms, featured_service_ids, recommended_service_ids, sort_rules, area_visibility, category_order, updated_by, updated_at)
      VALUES ('default', ${popularSearches ?? ['AC Service','Plumber','Electrician']}, ${trendingSearches ?? []}, ${JSON.stringify(synonyms ?? {})}, ${featuredServiceIds ?? []}, ${recommendedServiceIds ?? []}, ${JSON.stringify(sortRules ?? {})}, ${JSON.stringify(areaVisibility ?? {})}, ${categoryOrder ?? []}, ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (id) DO UPDATE SET popular_searches=${popularSearches ?? ['AC Service','Plumber','Electrician']}, trending_searches=${trendingSearches ?? []}, synonyms=${JSON.stringify(synonyms ?? {})}, featured_service_ids=${featuredServiceIds ?? []}, recommended_service_ids=${recommendedServiceIds ?? []}, sort_rules=${JSON.stringify(sortRules ?? {})}, area_visibility=${JSON.stringify(areaVisibility ?? {})}, category_order=${categoryOrder ?? []}, updated_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    await audit(req, 'UPSERT_DISCOVERY_CONTROL', 'discovery_control', 'default', old?.[0] ?? null, req.body, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/public/discovery-control', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT popular_searches, trending_searches, synonyms, featured_service_ids, recommended_service_ids, sort_rules, area_visibility, category_order FROM discovery_control WHERE id='default' LIMIT 1`;
    reply.header('Cache-Control', 'public, max-age=300');
    return reply.send({ success: true, data: row?.[0] ?? { popular_searches: ['AC Service','Plumber','Electrician'] } });
  });

  fastify.get('/api/v1/admin/cms-robots', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT * FROM cms_robots_config WHERE id='default' LIMIT 1`;
    return reply.send({ success: true, data: row?.[0] ?? {} });
  });

  fastify.put('/api/v1/admin/cms-robots', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { robotsTxt, sitemapXml, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM cms_robots_config WHERE id='default' LIMIT 1`;
    await prisma.$executeRaw`
      INSERT INTO cms_robots_config (id, robots_txt, sitemap_xml, updated_by, updated_at)
      VALUES ('default', ${robotsTxt ?? 'User-agent: *\nAllow: /'}, ${sitemapXml ?? ''}, ${req.user?.name || 'Admin'}, NOW())
      ON CONFLICT (id) DO UPDATE SET robots_txt=${robotsTxt ?? 'User-agent: *\nAllow: /'}, sitemap_xml=${sitemapXml ?? ''}, updated_by=${req.user?.name || 'Admin'}, updated_at=NOW()
    `;
    await audit(req, 'UPDATE_CMS_ROBOTS', 'cms_robots_config', 'default', old?.[0] ?? null, { robotsTxt, sitemapXml }, reason);
    return reply.send({ success: true });
  });

  fastify.get('/api/v1/public/robots.txt', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT robots_txt FROM cms_robots_config WHERE id='default' LIMIT 1`;
    reply.header('Content-Type', 'text/plain');
    return reply.send(row?.[0]?.robots_txt ?? 'User-agent: *\nAllow: /');
  });

  fastify.get('/api/v1/public/sitemap.xml', async (_req, reply) => {
    const row: any = await prisma.$queryRaw`SELECT sitemap_xml FROM cms_robots_config WHERE id='default' LIMIT 1`;
    reply.header('Content-Type', 'application/xml');
    return reply.send(row?.[0]?.sitemap_xml ?? '<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"></urlset>');
  });

  // ── 13. COVERAGE MAP ─────────────────────────────────────────────────────
  fastify.get('/api/v1/admin/app-coverage', {
    preHandler: [requireAuth, requirePermission('app_config:view')]
  }, async (req: any, reply) => {
    const { appId, status } = req.query as any;
    let rows: any;
    if (appId && status) {
      rows = await prisma.$queryRaw`SELECT * FROM app_coverage_item WHERE app_id=${appId} AND status=${status} ORDER BY app_id, screen, field_name`;
    } else if (appId) {
      rows = await prisma.$queryRaw`SELECT * FROM app_coverage_item WHERE app_id=${appId} ORDER BY app_id, screen, field_name`;
    } else if (status) {
      rows = await prisma.$queryRaw`SELECT * FROM app_coverage_item WHERE status=${status} ORDER BY app_id, screen, field_name`;
    } else {
      rows = await prisma.$queryRaw`SELECT * FROM app_coverage_item ORDER BY app_id, screen, field_name`;
    }
    const counts: any = await prisma.$queryRaw`SELECT app_id, status, COUNT(*) FROM app_coverage_item GROUP BY app_id, status`;
    return reply.send({ success: true, data: rows, counts });
  });

  fastify.post('/api/v1/admin/app-coverage/:id/convert', {
    preHandler: [requireAuth, requirePermission('app_config:edit')]
  }, async (req: any, reply) => {
    const { configKey, adminModule, reason } = req.body as any;
    if (!reason) return reply.status(400).send({ success: false, message: 'reason required' });
    const old: any = await prisma.$queryRaw`SELECT * FROM app_coverage_item WHERE id=${req.params.id} LIMIT 1`;
    await prisma.$executeRaw`
      UPDATE app_coverage_item SET status='ADMIN-CONTROLLED', config_key=${configKey ?? ''}, admin_module=${adminModule ?? ''}, converted_at=NOW(), converted_by=${req.user?.name || 'Admin'}, updated_at=NOW() WHERE id=${req.params.id}
    `;
    await audit(req, 'COVERAGE_CONVERT', 'app_coverage_item', req.params.id, old?.[0] ?? null, { configKey, adminModule }, reason);
    return reply.send({ success: true });
  });

  fastify.post('/api/v1/admin/app-coverage/seed', {
    preHandler: [requireAuth, requireRole('SUPER_ADMIN')]
  }, async (_req: any, reply) => {
    const seeds = [
      { app_id: 'CUSTOMER_APP', screen: 'CheckoutScreen', field_name: 'platform_fee_label', field_type: 'TEXT', status: 'ADMIN-CONTROLLED', admin_module: 'payment_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'CheckoutScreen', field_name: 'enabled_payment_methods', field_type: 'LIST', status: 'ADMIN-CONTROLLED', admin_module: 'payment_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'CheckoutScreen', field_name: 'tip_options', field_type: 'LIST', status: 'ADMIN-CONTROLLED', admin_module: 'payment_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'BookingFlow', field_name: 'lead_time_minutes', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'booking_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'BookingFlow', field_name: 'max_advance_days', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'booking_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'BookingFlow', field_name: 'min_order_value', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'booking_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'DiscoveryHome', field_name: 'popular_searches', field_type: 'LIST', status: 'ADMIN-CONTROLLED', admin_module: 'discovery_control' },
      { app_id: 'CUSTOMER_APP', screen: 'DiscoveryHome', field_name: 'featured_services', field_type: 'LIST', status: 'ADMIN-CONTROLLED', admin_module: 'discovery_control' },
      { app_id: 'CUSTOMER_APP', screen: 'WorkerCard', field_name: 'show_photo', field_type: 'BOOLEAN', status: 'ADMIN-CONTROLLED', admin_module: 'trust_display_rules' },
      { app_id: 'CUSTOMER_APP', screen: 'WorkerCard', field_name: 'min_rating_to_display', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'trust_display_rules' },
      { app_id: 'WORKER_APP', screen: 'JobOfferScreen', field_name: 'offer_expiry_seconds', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'job_offer_config' },
      { app_id: 'WORKER_APP', screen: 'JobOfferScreen', field_name: 'offer_mode', field_type: 'TEXT', status: 'ADMIN-CONTROLLED', admin_module: 'job_offer_config' },
      { app_id: 'WORKER_APP', screen: 'CheckInScreen', field_name: 'geofence_radius_meters', field_type: 'NUMBER', status: 'ADMIN-CONTROLLED', admin_module: 'worker_safety_config' },
      { app_id: 'WORKER_APP', screen: 'CheckInScreen', field_name: 'selfie_checkin_required', field_type: 'BOOLEAN', status: 'ADMIN-CONTROLLED', admin_module: 'worker_safety_config' },
      { app_id: 'WORKER_APP', screen: 'EarningsScreen', field_name: 'payout_schedule', field_type: 'TEXT', status: 'ADMIN-CONTROLLED', admin_module: 'payout_schedule_config' },
    ];
    let inserted = 0;
    for (const s of seeds) {
      await prisma.$executeRaw`
        INSERT INTO app_coverage_item (id, app_id, screen, field_name, field_type, status, admin_module)
        VALUES (gen_random_uuid()::text, ${s.app_id}, ${s.screen}, ${s.field_name}, ${s.field_type}, ${s.status}, ${s.admin_module})
        ON CONFLICT (app_id, screen, field_name) DO NOTHING
      `;
      inserted++;
    }
    return reply.send({ success: true, data: { seeded: inserted } });
  });
}
