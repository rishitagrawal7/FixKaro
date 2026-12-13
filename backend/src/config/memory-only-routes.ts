/**
 * Admin writes that are kept only in this process's memory: whatever is entered is lost on restart and not
 * shared between servers. They answer 403 unless the admin_module_unsaved_tools flag is ON (default OFF),
 * and the admin screens that use them are hidden. Reads stay open (they show sample data).
 * tests/admin_unsaved_tools_real_db.test.ts fails if a new memory-only write is not listed.
 */
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { getEnv } from './env.js';
import { isFeatureEnabled } from '../services/feature-flag.service.js';

export const UNSAVED_TOOLS_FLAG = 'admin_module_unsaved_tools';

export const MEMORY_ONLY_ADMIN_ROUTES: ReadonlySet<string> = new Set([
  // Kept in an array in admin.controller.ts
  'POST /api/v1/admin/incidents',
  'PATCH /api/v1/admin/incidents/:id',
  // Answer "saved" but store nothing
  'POST /api/v1/admin/incidents/response-center',
  'PATCH /api/v1/admin/incidents/response-center/:id/status',
  'POST /api/v1/admin/incidents/response-center/:id/postmortem',
  'DELETE /api/v1/admin/feature-flags/:id',
  'DELETE /api/v1/admin/governance/sessions/:id',
  'PATCH /api/v1/admin/b2b/accounts/:id/status',
  'PATCH /api/v1/admin/changes/:id/status',
  'PATCH /api/v1/admin/consent/preferences',
  'PATCH /api/v1/admin/contracts/:id/version',
  'PATCH /api/v1/admin/experiments/:id/status',
  'PATCH /api/v1/admin/feedback/:id/status',
  'PATCH /api/v1/admin/fraud/cases/:id',
  'PATCH /api/v1/admin/partners/:id/stage',
  'PATCH /api/v1/admin/platform/status/:id',
  'PATCH /api/v1/admin/privacy/requests/:id/legal-hold',
  'PATCH /api/v1/admin/procurement/requests/:id/status',
  'PATCH /api/v1/admin/recruitment/candidates/:id/stage',
  'PATCH /api/v1/admin/referrals/:id/flag-abuse',
  'PATCH /api/v1/admin/releases/:id/status',
  'PATCH /api/v1/admin/subscriptions/:id/status',
  'PATCH /api/v1/admin/tasks/:id',
  'PATCH /api/v1/admin/trust/profiles/:id',
  'POST /api/v1/admin/b2b/accounts',
  'POST /api/v1/admin/b2b/accounts/:id/assign-manager',
  'POST /api/v1/admin/b2b/accounts/:id/notes',
  'POST /api/v1/admin/bookings/:id/disputes/create',
  'POST /api/v1/admin/bookings/:id/notes',
  'POST /api/v1/admin/branches',
  'POST /api/v1/admin/campaigns',
  'POST /api/v1/admin/campaigns/:id/approve',
  'POST /api/v1/admin/campaigns/:id/launch',
  'POST /api/v1/admin/changes',
  'POST /api/v1/admin/communication/messages',
  'POST /api/v1/admin/communications/test-send',
  'POST /api/v1/admin/compensation/policies',
  'POST /api/v1/admin/contracts',
  'POST /api/v1/admin/developer/applications',
  'POST /api/v1/admin/developer/applications/:id/revoke-key',
  'POST /api/v1/admin/dispatch/recommendations/:id/process',
  'POST /api/v1/admin/documents/:id/version',
  'POST /api/v1/admin/documents/attach-evidence',
  'POST /api/v1/admin/enterprise/organizations',
  'POST /api/v1/admin/enterprise/organizations/:id/branches',
  'POST /api/v1/admin/experiments',
  'POST /api/v1/admin/feature-flags',
  'POST /api/v1/admin/feature-flags/:id/toggle',
  'POST /api/v1/admin/financial/settlement-cycles/:id/approve',
  'POST /api/v1/admin/fraud/cases',
  'POST /api/v1/admin/gift-cards',
  'POST /api/v1/admin/governance/approvals',
  'POST /api/v1/admin/governance/approvals/:id/review',
  'POST /api/v1/admin/incentives/approve-reward',
  'POST /api/v1/admin/incentives/programs',
  'POST /api/v1/admin/integrations/:id/toggle',
  'POST /api/v1/admin/integrations/failures/:failureId/retry',
  'POST /api/v1/admin/intelligence/recommendations/:id/execute',
  'POST /api/v1/admin/knowledge/articles',
  'POST /api/v1/admin/memberships/plans',
  'POST /api/v1/admin/memberships/subscribers/:id/revoke',
  'POST /api/v1/admin/memberships/subscribers/grant',
  'POST /api/v1/admin/notifications/templates-mgmt',
  'POST /api/v1/admin/offers/campaigns-ops',
  'POST /api/v1/admin/ops-command/alerts/:id/acknowledge',
  'POST /api/v1/admin/ops-command/alerts/:id/assign',
  'POST /api/v1/admin/ops-command/alerts/:id/resolve',
  'POST /api/v1/admin/partners',
  'POST /api/v1/admin/privacy/requests',
  'POST /api/v1/admin/procurement/requests',
  'POST /api/v1/admin/recovery/cases',
  'POST /api/v1/admin/recovery/cases/:id/execute-action',
  'POST /api/v1/admin/recruitment/candidates',
  'POST /api/v1/admin/recruitment/candidates/:id/convert-to-worker',
  'POST /api/v1/admin/releases',
  'POST /api/v1/admin/releases/:id/approval',
  'POST /api/v1/admin/rules',
  'POST /api/v1/admin/rules/:id/approval',
  'POST /api/v1/admin/search/synonyms',
  'POST /api/v1/admin/services/:id/media-assets',
  'POST /api/v1/admin/subscriptions/:id/redeem-visit',
  'POST /api/v1/admin/subscriptions/plans',
  'POST /api/v1/admin/tasks',
  'POST /api/v1/admin/tasks/:id/assign',
  'POST /api/v1/admin/training/certifications/issue',
  'POST /api/v1/admin/training/courses',
  'POST /api/v1/admin/waitlist',
  'POST /api/v1/admin/waitlist/:id/match',
  'POST /api/v1/admin/webhooks',
  'PUT /api/v1/admin/referrals/program-config',
]);

/** Added to each listed route after its own preHandlers, so sign-in and roles are checked first. */
export function registerUnsavedToolsGuard(app: FastifyInstance): void {
  const refuse = async (request: FastifyRequest, reply: FastifyReply) => {
    if (getEnv().ADMIN_UNSAVED_TOOLS) return;
    const prisma = (request.server as any).prisma;
    if (prisma && (await isFeatureEnabled(prisma, UNSAVED_TOOLS_FLAG))) return;
    return reply.status(403).send({
      success: false,
      error: {
        code: 'FEATURE_NOT_ENABLED',
        message: 'Switched off: this tool does not save its data yet.',
        flagKey: UNSAVED_TOOLS_FLAG,
        requestId: request.id
      }
    });
  };
  app.addHook('onRoute', (route) => {
    if (![route.method].flat().some((method) => MEMORY_ONLY_ADMIN_ROUTES.has(`${method} ${route.url}`))) return;
    route.preHandler = [...[route.preHandler ?? []].flat(), refuse];
  });
}
