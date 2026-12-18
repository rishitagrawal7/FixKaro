import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { UserRole } from '@prisma/client';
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
import {
  customerRequestCashCollectionHandler,
  workerConfirmCashCollectionHandler
} from '../controllers/cash-collection.controller.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';
import { createYoupiOrderHandler, switchToCashHandler, youpiHeartbeatHandler, youpiStatusHandler, youpiWebhookHandler } from '../controllers/youpi.controller.js';

import { idempotent } from '../services/request-idempotency.service.js';

export async function paymentRoutes(fastify: FastifyInstance) {
  const paymentOrderLimiter = createRateLimiter({ maxRequests: 30, windowMs: 60000 });
  const customerPaymentAuth = [requireAuth, requireRole('CUSTOMER', 'ADMIN')];

  fastify.post(
    '/api/v1/payments/razorpay/order',
    { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN'), paymentOrderLimiter] },
    createRazorpayOrderHandler
  );
  fastify.post(
    '/api/v1/payments/create-order',
    { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN'), paymentOrderLimiter] },
    createRazorpayOrderHandler
  );
  fastify.post(
    '/api/v1/payments/verify',
    { preHandler: customerPaymentAuth },
    verifyPaymentHandler
  );
  fastify.post(
    '/api/v1/payments/retry',
    { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN'), paymentOrderLimiter] },
    retryPaymentOrderHandler
  );
  // Admin only: customers are refunded automatically when they cancel
  fastify.post(
    '/api/v1/payments/refund',
    { preHandler: [requireAuth, requireRole('ADMIN')] },
    processRefundHandler
  );
  fastify.get(
    '/api/v1/payments/history',
    { preHandler: customerPaymentAuth },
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
    { preHandler: customerPaymentAuth },
    getSavedPaymentMethodsHandler
  );
  fastify.post(
    '/api/v1/payments/saved-methods',
    { preHandler: customerPaymentAuth },
    addSavedPaymentMethodHandler
  );
  fastify.patch(
    '/api/v1/payments/saved-methods/:id/default',
    { preHandler: customerPaymentAuth },
    setDefaultSavedPaymentMethodHandler
  );
  fastify.delete(
    '/api/v1/payments/saved-methods/:id',
    { preHandler: customerPaymentAuth },
    deleteSavedPaymentMethodHandler
  );

  // Reconciliation (strictly admin/staff only)
  fastify.post(
    '/api/v1/payments/reconcile',
    { preHandler: [requireAuth, requireRole(UserRole.ADMIN, UserRole.STAFF)] },
    reconcilePaymentHandler
  );

  // Cash Collection Request (Customer) and Confirmation (Worker/Admin)
  fastify.post(
    '/api/v1/cash-collections/request',
    { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN'), idempotent('cash-request')] },
    customerRequestCashCollectionHandler
  );
  fastify.post(
    '/api/v1/cash-collections/confirm',
    { preHandler: [requireAuth, requireRole('WORKER', 'ADMIN', 'STAFF'), idempotent('cash-confirm')] },
    workerConfirmCashCollectionHandler
  );

  // YouPI (off unless the flag is on and the sandbox or capped-pilot rules are met)
  fastify.get('/api/v1/public/youpi-status', { preHandler: [createRateLimiter({ maxRequests: 30, windowMs: 60000 })] }, youpiStatusHandler);
  fastify.post('/api/v1/payments/youpi/switch-to-cash', { preHandler: [requireAuth, requireRole('CUSTOMER'), paymentOrderLimiter] }, switchToCashHandler);
  fastify.post('/api/v1/payments/youpi/heartbeat', youpiHeartbeatHandler);
  fastify.post('/api/v1/payments/youpi/create-order', { preHandler: [requireAuth, requireRole('CUSTOMER'), paymentOrderLimiter] }, createYoupiOrderHandler);
  fastify.post('/api/v1/payments/youpi/webhook', youpiWebhookHandler);
  fastify.post('/api/v1/payments/razorpay/webhook', razorpayWebhookHandler);
  fastify.post('/api/v1/payments/webhook', razorpayWebhookHandler);
}
