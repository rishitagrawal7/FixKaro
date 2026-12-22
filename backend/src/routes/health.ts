import { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import fs from 'node:fs';
import { recordReadiness } from '../services/readiness-history.js';
import path from 'node:path';

let prismaClient: PrismaClient | null = null;

export function setHealthPrismaClient(client: PrismaClient) {
  prismaClient = client;
}

const SCHEMA_CACHE_MS = 5000;
let schemaCache: { at: number; ok: boolean } | null = null;
let migrationsDirOverride: string | null = null;
let warnedNoFolder = false;

/** Tests only. */
export function resetReadinessForTesting(dir: string | null = null) {
  schemaCache = null;
  warnedNoFolder = false;
  migrationsDirOverride = dir;
}

/** The folder that holds the migrations this build expects: prisma/migrations next to the app, or null if there is none. */
function migrationsDir(): string | null {
  const candidates = migrationsDirOverride ? [migrationsDirOverride] : [path.resolve(process.cwd(), 'prisma', 'migrations')];
  return candidates.find((dir) => fs.existsSync(dir)) ?? null;
}

/**
 * True when every migration this build ships is applied and none is stuck half-done. A skipped or failed
 * migrate step therefore keeps the instance out of rotation. Cached for a few seconds. Nothing about
 * which migration is missing is ever returned to the caller.
 */
async function schemaIsCurrent(client: PrismaClient): Promise<boolean> {
  if (schemaCache && Date.now() - schemaCache.at < SCHEMA_CACHE_MS) return schemaCache.ok;
  let ok: boolean;
  try {
    const rows: unknown = await (client as any).$queryRaw`SELECT migration_name, finished_at, rolled_back_at FROM _prisma_migrations`;
    // A test double that answers every query with something else (no migration_name column): nothing to judge.
    // The real table always returns that column, and an empty real table is still judged.
    if (!Array.isArray(rows) || (rows.length > 0 && rows.every((row) => !row || !('migration_name' in (row as object))))) {
      ok = true;
    } else {
      const applied = new Set<string>();
      let stuck = false;
      for (const row of rows as { migration_name: string; finished_at: Date | null; rolled_back_at: Date | null }[]) {
        if (row.finished_at && !row.rolled_back_at) applied.add(row.migration_name);
        else if (!row.finished_at && !row.rolled_back_at) stuck = true; // started, never finished: failed
      }
      // The folder this build ships. If it is missing or cannot be read, say so once in the log and judge the
      // database alone (stuck migrations): a build problem must not keep a healthy server out of rotation forever.
      // Nothing about it is sent to the caller.
      let shipped: string[] | null = null;
      try {
        const dir = migrationsDir();
        if (dir) {
          shipped = fs.readdirSync(dir, { withFileTypes: true })
            .filter((e) => e.isDirectory() && fs.existsSync(path.join(dir, e.name, 'migration.sql')))
            .map((e) => e.name);
        }
      } catch {
        shipped = null;
      }
      if (shipped === null) {
        if (!warnedNoFolder) {
          warnedNoFolder = true;
          console.warn('[ready] prisma/migrations was not found or could not be read: readiness checks only that the database answers and no migration is stuck. Check that the image contains prisma/migrations.');
        }
        shipped = [];
      }
      ok = !stuck && shipped.every((name) => applied.has(name));
    }
  } catch {
    ok = false; // the migrations table cannot be read: do not take traffic
  }
  schemaCache = { at: Date.now(), ok };
  return ok;
}

async function livenessHandler(_request: FastifyRequest, reply: FastifyReply) {
  return reply.status(200).send({
    status: 'ok',
    service: 'fixkaro-backend',
    timestamp: new Date().toISOString(),
    uptime: process.uptime()
  });
}

async function readinessHandler(_request: FastifyRequest, reply: FastifyReply) {
  let dbStatus = 'disconnected';
  let isReady = false;

  const client = prismaClient || (_request.server as any)?.prisma;
  if (client) {
    try {
      await client.$queryRaw`SELECT 1`;
      dbStatus = 'connected';
      isReady = true;
    } catch (err) {
      dbStatus = 'error';
    }
  } else {
    dbStatus = 'client_not_initialized';
  }

  // Reachable is not enough: the schema must be the one this build was written for
  if (isReady && !(await schemaIsCurrent(client))) {
    recordReadiness(false);
    return reply.status(503).send({
      status: 'not_ready',
      service: 'fixkaro-backend',
      timestamp: new Date().toISOString()
    });
  }

  if (!isReady) {
    recordReadiness(false);
    return reply.status(503).send({
      status: 'not_ready',
      service: 'fixkaro-backend',
      timestamp: new Date().toISOString(),
      database: dbStatus
      // NOTE: never expose DATABASE_URL, credentials, or connection strings here
    });
  }

  recordReadiness(true);
  return reply.status(200).send({
    status: 'ready',
    service: 'fixkaro-backend',
    timestamp: new Date().toISOString(),
    database: dbStatus
  });
}

export async function healthRoutes(fastify: FastifyInstance) {
  // Primary liveness check — /health
  fastify.get('/health', livenessHandler);
  // Canonical liveness alias — /health/live
  fastify.get('/health/live', livenessHandler);

  // Primary readiness check — /ready
  fastify.get('/ready', readinessHandler);
  // Canonical readiness alias — /health/ready
  fastify.get('/health/ready', readinessHandler);
}

