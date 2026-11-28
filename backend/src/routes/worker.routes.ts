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
  getWorkerServiceEligibilityHandler,
  // 5 New Operational Features:
  getWorkerShiftStatusHandler,
  startWorkerShiftHandler,
  endWorkerShiftHandler,
  toggleWorkerBreakHandler,
  getWorkerInventoryHandler,
  addWorkerInventoryItemHandler,
  updateWorkerInventoryItemHandler,
  deleteWorkerInventoryItemHandler,
  getWorkerToolsHandler,
  registerWorkerToolHandler,
  updateWorkerToolHandler,
  getServiceSopGuidesHandler,
  initiateWorkerCallHandler,
  collectCashHandler,
  getWorkerJobRemindersHandler,
  getWorkerEarningsStatementHandler,
  submitWorkerFeedbackHandler,
  getWorkerFeedbackListHandler,
  // 5 Completely New Features:
  // 1. Warranty & Revisits
  getWorkerWarrantiesHandler,
  getWorkerWarrantyRevisitsHandler,
  createWorkerWarrantyRevisitHandler,
  updateWorkerWarrantyRevisitStatusHandler,
  // 2. AMC Recurring Services
  getWorkerAmcSubscriptionsHandler,
  updateWorkerAmcStatusHandler,
  completeWorkerAmcCycleHandler,
  requestWorkerAmcChangeHandler,
  // 3. Worker Professional Portfolio
  getWorkerPortfolioHandler,
  updateWorkerPortfolioProfileHandler,
  addWorkerPortfolioItemHandler,
  updateWorkerPortfolioItemHandler,
  deleteWorkerPortfolioItemHandler,
  reorderWorkerPortfolioItemsHandler,
  // 4. Digital Worker ID & Verification Card
  getWorkerIdCardHandler,
  verifyWorkerPublicHandler,
  // 5. Privacy & Data Control Center
  getWorkerPrivacySettingsHandler,
  updateWorkerPrivacySettingsHandler,
  getWorkerStoredDataSummaryHandler,
  requestWorkerDataArchiveHandler,
  // Next 5 Differentiating Features:
  // 33. Smart Job Earnings Preview
  getSmartEarningsPreviewHandler,
  // 34. Smart Route Planner
  getSmartRoutePlanHandler,
  // 35. Customer Preferences & Service Notes
  getCustomerPreferencesAndNotesHandler,
  addCustomerServiceNoteHandler,
  // 36. Smart Job Conflict & Double-Booking Guard
  checkJobConflictHandler,
  // 37. Worker Reliability & Trust Score
  getWorkerReliabilityScoreHandler,
  // 38. Worker Tax & GST Document Center (Feature 1)
  getWorkerTaxDocumentsHandler,
  getWorkerTaxDocumentByYearHandler,
  // 39. Digital Job Receipt / Service Document (Feature 2)
  getWorkerJobReceiptHandler,
  // 40. App Update & Maintenance Center (Feature 5)
  getWorkerAppStatusHandler,
  // 41. Customer Tips
  submitCustomerTipHandler,
  getWorkerTipsHandler,
  // 42. Performance Bonus Engine
  getWorkerPerformanceBonusHandler,
  claimPerformanceBonusHandler,
  // 43. Emergency Job Replacement
  requestEmergencyReplacementHandler,
  getEmergencyReplacementStatusHandler,
  // 44. Job Quality Report
  submitJobQualityReportHandler,
  getJobQualityReportsHandler,
  // 45. Worker Earnings Advance
  getWorkerEarningsAdvanceEligibilityHandler,
  requestWorkerEarningsAdvanceHandler,
  // 8 New Features (46-53):
  getDemandHeatmapHandler,
  getPeakPayZonesHandler,
  getJobPeakPayHandler,
  getEnhancedWorkerReferralsHandler,
  claimReferralRewardHandler,
  getWorkerInsurancePolicyHandler,
  getWorkerInsuranceClaimsHandler,
  createWorkerInsuranceClaimHandler,
  getWorkerBenefitsHubHandler,
  getAcademyCoursesHandler,
  getAcademyCourseDetailsHandler,
  submitAcademyQuizHandler,
  getWorkerCareerRanksHandler,
  getWorkerCommunityFeedHandler,
  reactWorkerCommunityPostHandler,
  markWorkerCommunityPostReadHandler,
  // 54. Daily-use 8 Features
  setJobPreferenceHandler,
  getJobPreferencesHandler,
  sendJobChatPhotoHandler,
  createExtraWorkQuoteHandler,
  getExtraWorkQuotesHandler,
  updateExtraWorkQuoteStatusHandler,
  createMaterialRequestHandler,
  getMaterialRequestsHandler,
  updateMaterialRequestStatusHandler,
  submitBeforeAfterProofHandler,
  getBeforeAfterProofHandler,
  recordJobTimeTrackerActionHandler,
  getJobTimeTrackerHandler,
  recordNoShowContactAttemptHandler,
  getNoShowStatusHandler,
  resolveCustomerNoShowHandler,
  getWorkerEarningGoalsHandler,
  setWorkerEarningGoalsHandler,
  processOfflineSyncHandler,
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
  fastify.patch('/api/v1/worker/payouts/:id/status', { preHandler: [requireAuth, requireRole('ADMIN')] }, updateWorkerPayoutStatusHandler);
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

  // 23. Shift & Attendance Tracker
  fastify.get('/api/v1/worker/shifts/status', { preHandler: workerAuth }, getWorkerShiftStatusHandler);
  fastify.post('/api/v1/worker/shifts/start', { preHandler: workerAuth }, startWorkerShiftHandler);
  fastify.post('/api/v1/worker/shifts/end', { preHandler: workerAuth }, endWorkerShiftHandler);
  fastify.post('/api/v1/worker/shifts/break', { preHandler: workerAuth }, toggleWorkerBreakHandler);

  // 24. Worker Personal Inventory
  fastify.get('/api/v1/worker/inventory', { preHandler: workerAuth }, getWorkerInventoryHandler);
  fastify.post('/api/v1/worker/inventory', { preHandler: workerAuth }, addWorkerInventoryItemHandler);
  fastify.patch('/api/v1/worker/inventory/:id', { preHandler: workerAuth }, updateWorkerInventoryItemHandler);
  fastify.delete('/api/v1/worker/inventory/:id', { preHandler: workerAuth }, deleteWorkerInventoryItemHandler);

  // 25. Tool & Equipment Management
  fastify.get('/api/v1/worker/tools', { preHandler: workerAuth }, getWorkerToolsHandler);
  fastify.post('/api/v1/worker/tools', { preHandler: workerAuth }, registerWorkerToolHandler);
  fastify.patch('/api/v1/worker/tools/:id', { preHandler: workerAuth }, updateWorkerToolHandler);

  // 26. Service SOP Guides
  fastify.get('/api/v1/worker/guides', { preHandler: workerAuth }, getServiceSopGuidesHandler);

  // 27. Worker App Feedback
  fastify.post('/api/v1/worker/feedback', { preHandler: workerAuth }, submitWorkerFeedbackHandler);
  fastify.get('/api/v1/worker/feedback', { preHandler: workerAuth }, getWorkerFeedbackListHandler);

  // 28. Service Warranty & Revisit Management
  fastify.get('/api/v1/worker/warranties', { preHandler: workerAuth }, getWorkerWarrantiesHandler);
  fastify.get('/api/v1/worker/warranties/revisits', { preHandler: workerAuth }, getWorkerWarrantyRevisitsHandler);
  fastify.post('/api/v1/worker/warranties/revisits', { preHandler: workerAuth }, createWorkerWarrantyRevisitHandler);
  fastify.patch('/api/v1/worker/warranties/revisits/:id/status', { preHandler: workerAuth }, updateWorkerWarrantyRevisitStatusHandler);

  // 29. Recurring Service / AMC Management
  fastify.get('/api/v1/worker/amc/subscriptions', { preHandler: workerAuth }, getWorkerAmcSubscriptionsHandler);
  fastify.patch('/api/v1/worker/amc/subscriptions/:id/status', { preHandler: workerAuth }, updateWorkerAmcStatusHandler);
  fastify.post('/api/v1/worker/amc/subscriptions/:id/complete', { preHandler: workerAuth }, completeWorkerAmcCycleHandler);
  fastify.post('/api/v1/worker/amc/subscriptions/:id/request-change', { preHandler: workerAuth }, requestWorkerAmcChangeHandler);

  // 30. Worker Professional Portfolio
  fastify.get('/api/v1/worker/portfolio', { preHandler: workerAuth }, getWorkerPortfolioHandler);
  fastify.patch('/api/v1/worker/portfolio/profile', { preHandler: workerAuth }, updateWorkerPortfolioProfileHandler);
  fastify.post('/api/v1/worker/portfolio/items', { preHandler: workerAuth }, addWorkerPortfolioItemHandler);
  fastify.patch('/api/v1/worker/portfolio/items/:id', { preHandler: workerAuth }, updateWorkerPortfolioItemHandler);
  fastify.delete('/api/v1/worker/portfolio/items/:id', { preHandler: workerAuth }, deleteWorkerPortfolioItemHandler);
  fastify.put('/api/v1/worker/portfolio/reorder', { preHandler: workerAuth }, reorderWorkerPortfolioItemsHandler);

  // 31. Digital Worker ID & Verification Card
  fastify.get('/api/v1/worker/id-card', { preHandler: workerAuth }, getWorkerIdCardHandler);
  fastify.get('/api/v1/verify/worker/:workerId', verifyWorkerPublicHandler); // Public safe verification endpoint

  // 32. Privacy & Data Control Center
  fastify.get('/api/v1/worker/privacy/settings', { preHandler: workerAuth }, getWorkerPrivacySettingsHandler);
  fastify.patch('/api/v1/worker/privacy/settings', { preHandler: workerAuth }, updateWorkerPrivacySettingsHandler);
  fastify.get('/api/v1/worker/privacy/stored-data-summary', { preHandler: workerAuth }, getWorkerStoredDataSummaryHandler);
  fastify.post('/api/v1/worker/privacy/download-data', { preHandler: workerAuth }, requestWorkerDataArchiveHandler);
  // Note: /api/v1/worker/account/deactivate is handled under account routes with deactivateWorkerAccountHandler

  // 33. Smart Job Earnings Preview
  fastify.get('/api/v1/worker/jobs/:bookingId/earnings-preview', { preHandler: workerAuth }, getSmartEarningsPreviewHandler);

  // 34. Smart Route Planner
  fastify.get('/api/v1/worker/routes/plan', { preHandler: workerAuth }, getSmartRoutePlanHandler);

  // 35. Customer Preferences & Service Notes
  fastify.get('/api/v1/worker/jobs/:bookingId/customer-preferences', { preHandler: workerAuth }, getCustomerPreferencesAndNotesHandler);
  fastify.post('/api/v1/worker/jobs/:bookingId/service-notes', { preHandler: workerAuth }, addCustomerServiceNoteHandler);

  // 36. Smart Job Conflict & Double-Booking Guard
  fastify.post('/api/v1/worker/jobs/conflict-check', { preHandler: workerAuth }, checkJobConflictHandler);

  // 37. Worker Reliability & Trust Score
  fastify.get('/api/v1/worker/reliability-score', { preHandler: workerAuth }, getWorkerReliabilityScoreHandler);

  // 38. Worker Tax & GST Document Center (Feature 1)
  fastify.get('/api/v1/worker/tax-documents', { preHandler: workerAuth }, getWorkerTaxDocumentsHandler);
  fastify.get('/api/v1/worker/tax-documents/:year', { preHandler: workerAuth }, getWorkerTaxDocumentByYearHandler);

  // 39. Digital Job Receipt / Service Document (Feature 2)
  fastify.get('/api/v1/worker/jobs/:id/receipt', { preHandler: workerAuth }, getWorkerJobReceiptHandler);

  // 40. App Update & Maintenance Center (Feature 5)
  fastify.get('/api/v1/worker/app-status', getWorkerAppStatusHandler);

  // 41. Customer Tips
  fastify.post('/api/v1/bookings/:bookingId/tip', { preHandler: [requireAuth] }, submitCustomerTipHandler);
  fastify.get('/api/v1/worker/tips', { preHandler: workerAuth }, getWorkerTipsHandler);

  // 42. Performance Bonus Engine
  fastify.get('/api/v1/worker/performance-bonus', { preHandler: workerAuth }, getWorkerPerformanceBonusHandler);
  fastify.post('/api/v1/worker/performance-bonus/claim', { preHandler: workerAuth }, claimPerformanceBonusHandler);

  // 43. Emergency Job Replacement
  fastify.post('/api/v1/worker/jobs/:bookingId/request-replacement', { preHandler: workerAuth }, requestEmergencyReplacementHandler);
  fastify.get('/api/v1/worker/jobs/:bookingId/replacement-status', { preHandler: workerAuth }, getEmergencyReplacementStatusHandler);

  // 44. Job Quality Report
  fastify.post('/api/v1/worker/jobs/:bookingId/quality-report', { preHandler: workerAuth }, submitJobQualityReportHandler);
  fastify.get('/api/v1/worker/jobs/:bookingId/quality-reports', { preHandler: workerAuth }, getJobQualityReportsHandler);

  // 45. Worker Earnings Advance
  fastify.get('/api/v1/worker/earnings/advance-eligibility', { preHandler: workerAuth }, getWorkerEarningsAdvanceEligibilityHandler);
  fastify.post('/api/v1/worker/earnings/request-advance', { preHandler: workerAuth }, requestWorkerEarningsAdvanceHandler);

  // 46. Demand Heatmap
  fastify.get('/api/v1/worker/demand-heatmap', { preHandler: workerAuth }, getDemandHeatmapHandler);

  // 47. Peak Pay / Surge
  fastify.get('/api/v1/worker/peak-pay/zones', { preHandler: workerAuth }, getPeakPayZonesHandler);
  fastify.get('/api/v1/worker/peak-pay/job/:jobId', { preHandler: workerAuth }, getJobPeakPayHandler);

  // 48. Worker Referrals (Enhanced)
  fastify.get('/api/v1/worker/referrals/enhanced', { preHandler: workerAuth }, getEnhancedWorkerReferralsHandler);
  fastify.post('/api/v1/worker/referrals/claim-reward', { preHandler: workerAuth }, claimReferralRewardHandler);

  // 49. Insurance & Claims Center
  fastify.get('/api/v1/worker/insurance/policy', { preHandler: workerAuth }, getWorkerInsurancePolicyHandler);
  fastify.get('/api/v1/worker/insurance/claims', { preHandler: workerAuth }, getWorkerInsuranceClaimsHandler);
  fastify.post('/api/v1/worker/insurance/claims', { preHandler: workerAuth }, createWorkerInsuranceClaimHandler);

  // 50. Benefits Hub
  fastify.get('/api/v1/worker/benefits-hub', { preHandler: workerAuth }, getWorkerBenefitsHubHandler);

  // 51. Training Academy
  fastify.get('/api/v1/worker/academy/courses', { preHandler: workerAuth }, getAcademyCoursesHandler);
  fastify.get('/api/v1/worker/academy/courses/:id', { preHandler: workerAuth }, getAcademyCourseDetailsHandler);
  fastify.post('/api/v1/worker/academy/courses/:id/submit-quiz', { preHandler: workerAuth }, submitAcademyQuizHandler);

  // 52. Career Ranks
  fastify.get('/api/v1/worker/career-ranks', { preHandler: workerAuth }, getWorkerCareerRanksHandler);

  // 53. Worker Community
  fastify.get('/api/v1/worker/community/feed', { preHandler: workerAuth }, getWorkerCommunityFeedHandler);
  fastify.post('/api/v1/worker/community/posts/:id/react', { preHandler: workerAuth }, reactWorkerCommunityPostHandler);
  fastify.post('/api/v1/worker/community/posts/:id/read', { preHandler: workerAuth }, markWorkerCommunityPostReadHandler);

  // 54. Job Preference
  fastify.post('/api/v1/worker/jobs/:id/preference', { preHandler: workerAuth }, setJobPreferenceHandler);
  fastify.get('/api/v1/worker/jobs/preferences', { preHandler: workerAuth }, getJobPreferencesHandler);

  // 55. Job Chat + Safe Photos
  fastify.post('/api/v1/worker/jobs/:id/messages/photo', { preHandler: workerAuth }, sendJobChatPhotoHandler);

  // 56. Extra Work Quotation
  fastify.post('/api/v1/worker/jobs/:id/extra-work-quotes', { preHandler: workerAuth }, createExtraWorkQuoteHandler);
  fastify.get('/api/v1/worker/jobs/:id/extra-work-quotes', { preHandler: workerAuth }, getExtraWorkQuotesHandler);
  fastify.patch('/api/v1/worker/jobs/:id/extra-work-quotes/:quoteId/status', { preHandler: workerAuth }, updateExtraWorkQuoteStatusHandler);

  // 57. Material Request
  fastify.post('/api/v1/worker/jobs/:id/material-requests', { preHandler: workerAuth }, createMaterialRequestHandler);
  fastify.get('/api/v1/worker/jobs/:id/material-requests', { preHandler: workerAuth }, getMaterialRequestsHandler);
  fastify.patch('/api/v1/worker/jobs/:id/material-requests/:requestId/status', { preHandler: workerAuth }, updateMaterialRequestStatusHandler);

  // 58. Before / After Proof
  fastify.post('/api/v1/worker/jobs/:id/before-after-proof', { preHandler: workerAuth }, submitBeforeAfterProofHandler);
  fastify.get('/api/v1/worker/jobs/:id/before-after-proof', { preHandler: workerAuth }, getBeforeAfterProofHandler);

  // 59. Job Time Tracker
  fastify.post('/api/v1/worker/jobs/:id/time-tracker/action', { preHandler: workerAuth }, recordJobTimeTrackerActionHandler);
  fastify.get('/api/v1/worker/jobs/:id/time-tracker', { preHandler: workerAuth }, getJobTimeTrackerHandler);

  // 60. Customer No-Show
  fastify.post('/api/v1/worker/jobs/:id/no-show-attempt', { preHandler: workerAuth }, recordNoShowContactAttemptHandler);
  fastify.get('/api/v1/worker/jobs/:id/no-show-status', { preHandler: workerAuth }, getNoShowStatusHandler);
  fastify.post('/api/v1/worker/jobs/:id/no-show-resolve', { preHandler: workerAuth }, resolveCustomerNoShowHandler);

  // 61. Earning Goals
  fastify.get('/api/v1/worker/earning-goals', { preHandler: workerAuth }, getWorkerEarningGoalsHandler);
  fastify.put('/api/v1/worker/earning-goals', { preHandler: workerAuth }, setWorkerEarningGoalsHandler);

  // 62. Offline Sync Queue
  fastify.post('/api/v1/worker/offline-sync', { preHandler: workerAuth }, processOfflineSyncHandler);

  // 63. Masked Call & Cash Collection
  fastify.post('/api/v1/worker/jobs/:id/call-initiate', { preHandler: workerAuth }, initiateWorkerCallHandler);
  fastify.post('/api/v1/worker/jobs/:id/collect-cash', { preHandler: workerAuth }, collectCashHandler);

  // 64. Job Reminders (60m, 15m, late arrival)
  fastify.get('/api/v1/worker/jobs/reminders', { preHandler: workerAuth }, getWorkerJobRemindersHandler);

  // 65. Earnings Statement PDF
  fastify.get('/api/v1/worker/earnings/statement', { preHandler: workerAuth }, getWorkerEarningsStatementHandler);
}
