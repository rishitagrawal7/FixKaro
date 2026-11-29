import { FastifyInstance, FastifyRequest, FastifyReply } from 'fastify';
import { z, ZodSchema } from 'zod';
import { requireAuth, requirePermission, requireRole } from '../middleware/auth.middleware.js';
import { rethrowIfPrismaError } from './prisma-error.util.js';

export interface AdminResourceOptions<TCreate = any, TUpdate = any> {
  resourceName: string; // e.g. 'coupons', 'categories'
  moduleName: string;   // e.g. 'catalog', 'money'
  entityType: string;   // e.g. 'Coupon'
  modelName: string;    // prisma model delegate key, e.g. 'coupon'
  createSchema: ZodSchema<TCreate>;
  updateSchema: ZodSchema<TUpdate>;
  searchFields?: string[];
  filterFields?: string[];
  defaultSort?: { field: string; direction: 'asc' | 'desc' };
  supportsSoftDelete?: boolean;
  supportsToggle?: boolean;
  toggleField?: string;
  idField?: string;
}

export function registerAdminResource(fastify: FastifyInstance, options: AdminResourceOptions) {
  const {
    resourceName,
    moduleName,
    entityType,
    modelName,
    createSchema,
    updateSchema,
    searchFields = ['name', 'title', 'code'],
    filterFields = ['status', 'type', 'category'],
    defaultSort = { field: 'createdAt', direction: 'desc' },
    supportsSoftDelete = true,
    supportsToggle = true,
    toggleField = 'isActive',
    idField = 'id',
  } = options;

  const basePath = `/api/v1/admin/${resourceName}`;

  // Helper to extract actor details
  function getActor(req: any) {
    return {
      id: req.user?.userId || null,
      name: req.user?.fullName || req.user?.name || req.user?.phone || 'Admin',
    };
  }

  // 1. LIST / SEARCH / PAGINATE
  fastify.get(basePath, { preHandler: [requireAuth, requirePermission(`${moduleName}:view`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const query = (request.query as any) || {};

    const page = Math.max(1, parseInt(query.page || '1', 10));
    const limit = Math.min(100, Math.max(1, parseInt(query.limit || '20', 10)));
    const skip = (page - 1) * limit;

    const where: any = {};
    if (supportsSoftDelete) {
      where.deletedAt = null;
    }

    if (query.search && searchFields.length > 0) {
      const s = String(query.search).trim();
      where.OR = searchFields.map(f => ({ [f]: { contains: s, mode: 'insensitive' } }));
    }

    for (const f of filterFields) {
      if (query[f] !== undefined && query[f] !== '') {
        where[f] = query[f];
      }
    }

    try {
      const delegate = prisma[modelName];
      if (!delegate) {
        return reply.status(500).send({ success: false, error: { code: 'MODEL_NOT_FOUND', message: `Prisma delegate ${modelName} not found` } });
      }

      const [records, total] = await Promise.all([
        delegate.findMany({
          where,
          skip,
          take: limit,
          orderBy: { [defaultSort.field]: defaultSort.direction },
        }),
        delegate.count({ where }),
      ]);

      return reply.status(200).send({
        success: true,
        data: records,
        meta: {
          page,
          limit,
          total,
          pages: Math.ceil(total / limit),
        },
      });
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
    }
  });

  // 2. CSV EXPORT
  fastify.get(`${basePath}/export`, { preHandler: [requireAuth, requirePermission(`${moduleName}:export`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const delegate = prisma[modelName];
    const actor = getActor(request);

    try {
      const records = await delegate.findMany({
        where: supportsSoftDelete ? { deletedAt: null } : {},
        take: 2000,
        orderBy: { [defaultSort.field]: defaultSort.direction },
      });

      // Audit Log for export
      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `EXPORT_${entityType.toUpperCase()}_CSV`,
            entityType,
            entityId: 'ALL',
            reason: (request.query as any)?.reason || 'Bulk export CSV',
          },
        });
      } catch (_) {}

      if (records.length === 0) {
        reply.header('Content-Type', 'text/csv');
        reply.header('Content-Disposition', `attachment; filename="${resourceName}.csv"`);
        return reply.send('id\n');
      }

      const keys = Object.keys(records[0]);
      const csvLines = [keys.join(',')];
      for (const r of records) {
        csvLines.push(keys.map(k => JSON.stringify(r[k] ?? '')).join(','));
      }

      reply.header('Content-Type', 'text/csv');
      reply.header('Content-Disposition', `attachment; filename="${resourceName}.csv"`);
      return reply.send(csvLines.join('\n'));
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'EXPORT_ERROR', message: err.message } });
    }
  });

  // 3. GET SINGLE
  fastify.get(`${basePath}/:id`, { preHandler: [requireAuth, requirePermission(`${moduleName}:view`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const { id } = request.params as any;
    const delegate = prisma[modelName];

    try {
      const record = await delegate.findUnique({ where: { [idField]: id } });
      if (!record || (supportsSoftDelete && record.deletedAt)) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `${entityType} with id '${id}' not found` } });
      }
      return reply.status(200).send({ success: true, data: record });
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'DB_ERROR', message: err.message } });
    }
  });

  // 4. CREATE
  fastify.post(basePath, { preHandler: [requireAuth, requirePermission(`${moduleName}:create`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const delegate = prisma[modelName];
    const actor = getActor(request);

    const parsed = createSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { reason, ...data } = parsed.data as any;

    try {
      const created = await delegate.create({ data });

      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `CREATE_${entityType.toUpperCase()}`,
            entityType,
            entityId: created[idField] || 'NEW',
            newState: { ...created, actorName: actor.name, reason },
            reason: reason || 'Created via Admin API',
          },
        });
      } catch (_) {}

      return reply.status(201).send({ success: true, data: created });
    } catch (err: any) {
      return reply.status(500).send({ success: false, error: { code: 'CREATE_FAILED', message: err.message } });
    }
  });

  // 5. UPDATE
  fastify.patch(`${basePath}/:id`, { preHandler: [requireAuth, requirePermission(`${moduleName}:edit`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
    const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
    const delegate = prisma[modelName];
    const { id } = request.params as any;
    const actor = getActor(request);

    const parsed = updateSchema.safeParse(request.body);
    if (!parsed.success) {
      return reply.status(400).send({
        success: false,
        error: { code: 'VALIDATION_ERROR', message: parsed.error.errors.map(e => e.message).join(', ') },
      });
    }

    const { reason, ...updates } = parsed.data as any;

    try {
      const existing = await delegate.findUnique({ where: { [idField]: id } });
      if (!existing || (supportsSoftDelete && existing.deletedAt)) {
        return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `${entityType} with id '${id}' not found` } });
      }

      const updated = await delegate.update({
        where: { [idField]: id },
        data: updates,
      });

      try {
        await prisma.auditLog.create({
          data: {
            actorId: actor.id,
            action: `UPDATE_${entityType.toUpperCase()}`,
            entityType,
            entityId: id,
            oldState: existing,
            newState: { ...updated, actorName: actor.name, reason },
            reason: reason || 'Updated via Admin API',
          },
        });
      } catch (_) {}

      return reply.status(200).send({ success: true, data: updated });
    } catch (err: any) {
      rethrowIfPrismaError(err);
      return reply.status(500).send({ success: false, error: { code: 'UPDATE_FAILED', message: err.message } });
    }
  });

  // 6. TOGGLE STATUS
  if (supportsToggle) {
    fastify.post(`${basePath}/:id/toggle`, { preHandler: [requireAuth, requirePermission(`${moduleName}:edit`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
      const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
      const delegate = prisma[modelName];
      const { id } = request.params as any;
      const actor = getActor(request);
      const reason = (request.body as any)?.reason || 'Status toggled via Admin';

      try {
        const existing = await delegate.findUnique({ where: { [idField]: id } });
        if (!existing) {
          return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `${entityType} not found` } });
        }

        const currentVal = existing[toggleField];
        let newVal: any;
        if (typeof currentVal === 'boolean') {
          newVal = !currentVal;
        } else if (typeof currentVal === 'string') {
          newVal = currentVal.toUpperCase() === 'ACTIVE' ? 'INACTIVE' : 'ACTIVE';
        } else {
          newVal = !currentVal;
        }

        const updated = await delegate.update({
          where: { [idField]: id },
          data: { [toggleField]: newVal },
        });

        try {
          await prisma.auditLog.create({
            data: {
              actorId: actor.id,
              action: `TOGGLE_${entityType.toUpperCase()}_STATUS`,
              entityType,
              entityId: id,
              oldState: { [toggleField]: currentVal },
              newState: { [toggleField]: newVal, actorName: actor.name, reason },
              reason,
            },
          });
        } catch (_) {}

        return reply.status(200).send({ success: true, data: updated });
      } catch (err: any) {
        rethrowIfPrismaError(err);
        return reply.status(500).send({ success: false, error: { code: 'TOGGLE_FAILED', message: err.message } });
      }
    });
  }

  // 7. SOFT DELETE
  if (supportsSoftDelete) {
    fastify.delete(`${basePath}/:id`, { preHandler: [requireAuth, requirePermission(`${moduleName}:delete`)] }, async (request: FastifyRequest, reply: FastifyReply) => {
      const prisma = (fastify as any).prisma || (request as any).server?.prisma || (request as any).prisma;
      const delegate = prisma[modelName];
      const { id } = request.params as any;
      const actor = getActor(request);
      const reason = (request.query as any)?.reason || (request.body as any)?.reason || 'Soft deleted via Admin';

      try {
        const existing = await delegate.findUnique({ where: { [idField]: id } });
        if (!existing || existing.deletedAt) {
          return reply.status(404).send({ success: false, error: { code: 'NOT_FOUND', message: `${entityType} not found` } });
        }

        const updated = await delegate.update({
          where: { [idField]: id },
          data: { deletedAt: new Date() },
        });

        try {
          await prisma.auditLog.create({
            data: {
              actorId: actor.id,
              action: `SOFT_DELETE_${entityType.toUpperCase()}`,
              entityType,
              entityId: id,
              oldState: existing,
              newState: { deletedAt: updated.deletedAt, actorName: actor.name, reason },
              reason,
            },
          });
        } catch (_) {}

        return reply.status(200).send({ success: true, message: `${entityType} soft deleted successfully.` });
      } catch (err: any) {
        rethrowIfPrismaError(err);
        return reply.status(500).send({ success: false, error: { code: 'DELETE_FAILED', message: err.message } });
      }
    });
  }
}
