import { FastifyInstance } from 'fastify';
import {
  requestOtpHandler,
  verifyOtpHandler,
  refreshTokenHandler,
  logoutHandler
} from '../controllers/auth.controller.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';

export async function authRoutes(fastify: FastifyInstance) {
  const otpRequestLimiter = createRateLimiter({ maxRequests: 5, windowMs: 60000 });
  const otpVerifyLimiter = createRateLimiter({ maxRequests: 10, windowMs: 60000 });
  const refreshLimiter = createRateLimiter({ maxRequests: 20, windowMs: 60000 });

  fastify.post('/api/v1/auth/request-otp', { preHandler: [otpRequestLimiter] }, requestOtpHandler);
  fastify.post('/api/v1/auth/verify-otp', { preHandler: [otpVerifyLimiter] }, verifyOtpHandler);
  fastify.post('/api/v1/auth/refresh', { preHandler: [refreshLimiter] }, refreshTokenHandler);
  fastify.post('/api/v1/auth/logout', logoutHandler);
}
