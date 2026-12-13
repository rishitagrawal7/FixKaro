import { rethrowIfDatabaseError } from '../utils/prisma-error.util.js';
import { PrismaClient } from '@prisma/client';
import { FastifyRequest } from 'fastify';

const memoryIdempotency = new Map<string, { statusCode: number; responseBody: string; expireAt: number }>();

export function extractIdempotencyKey(request: FastifyRequest): string | undefined {
  const headerKey = request.headers['x-idempotency-key'] || request.headers['idempotency-key'];
  if (typeof headerKey === 'string' && headerKey.trim().length > 0) {
    return headerKey.trim();
  }
  const bodyKey = (request.body as any)?.idempotencyKey;
  if (typeof bodyKey === 'string' && bodyKey.trim().length > 0) {
    return bodyKey.trim();
  }
  return undefined;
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
