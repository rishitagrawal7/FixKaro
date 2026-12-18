/**
 * Idempotency-Key for money routes (cash). A repeat of the same request, by the same person, with the same
 * key and body, gets the stored answer and does nothing twice. Two copies arriving at once: one runs, the
 * other waits for its answer. The same key with a DIFFERENT body (another booking, worker or amount) is
 * refused with 409 and nothing runs: a key names one request.
 *
 * How: the first request claims a row in idempotency_records (unique key, status 0 = running). When the
 * answer is a success it is stored; any other answer (an error, a refusal, a crash) removes the claim, so
 * a corrected retry with the same key runs again. Keys are scoped to the route and the caller, so one
 * person's key can never replay another's answer. A fingerprint of the body is kept in the row's endpoint
 * column ("scope:fingerprint"), so no schema change is needed.
 */
import crypto from 'node:crypto';
import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';

const HEADERS = ['idempotency-key', 'x-idempotency-key'];
const TTL_MS = 24 * 3600_000;
const WAIT_MS = 8000;
const POLL_MS = 100;
const MAX_KEY_LENGTH = 200;
// Longer than any money transaction (the longest allowed is 120 s), so a live request is never taken over
const STALE_CLAIM_MS = 300_000;

interface Claim { key: string }

export function headerIdempotencyKey(request: FastifyRequest): string | undefined {
  for (const name of HEADERS) {
    const value = request.headers[name];
    const text = Array.isArray(value) ? value[0] : value;
    if (typeof text === 'string' && text.trim()) return text.trim().slice(0, MAX_KEY_LENGTH);
  }
  return undefined;
}

const sha = (text: string) => crypto.createHash('sha256').update(text).digest('hex');
const scopedKey = (scope: string, userId: string, key: string) => `idem:${scope}:${userId}:${sha(key)}`;
/** What the request asked for. Key order does not matter. */
const fingerprint = (body: unknown) =>
  sha(JSON.stringify(body ?? null, (_k, v) => (v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => a.localeCompare(b))) : v))).slice(0, 32);

const isUnique = (err: any) => err?.code === 'P2002' || String(err?.message ?? '').includes('Unique constraint');
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

const prismaOf = (request: FastifyRequest): PrismaClient | undefined => (request.server as any)?.prisma;

/** preHandler: replays a stored answer, waits for a running copy, or claims the key and lets the handler run. */
export function idempotent(scope: string) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    const raw = headerIdempotencyKey(request);
    const userId = request.user?.userId;
    const prisma = prismaOf(request);
    if (!raw || !userId || typeof (prisma as any)?.idempotencyRecord?.create !== 'function') return;
    const key = scopedKey(scope, userId, raw);
    const tag = `${scope}:${fingerprint(request.body)}`;

    const deadline = Date.now() + WAIT_MS;
    for (;;) {
      try {
        await prisma!.idempotencyRecord.create({
          data: { key, userId, endpoint: tag, statusCode: 0, responseBody: '', expireAt: new Date(Date.now() + TTL_MS) }
        });
        (request as any).idemClaim = { key } satisfies Claim;
        return;
      } catch (err) {
        if (!isUnique(err)) throw err;
      }
      const row = await prisma!.idempotencyRecord.findUnique({ where: { key } });
      if (!row) continue; // removed while we looked: claim it
      if (row.expireAt.getTime() <= Date.now()) {
        await prisma!.idempotencyRecord.deleteMany({ where: { key, expireAt: row.expireAt } });
        continue;
      }
      // The key was used for another request: refuse, change nothing
      if (row.endpoint !== tag) {
        return reply.status(409).send({
          success: false,
          error: { code: 'IDEMPOTENCY_KEY_REUSED', message: 'This Idempotency-Key was already used for a different request. Use a new key.', requestId: request.id }
        });
      }
      // A claim whose request died (server stopped) must not block the key forever
      if (row.statusCode === 0 && Date.now() - row.createdAt.getTime() > STALE_CLAIM_MS) {
        await prisma!.idempotencyRecord.deleteMany({ where: { key, statusCode: 0, createdAt: row.createdAt } });
        continue;
      }
      if (row.statusCode > 0) {
        reply.header('idempotent-replay', 'true').header('content-type', 'application/json; charset=utf-8');
        return reply.status(row.statusCode).send(row.responseBody);
      }
      if (Date.now() > deadline) {
        return reply.status(409).send({
          success: false,
          error: { code: 'REQUEST_IN_PROGRESS', message: 'The same request is still being processed. Please wait a moment.', requestId: request.id }
        });
      }
      await sleep(POLL_MS);
    }
  };
}

/** onSend hook: stores a success under the claim, removes the claim for anything else. */
export async function finishIdempotency(request: FastifyRequest, reply: FastifyReply, payload: unknown): Promise<unknown> {
  const claim = (request as any).idemClaim as Claim | undefined;
  if (!claim) return payload;
  (request as any).idemClaim = undefined;
  const prisma = prismaOf(request);
  if (!prisma) return payload;
  try {
    if (reply.statusCode >= 200 && reply.statusCode < 300 && typeof payload === 'string') {
      await prisma.idempotencyRecord.update({ where: { key: claim.key }, data: { statusCode: reply.statusCode, responseBody: payload } });
    } else {
      await prisma.idempotencyRecord.deleteMany({ where: { key: claim.key } });
    }
  } catch {
    // A claim that cannot be cleaned up expires by itself; the money step is protected by its own locks
    await prisma.idempotencyRecord.deleteMany({ where: { key: claim.key } }).catch(() => undefined);
  }
  return payload;
}
