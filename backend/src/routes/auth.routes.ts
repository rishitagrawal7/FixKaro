import { FastifyInstance } from 'fastify';
import {
  requestOtpHandler,
  verifyOtpHandler,
  refreshTokenHandler,
  logoutHandler
} from '../controllers/auth.controller.js';
import { truecallerHandlers } from '../controllers/truecaller-auth.controller.js';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { approvePairingHandler, createPairingHandler, pollPairingHandler, previewPairingHandler } from '../controllers/qr-login.controller.js';
import {
  stepUpOtpRequestHandler, stepUpOtpVerifyHandler, stepUpTruecallerStateHandler, stepUpTruecallerVerifyHandler
} from '../controllers/step-up.controller.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';

export async function authRoutes(fastify: FastifyInstance) {
  const otpRequestLimiter = createRateLimiter({ maxRequests: 5, windowMs: 60000 });
  const otpVerifyLimiter = createRateLimiter({ maxRequests: 10, windowMs: 60000 });
  const refreshLimiter = createRateLimiter({ maxRequests: 20, windowMs: 60000 });

  fastify.post('/api/v1/auth/request-otp', { preHandler: [otpRequestLimiter] }, requestOtpHandler);
  fastify.post('/api/v1/auth/verify-otp', { preHandler: [otpVerifyLimiter] }, verifyOtpHandler);
  // Truecaller 1-tap (off unless the admin flag is on)
  const customerTruecaller = truecallerHandlers('CUSTOMER');
  fastify.post('/api/v1/auth/truecaller/state', customerTruecaller.stateHandler);
  fastify.post('/api/v1/auth/truecaller/verify', customerTruecaller.verifyHandler);

  // Sign in on a computer by scanning a QR with the customer app (off unless login_qr_web_enabled)
  fastify.post('/api/v1/auth/qr/pairings', createPairingHandler);
  fastify.post('/api/v1/auth/qr/pairings/poll', pollPairingHandler);
  fastify.post('/api/v1/customer/qr/preview', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, previewPairingHandler);
  fastify.post('/api/v1/customer/qr/approve', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, approvePairingHandler);

  // Step-up: a fresh proof for bank details, payouts and account deletion (off unless login_step_up_enabled)
  fastify.post('/api/v1/auth/step-up/truecaller/state', { preHandler: [requireAuth] }, stepUpTruecallerStateHandler);
  fastify.post('/api/v1/auth/step-up/truecaller/verify', { preHandler: [requireAuth] }, stepUpTruecallerVerifyHandler);
  fastify.post('/api/v1/auth/step-up/otp/request', { preHandler: [requireAuth] }, stepUpOtpRequestHandler);
  fastify.post('/api/v1/auth/step-up/otp/verify', { preHandler: [requireAuth] }, stepUpOtpVerifyHandler);
  fastify.post('/api/v1/auth/refresh', { preHandler: [refreshLimiter] }, refreshTokenHandler);
  fastify.post('/api/v1/auth/logout', logoutHandler);
}
