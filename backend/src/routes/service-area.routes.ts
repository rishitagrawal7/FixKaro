import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  checkPincodeCoverageHandler,
  getAdminCitiesHandler,
  createAdminCityHandler,
  updateAdminCityHandler,
  getAdminServiceAreasHandler,
  createAdminServiceAreaHandler,
  updateAdminServiceAreaHandler,
} from '../controllers/service-area.controller.js';

export async function serviceAreaRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/service-areas/check', checkPincodeCoverageHandler);

  fastify.get('/api/v1/admin/service-cities', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getAdminCitiesHandler);
  fastify.post('/api/v1/admin/service-cities', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, createAdminCityHandler);
  fastify.patch('/api/v1/admin/service-cities/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, updateAdminCityHandler);

  fastify.get('/api/v1/admin/service-areas', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getAdminServiceAreasHandler);
  fastify.post('/api/v1/admin/service-areas', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, createAdminServiceAreaHandler);
  fastify.patch('/api/v1/admin/service-areas/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, updateAdminServiceAreaHandler);
}
