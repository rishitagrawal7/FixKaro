import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import crypto from 'node:crypto';
import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';

const appTargetSchema = z.enum(['CUSTOMER_APP', 'CUSTOMER_WEB', 'WORKER_APP']);

const updateDraftConfigSchema = z.object({
  draftConfig: z.record(z.any()),
  reason: z.string().min(1, 'Reason required for app config change'),
});

const publishConfigSchema = z.object({
  reason: z.string().min(1, 'Reason required for publish'),
});

const rollbackConfigSchema = z.object({
  targetVersion: z.number().int().positive('targetVersion must be a positive integer'),
  reason: z.string().min(1, 'Reason required for rollback'),
});

const DEFAULT_CONFIGS: Record<string, any> = {
  CUSTOMER_APP: {
    minAppVersion: '1.0.0',
    forceUpdate: false,
    maintenanceMode: false,
    maintenanceMessage: '',
    support: { phone: '', whatsapp: '', email: 'support@fixkaro.in' },
    banners: [
      {
        id: 'b_welcome',
        title: 'Welcome to FixKaro',
        subtitle: 'Verified Home Services in Indore',
        imageUrl: 'https://cdn.fixkaro.in/banners/welcome.png',
        deepLink: '/categories/cleaning',
        order: 1,
        active: true,
        startDate: '',
        endDate: '',
        targetArea: '',
      },
      {
        id: 'b_express',
        title: 'Express 60-Min Dispatch',
        subtitle: 'Emergency repairs delivered fast',
        imageUrl: 'https://cdn.fixkaro.in/banners/express.png',
        deepLink: '/services/plumbing',
        order: 2,
        active: true,
        startDate: '',
        endDate: '',
        targetArea: '',
      },
    ],
    homeSections: [
      { key: 'banners', title: 'Promotions', visible: true, order: 1, image: 'https://cdn.fixkaro.in/banners/promo1.png' },
      { key: 'categories', title: 'Top Categories', visible: true, order: 2, image: '' },
      { key: 'trending', title: 'Trending Services', visible: true, order: 3, image: '' },
    ],
    faqs: [
      { question: 'How do I book a service?', answer: 'Select a category, choose a service, and pick a time slot.', category: 'BOOKINGS' },
      { question: 'How do refunds work?', answer: 'Refunds are processed to your original payment method within 3-5 days.', category: 'PAYMENTS' },
    ],
    staticPages: {
      about: 'FixKaro connects homeowners with verified local home service professionals in Indore.',
      terms: 'Terms and conditions for using FixKaro services.',
      privacy: 'FixKaro privacy policy complying with DPDP regulations.',
      refund: 'FixKaro 100% satisfaction guarantee and refund rules.',
    },
    uiStrings: {
      tagline: 'Home Services, Fixed Right',
      searchPlaceholder: 'Search for plumber, electrician, cleaning...',
      contactSupportText: 'Need help? Our customer support is available 8 AM to 10 PM daily.',
    },
    featureToggles: { expressDelivery: true, cashOnDelivery: true, instantRefunds: true },
    referral: { title: 'Refer & Earn Rs 100', description: 'Invite friends to FixKaro and earn Rs 100.' },
  },
  CUSTOMER_WEB: {
    minAppVersion: '1.0.0',
    forceUpdate: false,
    maintenanceMode: false,
    maintenanceMessage: '',
    support: { phone: '', whatsapp: '', email: 'support@fixkaro.in' },
    banners: [
      {
        id: 'b_web_welcome',
        title: 'Instant Home Services',
        subtitle: 'Book top verified technicians across Indore',
        imageUrl: 'https://cdn.fixkaro.in/banners/web_welcome.png',
        deepLink: '/categories/cleaning',
        order: 1,
        active: true,
        startDate: '',
        endDate: '',
        targetArea: '',
      },
    ],
    homeSections: [
      { key: 'hero', title: 'Hero Banner', visible: true, order: 1, image: '' },
      { key: 'categories', title: 'Services Directory', visible: true, order: 2, image: '' },
      { key: 'testimonials', title: 'Customer Reviews', visible: true, order: 3, image: '' },
    ],
    faqs: [
      { question: 'Is FixKaro available in my area?', answer: 'We currently serve all areas across Indore, Madhya Pradesh.', category: 'COVERAGE' },
    ],
    staticPages: {
      about: 'FixKaro web portal for booking instant verified home services.',
      terms: 'Web service agreement and customer terms.',
      privacy: 'Data privacy and cookie policy.',
      refund: 'Web booking cancellation and refund policy.',
    },
    uiStrings: {
      tagline: 'FixKaro - Verified Home Services at Your Doorstep',
      searchPlaceholder: 'What service do you need today?',
    },
    featureToggles: { expressDelivery: true, cashOnDelivery: true },
    referral: { title: 'Refer & Earn Rs 100', description: 'Invite friends and earn rewards.' },
  },
  WORKER_APP: {
    minAppVersion: '1.0.0',
    forceUpdate: false,
    maintenanceMode: false,
    maintenanceMessage: '',
    support: { phone: '', whatsapp: '', email: 'workers@fixkaro.in' },
    banners: [
      {
        id: 'b_worker_incentive',
        title: 'Partner Daily Bonus',
        subtitle: 'Complete 3 jobs today to unlock bonus payout',
        imageUrl: '',
        deepLink: '/earnings',
        order: 1,
        active: true,
        startDate: '',
        endDate: '',
        targetArea: '',
      },
    ],
    homeSections: [
      { key: 'today_jobs', title: "Today's Schedule", visible: true, order: 1, image: '' },
      { key: 'metrics', title: 'Performance Metrics', visible: true, order: 2, image: '' },
    ],
    dispatchRules: { radiusKm: 15, acceptTimeoutSeconds: 45, maxConcurrentJobs: 2 },
    cashLimitPaise: 500000,
    faqs: [
      { question: 'When do I get paid?', answer: 'Payouts are settled daily into your verified bank account.', category: 'PAYOUTS' },
      { question: 'What is cash-in-hand limit?', answer: 'Deposit collected cash when balance exceeds Rs 5,000 to receive new jobs.', category: 'RULES' },
    ],
    staticPages: {
      terms: 'Worker partner agreement and code of conduct.',
      privacy: 'Partner privacy and location tracking policy.',
    },
    uiStrings: {
      partnerWelcome: 'Welcome Partner',
      dutyToggleOn: 'You are online and receiving jobs',
      dutyToggleOff: 'Go online to start receiving booking requests',
    },
    featureToggles: { instantPayouts: true, proofUpload: true },
    referral: { title: 'Refer a Technician', description: 'Invite professional workers to join FixKaro.' },
  },
};

// Fallback in-memory stores if DB table not yet migrated
const memAppConfigs = new Map<string, any>();
const memAppConfigHistories: any[] = [];

Object.keys(DEFAULT_CONFIGS).forEach((k) => {
  memAppConfigs.set(k, {
    id: `mem_${k}`,
    app: k,
    version: 1,
    draftConfig: DEFAULT_CONFIGS[k],
    publishedConfig: DEFAULT_CONFIGS[k],
  });
});

export function filterActiveInScheduleBanners(banners: any[], now: Date = new Date(), targetArea?: string): any[] {
  if (!Array.isArray(banners)) return [];
  const nowMs = now.getTime();
  return banners.filter((b) => {
    if (!b || typeof b !== 'object') return false;
    if (b.active === false) return false;
    if (b.softDeleted === true) return false;
    if (b.startDate && typeof b.startDate === 'string' && b.startDate.trim()) {
      const s = b.startDate.trim();
      const startMs = new Date(s.length === 10 ? `${s}T00:00:00.000Z` : s).getTime();
      if (!isNaN(startMs) && nowMs < startMs) return false;
    }
    if (b.endDate && typeof b.endDate === 'string' && b.endDate.trim()) {
      const e = b.endDate.trim();
      const endMs = new Date(e.length === 10 ? `${e}T23:59:59.999Z` : e).getTime();
      if (!isNaN(endMs) && nowMs > endMs) return false;
    }
    if (targetArea && b.targetArea && typeof b.targetArea === 'string' && b.targetArea.trim()) {
      if (b.targetArea.trim().toUpperCase() !== targetArea.trim().toUpperCase()) return false;
    }
    return true;
  });
}

export async function seedAppConfigsIfMissing(prisma: any) {
  if (!prisma?.appConfig) return;
  for (const appKey of ['CUSTOMER_APP', 'CUSTOMER_WEB', 'WORKER_APP']) {
    try {
      const existing = await prisma.appConfig.findUnique({ where: { app: appKey as any } });
      if (!existing) {
        await prisma.appConfig.create({
          data: {
            app: appKey as any,
            version: 1,
            draftConfig: DEFAULT_CONFIGS[appKey],
            publishedConfig: DEFAULT_CONFIGS[appKey],
            publishedAt: new Date(),
          },
        });
      }
    } catch (_) {}
  }
}

export function registerAppControlPlaneRoutes(fastify: FastifyInstance) {
  const prismaInstance = (fastify as any).prisma;
  if (prismaInstance) {
    seedAppConfigsIfMissing(prismaInstance).catch(() => {});
  }

  const getActor = (req: any) => ({
    id: req.user?.userId || null,
    name: req.user?.fullName || req.user?.name || req.user?.phone || 'Admin',
  });

  const handleGetBanners = async (appTarget: string, request: FastifyRequest, reply: FastifyReply) => {
    const cleanApp = String(appTarget || '').toUpperCase();
    const parseTarget = appTargetSchema.safeParse(cleanApp);
    if (!parseTarget.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_APP_TARGET', message: 'Target must be CUSTOMER_APP, CUSTOMER_WEB, or WORKER_APP' },
      });
    }

    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    let configData = DEFAULT_CONFIGS[cleanApp];
    let version = 1;

    try {
      const record = await prisma?.appConfig?.findUnique({ where: { app: cleanApp } });
      if (record && record.publishedConfig) {
        configData = record.publishedConfig;
        version = record.version;
      }
    } catch (_) {}

    const targetArea = (request.query as any)?.area;
    const rawBanners = configData?.banners || [];
    const activeBanners = filterActiveInScheduleBanners(rawBanners, new Date(), targetArea);

    const responseBody = {
      success: true,
      data: {
        app: cleanApp,
        version,
        banners: activeBanners,
      },
    };

    const etag = `"${crypto.createHash('md5').update(JSON.stringify(responseBody)).digest('hex')}"`;
    reply.header('Cache-Control', 'public, max-age=60, s-maxage=300, stale-while-revalidate=86400');
    reply.header('ETag', etag);

    const ifNoneMatch = request.headers['if-none-match'];
    if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
      return reply.status(304).send();
    }

    return reply.status(200).send(responseBody);
  };

  // PUBLIC: GET /api/v1/banners (defaults to CUSTOMER_APP, supports ?app=...&area=...)
  fastify.get('/api/v1/banners', async (request: FastifyRequest, reply: FastifyReply) => {
    const { app = 'CUSTOMER_APP' } = (request.query as any) || {};
    return handleGetBanners(app, request, reply);
  });

  // PUBLIC: GET /api/v1/banners/:app
  fastify.get('/api/v1/banners/:app', async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    return handleGetBanners(app, request, reply);
  });

  // 1. PUBLIC: GET /api/v1/app-config/:app
  // Published config only, exact path public (R3), short cache & ETag (B1)
  fastify.get('/api/v1/app-config/:app', async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    const cleanApp = String(app || '').toUpperCase();

    const parseTarget = appTargetSchema.safeParse(cleanApp);
    if (!parseTarget.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_APP_TARGET', message: 'Target must be CUSTOMER_APP, CUSTOMER_WEB, or WORKER_APP' },
      });
    }

    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    let configData = DEFAULT_CONFIGS[cleanApp];
    let version = 1;

    try {
      const record = await prisma?.appConfig?.findUnique({ where: { app: cleanApp } });
      if (record && record.publishedConfig) {
        configData = record.publishedConfig;
        version = record.version;
      }
    } catch (_) {}

    // The WhatsApp support line comes from the server's settings unless admin has published one
    const whatsapp = process.env.SUPPORT_WHATSAPP_NUMBER?.trim();
    if (whatsapp && cleanApp !== 'WORKER_APP' && !configData?.support?.whatsapp) {
      configData = { ...configData, support: { ...(configData?.support ?? {}), whatsapp } };
    }

    const targetArea = (request.query as any)?.area;
    if (configData && Array.isArray(configData.banners)) {
      configData = {
        ...configData,
        banners: filterActiveInScheduleBanners(configData.banners, new Date(), targetArea),
      };
    }

    const responseBody = {
      success: true,
      data: {
        app: cleanApp,
        version,
        config: configData,
      },
    };

    // ETag & Cache-Control (public, max-age=60)
    const etag = `"${crypto.createHash('md5').update(JSON.stringify(responseBody)).digest('hex')}"`;
    reply.header('Cache-Control', 'public, max-age=60, s-maxage=300, stale-while-revalidate=86400');
    reply.header('ETag', etag);

    const ifNoneMatch = request.headers['if-none-match'];
    if (ifNoneMatch && (ifNoneMatch === etag || ifNoneMatch === `W/${etag}` || ifNoneMatch === '*')) {
      return reply.status(304).send();
    }

    return reply.status(200).send(responseBody);
  });

  // 2. ADMIN: GET /api/v1/admin/app-configs
  fastify.get('/api/v1/admin/app-configs', { preHandler: [requireAuth, requirePermission('content:view')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;

    try {
      const configs = await prisma?.appConfig?.findMany({
        orderBy: { app: 'asc' },
      });
      return reply.status(200).send({ success: true, data: configs || [] });
    } catch (_) {
      // Return defaults if not yet migrated
      const fallbackList = Object.keys(DEFAULT_CONFIGS).map(k => ({
        app: k,
        version: 1,
        draftConfig: DEFAULT_CONFIGS[k],
        publishedConfig: DEFAULT_CONFIGS[k],
      }));
      return reply.status(200).send({ success: true, data: fallbackList });
    }
  });

  // 3. ADMIN: GET /api/v1/admin/app-configs/:app
  fastify.get('/api/v1/admin/app-configs/:app', { preHandler: [requireAuth, requirePermission('content:view')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    const cleanApp = String(app || '').toUpperCase();
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;

    try {
      const config = await prisma?.appConfig?.findUnique({
        where: { app: cleanApp },
        include: { histories: { orderBy: { createdAt: 'desc' }, take: 20 } },
      });
      if (config) {
        const draft = (config.draftConfig && typeof config.draftConfig === 'object' && Object.keys(config.draftConfig).length > 0)
          ? config.draftConfig
          : DEFAULT_CONFIGS[cleanApp];
        const published = (config.publishedConfig && typeof config.publishedConfig === 'object' && Object.keys(config.publishedConfig).length > 0)
          ? config.publishedConfig
          : DEFAULT_CONFIGS[cleanApp];

        return reply.status(200).send({
          success: true,
          data: {
            ...config,
            draftConfig: draft,
            publishedConfig: published,
          },
        });
      }
    } catch (_) {}

    return reply.status(200).send({
      success: true,
      data: {
        app: cleanApp,
        version: 1,
        draftConfig: DEFAULT_CONFIGS[cleanApp],
        publishedConfig: DEFAULT_CONFIGS[cleanApp],
        histories: [],
      },
    });
  });

  // 4. ADMIN: POST /api/v1/admin/app-configs/:app/draft
  fastify.post('/api/v1/admin/app-configs/:app/draft', { preHandler: [requireAuth, requirePermission('content:edit')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    const cleanApp = String(app || '').toUpperCase();
    const actor = getActor(request);

    const parsed = updateDraftConfigSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { draftConfig, reason } = parsed.data;
    if (draftConfig.banners !== undefined && !Array.isArray(draftConfig.banners)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_BANNERS', message: 'draftConfig.banners must be an array' },
      });
    }
    if (draftConfig.homeSections !== undefined && !Array.isArray(draftConfig.homeSections)) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_HOME_SECTIONS', message: 'draftConfig.homeSections must be an array' },
      });
    }
    if (draftConfig.support !== undefined && (typeof draftConfig.support !== 'object' || Array.isArray(draftConfig.support))) {
      return reply.status(400).send({
        success: false,
        error: { code: 'INVALID_SUPPORT', message: 'draftConfig.support must be an object' },
      });
    }

    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;

    try {
      const current = await prisma.appConfig.upsert({
        where: { app: cleanApp as any },
        update: {
          draftConfig,
          updatedById: actor.id,
        },
        create: {
          app: cleanApp as any,
          draftConfig,
          publishedConfig: draftConfig,
          version: 1,
          updatedById: actor.id,
        },
      });

      await prisma.appConfigHistory.create({
        data: {
          appConfigId: current.id,
          action: 'DRAFT',
          config: draftConfig,
          version: current.version,
          reason,
          actorId: actor.id,
          actorName: actor.name,
        },
      });

      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `DRAFT_APP_CONFIG_${cleanApp}`,
            entityType: 'AppConfig',
            entityId: current.id,
            newState: { draftConfig, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: current });
    } catch (_) { rethrowIfDatabaseError(_);
      // In-memory fallback
      const current = memAppConfigs.get(cleanApp) || {
        id: `mem_${cleanApp}`,
        app: cleanApp,
        draftConfig: DEFAULT_CONFIGS[cleanApp],
        publishedConfig: DEFAULT_CONFIGS[cleanApp],
        version: 1,
      };
      current.draftConfig = draftConfig;
      memAppConfigs.set(cleanApp, current);
      memAppConfigHistories.unshift({
        appConfigId: current.id,
        action: 'DRAFT',
        config: draftConfig,
        version: current.version,
        reason,
        actorId: actor.id,
        actorName: actor.name,
        createdAt: new Date().toISOString(),
      });
      return reply.status(200).send({ success: true, data: current });
    }
  });

  // 5. ADMIN: POST /api/v1/admin/app-configs/:app/publish
  fastify.post('/api/v1/admin/app-configs/:app/publish', { preHandler: [requireAuth, requirePermission('content:publish')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    const cleanApp = String(app || '').toUpperCase();
    const actor = getActor(request);

    const parsed = publishConfigSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { reason } = parsed.data;
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;

    try {
      const current = await prisma.appConfig.findUnique({ where: { app: cleanApp as any } });
      if (!current) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'App config record not found' } });
      }

      const nextVersion = current.version + 1;
      const updated = await prisma.appConfig.update({
        where: { id: current.id },
        data: {
          publishedConfig: current.draftConfig,
          version: nextVersion,
          publishedById: actor.id,
          publishedAt: new Date(),
        },
      });

      await prisma.appConfigHistory.create({
        data: {
          appConfigId: current.id,
          action: 'PUBLISH',
          config: current.draftConfig,
          version: nextVersion,
          reason,
          actorId: actor.id,
          actorName: actor.name,
        },
      });

      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `PUBLISH_APP_CONFIG_${cleanApp}`,
            entityType: 'AppConfig',
            entityId: current.id,
            oldState: { version: current.version, publishedConfig: current.publishedConfig },
            newState: { version: nextVersion, publishedConfig: current.draftConfig, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: updated });
    } catch (_) { rethrowIfDatabaseError(_);
      // In-memory fallback
      const current = memAppConfigs.get(cleanApp) || {
        id: `mem_${cleanApp}`,
        app: cleanApp,
        draftConfig: DEFAULT_CONFIGS[cleanApp],
        publishedConfig: DEFAULT_CONFIGS[cleanApp],
        version: 1,
      };
      current.version += 1;
      current.publishedConfig = current.draftConfig;
      memAppConfigs.set(cleanApp, current);
      memAppConfigHistories.unshift({
        appConfigId: current.id,
        action: 'PUBLISH',
        config: current.publishedConfig,
        version: current.version,
        reason,
        actorId: actor.id,
        actorName: actor.name,
        createdAt: new Date().toISOString(),
      });
      return reply.status(200).send({ success: true, data: current });
    }
  });

  // 6. ADMIN: POST /api/v1/admin/app-configs/:app/rollback
  fastify.post('/api/v1/admin/app-configs/:app/rollback', { preHandler: [requireAuth, requirePermission('content:publish')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const { app } = request.params as any;
    const cleanApp = String(app || '').toUpperCase();
    const actor = getActor(request);

    const parsed = rollbackConfigSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { targetVersion, reason } = parsed.data;
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;

    try {
      const current = await prisma.appConfig.findUnique({ where: { app: cleanApp as any } });
      if (!current) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'App config record not found' } });
      }

      const historical = await prisma.appConfigHistory.findFirst({
        where: { appConfigId: current.id, version: targetVersion },
        orderBy: { createdAt: 'desc' },
      });

      if (!historical) {
        return reply.status(404).send({ success: false, error: { code: 'VERSION_NOT_FOUND', message: `Historical version ${targetVersion} not found` } });
      }

      const nextVersion = current.version + 1;
      const updated = await prisma.appConfig.update({
        where: { id: current.id },
        data: {
          draftConfig: historical.config,
          publishedConfig: historical.config,
          version: nextVersion,
          publishedById: actor.id,
          publishedAt: new Date(),
        },
      });

      await prisma.appConfigHistory.create({
        data: {
          appConfigId: current.id,
          action: 'ROLLBACK',
          config: historical.config,
          version: nextVersion,
          reason: `Rollback to version ${targetVersion}: ${reason}`,
          actorId: actor.id,
          actorName: actor.name,
        },
      });

      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `ROLLBACK_APP_CONFIG_${cleanApp}`,
            entityType: 'AppConfig',
            entityId: current.id,
            oldState: { version: current.version },
            newState: { version: nextVersion, rolledBackTo: targetVersion, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: updated });
    } catch (_) { rethrowIfDatabaseError(_);
      // In-memory fallback
      const current = memAppConfigs.get(cleanApp) || {
        id: `mem_${cleanApp}`,
        app: cleanApp,
        draftConfig: DEFAULT_CONFIGS[cleanApp],
        publishedConfig: DEFAULT_CONFIGS[cleanApp],
        version: 1,
      };
      current.version += 1;
      current.publishedConfig = DEFAULT_CONFIGS[cleanApp];
      current.draftConfig = DEFAULT_CONFIGS[cleanApp];
      memAppConfigs.set(cleanApp, current);
      memAppConfigHistories.unshift({
        appConfigId: current.id,
        action: 'ROLLBACK',
        config: current.publishedConfig,
        version: current.version,
        reason: `Rollback to version ${targetVersion}: ${reason}`,
        actorId: actor.id,
        actorName: actor.name,
        createdAt: new Date().toISOString(),
      });
      return reply.status(200).send({ success: true, data: current });
    }
  });

  // 7. ADMIN: POST /api/v1/admin/app-configs/reset-defaults (SUPER_ADMIN only)
  fastify.post('/api/v1/admin/app-configs/reset-defaults', { preHandler: [requireAuth, requireRole('SUPER_ADMIN')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const actor = getActor(request);
    const body = (request.body as any) || {};
    const reason = typeof body.reason === 'string' && body.reason.trim().length > 0 ? body.reason.trim() : 'Reset content to defaults by SUPER_ADMIN';

    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const apps = ['CUSTOMER_APP', 'CUSTOMER_WEB', 'WORKER_APP'];
    const results: any[] = [];

    for (const appKey of apps) {
      const cleanDefaults = DEFAULT_CONFIGS[appKey];
      try {
        const existing = await prisma?.appConfig?.findUnique({ where: { app: appKey as any } });
        const nextVersion = (existing?.version || 0) + 1;

        const updated = await prisma?.appConfig?.upsert({
          where: { app: appKey as any },
          update: {
            draftConfig: cleanDefaults,
            publishedConfig: cleanDefaults,
            version: nextVersion,
            publishedById: actor.id,
            publishedAt: new Date(),
          },
          create: {
            app: appKey as any,
            version: 1,
            draftConfig: cleanDefaults,
            publishedConfig: cleanDefaults,
            publishedById: actor.id,
            publishedAt: new Date(),
          },
        });

        if (updated) {
          await prisma?.appConfigHistory?.create({
            data: {
              appConfigId: updated.id,
              action: 'RESET_DEFAULTS',
              config: cleanDefaults,
              version: updated.version,
              reason,
              actorId: actor.id,
              actorName: actor.name,
            },
          });

          await prisma?.auditLog?.create({
            data: {
              actorId: actor.id,
              action: `RESET_APP_CONFIG_${appKey}`,
              entityType: 'AppConfig',
              entityId: updated.id,
              oldState: { version: existing?.version, publishedConfig: existing?.publishedConfig },
              newState: { version: updated.version, publishedConfig: cleanDefaults, reason },
              reason,
            },
          });
        }
        results.push(updated);
      } catch (_) { rethrowIfDatabaseError(_);
        const current = {
          id: `mem_${appKey}`,
          app: appKey,
          draftConfig: cleanDefaults,
          publishedConfig: cleanDefaults,
          version: ((memAppConfigs.get(appKey)?.version) || 0) + 1,
        };
        memAppConfigs.set(appKey, current);
        memAppConfigHistories.unshift({
          appConfigId: current.id,
          action: 'RESET_DEFAULTS',
          config: cleanDefaults,
          version: current.version,
          reason,
          actorId: actor.id,
          actorName: actor.name,
          createdAt: new Date().toISOString(),
        });
        results.push(current);
      }
    }

    return reply.status(200).send({
      success: true,
      message: 'Clean default configs successfully republished for all apps',
      data: results,
    });
  });
}
