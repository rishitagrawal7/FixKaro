import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { getMyReferral, applyReferral } from '../controllers/referral.controller.js';

export async function referralRoutes(app: FastifyInstance): Promise<void> {
  // GET /api/v1/referrals/me — returns authoritative code + history
  app.get(
    '/api/v1/referrals/me',
    { preHandler: [requireAuth, requireRole('CUSTOMER')] },
    getMyReferral,
  );

  // POST /api/v1/referrals/apply — apply another customer's code
  app.post<{ Body: { code: string } }>(
    '/api/v1/referrals/apply',
    { preHandler: [requireAuth, requireRole('CUSTOMER')] },
    applyReferral,
  );
}
