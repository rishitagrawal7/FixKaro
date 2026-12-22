import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { getEnv } from '../config/env.js';
import { constantTimeCompare, generateOtp, hashValue } from '../utils/crypto.js';
import { consumeDbRateLimit, checkOtpResendCooldown, otpDailyCapDenial } from '../services/rate-limit.service.js';
import { getSmsProvider } from '../services/sms.service.js';
import { TruecallerError, checkState, clientIdFor, consumeState, getTruecallerClient, issueState, truecallerAvailable } from '../services/truecaller.service.js';
import { PROOF_HEADER, STEP_UP_TTL_SECONDS, auditStepUp, isPurpose, issueProof, stepUpEnabled } from '../services/step-up.service.js';
import { normalizeIndianPhone } from './auth.controller.js';

let prismaClient: PrismaClient | null = null;
export function setStepUpControllerPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const getPrisma = (): PrismaClient => {
  if (!prismaClient) throw new Error('Prisma client not initialized for StepUpController');
  return prismaClient;
};

const purposeSchema = z.object({ purpose: z.string() }).strict();
const truecallerVerifySchema = z.object({
  purpose: z.string(),
  authorizationCode: z.string().min(8).max(2048),
  state: z.string().min(20).max(512),
  codeVerifier: z.string().regex(/^[A-Za-z0-9\-._~]{43,128}$/, 'Invalid code verifier')
}).strict();
const otpVerifySchema = z.object({ purpose: z.string(), otp: z.string().regex(/^\d{4,8}$/) }).strict();

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

/** The state names the app and the purpose it was asked for, so it cannot be used for another. */
const stateApp = (role: string, purpose: string) => `SU_${purpose}_${role === 'WORKER' ? 'W' : 'C'}`;
const appFor = (role: string) => (role === 'WORKER' ? 'WORKER' : 'CUSTOMER') as 'WORKER' | 'CUSTOMER';

/** Common checks: flag on, a real app session (not a browser), a known purpose. */
async function begin(request: FastifyRequest, reply: FastifyReply, purposeRaw: string) {
  const prisma = getPrisma();
  let enabled: boolean;
  try {
    enabled = await stepUpEnabled(prisma);
  } catch {
    fail(reply, 503, 'SERVICE_UNAVAILABLE', 'Please try again in a moment.', request.id);
    return null;
  }
  if (!enabled) {
    fail(reply, 404, 'STEP_UP_UNAVAILABLE', 'This is not available.', request.id);
    return null;
  }
  const user = request.user!;
  if (user.role !== 'CUSTOMER' && user.role !== 'WORKER') {
    fail(reply, 403, 'FORBIDDEN', 'Not available for this account.', request.id);
    return null;
  }
  if (user.clientKind === 'web') {
    fail(reply, 403, 'STEP_UP_UNAVAILABLE_ON_WEB', 'Use the FixKaro app on your phone for this action.', request.id);
    return null;
  }
  if (!user.sessionId) {
    fail(reply, 409, 'SIGN_IN_AGAIN', 'Please sign in again, then confirm it is you.', request.id);
    return null;
  }
  if (!isPurpose(purposeRaw)) {
    fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
    return null;
  }
  return { prisma, userId: user.userId, role: user.role as string, sessionId: user.sessionId, purpose: purposeRaw };
}

export async function stepUpTruecallerStateHandler(request: FastifyRequest, reply: FastifyReply) {
  const parsed = purposeSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const ctx = await begin(request, reply, parsed.data.purpose);
  if (!ctx) return reply;
  if (!(await truecallerAvailable(ctx.prisma, appFor(ctx.role)))) return fail(reply, 404, 'LOGIN_METHOD_UNAVAILABLE', 'This method is not available.', request.id);
  const limit = await consumeDbRateLimit(ctx.prisma, `su:state:user:${ctx.userId}`, 20, 600000);
  if (!limit.allowed) {
    reply.header('Retry-After', limit.retryAfter.toString());
    return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
  }
  return reply.send({ success: true, data: { state: issueState(stateApp(ctx.role, ctx.purpose)), expiresInSeconds: 300 } });
}

export async function stepUpTruecallerVerifyHandler(request: FastifyRequest, reply: FastifyReply) {
  const parsed = truecallerVerifySchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const ctx = await begin(request, reply, parsed.data.purpose);
  if (!ctx) return reply;
  const app = appFor(ctx.role);
  if (!(await truecallerAvailable(ctx.prisma, app))) return fail(reply, 404, 'LOGIN_METHOD_UNAVAILABLE', 'This method is not available.', request.id);
  const limit = await consumeDbRateLimit(ctx.prisma, `su:verify:user:${ctx.userId}`, 10, 600000);
  if (!limit.allowed) {
    reply.header('Retry-After', limit.retryAfter.toString());
    return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
  }

  const { authorizationCode, state, codeVerifier } = parsed.data;
  const checked = checkState(state, stateApp(ctx.role, ctx.purpose));
  if (!checked.ok || !(await consumeState(ctx.prisma, checked))) {
    await auditStepUp(ctx.prisma, request, 'STEP_UP_FAILED', ctx.userId, { purpose: ctx.purpose, method: 'TRUECALLER', reason: checked.ok ? 'STATE_REPLAYED' : `STATE_${checked.reason}` });
    return fail(reply, 400, 'INVALID_STATE', 'This attempt is not valid. Please try again.', request.id);
  }

  let info;
  try {
    const { accessToken } = await getTruecallerClient().exchangeCode({ clientId: clientIdFor(app)!, code: authorizationCode, codeVerifier });
    info = await getTruecallerClient().fetchUserInfo(accessToken);
  } catch (error) {
    const unreachable = error instanceof TruecallerError && error.kind === 'UNAVAILABLE';
    await auditStepUp(ctx.prisma, request, 'STEP_UP_FAILED', ctx.userId, { purpose: ctx.purpose, method: 'TRUECALLER', reason: unreachable ? 'PROVIDER_UNAVAILABLE' : 'CODE_REJECTED' });
    return unreachable
      ? fail(reply, 503, 'TRUECALLER_UNAVAILABLE', 'Truecaller is not responding right now. Please confirm with an OTP instead.', request.id)
      : fail(reply, 401, 'TRUECALLER_VERIFICATION_FAILED', 'Truecaller could not verify you.', request.id);
  }

  let phone: string | null = null;
  try {
    if (info?.phone_number_verified === true && info.phone_number && (!info.phone_number_country_code || info.phone_number_country_code.toUpperCase() === 'IN')) {
      phone = normalizeIndianPhone(String(info.phone_number));
    }
  } catch {
    phone = null;
  }
  const owner = await ctx.prisma.user.findUnique({ where: { id: ctx.userId }, select: { phone: true } });
  // The number Truecaller proves must be this account's own number, never one the app names
  if (!phone || !owner || phone !== owner.phone) {
    await auditStepUp(ctx.prisma, request, 'STEP_UP_FAILED', ctx.userId, { purpose: ctx.purpose, method: 'TRUECALLER', reason: phone ? 'NUMBER_MISMATCH' : 'NUMBER_NOT_VERIFIED' });
    return fail(reply, 403, 'STEP_UP_NUMBER_MISMATCH', 'Truecaller could not confirm this account\'s number.', request.id);
  }

  const proof = await issueProof(ctx.prisma, { userId: ctx.userId, sessionId: ctx.sessionId, purpose: ctx.purpose, method: 'TRUECALLER' });
  await auditStepUp(ctx.prisma, request, 'STEP_UP_ISSUED', ctx.userId, { purpose: ctx.purpose, method: 'TRUECALLER' });
  return reply.send({ success: true, data: { proof, header: PROOF_HEADER, expiresInSeconds: STEP_UP_TTL_SECONDS } });
}

/** OTP is offered only where a real SMS provider is configured (or in tests). */
const otpAvailable = () => ['production', 'dev_test'].includes(getEnv().SMS_PROVIDER) || process.env.NODE_ENV === 'test';

export async function stepUpOtpRequestHandler(request: FastifyRequest, reply: FastifyReply) {
  const parsed = purposeSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const ctx = await begin(request, reply, parsed.data.purpose);
  if (!ctx) return reply;
  if (!otpAvailable()) return fail(reply, 404, 'STEP_UP_OTP_UNAVAILABLE', 'OTP confirmation is not available.', request.id);
  const owner = await ctx.prisma.user.findUnique({ where: { id: ctx.userId }, select: { phone: true } });
  if (!owner) return fail(reply, 404, 'NOT_FOUND', 'Account not found.', request.id);
  const limit = await consumeDbRateLimit(ctx.prisma, `su:otp:req:user:${ctx.userId}`, 5, 600000);
  if (!limit.allowed) {
    reply.header('Retry-After', limit.retryAfter.toString());
    return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
  }
  const cooldown = await checkOtpResendCooldown(ctx.prisma, owner.phone);
  if (!cooldown.allowed) {
    reply.header('Retry-After', cooldown.retryAfter.toString());
    return fail(reply, 429, 'OTP_RESEND_COOLDOWN', `Please wait ${cooldown.retryAfter}s before asking for another OTP.`, request.id);
  }
  const dayCap = await otpDailyCapDenial(ctx.prisma, { phone: owner.phone, ip: request.ip, deviceId: request.headers['x-device-id'] });
  if (dayCap) {
    reply.header('Retry-After', String(dayCap.retryAfter));
    return fail(reply, 429, 'DAILY_OTP_LIMIT', dayCap.message, request.id);
  }
  const env = getEnv();
  const otp = generateOtp();
  const otpHash = hashValue(otp);
  await ctx.prisma.otpVerification.updateMany({ where: { phone: owner.phone, isUsed: false }, data: { isUsed: true } });
  await ctx.prisma.otpVerification.create({ data: { phone: owner.phone, otpHash, expiresAt: new Date(Date.now() + env.OTP_EXPIRY_SECONDS * 1000) } });
  const sent = await getSmsProvider().sendOtp(owner.phone, otp).catch(() => false);
  if (!sent) {
    await ctx.prisma.otpVerification.deleteMany({ where: { phone: owner.phone, otpHash } });
    return fail(reply, 503, 'OTP_SEND_FAILED', 'We could not send the OTP. Please try again in a moment.', request.id);
  }
  return reply.send({ success: true, data: { expiresInSeconds: env.OTP_EXPIRY_SECONDS } });
}

export async function stepUpOtpVerifyHandler(request: FastifyRequest, reply: FastifyReply) {
  const parsed = otpVerifySchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'The request is not valid.', request.id);
  const ctx = await begin(request, reply, parsed.data.purpose);
  if (!ctx) return reply;
  if (!otpAvailable()) return fail(reply, 404, 'STEP_UP_OTP_UNAVAILABLE', 'OTP confirmation is not available.', request.id);
  const env = getEnv();
  const owner = await ctx.prisma.user.findUnique({ where: { id: ctx.userId }, select: { phone: true } });
  if (!owner) return fail(reply, 404, 'NOT_FOUND', 'Account not found.', request.id);
  const limit = await consumeDbRateLimit(ctx.prisma, `su:otp:verify:user:${ctx.userId}`, 10, 600000);
  if (!limit.allowed) {
    reply.header('Retry-After', limit.retryAfter.toString());
    return fail(reply, 429, 'TOO_MANY_REQUESTS', 'Too many attempts. Please try again later.', request.id);
  }
  const record = await ctx.prisma.otpVerification.findFirst({
    where: { phone: owner.phone, isUsed: false, expiresAt: { gt: new Date() } },
    orderBy: { createdAt: 'desc' }
  });
  if (!record) return fail(reply, 400, 'OTP_EXPIRED_OR_INVALID', 'OTP has expired or is invalid. Please request a new OTP.', request.id);
  if (!constantTimeCompare(hashValue(parsed.data.otp), record.otpHash)) {
    const attempts = record.attempts + 1;
    await ctx.prisma.otpVerification.update({ where: { id: record.id }, data: { attempts, isUsed: attempts >= env.MAX_OTP_ATTEMPTS } });
    await auditStepUp(ctx.prisma, request, 'STEP_UP_FAILED', ctx.userId, { purpose: ctx.purpose, method: 'OTP', reason: 'WRONG_OTP' });
    return fail(reply, 400, attempts >= env.MAX_OTP_ATTEMPTS ? 'MAX_ATTEMPTS_EXCEEDED' : 'INVALID_OTP', 'Incorrect OTP. Please check and try again.', request.id);
  }
  const marked = await ctx.prisma.otpVerification.updateMany({ where: { id: record.id, isUsed: false }, data: { isUsed: true } });
  if (marked.count === 0) return fail(reply, 400, 'OTP_ALREADY_USED', 'This OTP has already been used.', request.id);
  const proof = await issueProof(ctx.prisma, { userId: ctx.userId, sessionId: ctx.sessionId, purpose: ctx.purpose, method: 'OTP' });
  await auditStepUp(ctx.prisma, request, 'STEP_UP_ISSUED', ctx.userId, { purpose: ctx.purpose, method: 'OTP' });
  return reply.send({ success: true, data: { proof, header: PROOF_HEADER, expiresInSeconds: STEP_UP_TTL_SECONDS } });
}
