import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';
import {
  getAdminDashboardHandler,
  getAdminMeHandler,
  getAdminBookingsHandler,
  adminAssignWorkerHandler,
  getAdminWorkersHandler,
  adminUpdateWorkerVerificationHandler,
  adminUpdateWorkerAccountStatusHandler,
  adminVerifyKycDocumentHandler,
  adminCreateServiceHandler,
  adminUpdateServiceHandler,
  adminDeleteServiceHandler,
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
  getAdminQueueMetricsHandler,
  getAdminQueueDlqHandler,
  adminRetryQueueDlqJobHandler,
  adminPurgeQueueDlqHandler,
  getAdminPermissionsCatalogHandler,
  getAdminStaffListHandler,
  adminUpdateStaffPermissionsHandler,
  // Analytics
  getAdminRevenueAnalyticsHandler,
  getAdminAnalyticsChartHandler,
  // Feature Flags & Emergency Controls
  getPublicFeatureFlagsHandler,
  getAdminFeatureFlagsHandler,
  adminUpdateFeatureFlagHandler,
  adminSeedFeatureFlagsHandler,
  // View-As Mode
  adminStartViewAsHandler,
  adminEndViewAsHandler,
  adminGetViewAsSessionsHandler,
  adminViewAsPreviewDataHandler,
} from '../controllers/admin.controller.js';


export async function adminRoutes(fastify: FastifyInstance) {
  // Identity endpoint — lets authenticated clients check their admin role & permissions.
  fastify.get('/api/v1/admin/me', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminMeHandler as any));
  fastify.get('/api/v1/admin/dashboard', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminDashboardHandler as any));

  fastify.get('/api/v1/admin/bookings', { preHandler: [requireAuth, requirePermission('bookings:view')] }, (getAdminBookingsHandler as any));
  fastify.get('/api/v1/admin/bookings/:id', { preHandler: [requireAuth, requirePermission('bookings:view')] }, (getAdminBookingDetailHandler as any));
  fastify.post('/api/v1/admin/bookings/:id/assign', { preHandler: [requireAuth, requirePermission('bookings:assign')] }, (adminAssignWorkerHandler as any));
  fastify.post('/api/v1/admin/bookings/:id/unassign', { preHandler: [requireAuth, requirePermission('bookings:assign')] }, (adminUnassignWorkerHandler as any));
  fastify.get('/api/v1/admin/workers', { preHandler: [requireAuth, requirePermission('workers:view')] }, (getAdminWorkersHandler as any));
  fastify.get('/api/v1/admin/workers/:id', { preHandler: [requireAuth, requirePermission('workers:view')] }, (getAdminWorkerDetailHandler as any));
  fastify.patch('/api/v1/admin/workers/:id/verification', { preHandler: [requireAuth, requirePermission('workers:kyc')] }, (adminUpdateWorkerVerificationHandler as any));
  fastify.patch('/api/v1/admin/workers/:id/account-status', { preHandler: [requireAuth, requirePermission('workers:kyc')] }, (adminUpdateWorkerAccountStatusHandler as any));
  fastify.patch('/api/v1/admin/kyc/:id', { preHandler: [requireAuth, requirePermission('workers:kyc')] }, (adminVerifyKycDocumentHandler as any));
  fastify.get('/api/v1/admin/kyc/review-queue', { preHandler: [requireAuth, requirePermission('workers:kyc')] }, (getAdminKycReviewQueueHandler as any));
  fastify.post('/api/v1/admin/services', { preHandler: [requireAuth, requirePermission('services:manage')] }, (adminCreateServiceHandler as any));
  fastify.patch('/api/v1/admin/services/:id', { preHandler: [requireAuth, requirePermission('services:manage')] }, (adminUpdateServiceHandler as any));
  fastify.delete('/api/v1/admin/services/:id', { preHandler: [requireAuth, requirePermission('services:manage')] }, (adminDeleteServiceHandler as any));

  // ── Admin Analytics ──────────────────────────────────────────
  fastify.get('/api/v1/admin/analytics/revenue', { preHandler: [requireAuth, requirePermission('bookings:view')] }, (getAdminRevenueAnalyticsHandler as any));
  fastify.get('/api/v1/admin/analytics/chart', { preHandler: [requireAuth, requirePermission('bookings:view')] }, (getAdminAnalyticsChartHandler as any));
  fastify.get('/api/v1/admin/audit-logs', { preHandler: [requireAuth, requirePermission('audit:view')] }, (getAdminAuditLogsHandler as any));
  fastify.get('/api/v1/admin/customers', { preHandler: [requireAuth, requirePermission('customers:view')] }, (getAdminCustomersHandler as any));
  fastify.get('/api/v1/admin/payments', { preHandler: [requireAuth, requirePermission('payments:view')] }, (getAdminPaymentsHandler as any));
  fastify.post('/api/v1/admin/payments/:paymentId/refund', { preHandler: [requireAuth, requirePermission('payments:refund')] }, (adminInitiateRefundHandler as any));
  fastify.get('/api/v1/admin/payouts', { preHandler: [requireAuth, requirePermission('workers:payouts')] }, (getAdminPayoutsHandler as any));
  fastify.patch('/api/v1/admin/payouts/:id/status', { preHandler: [requireAuth, requirePermission('workers:payouts')] }, (adminUpdatePayoutStatusHandler as any));
  fastify.get('/api/v1/admin/disputes', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminDisputesHandler as any));
  fastify.get('/api/v1/admin/disputes/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminDisputeDetailHandler as any));
  fastify.patch('/api/v1/admin/disputes/:id/status', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminUpdateDisputeStatusHandler as any));
  fastify.get('/api/v1/admin/kyc', { preHandler: [requireAuth, requirePermission('workers:kyc')] }, (getAdminKycHandler as any));
  fastify.post('/api/v1/admin/incidents', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminCreateIncidentHandler as any));
  fastify.get('/api/v1/admin/incidents', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminGetIncidentsHandler as any));
  fastify.patch('/api/v1/admin/incidents/:id', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminResolveIncidentHandler as any));
  fastify.get('/api/v1/admin/diagnostics', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminDiagnosticsHandler as any));
  fastify.get('/api/v1/admin/queue/metrics', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminQueueMetricsHandler as any));
  fastify.get('/api/v1/admin/queue/dlq', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminQueueDlqHandler as any));
  fastify.post('/api/v1/admin/queue/dlq/:id/retry', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminRetryQueueDlqJobHandler as any));
  fastify.post('/api/v1/admin/queue/dlq/purge', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminPurgeQueueDlqHandler as any));
  fastify.get('/api/v1/admin/cache-queue/dashboard', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminQueueMetricsHandler as any));
  fastify.post('/api/v1/admin/cache-queue/purge-dlq', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (adminPurgeQueueDlqHandler as any));

  // Staff & Permissions Management
  fastify.get('/api/v1/admin/permissions', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, (getAdminPermissionsCatalogHandler as any));
  fastify.get('/api/v1/admin/staff', { preHandler: [requireAuth, requirePermission('staff:manage')] }, (getAdminStaffListHandler as any));
  fastify.patch('/api/v1/admin/staff/:id/permissions', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminUpdateStaffPermissionsHandler as any));

  // ── Feature Flags & App Config (Task 2) ──────────────────────────────
  // Public endpoint: no auth, cached by clients at startup
  fastify.get('/api/v1/config/flags', (getPublicFeatureFlagsHandler as any));
  // Admin endpoints: require config:manage permission
  fastify.get('/api/v1/admin/feature-flags', { preHandler: [requireAuth, requirePermission('config:manage')] }, (getAdminFeatureFlagsHandler as any));
  fastify.patch('/api/v1/admin/feature-flags/:key', { preHandler: [requireAuth, requirePermission('config:manage')] }, (adminUpdateFeatureFlagHandler as any));
  // Seed idempotent: ADMIN only
  fastify.post('/api/v1/admin/feature-flags/seed', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminSeedFeatureFlagsHandler as any));

  // ── Admin View-As Mode (Task 1) ────────────────────────────────────
  fastify.post('/api/v1/admin/view-as/start', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminStartViewAsHandler as any));
  fastify.delete('/api/v1/admin/view-as/:sessionId', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminEndViewAsHandler as any));
  fastify.get('/api/v1/admin/view-as/sessions', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminGetViewAsSessionsHandler as any));
  fastify.get('/api/v1/admin/view-as/preview-data', { preHandler: [requireAuth, requireRole('ADMIN')] }, (adminViewAsPreviewDataHandler as any));
}
