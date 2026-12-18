import crypto from 'node:crypto';
import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { isFeatureEnabled } from './feature-flag.service.js';

export const STEP_UP_FLAG = 'login_step_up_enabled';
export const STEP_UP_TTL_SECONDS = 300;

/** What a proof is for. A proof for one purpose is useless for another. */
export const STEP_UP_PURPOSES = ['BANK', 'PAYOUT', 'DELETE'] as const;
export type StepUpPurpose = (typeof STEP_UP_PURPOSES)[number];
export const isPurpose = (value: unknown): value is StepUpPurpose => (STEP_UP_PURPOSES as readonly string[]).includes(value as string);

export const PROOF_HEADER = 'x-step-up-proof';

const sha256 = (value: string) => crypto.createHash('sha256').update(value).digest('hex');

let prismaClient: PrismaClient | null = null;
export function setStepUpPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const db = (request: FastifyRequest): PrismaClient =>
  ((request as any).server?.prisma as PrismaClient | undefined) ?? prismaClient ?? (() => { throw new Error('Prisma client not initialized for step-up'); })();

/** The flag cannot be read, so the sensitive action must not go ahead unchecked. */
export class StepUpUnavailableError extends Error {
  constructor() {
    super('Step-up flag cannot be read');
    this.name = 'StepUpUnavailableError';
  }
}

/**
 * Fails closed. Outside NODE_ENV=test, a client with no feature-flag table, or any error while
 * reading the flag, throws StepUpUnavailableError (the routes answer 503) instead of quietly
 * treating the check as off. Only a bare test app (NODE_ENV=test, no table at all) uses the flag's
 * default, which is off.
 */
export async function stepUpEnabled(prisma: PrismaClient): Promise<boolean> {
  if (typeof (prisma as any)?.featureFlag?.findUnique !== 'function') {
    if (process.env.NODE_ENV === 'test') return isFeatureEnabled(prisma, STEP_UP_FLAG);
    throw new StepUpUnavailableError();
  }
  try {
    const flag = await prisma.featureFlag.findUnique({ where: { key: STEP_UP_FLAG } });
    if (flag) return Boolean(flag.enabled);
  } catch {
    throw new StepUpUnavailableError();
  }
  return isFeatureEnabled(prisma, STEP_UP_FLAG); // no row yet: the flag's default, off
}

const unavailable = (request: FastifyRequest, reply: FastifyReply) =>
  reply.status(503).send({ success: false, error: { code: 'SERVICE_UNAVAILABLE', message: 'Please try again in a moment.', requestId: request.id } });

export async function auditStepUp(
  prisma: PrismaClient, request: FastifyRequest, action: string, userId: string | null, detail: Record<string, unknown>
) {
  try {
    await prisma.auditLog.create({
      data: {
        actorId: userId,
        action,
        entityType: 'User',
        entityId: userId,
        ipAddress: (request.ip || '').slice(0, 45) || null,
        newState: detail as object
      }
    });
  } catch {
    // The decision must not depend on the audit write
  }
}

/** Gives the person a one-use proof for one purpose in this session. Only its hash is kept. */
export async function issueProof(
  prisma: PrismaClient, input: { userId: string; sessionId: string; purpose: StepUpPurpose; method: 'TRUECALLER' | 'OTP' }
): Promise<string> {
  const raw = crypto.randomBytes(32).toString('base64url');
  await prisma.stepUpProof.create({
    data: {
      userId: input.userId,
      sessionId: input.sessionId,
      purpose: input.purpose,
      method: input.method,
      tokenHash: sha256(raw),
      expiresAt: new Date(Date.now() + STEP_UP_TTL_SECONDS * 1000)
    }
  });
  if (Math.random() < 0.05) {
    await prisma.stepUpProof.deleteMany({ where: { expiresAt: { lt: new Date(Date.now() - 3600_000) } } }).catch(() => undefined);
  }
  return raw;
}

export type ProofCheck = { ok: true; tokenHash: string; claimedAt: Date } | { ok: false; reason: 'MISSING' | 'UNKNOWN' | 'OTHER_USER' | 'OTHER_SESSION' | 'WRONG_PURPOSE' | 'EXPIRED' | 'REUSED' };

/**
 * Uses a proof, once. The check and the use are one statement, so two requests with the same proof
 * cannot both pass. When it fails, a second look says why (for the audit log only).
 * The route guard hands the proof back (releaseProof) if the request is then refused as invalid.
 */
export async function consumeProof(
  prisma: PrismaClient, input: { userId: string; sessionId: string; purpose: StepUpPurpose; rawProof: string | undefined }
): Promise<ProofCheck> {
  if (!input.rawProof || input.rawProof.length < 20 || input.rawProof.length > 200) return { ok: false, reason: 'MISSING' };
  const tokenHash = sha256(input.rawProof);
  const claimedAt = new Date();
  const used = await prisma.stepUpProof.updateMany({
    where: {
      tokenHash, userId: input.userId, sessionId: input.sessionId, purpose: input.purpose,
      consumedAt: null, expiresAt: { gt: new Date() }
    },
    data: { consumedAt: claimedAt }
  });
  if (used.count === 1) return { ok: true, tokenHash, claimedAt };
  const row = await prisma.stepUpProof.findUnique({ where: { tokenHash } });
  if (!row) return { ok: false, reason: 'UNKNOWN' };
  if (row.userId !== input.userId) return { ok: false, reason: 'OTHER_USER' };
  if (row.sessionId !== input.sessionId) return { ok: false, reason: 'OTHER_SESSION' };
  if (row.purpose !== input.purpose) return { ok: false, reason: 'WRONG_PURPOSE' };
  if (row.consumedAt) return { ok: false, reason: 'REUSED' };
  return { ok: false, reason: 'EXPIRED' };
}

/** The status codes that mean "the request was refused as invalid, nothing was done". */
export const STEP_UP_RELEASE_STATUSES = [400, 422];

/**
 * Gives a claimed proof back, but only the claim this request made (same time stamp), so it can never
 * undo a use by another request. Used when the request is refused as invalid after the proof passed.
 */
export async function releaseProof(prisma: PrismaClient, claim: { tokenHash: string; claimedAt: Date }): Promise<void> {
  await prisma.stepUpProof.updateMany({ where: { tokenHash: claim.tokenHash, consumedAt: claim.claimedAt }, data: { consumedAt: null } });
}

/**
 * onSend hook. A typo should not cost a re-verify: if the guard claimed a proof and the handler then
 * answered 400/422 (invalid input, a blocker that stopped it before changing anything), the proof is
 * given back before the answer leaves. Any other answer, including a server error, keeps it used.
 */
export async function releaseStepUpOnRejection(request: FastifyRequest, reply: FastifyReply): Promise<void> {
  const claim = (request as any).stepUpClaim as { tokenHash: string; claimedAt: Date } | undefined;
  if (!claim || !STEP_UP_RELEASE_STATUSES.includes(reply.statusCode)) return;
  (request as any).stepUpClaim = undefined;
  try {
    await releaseProof(db(request), claim);
  } catch {
    // Keeping the proof used is the safe side
  }
}

/**
 * Route guard for a sensitive action. With the flag off it does nothing, so behaviour is unchanged.
 * With it on, the request needs a fresh single-use proof for this user, session and purpose.
 */
export function requireStepUp(purpose: StepUpPurpose) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    let prisma: PrismaClient;
    try {
      prisma = db(request);
    } catch {
      // No database client wired: only a bare test app, where the feature is off. Anywhere else, stop.
      if (process.env.NODE_ENV === 'test') return;
      return unavailable(request, reply);
    }
    // A browser session can never do these, with the step-up flag on or off
    if (request.user?.clientKind === 'web' && (request.user.role === 'CUSTOMER' || request.user.role === 'WORKER')) {
      await auditStepUp(prisma, request, 'STEP_UP_DENIED', request.user.userId, { purpose, reason: 'WEB_SESSION', route: request.routeOptions?.url });
      return reply.status(403).send({ success: false, error: { code: 'STEP_UP_UNAVAILABLE_ON_WEB', message: 'Use the FixKaro app on your phone for this action.', purpose, requestId: request.id } });
    }
    try {
      if (!(await stepUpEnabled(prisma))) return;
    } catch {
      return unavailable(request, reply);
    }
    const user = request.user;
    const deny = async (code: string, message: string, reason: string) => {
      await auditStepUp(prisma, request, 'STEP_UP_DENIED', user?.userId ?? null, { purpose, reason, route: request.routeOptions?.url });
      return reply.status(403).send({ success: false, error: { code, message, purpose, requestId: request.id } });
    };
    if (!user) return deny('STEP_UP_REQUIRED', 'Please confirm it is you to continue.', 'NO_USER');
    // Step-up protects customers and professionals; admin console actions have their own controls
    if (user.role !== 'CUSTOMER' && user.role !== 'WORKER') return;
    // A browser session can never confirm these actions: there is no way to prove it there
    if (user.clientKind === 'web') return deny('STEP_UP_UNAVAILABLE_ON_WEB', 'Use the FixKaro app on your phone for this action.', 'WEB_SESSION');
    if (!user.sessionId) return deny('STEP_UP_REQUIRED', 'Please sign in again, then confirm it is you.', 'NO_SESSION');
    const header = request.headers[PROOF_HEADER];
    const check = await consumeProof(prisma, {
      userId: user.userId, sessionId: user.sessionId, purpose, rawProof: Array.isArray(header) ? header[0] : header
    });
    if (!check.ok) {
      return deny(check.reason === 'MISSING' ? 'STEP_UP_REQUIRED' : 'STEP_UP_INVALID',
        check.reason === 'MISSING' ? 'Please confirm it is you to continue.' : 'The confirmation is not valid or has expired. Please confirm again.',
        check.reason);
    }
    (request as any).stepUpClaim = { tokenHash: check.tokenHash, claimedAt: check.claimedAt };
    await auditStepUp(prisma, request, 'STEP_UP_CONSUMED', user.userId, { purpose, route: request.routeOptions?.url });
  };
}
