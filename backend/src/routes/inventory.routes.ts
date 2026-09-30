import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  getInventoryDashboardHandler,
  getInventoryPartsHandler,
  createInventoryPartHandler,
  adjustStockHandler,
  getInventoryLedgerHandler,
  recordJobMaterialUsageHandler,
} from '../controllers/inventory.controller.js';

export async function inventoryRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/admin/inventory/dashboard', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getInventoryDashboardHandler);
  fastify.get('/api/v1/admin/inventory/parts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getInventoryPartsHandler);
  fastify.post('/api/v1/admin/inventory/parts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, createInventoryPartHandler);
  fastify.post('/api/v1/admin/inventory/parts/:id/adjust', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, adjustStockHandler);
  fastify.get('/api/v1/admin/inventory/ledger', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getInventoryLedgerHandler);
  fastify.post('/api/v1/worker/job-materials', { preHandler: [requireAuth, requireRole('WORKER')] }, recordJobMaterialUsageHandler);
}
