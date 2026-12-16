import crypto from 'node:crypto';
import { FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { isFeatureEnabled } from './feature-flag.service.js';
import { WEB_SESSION_MAX_DAYS } from './session.service.js';

export const QR_FLAG = 'login_qr_web_enabled';
export const PAIRING_TTL_SECONDS = 120;
export const MAX_CODE_ATTEMPTS = 3;
export const MAX_PENDING_TOTAL = 2000;
export const MAX_PENDING_PER_IP = 5;
/** A browser session is shorter than an app session (see session.service). */
export const WEB_SESSION_DAYS = WEB_SESSION_MAX_DAYS;

const sha256 = (value: string) => crypto.createHash('sha256').update(value).digest('hex');
const token = (bytes: number) => crypto.randomBytes(bytes).toString('base64url');

export class QrUnavailableError extends Error {
  constructor() {
    super('QR flag cannot be read');
    this.name = 'QrUnavailableError';
  }
}

/** Off unless switched on. If the database cannot be asked, the answer is "unavailable" (503), never "on". */
export async function qrEnabled(prisma: PrismaClient): Promise<boolean> {
  if (typeof (prisma as any)?.featureFlag?.findUnique !== 'function') {
    if (process.env.NODE_ENV === 'test') return isFeatureEnabled(prisma, QR_FLAG);
    throw new QrUnavailableError();
  }
  try {
    const flag = await prisma.featureFlag.findUnique({ where: { key: QR_FLAG } });
    if (flag) return Boolean(flag.enabled);
  } catch {
    throw new QrUnavailableError();
  }
  return false;
}

/**
 * What counts as "the same address": an IPv4 address, or an IPv6 /64 (one home or office gets a whole
 * /64, so counting single IPv6 addresses would let one person look like billions).
 */
export function networkKey(ip: string): string {
  const value = (ip || 'unknown').trim().toLowerCase().replace(/^::ffff:/, '');
  if (!value.includes(':')) return value;
  const [head, tail = ''] = value.split('::');
  const first = head ? head.split(':') : [];
  const last = tail ? tail.split(':') : [];
  const groups = [...first, ...Array(Math.max(0, 8 - first.length - last.length)).fill('0'), ...last];
  return groups.slice(0, 4).map((g) => g.padStart(4, '0')).join(':') + '::/64';
}

export const hashIp = (ip: string) => sha256(`qr-ip:${networkKey(ip)}`);

/** "Chrome on Windows" from the User-Agent: plain words for the confirm screen, nothing else kept. */
export function browserLabel(userAgent: string | undefined): string {
  const ua = userAgent ?? '';
  const browser = /Edg\//.test(ua) ? 'Edge' : /OPR\/|Opera/.test(ua) ? 'Opera' : /Firefox\//.test(ua) ? 'Firefox'
    : /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : 'Unknown browser';
  const os = /Windows/.test(ua) ? 'Windows' : /Android/.test(ua) ? 'Android' : /iPhone|iPad|iOS/.test(ua) ? 'iOS'
    : /Mac OS X|Macintosh/.test(ua) ? 'macOS' : /Linux/.test(ua) ? 'Linux' : 'unknown system';
  return `${browser} on ${os}`;
}

/**
 * A rough place from headers a trusted CDN or proxy adds. Those headers are only believed when
 * TRUSTED_PROXY_GEO=true says our own proxy sets (and strips) them: otherwise the caller could write
 * any city. Without it the answer is always "not available".
 */
export function approximateLocation(request: FastifyRequest): string {
  if (process.env.TRUSTED_PROXY_GEO !== 'true') return 'Location not available';
  const header = (name: string) => {
    const value = request.headers[name];
    const text = Array.isArray(value) ? value[0] : value;
    return text ? text.replace(/[^\p{L}\p{N} ,.'-]/gu, '').slice(0, 60) : '';
  };
  const city = header('x-vercel-ip-city') || header('cf-ipcity');
  const country = header('x-vercel-ip-country') || header('cf-ipcountry');
  const label = [city, country].filter(Boolean).join(', ');
  return label || 'Location not available';
}

export interface NewPairing {
  pairingId: string;
  secret: string;
  pollSecret: string;
  matchCode: string;
  expiresAt: Date;
}

export type CreateResult = { ok: true; pairing: NewPairing } | { ok: false; reason: 'TOO_MANY_FOR_IP' | 'BUSY' };

/** Starts a pairing. The ids and secrets are shown once and stored only as hashes. */
export async function createPairing(
  prisma: PrismaClient, input: { ip: string; browser: string; location: string }
): Promise<CreateResult> {
  const now = new Date();
  const ipHash = hashIp(input.ip);
  const [pendingForIp, pendingTotal] = await Promise.all([
    prisma.webLoginPairing.count({ where: { creatorIpHash: ipHash, status: 'PENDING', expiresAt: { gt: now } } }),
    prisma.webLoginPairing.count({ where: { status: 'PENDING', expiresAt: { gt: now } } })
  ]);
  if (pendingForIp >= MAX_PENDING_PER_IP) return { ok: false, reason: 'TOO_MANY_FOR_IP' };
  if (pendingTotal >= MAX_PENDING_TOTAL) return { ok: false, reason: 'BUSY' };

  const pairingId = token(18);
  const secret = token(24);
  const pollSecret = token(24);
  const matchCode = String(crypto.randomInt(100, 1000));
  const expiresAt = new Date(now.getTime() + PAIRING_TTL_SECONDS * 1000);
  await prisma.webLoginPairing.create({
    data: {
      idHash: sha256(pairingId),
      secretHash: sha256(secret),
      pollHash: sha256(pollSecret),
      codeHash: sha256(`${pairingId}:${matchCode}`),
      creatorIpHash: ipHash,
      browserLabel: input.browser,
      locationLabel: input.location,
      expiresAt
    }
  });
  if (Math.random() < 0.05) {
    await prisma.webLoginPairing.deleteMany({ where: { expiresAt: { lt: new Date(now.getTime() - 3600_000) } } }).catch(() => undefined);
  }
  return { ok: true, pairing: { pairingId, secret, pollSecret, matchCode, expiresAt } };
}

const lookup = (prisma: PrismaClient, pairingId: string) =>
  prisma.webLoginPairing.findUnique({ where: { idHash: sha256(pairingId) } });

const equal = (a: string, b: string) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
};

export type PreviewResult =
  | { ok: true; browser: string; location: string; requestedAt: Date; expiresAt: Date }
  | { ok: false };

/** What the person is asked to approve. Nothing about the pairing is revealed unless the QR secret matches. */
export async function previewPairing(prisma: PrismaClient, input: { pairingId: string; secret: string }): Promise<PreviewResult> {
  const row = await lookup(prisma, input.pairingId);
  if (!row || row.status !== 'PENDING' || row.expiresAt <= new Date() || !equal(row.secretHash, sha256(input.secret))) return { ok: false };
  return { ok: true, browser: row.browserLabel, location: row.locationLabel, requestedAt: row.createdAt, expiresAt: row.expiresAt };
}

export type ApproveResult = { ok: true } | { ok: false; reason: 'INVALID' | 'WRONG_CODE' | 'LOCKED' };

/**
 * Approval by a signed-in customer. It binds the pairing to that customer, only if the QR secret and
 * the number shown on the browser both match, and only once.
 */
export async function approvePairing(
  prisma: PrismaClient, input: { userId: string; pairingId: string; secret: string; code: string }
): Promise<ApproveResult> {
  const row = await lookup(prisma, input.pairingId);
  if (!row || row.status !== 'PENDING' || row.expiresAt <= new Date() || !equal(row.secretHash, sha256(input.secret))) {
    return { ok: false, reason: 'INVALID' };
  }
  const codeHash = sha256(`${input.pairingId}:${input.code}`);
  if (!equal(row.codeHash, codeHash)) {
    // One statement counts the try and ends the pairing on the third wrong one, so many tries sent at
    // once cannot get past the limit. A pairing already at the limit gives no row back.
    const counted = await prisma.$queryRaw<{ attempts: number }[]>`
      UPDATE web_login_pairings
      SET attempts = attempts + 1,
          status = CASE WHEN attempts + 1 >= ${MAX_CODE_ATTEMPTS} THEN 'DENIED' ELSE status END
      WHERE id = ${row.id}::uuid AND status = 'PENDING' AND attempts < ${MAX_CODE_ATTEMPTS}
      RETURNING attempts`;
    if (counted.length === 0 || counted[0].attempts >= MAX_CODE_ATTEMPTS) return { ok: false, reason: 'LOCKED' };
    return { ok: false, reason: 'WRONG_CODE' };
  }
  const approved = await prisma.webLoginPairing.updateMany({
    where: { id: row.id, status: 'PENDING', expiresAt: { gt: new Date() }, attempts: { lt: MAX_CODE_ATTEMPTS }, codeHash, secretHash: row.secretHash },
    data: { status: 'APPROVED', approvedByUserId: input.userId, approvedAt: new Date() }
  });
  return approved.count === 1 ? { ok: true } : { ok: false, reason: 'INVALID' };
}

/**
 * Reads only: is this pairing real and is this its poll secret? Answers with the row id, or null.
 * Nothing is written for a caller who does not hold the secret.
 */
export async function verifyPollSecret(prisma: PrismaClient, input: { pairingId: string; pollSecret: string }): Promise<string | null> {
  const row = await lookup(prisma, input.pairingId);
  return row && equal(row.pollHash, sha256(input.pollSecret)) ? row.id : null;
}

export type PollResult =
  | { state: 'PENDING' }
  | { state: 'GONE' }
  | { state: 'APPROVED'; userId: string; browser: string };

/**
 * The browser's poll. Only the holder of the poll secret gets an answer. An approved pairing hands its
 * user over exactly once: the status flips to CONSUMED in the same statement that checks it.
 */
export async function pollPairing(prisma: PrismaClient, input: { pairingId: string; pollSecret: string }): Promise<PollResult> {
  const row = await lookup(prisma, input.pairingId);
  if (!row || !equal(row.pollHash, sha256(input.pollSecret))) return { state: 'GONE' };
  if (row.expiresAt <= new Date() || row.status === 'DENIED' || row.status === 'CONSUMED') return { state: 'GONE' };
  if (row.status === 'PENDING') return { state: 'PENDING' };
  const consumed = await prisma.webLoginPairing.updateMany({
    where: { id: row.id, status: 'APPROVED', expiresAt: { gt: new Date() }, pollHash: row.pollHash, approvedByUserId: { not: null } },
    data: { status: 'CONSUMED', consumedAt: new Date() }
  });
  if (consumed.count !== 1 || !row.approvedByUserId) return { state: 'GONE' };
  return { state: 'APPROVED', userId: row.approvedByUserId, browser: row.browserLabel };
}
