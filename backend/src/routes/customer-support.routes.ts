import { FastifyInstance } from 'fastify';
import { customerSosHandler } from '../controllers/customer-sos.controller.js';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  createTicketHandler,
  getMyTicketsHandler,
  getTicketByIdHandler,
} from '../controllers/customer-support.controller.js';

export async function customerSupportRoutes(fastify: FastifyInstance) {
  fastify.post('/api/v1/customer/sos', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, customerSosHandler);
  fastify.post('/api/v1/customer/support/tickets', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, createTicketHandler);
  fastify.get('/api/v1/customer/support/tickets', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, getMyTicketsHandler);
  fastify.get('/api/v1/customer/support/tickets/:ticketId', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, getTicketByIdHandler);
}
