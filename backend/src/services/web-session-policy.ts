import { FastifyReply, FastifyRequest } from 'fastify';
import { getEnv } from '../config/env.js';
import { verifyJwt } from '../utils/crypto.js';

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

/** True when the request carries a valid token that names a browser session. */
export function carriesWebSessionToken(request: FastifyRequest): boolean {
  const header = request.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) return false;
  try {
    const payload = verifyJwt(header.substring(7).trim(), getEnv().JWT_SECRET) as { ck?: unknown };
    return payload.ck === 'web';
  } catch {
    return false; // not a valid token: the normal authentication refuses it
  }
}

/** Global hook: runs before anything else, so a refused route does no work at all. */
export async function webSessionGuard(request: FastifyRequest, reply: FastifyReply) {
  if (!carriesWebSessionToken(request)) return;
  if (isAllowedForWebSession(request.method, request.routeOptions?.url)) return;
  return reply.status(403).send({
    success: false,
    error: { code: 'WEB_SESSION_RESTRICTED', message: 'This is not available in a browser session. Use the FixKaro app on your phone.', requestId: request.id }
  });
}
