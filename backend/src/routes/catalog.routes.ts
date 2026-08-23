import { FastifyInstance } from 'fastify';
import {
  getCategoriesHandler,
  getServicesHandler,
  getServiceByIdHandler,
  getServiceAreaByPincodeHandler,
  checkPreBookingEligibilityHandler,
} from '../controllers/catalog.controller.js';

export async function catalogRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/categories', getCategoriesHandler);
  fastify.get('/api/v1/services', getServicesHandler);
  fastify.get('/api/v1/services/:id', getServiceByIdHandler);
  fastify.get('/api/v1/service-areas/:pincode', getServiceAreaByPincodeHandler);
  fastify.post('/api/v1/service-areas/check-eligibility', checkPreBookingEligibilityHandler);
}
