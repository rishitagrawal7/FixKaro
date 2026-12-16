import crypto from 'node:crypto';
import { FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';

/** A signed-in session: one sign-in, kept through every token refresh. */
export interface SessionMeta {
  sessionId: string;
  deviceId: string | null;
  deviceLabel: string | null;
  clientKind: 'app' | 'web';
}

/** A device that has not been re-verified for this long must sign in again. */
export const REVERIFY_AFTER_DAYS = 90;

const DEVICE_ID = /^[A-Za-z0-9._:-]{8,100}$/;

const cleanLabel = (value: unknown, max: number): string | null => {
  if (typeof value !== 'string') return null;
  // eslint-disable-next-line no-control-regex
  const text = value.replace(/[\u0000-\u001f\u007f<>"'`]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);
  return text.length > 0 ? text : null;
};

const header = (request: FastifyRequest, name: string): string | undefined => {
  const value = request.headers[name];
  return Array.isArray(value) ? value[0] : value;
};

/** The device the app says it is (an id it keeps, and a name for the session list), never trusted for access. */
export function deviceFromRequest(request: FastifyRequest): { deviceId: string | null; deviceLabel: string | null } {
  const rawId = header(request, 'x-device-id');
  const deviceId = rawId && DEVICE_ID.test(rawId) ? rawId : null;
  const deviceLabel = cleanLabel(header(request, 'x-device-label'), 120) ?? cleanLabel(header(request, 'user-agent'), 80);
  return { deviceId, deviceLabel };
}

export function newSession(request?: FastifyRequest, clientKind: 'app' | 'web' = 'app'): SessionMeta {
  const device = request ? deviceFromRequest(request) : { deviceId: null, deviceLabel: null };
  return { sessionId: crypto.randomUUID(), clientKind, ...device };
}

/** Why a refresh must become a new sign-in, or null when this device may carry on. */
export function reverifyReason(
  row: { deviceId: string | null; verifiedAt: Date | null; createdAt: Date; clientKind?: string },
  presentedDeviceId: string | null,
  now = Date.now()
): 'NEW_DEVICE' | 'EXPIRED' | null {
  if (row.deviceId && row.deviceId !== presentedDeviceId) return 'NEW_DEVICE';
  const verified = (row.verifiedAt ?? row.createdAt).getTime();
  const limitDays = row.clientKind === 'web' ? WEB_SESSION_MAX_DAYS : REVERIFY_AFTER_DAYS;
  if (now - verified > limitDays * 24 * 60 * 60 * 1000) return 'EXPIRED';
  return null;
}

/** A browser session ends this many days after it was approved, however often it refreshes. */
export const WEB_SESSION_MAX_DAYS = 7;

/** When a refreshed token ends: the usual lifetime, but never past a browser session's absolute end. */
export function refreshExpiry(
  row: { clientKind?: string; verifiedAt: Date | null; createdAt: Date }, normalDays: number, now = Date.now()
): Date {
  const normal = now + normalDays * 86400_000;
  if (row.clientKind !== 'web') return new Date(normal);
  const absolute = (row.verifiedAt ?? row.createdAt).getTime() + WEB_SESSION_MAX_DAYS * 86400_000;
  return new Date(Math.min(normal, absolute));
}

/** An access token stays valid only while its session still has a live refresh token. */
export async function sessionIsLive(prisma: PrismaClient, sessionId: string): Promise<boolean> {
  const row = await prisma.refreshToken.findFirst({
    where: { OR: [{ sessionId }, { id: sessionId }], isRevoked: false, expiresAt: { gt: new Date() } },
    select: { id: true }
  });
  return !!row;
}
