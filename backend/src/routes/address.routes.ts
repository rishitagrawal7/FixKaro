import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  getCustomerAddressesHandler,
  createAddressHandler,
  updateAddressHandler,
  deleteAddressHandler,
  setDefaultAddressHandler,
} from '../controllers/address.controller.js';

export async function addressRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/addresses', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, getCustomerAddressesHandler);
  fastify.post('/api/v1/addresses', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, createAddressHandler);
  fastify.patch('/api/v1/addresses/:id', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, updateAddressHandler);
  fastify.delete('/api/v1/addresses/:id', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, deleteAddressHandler);
  fastify.patch('/api/v1/addresses/:id/default', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, setDefaultAddressHandler);
}
