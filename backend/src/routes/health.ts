import { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';

let prismaClient: PrismaClient | null = null;

export function setHealthPrismaClient(client: PrismaClient) {
  prismaClient = client;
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

  if (!isReady) {
    return reply.status(503).send({
      status: 'not_ready',
      service: 'fixkaro-backend',
      timestamp: new Date().toISOString(),
      database: dbStatus
      // NOTE: never expose DATABASE_URL, credentials, or connection strings here
    });
  }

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

