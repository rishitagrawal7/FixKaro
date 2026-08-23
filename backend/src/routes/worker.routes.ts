import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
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
  markJobChatMessagesReadHandler
} from '../controllers/worker.controller.js';

export async function workerRoutes(fastify: FastifyInstance) {
  const otpRequestLimiter = createRateLimiter({ maxRequests: 5, windowMs: 60000 });
  const otpVerifyLimiter = createRateLimiter({ maxRequests: 10, windowMs: 60000 });

  // 1. Worker Auth routes (Dedicated Server-side role assignment)
  fastify.post('/api/v1/worker/auth/request-otp', { preHandler: [otpRequestLimiter] }, requestWorkerOtpHandler);
  fastify.post('/api/v1/worker/auth/verify-otp', { preHandler: [otpVerifyLimiter] }, verifyWorkerOtpHandler);

  // 2. Worker Profile & Onboarding
  fastify.get('/api/v1/worker/profile', { preHandler: [requireAuth] }, getWorkerProfileHandler);
  fastify.post('/api/v1/worker/onboarding', { preHandler: [requireAuth] }, completeWorkerOnboardingHandler);
  fastify.patch('/api/v1/worker/profile', { preHandler: [requireAuth] }, updateWorkerProfileHandler);

  // 3. Worker Availability (Preserved)
  fastify.patch('/api/v1/worker/availability', { preHandler: [requireAuth] }, toggleWorkerAvailabilityHandler);

  // 4. Worker KYC & Document Verification
  fastify.post('/api/v1/worker/kyc/submit', { preHandler: [requireAuth] }, submitWorkerKycHandler);
  fastify.get('/api/v1/worker/kyc/status', { preHandler: [requireAuth] }, getWorkerKycStatusHandler);

  // 5. Worker Service Area Management
  fastify.get('/api/v1/worker/service-areas', { preHandler: [requireAuth] }, getWorkerServiceAreasHandler);
  fastify.post('/api/v1/worker/service-areas', { preHandler: [requireAuth] }, addWorkerServiceAreaHandler);
  fastify.delete('/api/v1/worker/service-areas/:id', { preHandler: [requireAuth] }, removeWorkerServiceAreaHandler);

  // 6. Worker Financial & Payment Operations
  fastify.get('/api/v1/worker/payments/account', { preHandler: [requireAuth] }, getWorkerPaymentAccountHandler);
  fastify.get('/api/v1/worker/payments/methods', { preHandler: [requireAuth] }, getWorkerPaymentMethodsHandler);
  fastify.post('/api/v1/worker/payments/methods', { preHandler: [requireAuth] }, addWorkerPaymentMethodHandler);
  fastify.patch('/api/v1/worker/payments/methods/:id', { preHandler: [requireAuth] }, updateWorkerPaymentMethodHandler);
  fastify.delete('/api/v1/worker/payments/methods/:id', { preHandler: [requireAuth] }, deleteWorkerPaymentMethodHandler);

  fastify.get('/api/v1/worker/payments/payouts', { preHandler: [requireAuth] }, getWorkerPayoutsHandler);
  fastify.post('/api/v1/worker/payments/payouts', { preHandler: [requireAuth] }, requestWorkerPayoutHandler);
  fastify.get('/api/v1/worker/payments/payouts/:id', { preHandler: [requireAuth] }, getWorkerPayoutByIdHandler);
  fastify.get('/api/v1/worker/payouts', { preHandler: [requireAuth] }, getWorkerPayoutsHandler);
  fastify.post('/api/v1/worker/payouts/request', { preHandler: [requireAuth] }, requestWorkerPayoutHandler);
  fastify.get('/api/v1/worker/payouts/eligibility', { preHandler: [requireAuth] }, getWorkerPayoutEligibilityHandler);
  fastify.patch('/api/v1/worker/payouts/:id/status', { preHandler: [requireAuth] }, updateWorkerPayoutStatusHandler);
  fastify.get('/api/v1/worker/earnings/history', { preHandler: [requireAuth] }, getWorkerEarningsHistoryHandler);

  // 7. Worker Operations: Expenses, Checklist & Proof of Service
  fastify.post('/api/v1/worker/jobs/:id/expenses', { preHandler: [requireAuth] }, createWorkerJobExpenseHandler);
  fastify.get('/api/v1/worker/jobs/:id/expenses', { preHandler: [requireAuth] }, getWorkerJobExpensesHandler);
  fastify.get('/api/v1/worker/expenses/:id', { preHandler: [requireAuth] }, getWorkerExpenseByIdHandler);

  fastify.get('/api/v1/worker/jobs/:id/checklist', { preHandler: [requireAuth] }, getWorkerJobChecklistHandler);
  fastify.patch('/api/v1/worker/jobs/:id/checklist/:itemId', { preHandler: [requireAuth] }, updateWorkerJobChecklistItemHandler);

  fastify.post('/api/v1/worker/jobs/:id/proof', { preHandler: [requireAuth] }, createWorkerJobProofHandler);
  fastify.get('/api/v1/worker/jobs/:id/proof', { preHandler: [requireAuth] }, getWorkerJobProofHandler);

  // 7. Worker Jobs & Notifications
  fastify.get('/api/v1/worker/notifications', { preHandler: [requireAuth] }, getWorkerNotificationsHandler);
  fastify.patch('/api/v1/worker/notifications/read-all', { preHandler: [requireAuth] }, markAllNotificationsReadHandler);
  fastify.patch('/api/v1/worker/notifications/:id/read', { preHandler: [requireAuth] }, markNotificationReadHandler);
  fastify.get('/api/v1/worker/jobs/eligible', { preHandler: [requireAuth] }, getEligibleJobsHandler);
  fastify.get('/api/v1/worker/jobs/active', { preHandler: [requireAuth] }, getActiveJobHandler);
  fastify.get('/api/v1/worker/jobs/history', { preHandler: [requireAuth] }, getWorkerJobHistoryHandler);
  fastify.get('/api/v1/worker/jobs/:id', { preHandler: [requireAuth] }, getWorkerJobDetailsHandler);
  fastify.post('/api/v1/worker/jobs/:id/accept', { preHandler: [requireAuth] }, acceptJobHandler);
  fastify.post('/api/v1/worker/jobs/:id/decline', { preHandler: [requireAuth] }, declineJobHandler);
  fastify.post('/api/v1/worker/jobs/:id/cancel', { preHandler: [requireAuth] }, cancelWorkerJobHandler);
  fastify.patch('/api/v1/worker/jobs/:id/status', { preHandler: [requireAuth] }, updateWorkerJobStatusHandler);
  fastify.post('/api/v1/worker/jobs/:id/location', { preHandler: [requireAuth] }, updateWorkerLocationHandler);
  fastify.post('/api/v1/worker/location', { preHandler: [requireAuth] }, updateWorkerLocationHandler);
  fastify.post('/api/v1/worker/jobs/:id/arrive', { preHandler: [requireAuth] }, workerJobArrivalHandler);
  fastify.post('/api/v1/worker/jobs/:id/no-show', { preHandler: [requireAuth] }, workerReportCustomerNoShowHandler);

  // 8. Professional Profile
  fastify.get('/api/v1/worker/profile/professional', { preHandler: [requireAuth] }, getWorkerProfessionalProfileHandler);
  fastify.patch('/api/v1/worker/profile/professional', { preHandler: [requireAuth] }, updateWorkerProfessionalProfileHandler);

  // 9. Ratings & Reviews
  fastify.post('/api/v1/worker/ratings', { preHandler: [requireAuth] }, createWorkerRatingHandler);
  fastify.get('/api/v1/worker/ratings/summary', { preHandler: [requireAuth] }, getWorkerRatingsSummaryHandler);
  fastify.get('/api/v1/worker/ratings', { preHandler: [requireAuth] }, getWorkerRatingsHandler);

  // 10. Support & Tickets
  fastify.post('/api/v1/worker/support/tickets', { preHandler: [requireAuth] }, createWorkerSupportTicketHandler);
  fastify.get('/api/v1/worker/support/tickets', { preHandler: [requireAuth] }, getWorkerSupportTicketsHandler);
  fastify.get('/api/v1/worker/support/tickets/:id', { preHandler: [requireAuth] }, getWorkerSupportTicketByIdHandler);
  fastify.post('/api/v1/worker/support/tickets/:id/messages', { preHandler: [requireAuth] }, createWorkerSupportMessageHandler);
  fastify.get('/api/v1/worker/support/tickets/:id/messages', { preHandler: [requireAuth] }, getWorkerSupportTicketMessagesHandler);

  // 11. Performance Dashboard
  fastify.get('/api/v1/worker/performance', { preHandler: [requireAuth] }, getWorkerPerformanceDashboardHandler);

  // 12. Referral & Rewards
  fastify.get('/api/v1/worker/referrals/code', { preHandler: [requireAuth] }, getWorkerReferralCodeHandler);
  fastify.post('/api/v1/worker/referrals/apply', { preHandler: [requireAuth] }, applyWorkerReferralCodeHandler);
  fastify.get('/api/v1/worker/referrals', { preHandler: [requireAuth] }, getWorkerReferralsHandler);

  // 13. Incentives & Bonuses
  fastify.get('/api/v1/worker/incentives', { preHandler: [requireAuth] }, getWorkerIncentivesHandler);
  fastify.get('/api/v1/worker/incentives/history', { preHandler: [requireAuth] }, getWorkerIncentiveHistoryHandler);
  fastify.get('/api/v1/worker/incentives/:id', { preHandler: [requireAuth] }, getWorkerIncentiveByIdHandler);

  // 14. Account & Security Management
  fastify.get('/api/v1/worker/account/sessions', { preHandler: [requireAuth] }, getWorkerSessionsHandler);
  fastify.post('/api/v1/worker/account/sessions/revoke', { preHandler: [requireAuth] }, revokeWorkerSessionHandler);
  fastify.post('/api/v1/worker/account/sessions/revoke-others', { preHandler: [requireAuth] }, revokeOtherWorkerSessionsHandler);
  fastify.post('/api/v1/worker/account/deactivate', { preHandler: [requireAuth] }, deactivateWorkerAccountHandler);
  fastify.post('/api/v1/worker/account/deletion-request', { preHandler: [requireAuth] }, requestWorkerAccountDeletionHandler);
  fastify.get('/api/v1/worker/account/deletion-request', { preHandler: [requireAuth] }, getWorkerAccountDeletionStatusHandler);
  fastify.post('/api/v1/worker/account/deletion-request/cancel', { preHandler: [requireAuth] }, cancelWorkerAccountDeletionHandler);
  fastify.get('/api/v1/worker/account/security-logs', { preHandler: [requireAuth] }, getWorkerSecurityLogsHandler);

  // 15. Worker Certificates & Licenses
  fastify.get('/api/v1/worker/certificates', { preHandler: [requireAuth] }, getWorkerCertificatesHandler);
  fastify.post('/api/v1/worker/certificates', { preHandler: [requireAuth] }, createWorkerCertificateHandler);
  fastify.get('/api/v1/worker/certificates/:id', { preHandler: [requireAuth] }, getWorkerCertificateByIdHandler);
  fastify.patch('/api/v1/worker/certificates/:id', { preHandler: [requireAuth] }, updateWorkerCertificateHandler);
  fastify.delete('/api/v1/worker/certificates/:id', { preHandler: [requireAuth] }, deleteWorkerCertificateHandler);

  // 16. Detailed Schedule & Calendar
  fastify.get('/api/v1/worker/schedule', { preHandler: [requireAuth] }, getWorkerScheduleHandler);
  fastify.put('/api/v1/worker/schedule/weekly', { preHandler: [requireAuth] }, updateWorkerWeeklyScheduleHandler);
  fastify.post('/api/v1/worker/schedule/breaks', { preHandler: [requireAuth] }, addWorkerScheduleBreakHandler);
  fastify.delete('/api/v1/worker/schedule/breaks/:id', { preHandler: [requireAuth] }, deleteWorkerScheduleBreakHandler);
  fastify.post('/api/v1/worker/schedule/blocked-dates', { preHandler: [requireAuth] }, addWorkerBlockedDateHandler);
  fastify.delete('/api/v1/worker/schedule/blocked-dates/:id', { preHandler: [requireAuth] }, deleteWorkerBlockedDateHandler);
  fastify.post('/api/v1/worker/schedule/custom-availability', { preHandler: [requireAuth] }, addWorkerCustomAvailabilityHandler);
  fastify.get('/api/v1/worker/schedule/upcoming', { preHandler: [requireAuth] }, getWorkerUpcomingScheduleHandler);

  // 17. Job-Scoped Communication
  fastify.get('/api/v1/worker/jobs/:id/messages', { preHandler: [requireAuth] }, getJobChatMessagesHandler);
  fastify.post('/api/v1/worker/jobs/:id/messages', { preHandler: [requireAuth] }, sendJobChatMessageHandler);
  fastify.patch('/api/v1/worker/jobs/:id/messages/read', { preHandler: [requireAuth] }, markJobChatMessagesReadHandler);
}
