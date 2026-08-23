import fastify, { FastifyInstance } from 'fastify';
import cors from '@fastify/cors';
import { PrismaClient } from '@prisma/client';
import { getEnv } from './config/env.js';
import { healthRoutes, setHealthPrismaClient } from './routes/health.js';
import { authRoutes } from './routes/auth.routes.js';
import { setAuthPrismaClient } from './controllers/auth.controller.js';
import { catalogRoutes } from './routes/catalog.routes.js';
import { setCatalogPrismaClient } from './controllers/catalog.controller.js';
import { bookingRoutes } from './routes/booking.routes.js';
import { setBookingPrismaClient } from './controllers/booking.controller.js';
import { paymentRoutes } from './routes/payment.routes.js';
import { setPaymentPrismaClient } from './controllers/payment.controller.js';
import { workerRoutes } from './routes/worker.routes.js';
import { setWorkerPrismaClient } from './controllers/worker.controller.js';
import { adminRoutes } from './routes/admin.routes.js';
import { setAdminPrismaClient } from './controllers/admin.controller.js';
import { referralRoutes } from './routes/referral.routes.js';
import { setReferralPrismaClient } from './controllers/referral.controller.js';
import { addressRoutes } from './routes/address.routes.js';
import { setAddressPrismaClient } from './controllers/address.controller.js';
import { logUnexpectedError } from './services/observability.service.js';

export function buildApp(prisma?: PrismaClient): FastifyInstance {
  const env = getEnv();

  const app = fastify({
    bodyLimit: 1048576, // 1MB payload ceiling
    logger: {
      level: env.LOG_LEVEL,
      redact: [
        // Auth & tokens — never log raw credentials
        'req.headers.authorization',
        'req.headers.cookie',
        'body.otp',
        'body.password',
        'body.passwordHash',
        'body.token',
        'body.accessToken',
        'body.refreshToken',
        // Razorpay & payment secrets
        'body.razorpayKeySecret',
        'body.keySecret',
        'body.webhookSecret',
        'body.signature',
        'body.razorpaySignature',
        // Bank / payout destination fields
        'body.accountNumber',
        'body.ifscCode',
        'body.bankAccountNumber',
        // KYC identifiers
        'body.documentNumber',
        'body.panNumber',
        'body.aadharNumber',
        'body.kycNumber'
      ]
    },
    requestIdHeader: 'x-request-id'
  });

  // Preserve Raw Body string for Webhook HMAC Signature Verification
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (req, body: string, done) => {
    if (!body || body.trim() === '') {
      return done(null, {});
    }
    try {
      const json = JSON.parse(body);
      (req as any).rawBody = body;
      done(null, json);
    } catch (err) {
      done(err as Error, undefined);
    }
  });

  // Security Headers & Request ID Propagation
  app.addHook('onSend', async (request, reply) => {
    reply.header('x-request-id', request.id);
    reply.header('X-Content-Type-Options', 'nosniff');
    reply.header('X-Frame-Options', 'DENY');
    reply.header('X-XSS-Protection', '1; mode=block');
    reply.header('Referrer-Policy', 'strict-origin-when-cross-origin');
    reply.header('X-Permitted-Cross-Domain-Policies', 'none');
    reply.header(
      'Content-Security-Policy',
      "default-src 'none'; frame-ancestors 'none'"
    );
    reply.header(
      'Permissions-Policy',
      'camera=(), microphone=(), geolocation=(), payment=()'
    );
    if (env.NODE_ENV === 'production') {
      reply.header('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
    }
  });

  // Safe CORS Configuration
  app.register(cors, {
    origin: env.CORS_ORIGIN === '*' ? true : env.CORS_ORIGIN.split(','),
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: [
      'Content-Type',
      'Authorization',
      'x-request-id',
      'idempotency-key',
      'x-razorpay-signature',
      'x-razorpay-event-id',
      'x-test-rate-limit'
    ]
  });

  // Initialize Prisma instances for controllers & readiness probes if provided
  if (prisma) {
    app.decorate('prisma', prisma);
    setHealthPrismaClient(prisma);
    setAuthPrismaClient(prisma);
    setCatalogPrismaClient(prisma);
    setBookingPrismaClient(prisma);
    setPaymentPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setReferralPrismaClient(prisma);
    setAddressPrismaClient(prisma);
  }

  // Register Core Application Routes
  app.register(healthRoutes);
  app.register(authRoutes);
  app.register(catalogRoutes);
  app.register(bookingRoutes);
  app.register(paymentRoutes);
  app.register(workerRoutes);
  app.register(adminRoutes);
  app.register(referralRoutes);
  app.register(addressRoutes);

  // Global Structured Error Handler
  app.setErrorHandler((error: any, request, reply) => {
    const statusCode = error?.statusCode || 500;

    // Sanitize Prisma/DB errors — never leak SQL, schema, or connection details
    const isPrismaError = error?.constructor?.name?.startsWith('Prisma') ||
      error?.code?.startsWith('P') ||
      error?.meta != null;

    const safeCode = isPrismaError
      ? 'DATABASE_ERROR'
      : (error?.code || (statusCode === 429 ? 'RATE_LIMIT_EXCEEDED' : 'INTERNAL_SERVER_ERROR'));

    const safeMessage = (statusCode >= 500 || isPrismaError) && env.NODE_ENV === 'production'
      ? 'An internal server error occurred.'
      : (isPrismaError ? 'A database error occurred.' : (error?.message || 'An error occurred'));

    // Log without exposing secrets — use structured log only for non-client errors
    if (statusCode >= 500 || isPrismaError) {
      request.log.error({
        requestId: request.id,
        statusCode,
        errorCode: safeCode,
        // Never log error.message directly in case it contains SQL/credentials
        errorName: error?.name || 'Error'
      }, 'Unexpected server error');

      logUnexpectedError({
        correlationId: request.id,
        errorCode: safeCode,
        message: safeMessage
      });
    } else {
      request.log.warn({ requestId: request.id, statusCode, errorCode: safeCode }, error?.message || 'Request error');
    }

    const response = {
      success: false,
      error: {
        code: safeCode,
        message: safeMessage,
        requestId: request.id
      }
    };

    reply.status(statusCode).send(response);
  });


  // Default Not Found Handler
  app.setNotFoundHandler((request, reply) => {
    reply.status(404).send({
      success: false,
      error: {
        code: 'NOT_FOUND',
        message: `Route ${request.method} ${request.url} not found`,
        requestId: request.id
      }
    });
  });

  return app;
}
