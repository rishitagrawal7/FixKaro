import { FastifyRequest, FastifyReply } from 'fastify';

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

    const clientIp = request.ip || (request.headers['x-forwarded-for'] as string) || '127.0.0.1';
    const routePath = request.routeOptions?.url || request.url;
    const key = `${routePath}:${clientIp}`;
    const now = Date.now();

    let record = clientStore.get(key);
    if (!record) {
      record = { timestamps: [] };
      clientStore.set(key, record);
    }

    // Filter timestamps within current window
    record.timestamps = record.timestamps.filter(t => now - t < config.windowMs);

    const remaining = Math.max(0, config.maxRequests - record.timestamps.length);
    const resetTimeSeconds = Math.ceil(
      (record.timestamps.length > 0
        ? record.timestamps[0] + config.windowMs - now
        : config.windowMs) / 1000
    );

    reply.header('X-RateLimit-Limit', config.maxRequests);
    reply.header('X-RateLimit-Remaining', Math.max(0, remaining - 1));
    reply.header('X-RateLimit-Reset', resetTimeSeconds);

    if (record.timestamps.length >= config.maxRequests) {
      reply.header('Retry-After', resetTimeSeconds);
      return reply.status(429).send({
        success: false,
        error: {
          code: 'RATE_LIMIT_EXCEEDED',
          message: 'Too many requests. Please try again after some time.',
          requestId: request.id,
          retryAfter: resetTimeSeconds
        }
      });
    }

    record.timestamps.push(now);
  };
}

export const adminSensitiveRateLimiter = createRateLimiter({ maxRequests: 20, windowMs: 60000 });
