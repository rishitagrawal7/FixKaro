import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';

let prismaClient: PrismaClient | null = null;
export function setCustomerSessionPrismaClient(client: PrismaClient) {
  prismaClient = client;
}
const getPrisma = (): PrismaClient => {
  if (!prismaClient) throw new Error('Prisma client not initialized for CustomerSessionController');
  return prismaClient;
};

const revokeSchema = z.object({ sessionId: z.string().uuid() }).strict();

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

async function audit(prisma: PrismaClient, request: FastifyRequest, action: string, detail: Record<string, unknown>) {
  await prisma.auditLog.create({
    data: {
      actorId: request.user!.userId, action, entityType: 'User', entityId: request.user!.userId,
      ipAddress: (request.ip || '').slice(0, 45) || null, newState: detail as object
    }
  }).catch(() => undefined);
}

/** The signed-in person's own live sessions. Nobody else's are ever listed or touched. */
export async function listCustomerSessionsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const rows = await prisma.refreshToken.findMany({
    where: { userId: request.user!.userId, isRevoked: false, expiresAt: { gt: new Date() } },
    orderBy: { createdAt: 'desc' }
  });
  const current = request.user!.sessionId;
  return reply.send({
    success: true,
    data: rows.map((row) => {
      const sessionId = row.sessionId ?? row.id;
      return {
        sessionId,
        deviceLabel: row.deviceLabel ?? (row.clientKind === 'web' ? 'Web browser' : 'Mobile app'),
        clientKind: row.clientKind,
        signedInAt: row.verifiedAt ?? row.createdAt,
        lastUsedAt: row.lastUsedAt ?? row.createdAt,
        current: !!current && sessionId === current
      };
    })
  });
}

export async function revokeCustomerSessionHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const parsed = revokeSchema.safeParse(request.body);
  if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'sessionId is required.', request.id);
  const { sessionId } = parsed.data;
  // Removed rather than marked revoked: a revoked token shown again is read as theft and ends every session
  const result = await prisma.refreshToken.deleteMany({
    where: { userId: request.user!.userId, OR: [{ sessionId }, { id: sessionId }] }
  });
  // A session that is not yours looks exactly like one that does not exist
  if (result.count === 0) return fail(reply, 404, 'NOT_FOUND', 'Session not found.', request.id);
  await audit(prisma, request, 'SESSION_REVOKED', { sessionId, own: sessionId === request.user!.sessionId });
  return reply.send({ success: true, message: 'Session ended.' });
}

export async function revokeOtherCustomerSessionsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma();
  const current = request.user!.sessionId;
  if (!current) return fail(reply, 409, 'SIGN_IN_AGAIN', 'Please sign in again to use this.', request.id);
  // Ids first: a "not equal" test on a column that can be empty (older sessions) would skip those rows
  const keep = await prisma.refreshToken.findMany({
    where: { userId: request.user!.userId, OR: [{ sessionId: current }, { id: current }] },
    select: { id: true }
  });
  const result = await prisma.refreshToken.deleteMany({
    where: { userId: request.user!.userId, id: { notIn: keep.map((row) => row.id) } }
  });
  await audit(prisma, request, 'SESSIONS_REVOKED_OTHERS', { count: result.count });
  return reply.send({ success: true, data: { ended: result.count } });
}
