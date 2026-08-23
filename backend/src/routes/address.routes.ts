import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
import {
  getCustomerAddressesHandler,
  createAddressHandler,
  updateAddressHandler,
  deleteAddressHandler,
  setDefaultAddressHandler,
} from '../controllers/address.controller.js';

export async function addressRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/addresses', { preHandler: [requireAuth] }, getCustomerAddressesHandler);
  fastify.post('/api/v1/addresses', { preHandler: [requireAuth] }, createAddressHandler);
  fastify.patch('/api/v1/addresses/:id', { preHandler: [requireAuth] }, updateAddressHandler);
  fastify.delete('/api/v1/addresses/:id', { preHandler: [requireAuth] }, deleteAddressHandler);
  fastify.patch('/api/v1/addresses/:id/default', { preHandler: [requireAuth] }, setDefaultAddressHandler);
}
