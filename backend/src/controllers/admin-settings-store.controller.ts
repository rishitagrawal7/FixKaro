import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { z } from 'zod';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';
import { rethrowIfPrismaError } from '../utils/prisma-error.util.js';

const draftSettingSchema = z.object({
  namespace: z.string().min(1).max(50),
  key: z.string().min(1).max(100),
  draftValue: z.any(),
  description: z.string().optional(),
  reason: z.string().min(1, 'Reason required for setting change'),
});

const publishSettingSchema = z.object({
  reason: z.string().min(1, 'Reason required for publish'),
});

const rollbackSettingSchema = z.object({
  targetVersion: z.number().int().positive('targetVersion must be a positive integer'),
  reason: z.string().min(1, 'Reason required for rollback'),
});

export function registerSettingsStoreRoutes(fastify: FastifyInstance) {
  const getActor = (req: any) => ({
    id: req.user?.userId || null,
    name: req.user?.fullName || req.user?.name || req.user?.phone || 'Admin',
  });

  // 1. GET ALL SETTINGS OR BY NAMESPACE
  fastify.get('/api/v1/admin/settings-store', { preHandler: [requireAuth, requirePermission('settings:view')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { namespace } = (request.query as any) || {};

    try {
      const where: any = {};
      if (namespace) where.namespace = namespace;

      const settings = await prisma.adminSetting.findMany({
        where,
        orderBy: [{ namespace: 'asc' }, { key: 'asc' }],
      });
      return reply.status(200).send({ success: true, data: settings });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
    }
  });

  // 2. GET SINGLE SETTING BY NAMESPACE & KEY
  fastify.get('/api/v1/admin/settings-store/:namespace/:key', { preHandler: [requireAuth, requirePermission('settings:view')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { namespace, key } = request.params as any;

    try {
      const setting = await prisma.adminSetting.findUnique({
        where: { namespace_key: { namespace, key } },
        include: { histories: { orderBy: { createdAt: 'desc' }, take: 20 } },
      });

      if (!setting) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `Setting ${namespace}:${key} not found` } });
      }
      return reply.status(200).send({ success: true, data: setting });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
    }
  });

  // 3. SAVE DRAFT
  fastify.post('/api/v1/admin/settings-store/draft', { preHandler: [requireAuth, requirePermission('settings:edit')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const parsed = draftSettingSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') } });
    }

    const { namespace, key, draftValue, description, reason } = parsed.data;
    const actor = getActor(request);

    try {
      const setting = await prisma.adminSetting.upsert({
        where: { namespace_key: { namespace, key } },
        update: {
          draftValue,
          description: description || undefined,
          updatedById: actor.id,
        },
        create: {
          namespace,
          key,
          draftValue,
          description,
          updatedById: actor.id,
        },
      });

      // Record history
      await prisma.adminSettingHistory.create({
        data: {
          settingId: setting.id,
          action: 'DRAFT',
          value: draftValue,
          version: setting.version,
          reason,
          actorId: actor.id,
          actorName: actor.name,
        },
      });

      // Audit Log
      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: 'DRAFT_SETTING',
            entityType: 'AdminSetting',
            entityId: setting.id,
            newState: { namespace, key, draftValue, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: setting });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'SAVE_DRAFT_FAILED', message: err.message } });
    }
  });

  // 4. PUBLISH DRAFT -> PUBLISHED VALUE (Increment version)
  fastify.post('/api/v1/admin/settings-store/:id/publish', { preHandler: [requireAuth, requirePermission('settings:publish')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { id } = request.params as any;
    const parsed = publishSettingSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') } });
    }

    const { reason } = parsed.data;
    const actor = getActor(request);

    try {
      const existing = await prisma.adminSetting.findUnique({ where: { id } });
      if (!existing) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Setting not found' } });
      }

      if (existing.draftValue === null || existing.draftValue === undefined) {
        return reply.status(400).send({ success: false, error: { code: 'NO_DRAFT', message: 'No draft value available to publish' } });
      }

      const nextVersion = existing.version + 1;
      const updated = await prisma.adminSetting.update({
        where: { id },
        data: {
          publishedValue: existing.draftValue,
          version: nextVersion,
          publishedById: actor.id,
          publishedAt: new Date(),
        },
      });

      // History
      await prisma.adminSettingHistory.create({
        data: {
          settingId: id,
          action: 'PUBLISH',
          value: existing.draftValue,
          version: nextVersion,
          reason,
          actorId: actor.id,
          actorName: actor.name,
        },
      });

      // Audit Log
      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: 'PUBLISH_SETTING',
            entityType: 'AdminSetting',
            entityId: id,
            oldState: { publishedValue: existing.publishedValue, version: existing.version },
            newState: { publishedValue: existing.draftValue, version: nextVersion, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: updated });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'PUBLISH_FAILED', message: err.message } });
    }
  });

  // 5. ROLLBACK TO SPECIFIC VERSION
  fastify.post('/api/v1/admin/settings-store/:id/rollback', { preHandler: [requireAuth, requirePermission('settings:publish')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { id } = request.params as any;
    const parsed = rollbackSettingSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({ success: false, error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') } });
    }

    const { targetVersion, reason } = parsed.data;
    const actor = getActor(request);

    try {
      const existing = await prisma.adminSetting.findUnique({ where: { id } });
      if (!existing) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: 'Setting not found' } });
      }

      const historical = await prisma.adminSettingHistory.findFirst({
        where: { settingId: id, version: targetVersion },
        orderBy: { createdAt: 'desc' },
      });

      if (!historical) {
        return reply.status(404).send({ success: false, error: { code: 'VERSION_NOT_FOUND', message: `Historical version ${targetVersion} not found` } });
      }

      const nextVersion = existing.version + 1;
      const updated = await prisma.adminSetting.update({
        where: { id },
        data: {
          draftValue: historical.value,
          publishedValue: historical.value,
          version: nextVersion,
          publishedById: actor.id,
          publishedAt: new Date(),
        },
      });

      await prisma.adminSettingHistory.create({
        data: {
          settingId: id,
          action: 'ROLLBACK',
          value: historical.value,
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
            action: 'ROLLBACK_SETTING',
            entityType: 'AdminSetting',
            entityId: id,
            oldState: { version: existing.version, publishedValue: existing.publishedValue },
            newState: { version: nextVersion, publishedValue: historical.value, targetVersion, reason },
            reason,
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: updated });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'ROLLBACK_FAILED', message: err.message } });
    }
  });

  // 6. GET HISTORY FOR A SETTING
  fastify.get('/api/v1/admin/settings-store/:id/history', { preHandler: [requireAuth, requirePermission('settings:view')] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { id } = request.params as any;

    try {
      const history = await prisma.adminSettingHistory.findMany({
        where: { settingId: id },
        orderBy: { createdAt: 'desc' },
      });
      return reply.status(200).send({ success: true, data: history });
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
    }
  });
}
