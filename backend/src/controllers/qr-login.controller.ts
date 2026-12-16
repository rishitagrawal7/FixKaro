import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { generateRandomToken, hashValue, signJwt } from '../utils/crypto.js';
import { consumeDbRateLimit } from '../services/rate-limit.service.js';
import { sendPushToUser } from '../services/push.service.js';
import {
  QrUnavailableError, WEB_SESSION_DAYS, approvePairing, approximateLocation, browserLabel, createPairing, hashIp, pollPairing,
  previewPairing, qrEnabled, verifyPollSecret
} from '../services/qr-login.service.js';
import { issueRefreshToken } from './auth.controller.js';
import { newSession } from '../services/session.service.js';

let prismaClient: PrismaClient | null = null;
export function setQrLoginPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const getPrisma = (): PrismaClient => {
  if (!prismaClient) throw new Error('Prisma client not initialized for QrLoginController');
  return prismaClient;
};

const ID = z.string().min(20).max(64).regex(/^[A-Za-z0-9_-]+$/);
const SECRET = z.string().min(20).max(80).regex(/^[A-Za-z0-9_-]+$/);
const pollSchema = z.object({ pairingId: ID, pollSecret: SECRET }).strict();
const scanSchema = z.object({ pairingId: ID, secret: SECRET }).strict();
const approveSchema = z.object({ pairingId: ID, secret: SECRET, code: z.string().regex(/^\d{3}$/) }).strict();

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

const unavailable = (reply: FastifyReply, id: string) => fail(reply, 503, 'SERVICE_UNAVAILABLE', 'Please try again in a moment.', id);
const notFound = (reply: FastifyReply, id: string) => fail(reply, 404, 'LOGIN_METHOD_UNAVAILABLE', 'This login method is not available.', id);

/** The flag gate for every QR route: off is a 404, an unreadable flag is a 503, never "on". */
async function gate(request: FastifyRequest, reply: FastifyReply): Promise<PrismaClient | null> {
  const prisma = getPrisma();
  try {
    if (!(await qrEnabled(prisma))) {
      notFound(reply, request.id);
      return null;
    }
  } catch (error) {
    if (error instanceof QrUnavailableError) {
      unavailable(reply, request.id);
      return null;
    }
    throw error;
  }
  return prisma;
}

/** Records a step without any secret, code or token. */
async function audit(prisma: PrismaClient, request: FastifyRequest, action: string, userId: string | null, detail: Record<string, unknown>) {
  await prisma.auditLog.create({
    data: {
      actorId: userId, action, entityType: 'WebLoginPairing', entityId: userId,
      ipAddress: (request.ip || '').slice(0, 45) || null, newState: detail as object
    }
  }).catch(() => undefined);
}

const tooMany = (reply: FastifyReply, retryAfter: number, id: string) => {
  reply.header('Retry-After', String(retryAfter));
  return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', id);
};

/** The website asks for a pairing and shows the QR and the number. */
export async function createPairingHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = await gate(request, reply);
  if (!prisma) return reply;
  const limit = await consumeDbRateLimit(prisma, `qr:create:ip:${hashIp(request.ip)}`, 10, 600000);
  if (!limit.allowed) return tooMany(reply, limit.retryAfter, request.id);
  const result = await createPairing(prisma, {
    ip: request.ip,
    browser: browserLabel(request.headers['user-agent']),
    location: approximateLocation(request)
  });
  if (!result.ok) {
    await audit(prisma, request, 'QR_PAIRING_REFUSED', null, { reason: result.reason });
    return tooMany(reply, 30, request.id);
  }
  const { pairing } = result;
  await audit(prisma, request, 'QR_PAIRING_CREATED', null, {});
  return reply.status(201).send({
    success: true,
    data: {
      pairingId: pairing.pairingId,
      pollSecret: pairing.pollSecret,
      matchCode: pairing.matchCode,
      expiresInSeconds: Math.round((pairing.expiresAt.getTime() - Date.now()) / 1000),
      // What the QR carries: the id and the secret only the app will see
      qrPayload: `fixkaro-qr:1:${pairing.pairingId}:${pairing.secret}`
    }
  });
}

/** The website checks in, about once a second. The first answer after approval carries the session, once. */
export async function pollPairingHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = await gate(request, reply);
  if (!prisma) return reply;
  const parsed = pollSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  // Someone who does not hold the poll secret gets the plain "over" answer and nothing is written
  const rowId = await verifyPollSecret(prisma, parsed.data);
  if (!rowId) return reply.status(200).send({ success: true, data: { status: 'EXPIRED' } });
  // The address first, then one check a second for this pairing (keyed on the stored row, not on caller text)
  const perIp = await consumeDbRateLimit(prisma, `qr:poll:ip:${hashIp(request.ip)}`, 240, 600000);
  if (!perIp.allowed) return tooMany(reply, perIp.retryAfter, request.id);
  const perPairing = await consumeDbRateLimit(prisma, `qr:poll:${rowId}`, 1, 1000);
  if (!perPairing.allowed) return tooMany(reply, perPairing.retryAfter, request.id);

  const result = await pollPairing(prisma, parsed.data);
  if (result.state === 'PENDING') return reply.send({ success: true, data: { status: 'PENDING' } });
  if (result.state === 'GONE') return reply.status(200).send({ success: true, data: { status: 'EXPIRED' } });

  const user = await prisma.user.findUnique({ where: { id: result.userId } });
  if (!user || !user.isActive || user.role !== UserRole.CUSTOMER) {
    await audit(prisma, request, 'QR_LOGIN_FAILED', result.userId, { reason: 'ACCOUNT_NOT_ELIGIBLE' });
    return reply.send({ success: true, data: { status: 'EXPIRED' } });
  }

  // A browser session: its own refresh token, labelled "web", shorter than an app session
  const env = getEnv();
  const session = { ...newSession(undefined, 'web'), deviceLabel: `Web: ${result.browser}`.slice(0, 120) };
  const accessToken = signJwt({ userId: user.id, role: user.role, sid: session.sessionId, ck: 'web' }, env.JWT_SECRET, 900);
  const rawRefresh = generateRandomToken();
  const days = Math.min(env.REFRESH_TOKEN_EXPIRY_DAYS, WEB_SESSION_DAYS);
  await issueRefreshToken(prisma, {
    userId: user.id, tokenHash: hashValue(rawRefresh), expiresAt: new Date(Date.now() + days * 86400_000),
    sessionId: session.sessionId, deviceId: null, deviceLabel: session.deviceLabel, clientKind: 'web', verifiedAt: new Date()
  }, 5);
  await audit(prisma, request, 'QR_LOGIN_CONSUMED', user.id, { browser: result.browser });
  // Tell the person's phone, if push is set up (never blocks the sign-in)
  void sendPushToUser(prisma, user.id, { title: 'Signed in on the web', body: `${result.browser}. If this was not you, end the session in Settings.`, data: { type: 'WEB_LOGIN' } });

  return reply.send({
    success: true,
    data: {
      status: 'APPROVED',
      user: { id: user.id, phone: user.phone, role: user.role },
      tokens: { accessToken, refreshToken: rawRefresh, tokenType: 'Bearer', expiresInSeconds: 900 }
    }
  });
}

/** Only a signed-in customer in the phone app may scan or approve: never a browser session, never a professional. */
async function appCustomerOnly(request: FastifyRequest, reply: FastifyReply): Promise<PrismaClient | null> {
  const prisma = await gate(request, reply);
  if (!prisma) return null;
  const user = request.user;
  if (!user || user.role !== 'CUSTOMER') {
    fail(reply, 403, 'FORBIDDEN', 'Not available for this account.', request.id);
    return null;
  }
  if (user.clientKind === 'web') {
    await audit(prisma, request, 'QR_APPROVAL_DENIED', user.userId, { reason: 'WEB_SESSION' });
    fail(reply, 403, 'FORBIDDEN', 'Use the FixKaro app on your phone.', request.id);
    return null;
  }
  return prisma;
}

/** The app scanned a QR: show what it is asking for. */
export async function previewPairingHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = await appCustomerOnly(request, reply);
  if (!prisma) return reply;
  const parsed = scanSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const limit = await consumeDbRateLimit(prisma, `qr:preview:user:${request.user!.userId}`, 20, 600000);
  if (!limit.allowed) return tooMany(reply, limit.retryAfter, request.id);
  const result = await previewPairing(prisma, parsed.data);
  if (!result.ok) return fail(reply, 404, 'QR_INVALID_OR_EXPIRED', 'This QR code is not valid or has expired.', request.id);
  await audit(prisma, request, 'QR_PAIRING_PREVIEWED', request.user!.userId, {});
  return reply.send({
    success: true,
    data: { browser: result.browser, location: result.location, requestedAt: result.requestedAt, expiresAt: result.expiresAt }
  });
}

/** The person confirms, typing the number the browser shows. */
export async function approvePairingHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = await appCustomerOnly(request, reply);
  if (!prisma) return reply;
  const parsed = approveSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const userId = request.user!.userId;
  const limit = await consumeDbRateLimit(prisma, `qr:approve:user:${userId}`, 10, 600000);
  if (!limit.allowed) return tooMany(reply, limit.retryAfter, request.id);
  const result = await approvePairing(prisma, { userId, ...parsed.data, code: parsed.data.code });
  if (result.ok) {
    await audit(prisma, request, 'QR_PAIRING_APPROVED', userId, {});
    return reply.send({ success: true, data: { approved: true } });
  }
  await audit(prisma, request, 'QR_APPROVAL_DENIED', userId, { reason: result.reason });
  if (result.reason === 'WRONG_CODE') return fail(reply, 400, 'QR_CODE_MISMATCH', 'The number does not match the one on the computer.', request.id);
  if (result.reason === 'LOCKED') return fail(reply, 403, 'QR_LOCKED', 'Too many wrong numbers. Start again on the computer.', request.id);
  return fail(reply, 404, 'QR_INVALID_OR_EXPIRED', 'This QR code is not valid or has expired.', request.id);
}
