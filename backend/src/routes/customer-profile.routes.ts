import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  getProfileHandler,
  updateProfileHandler,
  registerCustomerFcmTokenHandler,
  requestCustomerAccountDeletionHandler
} from '../controllers/customer-profile.controller.js';

export async function customerProfileRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/profile', { preHandler: [requireAuth] }, getProfileHandler);
  fastify.patch('/api/v1/profile', { preHandler: [requireAuth] }, updateProfileHandler);
  fastify.post('/api/v1/customer/notifications/fcm-token', { preHandler: [requireAuth] }, registerCustomerFcmTokenHandler);
  fastify.delete('/api/v1/profile', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, requestCustomerAccountDeletionHandler);
  fastify.post('/api/v1/profile/account/delete', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, requestCustomerAccountDeletionHandler);
}
