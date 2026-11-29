import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';
import {
  getWarrantyEligibilityHandler,
  createWarrantyClaimHandler,
  getCustomerWarrantyClaimsHandler,
  getAdminWarrantyClaimsHandler,
  updateAdminWarrantyClaimStatusHandler,
  workerCompleteWarrantyReworkHandler,
} from '../controllers/warranty.controller.js';

export async function warrantyRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/bookings/:id/warranty-eligibility', { preHandler: [requireAuth] }, getWarrantyEligibilityHandler);
  fastify.post('/api/v1/customer/warranty-claims', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, createWarrantyClaimHandler);
  fastify.get('/api/v1/customer/warranty-claims', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, getCustomerWarrantyClaimsHandler);

  fastify.get('/api/v1/admin/warranty-claims', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF'), requirePermission('disputes:view')] }, getAdminWarrantyClaimsHandler);
  fastify.patch('/api/v1/admin/warranty-claims/:id/status', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF'), requirePermission('disputes:edit')] }, updateAdminWarrantyClaimStatusHandler);

  fastify.post('/api/v1/worker/warranty-jobs/:id/complete', { preHandler: [requireAuth, requireRole('WORKER')] }, workerCompleteWarrantyReworkHandler);
}
