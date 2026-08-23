import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
import {
  createRazorpayOrderHandler,
  verifyPaymentHandler,
  retryPaymentOrderHandler,
  processRefundHandler,
  getPaymentHistoryHandler,
  razorpayWebhookHandler,
  generatePaymentReceiptHandler,
  getSavedPaymentMethodsHandler,
  addSavedPaymentMethodHandler,
  setDefaultSavedPaymentMethodHandler,
  deleteSavedPaymentMethodHandler,
  reconcilePaymentHandler
} from '../controllers/payment.controller.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';

export async function paymentRoutes(fastify: FastifyInstance) {
  const paymentOrderLimiter = createRateLimiter({ maxRequests: 30, windowMs: 60000 });

  fastify.post(
    '/api/v1/payments/razorpay/order',
    { preHandler: [requireAuth, paymentOrderLimiter] },
    createRazorpayOrderHandler
  );
  fastify.post(
    '/api/v1/payments/create-order',
    { preHandler: [requireAuth, paymentOrderLimiter] },
    createRazorpayOrderHandler
  );
  fastify.post(
    '/api/v1/payments/verify',
    { preHandler: [requireAuth] },
    verifyPaymentHandler
  );
  fastify.post(
    '/api/v1/payments/retry',
    { preHandler: [requireAuth, paymentOrderLimiter] },
    retryPaymentOrderHandler
  );
  fastify.post(
    '/api/v1/payments/refund',
    { preHandler: [requireAuth] },
    processRefundHandler
  );
  fastify.get(
    '/api/v1/payments/history',
    { preHandler: [requireAuth] },
    getPaymentHistoryHandler
  );

  // Payment Receipts
  fastify.get(
    '/api/v1/payments/:id/receipt',
    { preHandler: [requireAuth] },
    generatePaymentReceiptHandler
  );

  // Saved Payment Methods
  fastify.get(
    '/api/v1/payments/saved-methods',
    { preHandler: [requireAuth] },
    getSavedPaymentMethodsHandler
  );
  fastify.post(
    '/api/v1/payments/saved-methods',
    { preHandler: [requireAuth] },
    addSavedPaymentMethodHandler
  );
  fastify.patch(
    '/api/v1/payments/saved-methods/:id/default',
    { preHandler: [requireAuth] },
    setDefaultSavedPaymentMethodHandler
  );
  fastify.delete(
    '/api/v1/payments/saved-methods/:id',
    { preHandler: [requireAuth] },
    deleteSavedPaymentMethodHandler
  );

  // Reconciliation (admin-ready, requires auth)
  fastify.post(
    '/api/v1/payments/reconcile',
    { preHandler: [requireAuth] },
    reconcilePaymentHandler
  );

  fastify.post('/api/v1/payments/razorpay/webhook', razorpayWebhookHandler);
}

