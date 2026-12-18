import { FastifyReply, FastifyRequest } from 'fastify';
import { PrismaClient, UserRole } from '@prisma/client';
import { z } from 'zod';

/**
 * Support staff see where a customer or professional is signed in and can end one session or all of
 * them (a lost phone, a relayed QR). Permissions and module access are checked by the routes and the
 * admin plugin; every change is written to the audit log.
 */
const revokeSchema = z.object({ sessionId: z.string().uuid().optional(), reason: z.string().trim().min(3).max(300) }).strict();

const fail = (reply: FastifyReply, status: number, code: string, message: string, requestId: string) =>
  reply.status(status).send({ success: false, error: { code, message, requestId } });

const db = (request: FastifyRequest): PrismaClient => (request.server as any).prisma as PrismaClient;

/** The id may be the user's id or their customer / professional profile id. Only that role matches. */
async function findUser(prisma: PrismaClient, id: string, role: 'CUSTOMER' | 'WORKER') {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  const profileMatch = role === 'CUSTOMER' ? { customerProfile: { is: { id } } } : { workerProfile: { is: { id } } };
  return prisma.user.findFirst({ where: { role: role as UserRole, OR: [{ id }, profileMatch] }, select: { id: true } });
}

export function adminUserSessionHandlers(role: 'CUSTOMER' | 'WORKER') {
  async function list(request: FastifyRequest, reply: FastifyReply) {
    const prisma = db(request);
    const user = await findUser(prisma, (request.params as { id: string }).id, role);
    if (!user) return fail(reply, 404, 'NOT_FOUND', 'Account not found.', request.id);
    const rows = await prisma.refreshToken.findMany({
      where: { userId: user.id, isRevoked: false, expiresAt: { gt: new Date() } },
      orderBy: { createdAt: 'desc' }
    });
    return reply.send({
      success: true,
      data: rows.map((r) => ({
        sessionId: r.sessionId ?? r.id,
        deviceLabel: r.deviceLabel ?? 'Unknown device',
        clientKind: r.clientKind,
        signedInAt: r.verifiedAt ?? r.createdAt,
        lastUsedAt: r.lastUsedAt ?? r.createdAt
      }))
    });
  }

  async function revoke(request: FastifyRequest, reply: FastifyReply) {
    const prisma = db(request);
    const parsed = revokeSchema.safeParse(request.body);
    if (!parsed.success) return fail(reply, 400, 'INVALID_INPUT', 'Give a reason (and, for one device, its sessionId).', request.id);
    const user = await findUser(prisma, (request.params as { id: string }).id, role);
    if (!user) return fail(reply, 404, 'NOT_FOUND', 'Account not found.', request.id);
    const { sessionId, reason } = parsed.data;
    // One transaction: if the audit row cannot be written, no session is ended
    // Removed, not marked revoked, so the device's next refresh is a plain "sign in again", not a theft alarm
    const result = await prisma.$transaction(async (tx) => {
      const ended = await tx.refreshToken.deleteMany({
        where: { userId: user.id, ...(sessionId ? { OR: [{ sessionId }, { id: sessionId }] } : {}) }
      });
      if (sessionId && ended.count === 0) return null;
      if (!sessionId) {
        // A sign-in waiting to be collected must not survive "sign out everywhere"
        await tx.webLoginPairing.updateMany({ where: { approvedByUserId: user.id, status: 'APPROVED' }, data: { status: 'DENIED' } });
      }
      await tx.auditLog.create({
        data: {
          actorId: request.user!.userId,
          action: sessionId ? 'ADMIN_SESSION_REVOKED' : 'ADMIN_SESSIONS_REVOKED_ALL',
          entityType: 'User',
          entityId: user.id,
          ipAddress: (request.ip || '').slice(0, 45) || null,
          newState: { role, sessionId: sessionId ?? null, ended: ended.count, reason }
        }
      });
      return ended;
    });
    if (!result) return fail(reply, 404, 'NOT_FOUND', 'Session not found.', request.id);
    return reply.send({ success: true, data: { ended: result.count } });
  }

  return { list, revoke };
}
