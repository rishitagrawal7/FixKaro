import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { consumeDbRateLimit } from '../services/rate-limit.service.js';
import {
  TruecallerApp, TruecallerError, checkState, clientIdFor, consumeState, getTruecallerClient, issueState, truecallerAvailable
} from '../services/truecaller.service.js';
import { normalizeIndianPhone, signInCustomerByPhone } from './auth.controller.js';
import { newSession } from '../services/session.service.js';
import { signInWorkerByPhone } from './worker.controller.js';

let prismaClient: PrismaClient | null = null;
export function setTruecallerAuthPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const getPrisma = (): PrismaClient => {
  if (!prismaClient) throw new Error('Prisma client not initialized for TruecallerAuthController');
  return prismaClient;
};

const verifySchema = z.object({
  authorizationCode: z.string().min(8).max(2048),
  state: z.string().min(20).max(512),
  // PKCE verifier: 43-128 characters from the unreserved set (RFC 7636)
  codeVerifier: z.string().regex(/^[A-Za-z0-9\-._~]{43,128}$/, 'Invalid code verifier')
}).strict();

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

/** Records what happened without a code, token or full number. */
async function audit(prisma: PrismaClient, request: FastifyRequest, app: TruecallerApp, action: string, userId: string | null, detail: Record<string, unknown>) {
  try {
    await prisma.auditLog.create({
      data: {
        actorId: userId,
        action,
        entityType: 'User',
        entityId: userId,
        ipAddress: (request.ip || '').slice(0, 45) || null,
        newState: { app, ...detail } as object
      }
    });
  } catch {
    // The login result must not depend on the audit write
  }
}

const last4 = (phone: string) => phone.slice(-4);

/** The pair of public handlers (state, verify) for one app. */
export function truecallerHandlers(app: TruecallerApp) {
  const unavailable = (reply: FastifyReply, requestId: string) =>
    fail(reply, 404, 'LOGIN_METHOD_UNAVAILABLE', 'This login method is not available.', requestId);

  async function stateHandler(request: FastifyRequest, reply: FastifyReply) {
    const prisma = getPrisma();
    if (!(await truecallerAvailable(prisma, app))) return unavailable(reply, request.id);
    const ip = await consumeDbRateLimit(prisma, `tc:state:ip:${request.ip || 'unknown'}`, 30, 600000);
    if (!ip.allowed) {
      reply.header('Retry-After', ip.retryAfter.toString());
      return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
    }
    return reply.send({ success: true, data: { state: issueState(app), expiresInSeconds: 300 } });
  }

  async function verifyHandler(request: FastifyRequest, reply: FastifyReply) {
    const prisma = getPrisma();
    const env = getEnv();
    const parsed = verifySchema.safeParse(request.body);
    if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The login details are not valid.', request.id);
    if (!(await truecallerAvailable(prisma, app))) return unavailable(reply, request.id);
    const clientId = clientIdFor(app)!;

    const ip = await consumeDbRateLimit(prisma, `tc:verify:ip:${request.ip || 'unknown'}`, 20, 600000);
    if (!ip.allowed) {
      reply.header('Retry-After', ip.retryAfter.toString());
      return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
    }

    const { authorizationCode, state, codeVerifier } = parsed.data;
    const checked = checkState(state, app);
    if (!checked.ok) {
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: `STATE_${checked.reason}` });
      return fail(reply, 400, 'INVALID_STATE', 'This login attempt is not valid. Please try again.', request.id);
    }
    if (!(await consumeState(prisma, checked))) {
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: 'STATE_REPLAYED' });
      return fail(reply, 400, 'INVALID_STATE', 'This login attempt is not valid. Please try again.', request.id);
    }

    let info;
    try {
      const { accessToken } = await getTruecallerClient().exchangeCode({ clientId, code: authorizationCode, codeVerifier });
      info = await getTruecallerClient().fetchUserInfo(accessToken);
    } catch (error) {
      const unreachable = error instanceof TruecallerError && error.kind === 'UNAVAILABLE';
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: unreachable ? 'PROVIDER_UNAVAILABLE' : 'CODE_REJECTED' });
      if (unreachable) reply.header('Retry-After', '30');
      return unreachable
        ? fail(reply, 503, 'TRUECALLER_UNAVAILABLE', 'Truecaller is not responding right now. Please use your phone number instead.', request.id)
        : fail(reply, 401, 'TRUECALLER_VERIFICATION_FAILED', 'Truecaller could not verify you. Please use your phone number instead.', request.id);
    }

    // Only a number Truecaller itself marks as verified counts; the app never supplies one
    if (info?.phone_number_verified !== true || !info.phone_number) {
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: 'NUMBER_NOT_VERIFIED' });
      return fail(reply, 401, 'TRUECALLER_VERIFICATION_FAILED', 'Truecaller could not verify your number. Please use your phone number instead.', request.id);
    }
    let phone: string;
    try {
      if (info.phone_number_country_code && info.phone_number_country_code.toUpperCase() !== 'IN') throw new Error('not India');
      phone = normalizeIndianPhone(String(info.phone_number));
    } catch {
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: 'NUMBER_FORMAT' });
      return fail(reply, 422, 'UNSUPPORTED_PHONE_NUMBER', 'Only Indian mobile numbers can sign in this way.', request.id);
    }

    const phoneLimit = await consumeDbRateLimit(prisma, `tc:verify:phone:${phone}`, 10, 600000);
    if (!phoneLimit.allowed) {
      reply.header('Retry-After', phoneLimit.retryAfter.toString());
      return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts for this number. Please try again later.', request.id);
    }

    // The same account rules and tokens as the OTP login
    const result = app === 'CUSTOMER'
      ? await signInCustomerByPhone(prisma, env, phone, false, newSession(request))
      : await signInWorkerByPhone(prisma, env, phone, newSession(request));
    if (!result.ok) {
      await audit(prisma, request, app, 'TRUECALLER_LOGIN_FAILED', null, { reason: result.code, phoneLast4: last4(phone) });
      return fail(reply, result.status, result.code, result.message, request.id);
    }
    await audit(prisma, request, app, 'TRUECALLER_LOGIN_SUCCEEDED', result.data.user.id, { phoneLast4: last4(phone) });
    if (app === 'CUSTOMER') {
      // Like the OTP sign-up: a record that the person was shown and accepted the terms on this screen
      await prisma.auditLog.create({
        data: { actorId: result.data.user.id, action: 'TERMS_CONSENT', entityType: 'CustomerProfile', newState: { source: 'TRUECALLER', consentTimestamp: new Date().toISOString(), ipAddress: request.ip } }
      }).catch(() => undefined);
    }
    return reply.status(200).send({ success: true, data: result.data });
  }

  return { stateHandler, verifyHandler };
}
