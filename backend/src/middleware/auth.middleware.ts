import { FastifyRequest, FastifyReply } from 'fastify';
import { UserRole } from '@prisma/client';
import { getEnv } from '../config/env.js';
import { verifyJwt } from '../utils/crypto.js';

declare module 'fastify' {
  interface FastifyRequest {
    user?: {
      userId: string;
      role: UserRole;
    };
  }
}

export async function requireAuth(request: FastifyRequest, reply: FastifyReply) {
  const authHeader = request.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return reply.status(401).send({
      success: false,
      error: {
        code: 'UNAUTHORIZED',
        message: 'Authentication required. Missing or malformed Bearer token.',
        requestId: request.id
      }
    });
  }

  const token = authHeader.substring(7).trim();
  const env = getEnv();

  try {
    const payload = verifyJwt(token, env.JWT_SECRET);
    request.user = {
      userId: payload.sub || (payload as any).userId,
      role: payload.role as UserRole
    };
  } catch (err) {
    return reply.status(401).send({
      success: false,
      error: {
        code: 'INVALID_TOKEN',
        message: `Authentication failed: ${(err as Error).message}`,
        requestId: request.id
      }
    });
  }
}

export function requireRole(...allowedRoles: UserRole[]) {
  return async (request: FastifyRequest, reply: FastifyReply) => {
    // Ensure requireAuth ran first
    if (!request.user) {
      return reply.status(401).send({
        success: false,
        error: {
          code: 'UNAUTHORIZED',
          message: 'Authentication required before checking permissions.',
          requestId: request.id
        }
      });
    }

    if (!allowedRoles.includes(request.user.role)) {
      return reply.status(403).send({
        success: false,
        error: {
          code: 'FORBIDDEN',
          message: `Access denied. Requires one of roles: ${allowedRoles.join(', ')}`,
          requestId: request.id
        }
      });
    }
  };
}
