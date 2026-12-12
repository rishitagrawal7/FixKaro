import { FastifyInstance } from 'fastify';
import crypto from 'crypto';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';

export function computeStableBucket(userId: string, flagKey: string): number {
  const hash = crypto.createHash('sha256').update(`${userId}:${flagKey}`).digest();
  return hash.readUInt32BE(0) % 100;
}

export function evaluateFlagRule(rule: any, ctx: { userId?: string; appVersion?: string; area?: string; cohort?: string; now?: Date }): boolean {
  if (!rule || !rule.isEnabled) return false;
  const now = ctx.now || new Date();
  if (rule.scheduledOnAt && now < new Date(rule.scheduledOnAt)) return false;
  if (rule.scheduledOffAt && now > new Date(rule.scheduledOffAt)) return false;

  const killVersions: string[] = Array.isArray(rule.killSwitchVersions) ? rule.killSwitchVersions : [];
  if (ctx.appVersion && killVersions.includes(ctx.appVersion)) return false;

  const targetAreas: string[] = Array.isArray(rule.targetAreas) ? rule.targetAreas : [];
  if (targetAreas.length > 0 && (!ctx.area || !targetAreas.includes(ctx.area))) return false;

  const targetCohorts: string[] = Array.isArray(rule.targetCohorts) ? rule.targetCohorts : [];
  if (targetCohorts.length > 0 && (!ctx.cohort || !targetCohorts.includes(ctx.cohort))) return false;

  const pct = Number(rule.rolloutPct ?? 100);
  if (pct <= 0) return false;
  if (pct >= 100) return true;
  if (!ctx.userId) return false;
  return computeStableBucket(ctx.userId, rule.flagKey) < pct;
}

export async function registerB16AppControlRoutes(fastify: FastifyInstance) {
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
  // PUBLIC ENDPOINTS (ETag + Version + Cached)
  // =========================================================================
  fastify.get('/api/v1/public/app-bundle/:appTarget', async (request: any, reply: any) => {
    try {
      const appTarget = String(request.params.appTarget || 'CUSTOMER_APP').toUpperCase();
      const { userId, appVersion = '1.0.0', area, cohort, lang = 'en' } = request.query as any;
      const now = new Date();

      const published = await prisma.appControlVersion.findMany({
        where: { appTarget, status: 'PUBLISHED' },
        orderBy: { version: 'desc' },
      });

      const sections: Record<string, any> = {};
      let maxVersion = 1;
      for (const row of published) {
        if (!sections[row.sectionKey]) {
          sections[row.sectionKey] = row.configJson;
          if (row.version > maxVersion) maxVersion = row.version;
        }
      }

      // Feature flags evaluation
      let evaluatedFlags: Record<string, boolean> = {};
      try {
        const rules = await prisma.featureFlagRule.findMany({ where: { appTarget: { in: [appTarget, 'ALL'] } } });
        for (const r of rules) {
          evaluatedFlags[r.flagKey] = evaluateFlagRule(r, { userId, appVersion, area, cohort, now });
        }
      } catch (_) {}

      // Active incident banners
      let incidents: any[] = [];
      try {
        const allInc = await prisma.incidentBanner.findMany({ where: { isActive: true } });
        incidents = allInc.filter((b: any) => (b.appTarget === 'ALL' || b.appTarget === appTarget) && (!b.expiresAt || new Date(b.expiresAt) > now) && (!b.areaPincode || b.areaPincode === area));
      } catch (_) {}

      // Active in-app messages
      let messages: any[] = [];
      try {
        const allMsg = await prisma.inAppMessage.findMany({ where: { isActive: true, isDeleted: false, appTarget } });
        messages = allMsg.filter((m: any) => (!m.endsAt || new Date(m.endsAt) > now) && (!m.targetArea || m.targetArea === area));
      } catch (_) {}

      // Localization strings
      let strings: Record<string, string> = {};
      try {
        const keys = await prisma.translationKey.findMany({ where: { language: lang } });
        for (const k of keys) strings[k.key] = k.value;
      } catch (_) {}

      const payload = { appTarget, version: maxVersion, sections, flags: evaluatedFlags, incidents, messages, strings };
      const etag = `"b16-${crypto.createHash('md5').update(JSON.stringify(payload)).digest('hex')}"`;
      if (request.headers['if-none-match'] === etag) {
        return reply.status(304).send();
      }
      reply.header('ETag', etag);
      reply.header('Cache-Control', 'public, max-age=60');
      return reply.send({ success: true, data: payload });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/public/events', async (request: any, reply: any) => {
    try {
      const { eventName, appTarget = 'CUSTOMER_APP', appVersion = '1.0.0', userId, sessionId, properties = {} } = request.body || {};
      if (!eventName) return reply.status(400).send({ success: false, error: 'eventName required' });
      const ev = await prisma.appEvent.create({ data: { eventName, appTarget, appVersion, userId, sessionId, properties } });
      return reply.status(201).send({ success: true, data: ev });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/public/cms/:slug', async (request: any, reply: any) => {
    try {
      const page = await prisma.cmsPage.findUnique({ where: { slug: request.params.slug } });
      if (!page || page.isDeleted || page.status !== 'PUBLISHED') return reply.status(404).send({ success: false, error: 'Page not found' });
      return reply.send({ success: true, data: page });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/public/cms-testimonials', async (_req: any, reply: any) => {
    try {
      const items = await prisma.cmsTestimonial.findMany({ where: { verified: true, isVisible: true }, orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Server-enforced checkout & booking rules validation
  fastify.post('/api/v1/public/validate-checkout', async (request: any, reply: any) => {
    try {
      const { appTarget = 'CUSTOMER_APP', paymentMethod, amountPaise = 0, bookingsTodayCount = 0 } = request.body || {};
      const chkRow = await prisma.appControlVersion.findFirst({ where: { appTarget, sectionKey: 'checkout_rules', status: 'PUBLISHED' }, orderBy: { version: 'desc' } });
      const bkgRow = await prisma.appControlVersion.findFirst({ where: { appTarget, sectionKey: 'booking_rules', status: 'PUBLISHED' }, orderBy: { version: 'desc' } });
      const chk: any = chkRow?.configJson || {};
      const bkg: any = bkgRow?.configJson || {};

      const enabled: string[] = chk.enabledMethods || ['UPI', 'CARD', 'COD'];
      if (paymentMethod && !enabled.includes(paymentMethod)) {
        return reply.status(400).send({ success: false, error: 'PAYMENT_METHOD_DISABLED', message: `${paymentMethod} is disabled by admin` });
      }
      if (paymentMethod === 'COD') {
        if (chk.codMinPaise && amountPaise < chk.codMinPaise) return reply.status(400).send({ success: false, error: 'COD_BELOW_MIN' });
        if (chk.codMaxPaise && amountPaise > chk.codMaxPaise) return reply.status(400).send({ success: false, error: 'COD_ABOVE_MAX' });
      }
      if (bkg.minOrderPaise && amountPaise < bkg.minOrderPaise) {
        return reply.status(400).send({ success: false, error: 'BELOW_MIN_ORDER' });
      }
      if (bkg.maxBookingsPerDay && bookingsTodayCount >= bkg.maxBookingsPerDay) {
        return reply.status(400).send({ success: false, error: 'DAILY_BOOKING_LIMIT_EXCEEDED' });
      }
      return reply.send({ success: true, data: { valid: true } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Server-enforced worker job offer rules
  fastify.post('/api/v1/public/evaluate-job-offer', async (request: any, reply: any) => {
    try {
      const { activeJobsCount = 0, acceptanceRatePct = 100 } = request.body || {};
      const row = await prisma.appControlVersion.findFirst({ where: { appTarget: 'WORKER_APP', sectionKey: 'job_offer_rules', status: 'PUBLISHED' }, orderBy: { version: 'desc' } });
      const rules: any = row?.configJson || {};
      if (rules.maxConcurrentJobs && activeJobsCount >= rules.maxConcurrentJobs) {
        return reply.status(409).send({ success: false, error: 'MAX_CONCURRENT_JOBS_REACHED' });
      }
      if (rules.minAcceptanceRatePct && acceptanceRatePct < rules.minAcceptanceRatePct) {
        return reply.status(403).send({ success: false, error: 'ACCEPTANCE_RATE_TOO_LOW' });
      }
      return reply.send({ success: true, data: { eligible: true, rules } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // ADMIN: CONFIG LIFECYCLE (draft -> preview -> publish -> rollback)
  // =========================================================================
  fastify.get('/api/v1/admin/app-control/sections/:appTarget/:sectionKey', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { appTarget, sectionKey } = request.params;
      const versions = await prisma.appControlVersion.findMany({
        where: { appTarget: appTarget.toUpperCase(), sectionKey },
        orderBy: { version: 'desc' },
        take: 20,
      });
      return reply.send({ success: true, data: versions });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/sections/:appTarget/:sectionKey/draft', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const appTarget = request.params.appTarget.toUpperCase();
      const { sectionKey } = request.params;
      let { configJson, reason, publishAt } = request.body || {};
      if (typeof configJson === 'string') {
        try { configJson = JSON.parse(configJson); } catch { return reply.status(400).send({ success: false, error: 'Invalid configJson string' }); }
      }
      if (!configJson || !reason) return reply.status(400).send({ success: false, error: 'configJson and reason required' });
      const latest = await prisma.appControlVersion.findFirst({ where: { appTarget, sectionKey }, orderBy: { version: 'desc' } });
      const nextVer = (latest?.version || 0) + 1;
      const etag = `etag_${sectionKey}_v${nextVer}_${Date.now()}`;
      const created = await prisma.appControlVersion.create({
        data: { appTarget, sectionKey, version: nextVer, status: 'DRAFT', configJson, etag, reason, publishAt: publishAt ? new Date(publishAt) : null, createdBy: request.user?.userId },
      });
      await writeAudit(request, 'CREATE_APP_CONFIG_DRAFT', 'AppControlVersion', created.id, latest?.configJson || null, configJson, reason);
      return reply.status(201).send({ success: true, data: created });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/sections/:id/publish', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const draft = await prisma.appControlVersion.findUnique({ where: { id } });
      if (!draft) return reply.status(404).send({ success: false, error: 'Draft not found' });
      const updated = await prisma.appControlVersion.update({
        where: { id },
        data: { status: 'PUBLISHED', publishedBy: request.user?.userId, publishedAt: new Date() },
      });
      await writeAudit(request, 'PUBLISH_APP_CONFIG', 'AppControlVersion', id, { status: draft.status }, { status: 'PUBLISHED', version: draft.version }, reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/sections/:id/rollback', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason is required' });
      const target = await prisma.appControlVersion.findUnique({ where: { id } });
      if (!target) return reply.status(404).send({ success: false, error: 'Version not found' });
      const latest = await prisma.appControlVersion.findFirst({ where: { appTarget: target.appTarget, sectionKey: target.sectionKey }, orderBy: { version: 'desc' } });
      const nextVer = (latest?.version || 0) + 1;
      const rolled = await prisma.appControlVersion.create({
        data: {
          appTarget: target.appTarget,
          sectionKey: target.sectionKey,
          version: nextVer,
          status: 'PUBLISHED',
          configJson: target.configJson,
          etag: `etag_rb_${nextVer}_${Date.now()}`,
          reason: `Rollback to v${target.version}: ${reason}`,
          createdBy: request.user?.userId,
          publishedBy: request.user?.userId,
          publishedAt: new Date(),
        },
      });
      await writeAudit(request, 'ROLLBACK_APP_CONFIG', 'AppControlVersion', rolled.id, { fromVersion: latest?.version }, { toVersion: target.version, newVersion: nextVer }, reason);
      return reply.status(201).send({ success: true, data: rolled });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // ADMIN: FEATURE FLAGS & ROLLOUTS
  // =========================================================================
  fastify.get('/api/v1/admin/app-control/flags', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.featureFlagRule.findMany({ orderBy: { flagKey: 'asc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.put('/api/v1/admin/app-control/flags/:flagKey', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { flagKey } = request.params;
      const { appTarget = 'ALL', isEnabled = true, rolloutPct = 100, minVersion, maxVersion, targetAreas = [], targetCohorts = [], killSwitchVersions = [], scheduledOnAt, scheduledOffAt, reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason required' });
      const old = await prisma.featureFlagRule.findUnique({ where: { flagKey_appTarget: { flagKey, appTarget } } });
      const saved = await prisma.featureFlagRule.upsert({
        where: { flagKey_appTarget: { flagKey, appTarget } },
        update: { isEnabled, rolloutPct, minVersion, maxVersion, targetAreas, targetCohorts, killSwitchVersions, scheduledOnAt: scheduledOnAt ? new Date(scheduledOnAt) : null, scheduledOffAt: scheduledOffAt ? new Date(scheduledOffAt) : null, updatedBy: request.user?.userId },
        create: { flagKey, appTarget, isEnabled, rolloutPct, minVersion, maxVersion, targetAreas, targetCohorts, killSwitchVersions, scheduledOnAt: scheduledOnAt ? new Date(scheduledOnAt) : null, scheduledOffAt: scheduledOffAt ? new Date(scheduledOffAt) : null, updatedBy: request.user?.userId },
      });
      await writeAudit(request, 'UPDATE_FEATURE_FLAG_RULE', 'FeatureFlagRule', saved.id, old, saved, reason);
      return reply.send({ success: true, data: saved });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // ADMIN: LOCALIZATION (translation_keys) + MISSING REPORT
  // =========================================================================
  fastify.get('/api/v1/admin/app-control/localization', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { lang, search } = request.query as any;
      const where: any = {};
      if (lang) where.language = lang;
      if (search) where.key = { contains: search };
      const items = await prisma.translationKey.findMany({ where, orderBy: { key: 'asc' }, take: 200 });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.put('/api/v1/admin/app-control/localization', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { key, language, value, category = 'app' } = request.body || {};
      if (!key || !language || value === undefined) return reply.status(400).send({ success: false, error: 'key, language, value required' });
      const saved = await prisma.translationKey.upsert({
        where: { key_language: { key, language } },
        update: { value, category, updatedBy: request.user?.userId },
        create: { key, language, value, category, updatedBy: request.user?.userId },
      });
      await writeAudit(request, 'UPSERT_TRANSLATION_KEY', 'TranslationKey', saved.id, null, { key, language, value }, 'Localization edit');
      return reply.send({ success: true, data: saved });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/localization/missing', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const all = await prisma.translationKey.findMany();
      const enKeys = new Set(all.filter((k: any) => k.language === 'en').map((k: any) => k.key));
      const hiKeys = new Set(all.filter((k: any) => k.language === 'hi').map((k: any) => k.key));
      const missingInHi = [...enKeys].filter((k) => !hiKeys.has(k));
      const missingInEn = [...hiKeys].filter((k) => !enKeys.has(k));
      return reply.send({ success: true, data: { missingInHi, missingInEn } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // =========================================================================
  // ADMIN: IN-APP MESSAGING, CMS, DAMAGE CLAIMS, CONDUCT, DEVICES, EVENTS, LEAKAGE, CITIES, INCIDENTS, VIEW-AS
  // =========================================================================
  fastify.get('/api/v1/admin/app-control/messages', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.inAppMessage.findMany({ where: { isDeleted: false }, orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/messages', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { title, body, messageType = 'POPUP', appTarget = 'CUSTOMER_APP', frequencyCap = 1 } = request.body || {};
      if (!title || !body) return reply.status(400).send({ success: false, error: 'title and body required' });
      const created = await prisma.inAppMessage.create({ data: { title, body, messageType, appTarget, frequencyCap, createdBy: request.user?.userId } });
      return reply.status(201).send({ success: true, data: created });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/cms/pages', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.cmsPage.findMany({ where: { isDeleted: false }, orderBy: { updatedAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/cms/pages', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { slug, title, metaDescription, contentMarkdown = '', pageType = 'LANDING', status = 'PUBLISHED' } = request.body || {};
      if (!slug || !title) return reply.status(400).send({ success: false, error: 'slug and title required' });
      const saved = await prisma.cmsPage.upsert({
        where: { slug },
        update: { title, metaDescription, contentMarkdown, pageType, status, updatedBy: request.user?.userId },
        create: { slug, title, metaDescription, contentMarkdown, pageType, status, updatedBy: request.user?.userId },
      });
      return reply.status(201).send({ success: true, data: saved });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/cms/testimonials', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.cmsTestimonial.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/cms/testimonials', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { customerName, bookingId, quote, rating = 5, verified = false, isVisible = false, city } = request.body || {};
      if (!customerName || !bookingId || !quote) return reply.status(400).send({ success: false, error: 'customerName, bookingId (proof), and quote required' });
      const created = await prisma.cmsTestimonial.create({ data: { customerName, bookingId, quote, rating, verified, isVisible: verified ? isVisible : false, city } });
      return reply.status(201).send({ success: true, data: created });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.patch('/api/v1/admin/app-control/cms/testimonials/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { verified, isVisible } = request.body || {};
      const existing = await prisma.cmsTestimonial.findUnique({ where: { id } });
      if (!existing) return reply.status(404).send({ success: false, error: 'Testimonial not found' });
      const nextVerified = verified ?? existing.verified;
      const nextVisible = nextVerified ? (isVisible ?? existing.isVisible) : false;
      const updated = await prisma.cmsTestimonial.update({ where: { id }, data: { verified: nextVerified, isVisible: nextVisible } });
      await writeAudit(request, 'UPDATE_CMS_TESTIMONIAL', 'CmsTestimonial', id, existing, updated, 'Testimonial moderation');
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Damage claims + financial ledger deduction
  fastify.get('/api/v1/admin/app-control/damage-claims', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.damageClaim.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items.map((c: any) => ({ ...c, claimAmountPaise: Number(c.claimAmountPaise), workerLiabilityPaise: Number(c.workerLiabilityPaise) })) });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/damage-claims/:id/approve', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { workerLiabilityPaise = 0, reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason required' });
      const claim = await prisma.damageClaim.findUnique({ where: { id } });
      if (!claim) return reply.status(404).send({ success: false, error: 'Claim not found' });
      let ledgerEntryId: string | null = null;
      if (workerLiabilityPaise > 0) {
        const le = await prisma.financialLedger.create({
          data: {
            bookingId: claim.bookingId,
            entryType: 'WORKER_LIABILITY_DEDUCTION',
            amountPaise: BigInt(workerLiabilityPaise),
            description: `Damage claim ${id}: ${reason}`,
          },
        });
        ledgerEntryId = le.id;
      }
      const updated = await prisma.damageClaim.update({
        where: { id },
        data: { status: 'APPROVED', workerLiabilityPaise: BigInt(workerLiabilityPaise), approvedBy: request.user?.userId, ledgerEntryId },
      });
      await writeAudit(request, 'APPROVE_DAMAGE_CLAIM', 'DamageClaim', id, claim, { status: 'APPROVED', workerLiabilityPaise, ledgerEntryId }, reason);
      return reply.send({ success: true, data: { ...updated, claimAmountPaise: Number(updated.claimAmountPaise), workerLiabilityPaise: Number(updated.workerLiabilityPaise) } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Conduct ladder with auto-action
  fastify.get('/api/v1/admin/app-control/conduct/:workerId', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const items = await prisma.workerConductStrike.findMany({ where: { workerId: request.params.workerId }, orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/conduct/strike', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { workerId, violationCode, reason, strikePoints = 1 } = request.body || {};
      if (!workerId || !violationCode || !reason) return reply.status(400).send({ success: false, error: 'workerId, violationCode, reason required' });
      const prior = await prisma.workerConductStrike.findMany({ where: { workerId } });
      const totalPoints = prior.reduce((s: number, r: any) => s + (r.strikePoints || 1), 0) + strikePoints;
      let actionTaken = 'WARNING';
      if (totalPoints >= 5) actionTaken = 'BAN';
      else if (totalPoints >= 3) actionTaken = 'SUSPENSION';
      else if (totalPoints >= 2) actionTaken = 'PENALTY';
      const strike = await prisma.workerConductStrike.create({ data: { workerId, violationCode, reason, strikePoints, actionTaken } });
      if (actionTaken === 'SUSPENSION' || actionTaken === 'BAN') {
        try { await prisma.workerProfile.update({ where: { id: workerId }, data: { accountStatus: actionTaken === 'BAN' ? 'BANNED' : 'SUSPENDED', isOnline: false } }); } catch (_) {}
      }
      await writeAudit(request, `CONDUCT_STRIKE_${actionTaken}`, 'WorkerProfile', workerId, { totalPoints: totalPoints - strikePoints }, { totalPoints, actionTaken }, reason);
      return reply.status(201).send({ success: true, data: { strike, totalPoints, actionTaken } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Worker device integrity
  fastify.get('/api/v1/admin/app-control/devices', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.workerDevice.findMany({ orderBy: { lastSeenAt: 'desc' }, take: 100 });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/devices/:id/force-logout', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason required' });
      const dev = await prisma.workerDevice.findUnique({ where: { id } });
      if (!dev) return reply.status(404).send({ success: false, error: 'Device not found' });
      const updated = await prisma.workerDevice.update({ where: { id }, data: { isActive: false } });
      await writeAudit(request, 'FORCE_LOGOUT_DEVICE', 'WorkerDevice', id, { isActive: dev.isActive }, { isActive: false }, reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Event funnel
  fastify.get('/api/v1/admin/app-control/events/funnel', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const events = await prisma.appEvent.findMany({ take: 500 });
      const counts: Record<string, number> = {};
      const errorsByVersion: Record<string, number> = {};
      for (const e of events) {
        counts[e.eventName] = (counts[e.eventName] || 0) + 1;
        if (e.eventName === 'error' || e.eventName === 'payment_failed') {
          errorsByVersion[e.appVersion] = (errorsByVersion[e.appVersion] || 0) + 1;
        }
      }
      return reply.send({ success: true, data: { totalEvents: events.length, counts, errorsByVersion } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // Leakage detector
  fastify.post('/api/v1/admin/app-control/leakage/scan', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { text = '', bookingId, workerId, customerId } = request.body || {};
      const phoneMatch = text.match(/(?:\+91[\s-]?)?[6-9]\d{9}/);
      const upiMatch = text.match(/[a-zA-Z0-9._-]+@(?:ybl|okaxis|okicici|paytm|upi|ibl)/i);
      const created: any[] = [];
      if (phoneMatch) {
        created.push(await prisma.leakageFlag.create({ data: { bookingId, workerId, customerId, flagType: 'PHONE_IN_CHAT', matchedSnippet: phoneMatch[0] } }));
      }
      if (upiMatch) {
        created.push(await prisma.leakageFlag.create({ data: { bookingId, workerId, customerId, flagType: 'UPI_IN_CHAT', matchedSnippet: upiMatch[0] } }));
      }
      return reply.send({ success: true, data: { flaggedCount: created.length, flags: created } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/leakage', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.leakageFlag.findMany({ orderBy: { createdAt: 'desc' }, take: 50 });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/leakage/:id/resolve', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { id } = request.params;
      const { resolutionAction = 'WARNED', reason } = request.body || {};
      if (!reason) return reply.status(400).send({ success: false, error: 'reason required' });
      const existing = await prisma.leakageFlag.findUnique({ where: { id } });
      if (!existing) return reply.status(404).send({ success: false, error: 'Leakage flag not found' });
      const updated = await prisma.leakageFlag.update({
        where: { id },
        data: { status: 'RESOLVED', resolvedBy: request.user?.userId, resolutionAction, reason },
      });
      await writeAudit(request, 'RESOLVE_LEAKAGE_FLAG', 'LeakageFlag', id, existing, updated, reason);
      return reply.send({ success: true, data: updated });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  // City launch & Incident banners & View-as
  fastify.get('/api/v1/admin/app-control/cities', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.cityLaunchConfig.findMany({ orderBy: { cityName: 'asc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.put('/api/v1/admin/app-control/cities/:cityName', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN')] }, async (request: any, reply: any) => {
    try {
      const { cityName } = request.params;
      const { minWorkers = 10, pincodes = [], supportPhone, paymentMethods = ['UPI', 'COD'], isLive = false, goLiveReason } = request.body || {};
      const saved = await prisma.cityLaunchConfig.upsert({
        where: { cityName },
        update: { minWorkers, pincodes, supportPhone, paymentMethods, isLive, goLiveReason },
        create: { cityName, minWorkers, pincodes, supportPhone, paymentMethods, isLive, goLiveReason },
      });
      await writeAudit(request, 'UPDATE_CITY_LAUNCH', 'CityLaunchConfig', saved.id, null, saved, goLiveReason || 'City launch updated');
      return reply.send({ success: true, data: saved });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/incident-banners', { preHandler: [requireAuth] }, async (_req: any, reply: any) => {
    try {
      const items = await prisma.incidentBanner.findMany({ orderBy: { createdAt: 'desc' } });
      return reply.send({ success: true, data: items });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.post('/api/v1/admin/app-control/incident-banners', { preHandler: [requireAuth, requireRole('ADMIN', 'SUPER_ADMIN', 'OPS')] }, async (request: any, reply: any) => {
    try {
      const { title, message, appTarget = 'ALL', areaPincode, severity = 'WARNING', expiresAt } = request.body || {};
      if (!title || !message) return reply.status(400).send({ success: false, error: 'title and message required' });
      const created = await prisma.incidentBanner.create({
        data: { title, message, appTarget, areaPincode, severity, expiresAt: expiresAt ? new Date(expiresAt) : null, createdBy: request.user?.userId },
      });
      await writeAudit(request, 'CREATE_INCIDENT_BANNER', 'IncidentBanner', created.id, null, created, 'Incident banner created');
      return reply.status(201).send({ success: true, data: created });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });

  fastify.get('/api/v1/admin/app-control/view-as/:targetType/:id', { preHandler: [requireAuth] }, async (request: any, reply: any) => {
    try {
      const { targetType, id } = request.params;
      await writeAudit(request, 'VIEW_AS_APP_USER', targetType.toUpperCase(), id, null, { masked: true }, 'Admin View-As inspection');
      return reply.send({ success: true, data: { targetType: targetType.toUpperCase(), id, piiMasked: true, phone: '******3210', email: 'm***@fixkaro.in' } });
    } catch (e: any) { return reply.status(500).send({ success: false, error: e.message }); }
  });
}
