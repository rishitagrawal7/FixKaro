import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { PrismaClient } from '@prisma/client';
import { FastifyRequest } from 'fastify';
import crypto from 'node:crypto';

const memoryIdempotency = new Map<string, { statusCode: number; responseBody: string; expireAt: number }>();

const sha = (text: string) => crypto.createHash('sha256').update(text).digest('hex');

/**
 * The key the client sent, made private to the signed-in person and to the route: `<userId>:<route>:<key>`.
 * A key someone else sent, or the same key on another route, is a different key, so one person can never get
 * another person's stored answer (or booking) back by guessing or reusing a key. Without a signed-in user there
 * is no idempotency (every caller of this is behind sign-in). A long key is shortened by hashing, so the stored
 * value always fits the 255-character columns.
 */
export function extractIdempotencyKey(request: FastifyRequest): string | undefined {
  const headerKey = request.headers['x-idempotency-key'] || request.headers['idempotency-key'];
  let raw: string | undefined;
  if (typeof headerKey === 'string' && headerKey.trim().length > 0) raw = headerKey.trim();
  else {
    const bodyKey = (request.body as any)?.idempotencyKey;
    if (typeof bodyKey === 'string' && bodyKey.trim().length > 0) raw = bodyKey.trim();
  }
  const userId = request.user?.userId;
  if (!raw || !userId) return undefined;
  const route = String(request.routeOptions?.url ?? request.url ?? '').split('?')[0];
  return `${userId}:${sha(route).slice(0, 10)}:${raw.length > 150 ? sha(raw) : raw}`;
}

export async function getIdempotencyRecord(
  prisma: PrismaClient,
  key: string
): Promise<{ statusCode: number; responseBody: string } | null> {
  const now = Date.now();
  try {
    const record = await prisma.idempotencyRecord.findUnique({
      where: { key }
    });
    if (record && record.expireAt.getTime() > now) {
      return {
        statusCode: record.statusCode,
        responseBody: record.responseBody
      };
    }
    return null;
  } catch (dbError) { rethrowIfDatabaseError(dbError);
    const mem = memoryIdempotency.get(key);
    if (mem && mem.expireAt > now) {
      return {
        statusCode: mem.statusCode,
        responseBody: mem.responseBody
      };
    }
    return null;
  }
}

export async function saveIdempotencyRecord(
  prisma: PrismaClient,
  key: string,
  endpoint: string,
  statusCode: number,
  responseBody: any,
  userId?: string,
  ttlMs = 86400000
): Promise<void> {
  const expireAt = new Date(Date.now() + ttlMs);
  const serialized = typeof responseBody === 'string' ? responseBody : JSON.stringify(responseBody);

  try {
    await prisma.idempotencyRecord.upsert({
      where: { key },
      update: {
        statusCode,
        responseBody: serialized,
        expireAt
      },
      create: {
        key,
        userId: userId || null,
        endpoint,
        statusCode,
        responseBody: serialized,
        expireAt
      }
    });
  } catch (dbError) { rethrowIfDatabaseError(dbError);
    memoryIdempotency.set(key, {
      statusCode,
      responseBody: serialized,
      expireAt: expireAt.getTime()
    });
  }
}
