import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { createRateLimiter } from '../middleware/rate-limit.middleware.js';
import {
  requestWorkerOtpHandler,
  verifyWorkerOtpHandler,
  completeWorkerOnboardingHandler,
  getWorkerProfileHandler,
  updateWorkerProfileHandler,
  toggleWorkerAvailabilityHandler,
  getEligibleJobsHandler,
  getActiveJobHandler,
  getWorkerJobHistoryHandler,
  getWorkerJobDetailsHandler,
  acceptJobHandler,
  declineJobHandler,
  cancelWorkerJobHandler,
  updateWorkerJobStatusHandler,
  getWorkerNotificationsHandler,
  markNotificationReadHandler,
  markAllNotificationsReadHandler,
  registerWorkerFcmTokenHandler,
  submitWorkerKycHandler,
  getWorkerKycStatusHandler,
  getWorkerServiceAreasHandler,
  addWorkerServiceAreaHandler,
  removeWorkerServiceAreaHandler,
  getWorkerPayoutsHandler,
  requestWorkerPayoutHandler,
  getWorkerPaymentAccountHandler,
  getWorkerPaymentMethodsHandler,
  addWorkerPaymentMethodHandler,
  updateWorkerPaymentMethodHandler,
  deleteWorkerPaymentMethodHandler,
  getWorkerPayoutByIdHandler,
  getWorkerPayoutEligibilityHandler,
  updateWorkerPayoutStatusHandler,
  getWorkerEarningsHistoryHandler,
  createWorkerJobExpenseHandler,
  getWorkerJobExpensesHandler,
  getWorkerExpenseByIdHandler,
  getWorkerJobChecklistHandler,
  updateWorkerJobChecklistItemHandler,
  createWorkerJobProofHandler,
  getWorkerJobProofHandler,
  getWorkerProfessionalProfileHandler,
  updateWorkerProfessionalProfileHandler,
  createWorkerRatingHandler,
  getWorkerRatingsSummaryHandler,
  getWorkerRatingsHandler,
  createWorkerSupportTicketHandler,
  getWorkerSupportTicketsHandler,
  getWorkerSupportTicketByIdHandler,
  createWorkerSupportMessageHandler,
  getWorkerSupportTicketMessagesHandler,
  getWorkerPerformanceDashboardHandler,
  getWorkerReferralCodeHandler,
  applyWorkerReferralCodeHandler,
  getWorkerReferralsHandler,
  getWorkerIncentivesHandler,
  getWorkerIncentiveByIdHandler,
  getWorkerIncentiveHistoryHandler,
  getWorkerSessionsHandler,
  revokeWorkerSessionHandler,
  updateWorkerLocationHandler,
  workerJobArrivalHandler,
  workerReportCustomerNoShowHandler,
  revokeOtherWorkerSessionsHandler,
  deactivateWorkerAccountHandler,
  requestWorkerAccountDeletionHandler,
  getWorkerAccountDeletionStatusHandler,
  cancelWorkerAccountDeletionHandler,
  getWorkerSecurityLogsHandler,
  getWorkerCertificatesHandler,
  createWorkerCertificateHandler,
  getWorkerCertificateByIdHandler,
  updateWorkerCertificateHandler,
  deleteWorkerCertificateHandler,
  getWorkerScheduleHandler,
  updateWorkerWeeklyScheduleHandler,
  addWorkerScheduleBreakHandler,
  deleteWorkerScheduleBreakHandler,
  addWorkerBlockedDateHandler,
  deleteWorkerBlockedDateHandler,
  addWorkerCustomAvailabilityHandler,
  getWorkerUpcomingScheduleHandler,
  getJobChatMessagesHandler,
  sendJobChatMessageHandler,
  markJobChatMessagesReadHandler,
  triggerWorkerSosHandler,
  resolveWorkerSosHandler,
  // Feature 2: Worker Analytics & Earnings
  getWorkerAnalyticsDashboardHandler,
  getWorkerEarningsTransactionsHandler,
  // Feature 6: Profile Photo
  uploadWorkerProfilePhotoHandler,
  removeWorkerProfilePhotoHandler,
  // Feature 4: Document Upload
  uploadWorkerDocumentHandler,
  // Feature 14: Profile Completion
  getWorkerProfileCompletionHandler,
  // Feature 15: Service Eligibility
  getWorkerServiceEligibilityHandler
} from '../controllers/worker.controller.js';

export async function workerRoutes(fastify: FastifyInstance) {
  const otpRequestLimiter = createRateLimiter({ maxRequests: 5, windowMs: 60000 });
  const otpVerifyLimiter = createRateLimiter({ maxRequests: 10, windowMs: 60000 });
  const workerAuth = [requireAuth, requireRole('WORKER', 'ADMIN')];

  // 1. Worker Auth routes (Dedicated Server-side role assignment)
  fastify.post('/api/v1/worker/auth/request-otp', { preHandler: [otpRequestLimiter] }, requestWorkerOtpHandler);
  fastify.post('/api/v1/worker/auth/verify-otp', { preHandler: [otpVerifyLimiter] }, verifyWorkerOtpHandler);

  // 2. Worker Profile & Onboarding
  fastify.get('/api/v1/worker/profile', { preHandler: workerAuth }, getWorkerProfileHandler);
  fastify.post('/api/v1/worker/onboarding', { preHandler: workerAuth }, completeWorkerOnboardingHandler);
  fastify.patch('/api/v1/worker/profile', { preHandler: workerAuth }, updateWorkerProfileHandler);

  // 3. Worker Availability (Preserved)
  fastify.patch('/api/v1/worker/availability', { preHandler: workerAuth }, toggleWorkerAvailabilityHandler);

  // 4. Worker KYC & Document Verification
  fastify.post('/api/v1/worker/kyc/submit', { preHandler: workerAuth }, submitWorkerKycHandler);
  fastify.get('/api/v1/worker/kyc/status', { preHandler: workerAuth }, getWorkerKycStatusHandler);

  // 5. Worker Service Area Management
  fastify.get('/api/v1/worker/service-areas', { preHandler: workerAuth }, getWorkerServiceAreasHandler);
  fastify.post('/api/v1/worker/service-areas', { preHandler: workerAuth }, addWorkerServiceAreaHandler);
  fastify.delete('/api/v1/worker/service-areas/:id', { preHandler: workerAuth }, removeWorkerServiceAreaHandler);

  // 6. Worker Financial & Payment Operations
  fastify.get('/api/v1/worker/payments/account', { preHandler: workerAuth }, getWorkerPaymentAccountHandler);
  fastify.get('/api/v1/worker/payments/methods', { preHandler: workerAuth }, getWorkerPaymentMethodsHandler);
  fastify.post('/api/v1/worker/payments/methods', { preHandler: workerAuth }, addWorkerPaymentMethodHandler);
  fastify.patch('/api/v1/worker/payments/methods/:id', { preHandler: workerAuth }, updateWorkerPaymentMethodHandler);
  fastify.delete('/api/v1/worker/payments/methods/:id', { preHandler: workerAuth }, deleteWorkerPaymentMethodHandler);

  fastify.get('/api/v1/worker/payments/payouts', { preHandler: workerAuth }, getWorkerPayoutsHandler);
  fastify.post('/api/v1/worker/payments/payouts', { preHandler: workerAuth }, requestWorkerPayoutHandler);
  fastify.get('/api/v1/worker/payments/payouts/:id', { preHandler: workerAuth }, getWorkerPayoutByIdHandler);
  fastify.get('/api/v1/worker/payouts', { preHandler: workerAuth }, getWorkerPayoutsHandler);
  fastify.post('/api/v1/worker/payouts/request', { preHandler: workerAuth }, requestWorkerPayoutHandler);
  fastify.get('/api/v1/worker/payouts/eligibility', { preHandler: workerAuth }, getWorkerPayoutEligibilityHandler);
  fastify.patch('/api/v1/worker/payouts/:id/status', { preHandler: workerAuth }, updateWorkerPayoutStatusHandler);
  fastify.get('/api/v1/worker/earnings/history', { preHandler: workerAuth }, getWorkerEarningsHistoryHandler);

  // 7. Worker Operations: Expenses, Checklist & Proof of Service
  fastify.post('/api/v1/worker/jobs/:id/expenses', { preHandler: workerAuth }, createWorkerJobExpenseHandler);
  fastify.get('/api/v1/worker/jobs/:id/expenses', { preHandler: workerAuth }, getWorkerJobExpensesHandler);
  fastify.get('/api/v1/worker/expenses/:id', { preHandler: workerAuth }, getWorkerExpenseByIdHandler);

  fastify.get('/api/v1/worker/jobs/:id/checklist', { preHandler: workerAuth }, getWorkerJobChecklistHandler);
  fastify.patch('/api/v1/worker/jobs/:id/checklist/:itemId', { preHandler: workerAuth }, updateWorkerJobChecklistItemHandler);

  fastify.post('/api/v1/worker/jobs/:id/proof', { preHandler: workerAuth }, createWorkerJobProofHandler);
  fastify.get('/api/v1/worker/jobs/:id/proof', { preHandler: workerAuth }, getWorkerJobProofHandler);

  // 7. Worker Jobs & Notifications
  fastify.get('/api/v1/worker/notifications', { preHandler: workerAuth }, getWorkerNotificationsHandler);
  fastify.patch('/api/v1/worker/notifications/read-all', { preHandler: workerAuth }, markAllNotificationsReadHandler);
  fastify.patch('/api/v1/worker/notifications/:id/read', { preHandler: workerAuth }, markNotificationReadHandler);
  fastify.post('/api/v1/worker/notifications/fcm-token', { preHandler: workerAuth }, registerWorkerFcmTokenHandler);
  fastify.get('/api/v1/worker/jobs/eligible', { preHandler: workerAuth }, getEligibleJobsHandler);
  fastify.get('/api/v1/worker/jobs/active', { preHandler: workerAuth }, getActiveJobHandler);
  fastify.get('/api/v1/worker/jobs/history', { preHandler: workerAuth }, getWorkerJobHistoryHandler);
  fastify.get('/api/v1/worker/jobs/:id', { preHandler: workerAuth }, getWorkerJobDetailsHandler);
  fastify.post('/api/v1/worker/jobs/:id/accept', { preHandler: workerAuth }, acceptJobHandler);
  fastify.post('/api/v1/worker/jobs/:id/decline', { preHandler: workerAuth }, declineJobHandler);
  fastify.post('/api/v1/worker/jobs/:id/cancel', { preHandler: workerAuth }, cancelWorkerJobHandler);
  fastify.patch('/api/v1/worker/jobs/:id/status', { preHandler: workerAuth }, updateWorkerJobStatusHandler);
  fastify.post('/api/v1/worker/jobs/:id/location', { preHandler: workerAuth }, updateWorkerLocationHandler);
  fastify.post('/api/v1/worker/location', { preHandler: workerAuth }, updateWorkerLocationHandler);
  fastify.post('/api/v1/worker/jobs/:id/arrive', { preHandler: workerAuth }, workerJobArrivalHandler);
  fastify.post('/api/v1/worker/jobs/:id/no-show', { preHandler: workerAuth }, workerReportCustomerNoShowHandler);

  // 8. Professional Profile
  fastify.get('/api/v1/worker/profile/professional', { preHandler: workerAuth }, getWorkerProfessionalProfileHandler);
  fastify.patch('/api/v1/worker/profile/professional', { preHandler: workerAuth }, updateWorkerProfessionalProfileHandler);

  // 9. Ratings & Reviews
  fastify.post('/api/v1/worker/ratings', { preHandler: [requireAuth, requireRole('CUSTOMER', 'ADMIN')] }, createWorkerRatingHandler);
  fastify.get('/api/v1/worker/ratings/summary', { preHandler: workerAuth }, getWorkerRatingsSummaryHandler);
  fastify.get('/api/v1/worker/ratings', { preHandler: workerAuth }, getWorkerRatingsHandler);

  // 10. Support & Tickets
  fastify.post('/api/v1/worker/support/tickets', { preHandler: workerAuth }, createWorkerSupportTicketHandler);
  fastify.get('/api/v1/worker/support/tickets', { preHandler: workerAuth }, getWorkerSupportTicketsHandler);
  fastify.get('/api/v1/worker/support/tickets/:id', { preHandler: workerAuth }, getWorkerSupportTicketByIdHandler);
  fastify.post('/api/v1/worker/support/tickets/:id/messages', { preHandler: workerAuth }, createWorkerSupportMessageHandler);
  fastify.get('/api/v1/worker/support/tickets/:id/messages', { preHandler: workerAuth }, getWorkerSupportTicketMessagesHandler);

  // 11. Performance Dashboard
  fastify.get('/api/v1/worker/performance', { preHandler: workerAuth }, getWorkerPerformanceDashboardHandler);

  // 12. Referral & Rewards
  fastify.get('/api/v1/worker/referrals/code', { preHandler: workerAuth }, getWorkerReferralCodeHandler);
  fastify.post('/api/v1/worker/referrals/apply', { preHandler: workerAuth }, applyWorkerReferralCodeHandler);
  fastify.get('/api/v1/worker/referrals', { preHandler: workerAuth }, getWorkerReferralsHandler);

  // 13. Incentives & Bonuses
  fastify.get('/api/v1/worker/incentives', { preHandler: workerAuth }, getWorkerIncentivesHandler);
  fastify.get('/api/v1/worker/incentives/history', { preHandler: workerAuth }, getWorkerIncentiveHistoryHandler);
  fastify.get('/api/v1/worker/incentives/:id', { preHandler: workerAuth }, getWorkerIncentiveByIdHandler);

  // 14. Account & Security Management
  fastify.get('/api/v1/worker/account/sessions', { preHandler: workerAuth }, getWorkerSessionsHandler);
  fastify.post('/api/v1/worker/account/sessions/revoke', { preHandler: workerAuth }, revokeWorkerSessionHandler);
  fastify.post('/api/v1/worker/account/sessions/revoke-others', { preHandler: workerAuth }, revokeOtherWorkerSessionsHandler);
  fastify.post('/api/v1/worker/account/deactivate', { preHandler: workerAuth }, deactivateWorkerAccountHandler);
  fastify.post('/api/v1/worker/account/deletion-request', { preHandler: workerAuth }, requestWorkerAccountDeletionHandler);
  fastify.get('/api/v1/worker/account/deletion-request', { preHandler: workerAuth }, getWorkerAccountDeletionStatusHandler);
  fastify.post('/api/v1/worker/account/deletion-request/cancel', { preHandler: workerAuth }, cancelWorkerAccountDeletionHandler);
  fastify.get('/api/v1/worker/account/security-logs', { preHandler: workerAuth }, getWorkerSecurityLogsHandler);

  // 15. Worker Certificates & Licenses
  fastify.get('/api/v1/worker/certificates', { preHandler: workerAuth }, getWorkerCertificatesHandler);
  fastify.post('/api/v1/worker/certificates', { preHandler: workerAuth }, createWorkerCertificateHandler);
  fastify.get('/api/v1/worker/certificates/:id', { preHandler: workerAuth }, getWorkerCertificateByIdHandler);
  fastify.patch('/api/v1/worker/certificates/:id', { preHandler: workerAuth }, updateWorkerCertificateHandler);
  fastify.delete('/api/v1/worker/certificates/:id', { preHandler: workerAuth }, deleteWorkerCertificateHandler);

  // 16. Detailed Schedule & Calendar
  fastify.get('/api/v1/worker/schedule', { preHandler: workerAuth }, getWorkerScheduleHandler);
  fastify.put('/api/v1/worker/schedule/weekly', { preHandler: workerAuth }, updateWorkerWeeklyScheduleHandler);
  fastify.post('/api/v1/worker/schedule/breaks', { preHandler: workerAuth }, addWorkerScheduleBreakHandler);
  fastify.delete('/api/v1/worker/schedule/breaks/:id', { preHandler: workerAuth }, deleteWorkerScheduleBreakHandler);
  fastify.post('/api/v1/worker/schedule/blocked-dates', { preHandler: workerAuth }, addWorkerBlockedDateHandler);
  fastify.delete('/api/v1/worker/schedule/blocked-dates/:id', { preHandler: workerAuth }, deleteWorkerBlockedDateHandler);
  fastify.post('/api/v1/worker/schedule/custom-availability', { preHandler: workerAuth }, addWorkerCustomAvailabilityHandler);
  fastify.get('/api/v1/worker/schedule/upcoming', { preHandler: workerAuth }, getWorkerUpcomingScheduleHandler);

  // 17. Job-Scoped Communication
  fastify.get('/api/v1/worker/jobs/:id/messages', { preHandler: [requireAuth, requireRole('WORKER', 'CUSTOMER', 'ADMIN')] }, getJobChatMessagesHandler);
  fastify.post('/api/v1/worker/jobs/:id/messages', { preHandler: [requireAuth, requireRole('WORKER', 'CUSTOMER', 'ADMIN')] }, sendJobChatMessageHandler);
  fastify.patch('/api/v1/worker/jobs/:id/messages/read', { preHandler: [requireAuth, requireRole('WORKER', 'CUSTOMER', 'ADMIN')] }, markJobChatMessagesReadHandler);

  // 18. Emergency SOS Safety
  fastify.post('/api/v1/worker/sos', { preHandler: workerAuth }, triggerWorkerSosHandler);
  fastify.post('/api/v1/worker/sos/:id/resolve', { preHandler: workerAuth }, resolveWorkerSosHandler);

  // 19. Analytics Dashboard & Earnings Transactions
  fastify.get('/api/v1/worker/analytics/dashboard', { preHandler: workerAuth }, getWorkerAnalyticsDashboardHandler);
  fastify.get('/api/v1/worker/earnings/transactions', { preHandler: workerAuth }, getWorkerEarningsTransactionsHandler);

  // 20. Profile Photo
  fastify.post('/api/v1/worker/profile/photo', { preHandler: workerAuth }, uploadWorkerProfilePhotoHandler);
  fastify.delete('/api/v1/worker/profile/photo', { preHandler: workerAuth }, removeWorkerProfilePhotoHandler);

  // 21. Document Upload (KYC)
  fastify.post('/api/v1/worker/kyc/documents', { preHandler: workerAuth }, uploadWorkerDocumentHandler);

  // 22. Profile Completion & Service Eligibility
  fastify.get('/api/v1/worker/profile/completion', { preHandler: workerAuth }, getWorkerProfileCompletionHandler);
  fastify.get('/api/v1/worker/service/eligibility', { preHandler: workerAuth }, getWorkerServiceEligibilityHandler);
}
