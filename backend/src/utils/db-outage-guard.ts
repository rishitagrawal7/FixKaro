/**
 * One guarantee for every write request: if the database failed while it was being handled, the client
 * gets 503, even if some code path caught the error and carried on. Nothing is reported as saved that
 * may not have been.
 */
import { AsyncLocalStorage } from 'node:async_hooks';
import { PrismaClient } from '@prisma/client';
import type { FastifyInstance } from 'fastify';

/**
 * The database is down, unreachable, out of connections or dropped ours: a 503 the client may retry.
 * Prisma reports this in more than one shape: an initialization error with no code when it cannot
 * connect at all, and P2010 wrapping the Postgres code when a raw query loses its connection.
 */
export function isDatabaseUnavailable(error: any): boolean {
  const code = error?.code ?? error?.errorCode;
  if (['P1001', 'P1002', 'P1008', 'P1017', 'P2024', 'P2028'].includes(code)) return true;
  if (error?.constructor?.name === 'PrismaClientInitializationError') return true;
  // 08xxx connection exceptions, 57P01-57P03 server shutting down, 53300 too many connections
  const pgCode = String(error?.meta?.code ?? '');
  return code === 'P2010' && (/^08/.test(pgCode) || /^57P0[123]$/.test(pgCode) || pgCode === '53300');
}

type RequestState = { down: boolean };
const requestState = new AsyncLocalStorage<RequestState>();

const WATCHED = Symbol('fixkaro.watched');

/**
 * Notes on the current request any operation the database could not serve, and returns the same client.
 * Every model and raw query of a Prisma client goes through its `_request` method, including those inside
 * transactions. That is internal to Prisma: tests/db_outage_real_db.test.ts fails if an upgrade drops it.
 */
export function watchDatabase(prisma: PrismaClient): PrismaClient {
  const client = prisma as any;
  if (!client || typeof client._request !== 'function' || client[WATCHED]) return prisma;
  client[WATCHED] = true;
  const request = client._request;
  client._request = async function watchedRequest(this: unknown, params: unknown) {
    try {
      return await request.call(this, params);
    } catch (error) {
      if (isDatabaseUnavailable(error)) {
        const state = requestState.getStore();
        if (state) state.down = true;
      }
      throw error;
    }
  };
  return prisma;
}

const SAFE_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);

export function registerOutageGuard(app: FastifyInstance): void {
  app.decorateRequest('dbState', null);
  // preValidation runs after the body is read, so the request's context survives it
  app.addHook('preValidation', (request, _reply, done) => {
    const state: RequestState = { down: false };
    (request as any).dbState = state;
    requestState.run(state, done);
  });
  app.addHook('onSend', async (request, reply, payload) => {
    const state = (request as any).dbState as RequestState | null;
    if (!state?.down || SAFE_METHODS.has(request.method) || reply.statusCode >= 500) return payload;
    reply.code(503).header('content-type', 'application/json; charset=utf-8');
    return JSON.stringify({
      success: false,
      error: { code: 'DATABASE_UNAVAILABLE', message: 'Database is temporarily unavailable. Please retry shortly.', requestId: request.id },
    });
  });
}
