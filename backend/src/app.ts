import { maskUrlForLog } from './services/privacy.service.js';
import { registerUnsavedToolsGuard } from './config/memory-only-routes.js';
import { registerStorageUrls } from './utils/storage-urls.js';
import { setBusinessRulesPrismaClient } from './config/businessRules.config.js';
import fastify, { FastifyInstance } from 'fastify';
import cors from '@fastify/cors';
import { PrismaClient } from '@prisma/client';
import { getEnv } from './config/env.js';
import { healthRoutes, setHealthPrismaClient } from './routes/health.js';
import { authRoutes } from './routes/auth.routes.js';
import { setAuthPrismaClient } from './controllers/auth.controller.js';
import { setTruecallerAuthPrismaClient } from './controllers/truecaller-auth.controller.js';
import { setStepUpControllerPrismaClient } from './controllers/step-up.controller.js';
import { setQrLoginPrismaClient } from './controllers/qr-login.controller.js';
import { setWebBookingHoldPrismaClient } from './controllers/web-booking-hold.controller.js';
import { webSessionGuard } from './services/web-session-policy.js';
import { setStepUpPrismaClient, releaseStepUpOnRejection } from './services/step-up.service.js';
import { finishIdempotency } from './services/request-idempotency.service.js';
import { setCustomerSessionPrismaClient } from './controllers/customer-session.controller.js';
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
import { inventoryRoutes } from './routes/inventory.routes.js';
import { setInventoryPrismaClient } from './controllers/inventory.controller.js';
import { attendanceRoutes } from './routes/attendance.routes.js';
import { setAttendancePrismaClient } from './controllers/attendance.controller.js';
import { warrantyRoutes } from './routes/warranty.routes.js';
import { setWarrantyPrismaClient } from './controllers/warranty.controller.js';
import { uploadRoutes } from './routes/upload.routes.js';
import { serviceAreaRoutes } from './routes/service-area.routes.js';
import { setServiceAreaPrismaClient } from './controllers/service-area.controller.js';
import { customerProfileRoutes } from './routes/customer-profile.routes.js';
import { couponRoutes } from './routes/coupon.routes.js';
import { setCustomerProfilePrismaClient } from './controllers/customer-profile.controller.js';
import { setCustomerFavoritesPrismaClient } from './controllers/customer-favorites.controller.js';
import { customerSupportRoutes } from './routes/customer-support.routes.js';
import { setCustomerSupportPrismaClient } from './controllers/customer-support.controller.js';
import { logUnexpectedError } from './services/observability.service.js';
import { devOtpRoutes, devUploadRoutes } from './routes/dev.routes.js';
import { checkOperationalGate, isFeatureEnabled } from './services/feature-flag.service.js';
import { matchAdminModuleFlag } from './config/admin-module-flags.js';
import { isDatabaseUnavailable, watchDatabase, registerOutageGuard } from './utils/db-outage-guard.js';

// Global BigInt JSON serialization support for Prisma BigInt fields
if (typeof (BigInt.prototype as any).toJSON !== 'function') {
  (BigInt.prototype as any).toJSON = function () {
    return Number(this);
  };
}

export { isDatabaseUnavailable };

export function buildApp(client?: PrismaClient): FastifyInstance {
  const prisma = client ? watchDatabase(client) : undefined;
  const env = getEnv();
  if (env.NODE_ENV === 'production') {
    const hasDbRateLimitStore = Boolean(prisma && typeof (prisma as any).rateLimitRecord?.findUnique === 'function');
    const hasRedis = Boolean(env.REDIS_URL && env.REDIS_URL.trim().length > 0);
    if (!hasDbRateLimitStore && !hasRedis) {
      throw new Error('[PRODUCTION] Rate limiting requires a DB-backed store (RateLimitRecord) or REDIS_URL. Refusing to start with in-memory fallback.');
    }
  }
  // trustProxy: Fastify accepts string | boolean | string[].
  // A hop count needs a function: Fastify reads the string "1" as an IP address and trusts nothing.
  const trustProxyConfig: string | boolean | string[] | ((address: string, hop: number) => boolean) = env.TRUST_PROXY === 'true'
    ? (env.NODE_ENV === 'production' ? false : true)
    : env.TRUST_PROXY === 'false'
    ? false
    : /^\d+$/.test(env.TRUST_PROXY)
    ? (_address: string, hop: number) => hop < Number(env.TRUST_PROXY)
    : env.TRUST_PROXY.includes(',')
    ? env.TRUST_PROXY.split(',').map(s => s.trim())
    : env.TRUST_PROXY; // single IP or CIDR

  const app = fastify({
    trustProxy: trustProxyConfig,
    bodyLimit: 1048576, // 1MB payload ceiling
    logger: {
      level: env.LOG_LEVEL,
      serializers: {
        req: (req: any) => ({ method: req.method, url: maskUrlForLog(req.url), host: req.host, remoteAddress: req.ip })
      },
      redact: [
        // Auth & tokens — never log raw credentials
        'req.headers.authorization',
        'req.headers.cookie',
        'body.otp',
        'body.authorizationCode',
        'body.codeVerifier',
        'body.password',
        'body.passwordHash',
        'body.token',
        'body.accessToken',
        'body.refreshToken',
        // Phone numbers, access codes & gate codes
        'body.phone',
        'body.phoneNumber',
        'body.accessCode',
        'body.gateCode',
        'body.pin',
        // Razorpay & payment secrets
        'body.razorpayKeySecret',
        'body.keySecret',
        'body.webhookSecret',
        'body.signature',
        'body.razorpaySignature',
        'body.cardNumber',
        'body.cvv',
        // Bank / payout destination fields
        'body.accountNumber',
        'body.ifscCode',
        'body.bankAccountNumber',
        'body.bankAccount',
        'body.details',
        'body.upiId',
        'body.items[*].bankAccount',
        // KYC identifiers
        'body.documentNumber',
        'body.panNumber',
        'body.aadharNumber',
        'body.kycNumber'
      ]
    },
    requestIdHeader: 'x-request-id'
  });

  registerOutageGuard(app);
  registerStorageUrls(app);
  registerUnsavedToolsGuard(app);

  // Preserve Raw Body string for Webhook HMAC Signature Verification
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (req, body, done) => {
    if (!body || (typeof body === 'string' && body.trim() === '')) {
      return done(null, {});
    }

    try {
      const rawBody = typeof body === 'string' ? body : JSON.stringify(body);
      const json = typeof body === 'string' ? JSON.parse(body) : body;
      (req as any).rawBody = rawBody;
      done(null, json);
    } catch (err) {
      done(err as Error, undefined);
    }
  });

  // Security Headers & Request ID Propagation
  // Browser sessions (QR login) are deny-by-default: only the allowlist gets through
  app.addHook('onRequest', webSessionGuard);
  // A step-up proof is only used up by a request that was not refused as invalid
  app.addHook('onSend', releaseStepUpOnRejection);
  // Idempotency-Key on money routes: store the success, free the key on anything else
  app.addHook('onSend', finishIdempotency);

  app.addHook('onSend', async (request, reply) => {
    reply.header('x-request-id', request.id);
    reply.header('X-Content-Type-Options', 'nosniff');
    reply.header('X-Frame-Options', 'DENY');
    reply.header('X-XSS-Protection', '1; mode=block');
    reply.header('Referrer-Policy', 'strict-origin-when-cross-origin');
    reply.header('X-Permitted-Cross-Domain-Policies', 'none');
    const isApiRequest = request.url.startsWith('/api/') || request.url === '/health';
    reply.header(
      'Content-Security-Policy',
      isApiRequest
        ? "default-src 'none'; frame-ancestors 'none'"
        : "default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval' 'unsafe-inline' https://unpkg.com https://www.gstatic.com; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com data:; img-src 'self' data: blob: https://images.unsplash.com https://*.unsplash.com https://media.fixkaro.in; connect-src 'self' https://api.fixkaro.in http://localhost:* ws://localhost:* http://127.0.0.1:* ws://127.0.0.1:* https://images.unsplash.com https://*.unsplash.com https://media.fixkaro.in https://unpkg.com https://fonts.googleapis.com https://fonts.gstatic.com https://www.gstatic.com; frame-ancestors 'none'; object-src 'none'"
    );
    reply.header(
      'Permissions-Policy',
      'camera=(), microphone=(), geolocation=(), payment=()'
    );
    if (env.NODE_ENV === 'production') {
      reply.header('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
    }
  });

  // Safe CORS Configuration: allows any localhost/127.0.0.1 in dev/test, and explicit CORS_ORIGINS
  const rawOrigins = env.CORS_ORIGINS || (env.CORS_ORIGIN !== '*' ? env.CORS_ORIGIN : '');
  const configuredOrigins = rawOrigins
    ? rawOrigins.split(',').map(s => s.trim()).filter(Boolean)
    : [];

  app.register(cors, {
    origin: (origin, cb) => {
      // Allow requests with no origin (mobile apps, curl, server-to-server)
      if (!origin) return cb(null, true);

      // In dev/test only, allow any localhost port. Production allows exactly what CORS_ORIGINS lists (never '*')
      const isLocalhost =
        env.NODE_ENV !== 'production' &&
        (origin.startsWith('http://localhost:') ||
          origin.startsWith('http://127.0.0.1:') ||
          origin === 'http://localhost' ||
          origin === 'http://127.0.0.1');

      if (isLocalhost) {
        return cb(null, true);
      }

      // Check explicit configured origins
      if (configuredOrigins.length > 0 && configuredOrigins.includes(origin)) {
        return cb(null, true);
      }

      // Disallow all other origins
      return cb(null, false);
    },
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: [
      'Content-Type',
      'Authorization',
      'x-request-id',
      'idempotency-key',
      'x-idempotency-key',
      'x-razorpay-signature',
      // The web apps send these from their own host; without them the browser blocks every API call
      'x-device-id',
      'x-device-label',
      'x-step-up-proof',
      'x-razorpay-event-id',
      'x-test-rate-limit',
      'Access-Control-Request-Private-Network'
    ],
    exposedHeaders: ['x-request-id'],
    credentials: true,
    preflightContinue: false,
    optionsSuccessStatus: 204
  });

  // Initialize Prisma instances for controllers & readiness probes if provided
  if (prisma) {
    app.decorate('prisma', prisma);
    setHealthPrismaClient(prisma);
    setBusinessRulesPrismaClient(prisma);
    setAuthPrismaClient(prisma);
    setTruecallerAuthPrismaClient(prisma);
    setStepUpControllerPrismaClient(prisma);
    setQrLoginPrismaClient(prisma);
    setWebBookingHoldPrismaClient(prisma);
    setStepUpPrismaClient(prisma);
    setCustomerSessionPrismaClient(prisma);
    setCatalogPrismaClient(prisma);
    setBookingPrismaClient(prisma);
    setPaymentPrismaClient(prisma);
    setWorkerPrismaClient(prisma);
    setAdminPrismaClient(prisma);
    setReferralPrismaClient(prisma);
    setAddressPrismaClient(prisma);
    setInventoryPrismaClient(prisma);
    setAttendancePrismaClient(prisma);
    setWarrantyPrismaClient(prisma);
    setServiceAreaPrismaClient(prisma);
    setCustomerProfilePrismaClient(prisma);
    setCustomerFavoritesPrismaClient(prisma);
    setCustomerSupportPrismaClient(prisma);
  }

  // Admin Module Feature Flag Guard: rejects disabled non-critical admin modules with 403
  app.addHook('preHandler', async (request, reply) => {
    if ((request as any).is404) {
      return;
    }
    const url = (request as any).routeOptions?.url || request.url;
    if (!url.startsWith('/api/v1/admin')) {
      return;
    }
    const rule = matchAdminModuleFlag(url);
    if (!rule) {
      return;
    }
    const prismaClientInstance = (request as any).server?.prisma || (request as any).prisma || prisma;
    if (!prismaClientInstance) {
      return;
    }
    const enabled = await isFeatureEnabled(prismaClientInstance, rule.flagKey);
    if (!enabled) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FEATURE_NOT_ENABLED',
          message: `Admin module (${rule.flagKey}) is disabled by feature flag.`,
          flagKey: rule.flagKey,
          requestId: request.id
        }
      });
    }
  });

  // Global Maintenance Mode Guard: blocks customer/worker mutating operations with 503
  // Admin routes (/api/v1/admin/*) and health checks are exempted
  app.addHook('preHandler', async (request, reply) => {
    if (['GET', 'HEAD', 'OPTIONS'].includes(request.method)) {
      return;
    }
    const url = request.url;
    if (
      url.startsWith('/api/v1/admin') ||
      url.startsWith('/health') ||
      url.startsWith('/readiness') ||
      url.startsWith('/live') ||
      url.startsWith('/api/v1/auth') ||
      url.startsWith('/dev-otp')
    ) {
      return;
    }

    const prismaClientInstance = (request as any).server?.prisma || (request as any).prisma || prisma;
    if (prismaClientInstance) {
      try {
        const gateCheck = await checkOperationalGate(prismaClientInstance, 'MAINTENANCE');
        if (!gateCheck.allowed) {
          return reply.status(503).send({
            success: false,
            error: {
              code: gateCheck.code || 'MAINTENANCE_MODE_ACTIVE',
              message: gateCheck.reason || 'Platform is currently undergoing maintenance. Please try again shortly.',
              requestId: request.id
            }
          });
        }
      } catch (_) {}
    }
  });

  // Register Core Application Routes
  app.register(healthRoutes);
  app.register(authRoutes);
  app.register(customerProfileRoutes);
  app.register(customerSupportRoutes);
  app.register(couponRoutes);
  app.register(catalogRoutes);
  app.register(bookingRoutes);
  app.register(paymentRoutes);
  app.register(workerRoutes);
  app.register(adminRoutes);
  app.register(referralRoutes);
  app.register(addressRoutes);
  app.register(inventoryRoutes);
  app.register(attendanceRoutes);
  app.register(warrantyRoutes);
  app.register(serviceAreaRoutes);
  app.register(uploadRoutes);

  // TEST-ONLY: Mount dev routes (never in production)
  // This conditional is evaluated at buildApp() time — the routes are never registered in production.
  if (env.NODE_ENV !== 'production') {
    app.register(devOtpRoutes);
  }
  if (env.NODE_ENV === 'development') {
    app.register(devUploadRoutes);
  }

  const registeredRoutes: Array<{ method: string; url: string }> = [];
  app.addHook('onRoute', (routeOptions) => {
    const methods = Array.isArray(routeOptions.method) ? routeOptions.method : [routeOptions.method];
    for (const m of methods) {
      if (m !== 'HEAD') {
        registeredRoutes.push({ method: String(m).toUpperCase(), url: routeOptions.url });
      }
    }
  });
  app.decorate('registeredRoutes', registeredRoutes);

  // Global Structured Error Handler
  app.setErrorHandler((error: any, request, reply) => {
    let statusCode = error?.statusCode || 500;

    // Sanitize Prisma/DB errors — never leak SQL, schema, or connection details
    const isPrismaError = error?.constructor?.name?.startsWith('Prisma') ||
      error?.code?.startsWith('P') ||
      error?.meta != null;

    let safeCode = isPrismaError
      ? 'DATABASE_ERROR'
      : (error?.code || (statusCode === 429 ? 'RATE_LIMIT_EXCEEDED' : 'INTERNAL_SERVER_ERROR'));

    let rawMessage = (statusCode >= 500 || isPrismaError) && env.NODE_ENV === 'production'
      ? 'An internal server error occurred.'
      : (isPrismaError ? 'A database error occurred.' : (error?.message || 'An error occurred'));

    if (error?.code === 'P2023') {
      statusCode = 400;
      safeCode = 'INVALID_ID';
      rawMessage = 'Invalid identifier format.';
    } else if (error?.code === 'P2025') {
      statusCode = 404;
      safeCode = 'NOT_FOUND';
      rawMessage = 'Requested resource was not found.';
    } else if (error?.code === 'P2002') {
      statusCode = 409;
      safeCode = 'CONFLICT';
      rawMessage = 'Resource already exists.';
    } else if (error?.code === 'P2000') {
      statusCode = 400;
      safeCode = 'VALIDATION_ERROR';
      rawMessage = 'Input value exceeds maximum allowed length.';
    } else if (error?.code === 'P2003') {
      statusCode = 400;
      safeCode = 'INVALID_REFERENCE';
      rawMessage = 'Referenced resource does not exist.';
    } else if (isDatabaseUnavailable(error)) {
      statusCode = 503;
      safeCode = 'DATABASE_UNAVAILABLE';
      rawMessage = 'Database is temporarily unavailable. Please retry shortly.';
    } else if (error?.validation || error?.name === 'ZodError') {
      statusCode = 400;
      safeCode = 'VALIDATION_ERROR';
      rawMessage = 'Invalid request parameters.';
    }

    const sanitizeMessage = (msg: string): string => {
      if (!msg) return 'An error occurred.';
      return msg
        .replace(/(password|secret|jwt|token|otp|api[_-]?key|auth[_-]?token|access[_-]?token|refresh[_-]?token|authorization|access[_-]?code|gate[_-]?code|phone|phone[_-]?number)=[\w\-\.\:\+\/]+/gi, '$1=[REDACTED]')
        .replace(/("(?:password|secret|jwt|token|otp|apiKey|api_key|authToken|accessToken|refreshToken|authorization|accessCode|gateCode|phone|phoneNumber|panNumber|aadharNumber)"):\s*"[^"]+"/gi, '$1: "[REDACTED]"');
    };

    const safeMessage = sanitizeMessage(rawMessage);

    // Log without exposing secrets — use structured log only for non-client errors
    if (statusCode >= 500 || isPrismaError) {
      if (env.NODE_ENV !== 'production') {
        console.error('[DEV ERROR LOG]', error);
      }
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
