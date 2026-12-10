import { FastifyInstance } from 'fastify';
import { getCouponsHandler, validateCouponHandler } from '../controllers/coupon.controller.js';

export async function couponRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/coupons', getCouponsHandler);
  fastify.post('/api/v1/coupons/validate', validateCouponHandler);
}
