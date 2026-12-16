import { FastifyReply, FastifyRequest } from 'fastify';
import { getEnv } from '../config/env.js';
import { verifyJwt } from '../utils/crypto.js';
import { consumeDbRateLimit } from './rate-limit.service.js';

/** A browser session may place only a few bookings in ten minutes (an app session has its own limits). */
export const WEB_BOOKING_LIMIT = { max: 5, windowMs: 600_000 };

/**
 * A browser session (signed in by scanning a QR with the app) is deny-by-default. It may read, and it
 * may create and view bookings; every other route is refused, so a route added later is refused too
 * until someone adds it here on purpose.
 *
 * Refused, among others: listing or ending sessions (a browser can never touch the phone's session; the
 * app can end the browser's), push tokens, saved payment methods, profile changes, bank details,
 * payouts, deleting the account, step-up, and approving another QR.
 */
export type AllowedRoute = { method: 'GET' | 'POST'; url: string };

export const WEB_SESSION_ALLOWED: readonly AllowedRoute[] = [
  // The person's own account, read only
  { method: 'GET', url: '/api/v1/profile' },
  { method: 'GET', url: '/api/v1/addresses' },
  { method: 'GET', url: '/api/v1/customer/favorites' },
  { method: 'GET', url: '/api/v1/customer/notifications' },
  { method: 'GET', url: '/api/v1/customer/maintenance-calendar' },
  { method: 'GET', url: '/api/v1/customer/saved-bundles' },
  { method: 'GET', url: '/api/v1/customer/preference-profile' },
  { method: 'GET', url: '/api/v1/customer/service-passport' },
  { method: 'GET', url: '/api/v1/customer/late-fee' },
  // Bookings: view, and create (with the checks it needs)
  { method: 'GET', url: '/api/v1/bookings' },
  { method: 'GET', url: '/api/v1/bookings/:id' },
  { method: 'GET', url: '/api/v1/bookings/:id/available-slots' },
  { method: 'GET', url: '/api/v1/bookings/:id/tracking' },
  { method: 'GET', url: '/api/v1/bookings/:id/review' },
  { method: 'GET', url: '/api/v1/bookings/:id/reschedule-history' },
  { method: 'GET', url: '/api/v1/bookings/:id/extra-work-quotes' },
  { method: 'GET', url: '/api/v1/bookings/:id/disputes' },
  { method: 'POST', url: '/api/v1/bookings' },
  { method: 'POST', url: '/api/v1/bookings/quote' },
  { method: 'POST', url: '/api/v1/bookings/availability-check' },
  // Catalogue and service areas
  { method: 'GET', url: '/api/v1/categories' },
  { method: 'GET', url: '/api/v1/services' },
  { method: 'GET', url: '/api/v1/services/:id' },
  { method: 'GET', url: '/api/v1/service-areas/:pincode' },
  { method: 'GET', url: '/api/v1/service-areas/check' },
  { method: 'GET', url: '/api/v1/coupons' },
  // Staying signed in, and signing out of this browser
  { method: 'POST', url: '/api/v1/auth/refresh' },
  { method: 'POST', url: '/api/v1/auth/logout' },
  // Health checks
  { method: 'GET', url: '/health' },
  { method: 'GET', url: '/health/live' },
  { method: 'GET', url: '/health/ready' },
  { method: 'GET', url: '/ready' }
];

const key = (method: string, url: string) => `${method.toUpperCase()} ${url}`;
const ALLOWED = new Set(WEB_SESSION_ALLOWED.map((r) => key(r.method, r.url)));

export function isAllowedForWebSession(method: string, routeUrl: string | undefined): boolean {
  return !!routeUrl && ALLOWED.has(key(method, routeUrl));
}

/** The signed token's claims when it names a browser session, else null. */
function webSessionClaims(request: FastifyRequest): { sub?: string } | null {
  const header = request.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) return null;
  try {
    const payload = verifyJwt(header.substring(7).trim(), getEnv().JWT_SECRET) as { ck?: unknown; sub?: string };
    return payload.ck === 'web' ? payload : null;
  } catch {
    return null; // not a valid token: the normal authentication refuses it
  }
}

/** True when the request carries a valid token that names a browser session. */
export function carriesWebSessionToken(request: FastifyRequest): boolean {
  return webSessionClaims(request) !== null;
}

/** Global hook: runs before anything else, so a refused route does no work at all. */
export async function webSessionGuard(request: FastifyRequest, reply: FastifyReply) {
  const claims = webSessionClaims(request);
  if (!claims) return;
  if (isAllowedForWebSession(request.method, request.routeOptions?.url)) {
    // Creating a booking from a browser is limited per person
    if (request.method === 'POST' && request.routeOptions?.url === '/api/v1/bookings' && claims.sub) {
      const prisma = (request as any).server?.prisma;
      try {
        const limit = await consumeDbRateLimit(prisma, `web:booking:user:${claims.sub}`, WEB_BOOKING_LIMIT.max, WEB_BOOKING_LIMIT.windowMs);
        if (!limit.allowed) {
          reply.header('Retry-After', String(limit.retryAfter));
          return reply.status(429).send({ success: false, error: { code: 'TOO_MANY_REQUESTS', message: 'Too many bookings from this browser. Please try again later or use the app.', requestId: request.id } });
        }
      } catch {
        return reply.status(503).send({ success: false, error: { code: 'SERVICE_UNAVAILABLE', message: 'Please try again in a moment.', requestId: request.id } });
      }
    }
    return;
  }
  return reply.status(403).send({
    success: false,
    error: { code: 'WEB_SESSION_RESTRICTED', message: 'This is not available in a browser session. Use the FixKaro app on your phone.', requestId: request.id }
  });
}
