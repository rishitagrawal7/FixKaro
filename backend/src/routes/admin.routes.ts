import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
import {
  getAdminDashboardHandler,
  getAdminBookingsHandler,
  adminAssignWorkerHandler,
  getAdminWorkersHandler,
  adminUpdateWorkerVerificationHandler,
  adminUpdateWorkerAccountStatusHandler,
  adminVerifyKycDocumentHandler,
  adminCreateServiceHandler,
  adminUpdateServiceHandler,
  getAdminAuditLogsHandler,
  getAdminCustomersHandler,
  getAdminPaymentsHandler,
  getAdminPayoutsHandler,
  adminUpdatePayoutStatusHandler,
  getAdminDisputesHandler,
  getAdminKycHandler,
  getAdminKycReviewQueueHandler,
  adminInitiateRefundHandler,
  getAdminBookingDetailHandler,
  adminUnassignWorkerHandler,
  getAdminWorkerDetailHandler,
  getAdminDisputeDetailHandler,
  adminUpdateDisputeStatusHandler,
  adminCreateIncidentHandler,
  adminGetIncidentsHandler,
  adminResolveIncidentHandler,
  getAdminDiagnosticsHandler,
} from '../controllers/admin.controller.js';

export async function adminRoutes(fastify: FastifyInstance) {
  fastify.get('/api/v1/admin/dashboard', { preHandler: [requireAuth] }, getAdminDashboardHandler);
  fastify.get('/api/v1/admin/bookings', { preHandler: [requireAuth] }, getAdminBookingsHandler);
  fastify.get('/api/v1/admin/bookings/:id', { preHandler: [requireAuth] }, getAdminBookingDetailHandler);
  fastify.post('/api/v1/admin/bookings/:id/assign', { preHandler: [requireAuth] }, adminAssignWorkerHandler);
  fastify.post('/api/v1/admin/bookings/:id/unassign', { preHandler: [requireAuth] }, adminUnassignWorkerHandler);
  fastify.get('/api/v1/admin/workers', { preHandler: [requireAuth] }, getAdminWorkersHandler);
  fastify.get('/api/v1/admin/workers/:id', { preHandler: [requireAuth] }, getAdminWorkerDetailHandler);
  fastify.patch('/api/v1/admin/workers/:id/verification', { preHandler: [requireAuth] }, adminUpdateWorkerVerificationHandler);
  fastify.patch('/api/v1/admin/workers/:id/account-status', { preHandler: [requireAuth] }, adminUpdateWorkerAccountStatusHandler);
  fastify.patch('/api/v1/admin/kyc/:id', { preHandler: [requireAuth] }, adminVerifyKycDocumentHandler);
  fastify.get('/api/v1/admin/kyc/review-queue', { preHandler: [requireAuth] }, getAdminKycReviewQueueHandler);
  fastify.post('/api/v1/admin/services', { preHandler: [requireAuth] }, adminCreateServiceHandler);
  fastify.patch('/api/v1/admin/services/:id', { preHandler: [requireAuth] }, adminUpdateServiceHandler);
  fastify.get('/api/v1/admin/audit-logs', { preHandler: [requireAuth] }, getAdminAuditLogsHandler);
  fastify.get('/api/v1/admin/customers', { preHandler: [requireAuth] }, getAdminCustomersHandler);
  fastify.get('/api/v1/admin/payments', { preHandler: [requireAuth] }, getAdminPaymentsHandler);
  fastify.post('/api/v1/admin/payments/:paymentId/refund', { preHandler: [requireAuth] }, adminInitiateRefundHandler);
  fastify.get('/api/v1/admin/payouts', { preHandler: [requireAuth] }, getAdminPayoutsHandler);
  fastify.patch('/api/v1/admin/payouts/:id/status', { preHandler: [requireAuth] }, adminUpdatePayoutStatusHandler);
  fastify.get('/api/v1/admin/disputes', { preHandler: [requireAuth] }, getAdminDisputesHandler);
  fastify.get('/api/v1/admin/disputes/:id', { preHandler: [requireAuth] }, getAdminDisputeDetailHandler);
  fastify.patch('/api/v1/admin/disputes/:id/status', { preHandler: [requireAuth] }, adminUpdateDisputeStatusHandler);
  fastify.get('/api/v1/admin/kyc', { preHandler: [requireAuth] }, getAdminKycHandler);
  fastify.post('/api/v1/admin/incidents', { preHandler: [requireAuth] }, adminCreateIncidentHandler);
  fastify.get('/api/v1/admin/incidents', { preHandler: [requireAuth] }, adminGetIncidentsHandler);
  fastify.patch('/api/v1/admin/incidents/:id', { preHandler: [requireAuth] }, adminResolveIncidentHandler);
  fastify.get('/api/v1/admin/diagnostics', { preHandler: [requireAuth] }, getAdminDiagnosticsHandler);
}
