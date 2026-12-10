import { FastifyRequest, FastifyReply } from 'fastify';
import { consumeDbRateLimit } from '../services/rate-limit.service.js';

interface RateLimitConfig {
  maxRequests: number;
  windowMs: number;
}

interface ClientRecord {
  timestamps: number[];
}

const clientStore = new Map<string, ClientRecord>();

// Cleanup stale client records every 5 minutes to prevent memory leaks
setInterval(() => {
  const now = Date.now();
  for (const [key, record] of clientStore.entries()) {
    record.timestamps = record.timestamps.filter(t => now - t < 300000);
    if (record.timestamps.length === 0) {
      clientStore.delete(key);
    }
  }
}, 300000).unref();

export function createRateLimiter(config: RateLimitConfig = { maxRequests: 20, windowMs: 60000 }) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    // In test environment, allow bypassing unless testing rate limit
    if (process.env.NODE_ENV === 'test' && !request.headers['x-test-rate-limit']) {
      return;
    }

    // Fastify authoritatively evaluates request.ip based on trustProxy boundary
    const clientIp = request.ip || '127.0.0.1';
    const userPart = (request as any).user?.userId ? `user:${(request as any).user.userId}` : `ip:${clientIp}`;
    const rawUrl = request.routeOptions?.url || request.url || '';
    const routePath = rawUrl.split('?')[0];

    // Target phone binding for unauthenticated auth endpoints (prevents spamming victim phone across multiple IPs)
    const body = request.body as any;
    const phone = typeof body?.phone === 'string' && body.phone.trim().length > 0 ? body.phone.trim() : null;

    const now = Date.now();
    const keysToCheck: string[] = [`${routePath}:${userPart}`];
    if (phone && !(request as any).user?.userId) {
      keysToCheck.push(`${routePath}:phone:${phone}`);
    }

    if (process.env.NODE_ENV === 'production') {
      const prisma = (request.server as any)?.prisma || (request as any).prisma;
      if (!prisma || typeof prisma.rateLimitRecord?.findUnique !== 'function') {
        return reply.status(503).send({
          success: false,
          error: {
            code: 'RATE_LIMIT_STORE_UNAVAILABLE',
            message: 'Persistent rate-limit store is unavailable in production.',
            requestId: request.id
          }
        });
      }

      let isRateLimited = false;
      let worstRemaining = config.maxRequests;
      let worstResetTimeSeconds = Math.ceil(config.windowMs / 1000);

      try {
        for (const key of keysToCheck) {
          const result = await consumeDbRateLimit(prisma, `mw:${key}`, config.maxRequests, config.windowMs);
          if (!result.allowed) isRateLimited = true;
          if (result.remaining < worstRemaining) worstRemaining = result.remaining;
          if (result.retryAfter > worstResetTimeSeconds) worstResetTimeSeconds = result.retryAfter;
        }
      } catch {
        return reply.status(503).send({
          success: false,
          error: {
            code: 'RATE_LIMIT_STORE_UNAVAILABLE',
            message: 'Persistent rate-limit store failed in production.',
            requestId: request.id
          }
        });
      }

      reply.header('X-RateLimit-Limit', config.maxRequests);
      reply.header('X-RateLimit-Remaining', worstRemaining);
      reply.header('X-RateLimit-Reset', worstResetTimeSeconds);

      if (isRateLimited) {
        reply.header('Retry-After', worstResetTimeSeconds);
        return reply.status(429).send({
          success: false,
          error: {
            code: 'RATE_LIMIT_EXCEEDED',
            message: 'Too many requests. Please try again after some time.',
            requestId: request.id,
            retryAfter: worstResetTimeSeconds
          }
        });
      }
      return;
    }

    let isRateLimited = false;
    let worstRemaining = config.maxRequests;
    let worstResetTimeSeconds = Math.ceil(config.windowMs / 1000);

    for (const key of keysToCheck) {
      let record = clientStore.get(key);
      if (!record) {
        record = { timestamps: [] };
        clientStore.set(key, record);
      }
      record.timestamps = record.timestamps.filter(t => now - t < config.windowMs);

      const remaining = Math.max(0, config.maxRequests - record.timestamps.length);
      if (remaining < worstRemaining) worstRemaining = remaining;

      const resetSec = Math.ceil(
        (record.timestamps.length > 0
          ? record.timestamps[0] + config.windowMs - now
          : config.windowMs) / 1000
      );
      if (resetSec > worstResetTimeSeconds) worstResetTimeSeconds = resetSec;

      if (record.timestamps.length >= config.maxRequests) {
        isRateLimited = true;
      }
    }

    reply.header('X-RateLimit-Limit', config.maxRequests);
    reply.header('X-RateLimit-Remaining', Math.max(0, worstRemaining - 1));
    reply.header('X-RateLimit-Reset', worstResetTimeSeconds);

    if (isRateLimited) {
      reply.header('Retry-After', worstResetTimeSeconds);
      return reply.status(429).send({
        success: false,
        error: {
          code: 'RATE_LIMIT_EXCEEDED',
          message: 'Too many requests. Please try again after some time.',
          requestId: request.id,
          retryAfter: worstResetTimeSeconds
        }
      });
    }

    for (const key of keysToCheck) {
      const record = clientStore.get(key);
      if (record) {
        record.timestamps.push(now);
      }
    }
  };
}

export const adminSensitiveRateLimiter = createRateLimiter({ maxRequests: 20, windowMs: 60000 });
