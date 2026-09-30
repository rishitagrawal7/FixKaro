import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  static String get baseUrl {
    const override = String.fromEnvironment('API_BASE_URL');
    if (kReleaseMode) {
      if (override.isNotEmpty &&
          override.startsWith('https://') &&
          !override.contains('localhost') &&
          !override.contains('10.0.2.2') &&
          !override.contains('127.0.0.1')) {
        return override;
      }
      return 'https://api.fixkaro.in';
    }
    if (override.isNotEmpty) {
      return override;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  // Auth endpoints
  static String get requestOtp => '$baseUrl/api/v1/auth/request-otp';
  static String get verifyOtp => '$baseUrl/api/v1/auth/verify-otp';
  static String get refreshToken => '$baseUrl/api/v1/auth/refresh';
  static String get logout => '$baseUrl/api/v1/auth/logout';

  // Catalog endpoints
  static String get categories => '$baseUrl/api/v1/categories';
  static String get services => '$baseUrl/api/v1/services';
  static String serviceById(String id) => '$baseUrl/api/v1/services/$id';
  static String serviceAreaByPincode(String pincode) => '$baseUrl/api/v1/service-areas/$pincode';
  static String get checkServiceEligibility => '$baseUrl/api/v1/service-areas/check-eligibility';

  // Booking endpoints
  static String get bookingQuote => '$baseUrl/api/v1/bookings/quote';
  static String get bookings => '$baseUrl/api/v1/bookings';
  static String bookingById(String id) => '$baseUrl/api/v1/bookings/$id';
  static String bookingTracking(String id) => '$baseUrl/api/v1/bookings/$id/tracking';
  static String bookingAvailableSlots(String id) => '$baseUrl/api/v1/bookings/$id/available-slots';
  static String get bookingAvailabilityCheck => '$baseUrl/api/v1/bookings/availability-check';
  static String rescheduleBooking(String id) => '$baseUrl/api/v1/bookings/$id/reschedule';
  static String cancelBooking(String id) => '$baseUrl/api/v1/bookings/$id/cancel';
  static String customerWorkerNoShow(String id) => '$baseUrl/api/v1/bookings/$id/worker-no-show';
  static String confirmService(String id) => '$baseUrl/api/v1/bookings/$id/confirm';
  static String updateJobProgress(String id) => '$baseUrl/api/v1/bookings/$id/progress';
  static String customerDispute(String id) => '$baseUrl/api/v1/bookings/$id/dispute';
  static String customerDisputes(String id) => '$baseUrl/api/v1/bookings/$id/disputes';
  static String addDisputeMessage(String id, String ticketId) => '$baseUrl/api/v1/bookings/$id/disputes/$ticketId/messages';
  static String get workerLocation => '$baseUrl/api/v1/worker/location';
  static String workerJobArrive(String id) => '$baseUrl/api/v1/worker/jobs/$id/arrive';
  static String workerJobNoShow(String id) => '$baseUrl/api/v1/worker/jobs/$id/no-show';

  // Customer Address endpoints
  static String get customerAddresses => '$baseUrl/api/v1/addresses';
  static String customerAddressById(String id) => '$baseUrl/api/v1/addresses/$id';
  static String customerAddressDefault(String id) => '$baseUrl/api/v1/addresses/$id/default';

  // Payment endpoints
  static String get razorpayOrder => '$baseUrl/api/v1/payments/razorpay/order';
  static String get upiMerchantVpa => const String.fromEnvironment('UPI_MERCHANT_VPA', defaultValue: 'pay.fixkaro@icici');
  static String get upiMerchantName => const String.fromEnvironment('UPI_MERCHANT_NAME', defaultValue: 'FixKaro Home Services');

  // Customer Profile & Notification endpoints
  static String get customerProfile => '$baseUrl/api/v1/profile';
  static String get customerFcmToken => '$baseUrl/api/v1/customer/notifications/fcm-token';
  static String bookingReview(String id) => '$baseUrl/api/v1/bookings/$id/review';

  // Coupon endpoints
  static String get coupons => '$baseUrl/api/v1/coupons';
  static String get validateCoupon => '$baseUrl/api/v1/coupons/validate';

  // Referral endpoints
  static String get myReferral => '$baseUrl/api/v1/referrals/me';
  static String get applyReferral => '$baseUrl/api/v1/referrals/apply';

  // Worker endpoints (session keys remain isolated in WorkerRepository)
  static String get workerRequestOtp => '$baseUrl/api/v1/worker/auth/request-otp';
  static String get workerVerifyOtp => '$baseUrl/api/v1/worker/auth/verify-otp';
  static String get workerOnboarding => '$baseUrl/api/v1/worker/onboarding';
  static String get workerProfile => '$baseUrl/api/v1/worker/profile';
  static String get workerAvailability => '$baseUrl/api/v1/worker/availability';
  static String get workerNotifications => '$baseUrl/api/v1/worker/notifications';
  static String workerNotificationRead(String id) => '$baseUrl/api/v1/worker/notifications/$id/read';
  static String get workerNotificationsReadAll => '$baseUrl/api/v1/worker/notifications/read-all';
  static String get workerFcmToken => '$baseUrl/api/v1/worker/notifications/fcm-token';
  static String get workerKycSubmit => '$baseUrl/api/v1/worker/kyc/submit';
  static String get workerKycStatus => '$baseUrl/api/v1/worker/kyc/status';
  static String get workerServiceAreas => '$baseUrl/api/v1/worker/service-areas';
  static String workerServiceAreaById(String id) => '$baseUrl/api/v1/worker/service-areas/$id';
  static String get workerPayouts => '$baseUrl/api/v1/worker/payouts';
  static String get workerPayoutRequest => '$baseUrl/api/v1/worker/payouts/request';
  static String get workerPaymentAccount => '$baseUrl/api/v1/worker/payments/account';
  static String get workerPaymentMethods => '$baseUrl/api/v1/worker/payments/methods';
  static String workerPaymentMethodById(String id) => '$baseUrl/api/v1/worker/payments/methods/$id';
  static String get workerPaymentPayouts => '$baseUrl/api/v1/worker/payments/payouts';
  static String workerPaymentPayoutById(String id) => '$baseUrl/api/v1/worker/payments/payouts/$id';
  static String workerJobExpenses(String jobId) => '$baseUrl/api/v1/worker/jobs/$jobId/expenses';
  static String workerExpenseById(String id) => '$baseUrl/api/v1/worker/expenses/$id';
  static String workerJobChecklist(String jobId) => '$baseUrl/api/v1/worker/jobs/$jobId/checklist';
  static String workerJobChecklistItem(String jobId, String itemId) => '$baseUrl/api/v1/worker/jobs/$jobId/checklist/$itemId';
  static String workerJobProof(String jobId) => '$baseUrl/api/v1/worker/jobs/$jobId/proof';
  static String get workerProfessionalProfile => '$baseUrl/api/v1/worker/profile/professional';
  static String get workerRatingsSummary => '$baseUrl/api/v1/worker/ratings/summary';
  static String get workerRatings => '$baseUrl/api/v1/worker/ratings';
  static String get workerSupportTickets => '$baseUrl/api/v1/worker/support/tickets';
  static String workerSupportTicketById(String id) => '$baseUrl/api/v1/worker/support/tickets/$id';
  static String workerSupportTicketMessages(String id) => '$baseUrl/api/v1/worker/support/tickets/$id/messages';
  static String get workerPerformanceDashboard => '$baseUrl/api/v1/worker/performance';
  static String get workerEligibleJobs => '$baseUrl/api/v1/worker/jobs/eligible';
  static String get workerActiveJob => '$baseUrl/api/v1/worker/jobs/active';
  static String get workerJobHistory => '$baseUrl/api/v1/worker/jobs/history';
  static String workerJobById(String id) => '$baseUrl/api/v1/worker/jobs/$id';
  static String workerAcceptJob(String id) => '$baseUrl/api/v1/worker/jobs/$id/accept';
  static String workerDeclineJob(String id) => '$baseUrl/api/v1/worker/jobs/$id/decline';
  static String workerCancelJob(String id) => '$baseUrl/api/v1/worker/jobs/$id/cancel';
  static String workerUpdateJobStatus(String id) => '$baseUrl/api/v1/worker/jobs/$id/status';
  static String workerJobLocation(String id) => '$baseUrl/api/v1/worker/jobs/$id/location';
  static String get workerEarningsHistory => '$baseUrl/api/v1/worker/earnings/history';

  // Referral & Rewards
  static String get workerReferralCode => '$baseUrl/api/v1/worker/referrals/code';
  static String get workerReferralApply => '$baseUrl/api/v1/worker/referrals/apply';
  static String get workerReferrals => '$baseUrl/api/v1/worker/referrals';

  // Incentives & Bonuses
  static String get workerIncentives => '$baseUrl/api/v1/worker/incentives';
  static String get workerIncentiveHistory => '$baseUrl/api/v1/worker/incentives/history';
  static String workerIncentiveById(String id) => '$baseUrl/api/v1/worker/incentives/$id';

  // Account & Security Management
  static String get workerSessions => '$baseUrl/api/v1/worker/account/sessions';
  static String get workerSessionRevoke => '$baseUrl/api/v1/worker/account/sessions/revoke';
  static String get workerSessionRevokeOthers => '$baseUrl/api/v1/worker/account/sessions/revoke-others';
  static String get workerAccountDeactivate => '$baseUrl/api/v1/worker/account/deactivate';
  static String get workerAccountDeletionRequest => '$baseUrl/api/v1/worker/account/deletion-request';
  static String get workerAccountDeletionCancel => '$baseUrl/api/v1/worker/account/deletion-request/cancel';
  static String get workerSecurityLogs => '$baseUrl/api/v1/worker/account/security-logs';

  // Certificates & Licenses
  static String get workerCertificates => '$baseUrl/api/v1/worker/certificates';
  static String workerCertificateById(String id) => '$baseUrl/api/v1/worker/certificates/$id';

  // Detailed Schedule & Calendar
  static String get workerSchedule => '$baseUrl/api/v1/worker/schedule';
  static String get workerScheduleWeekly => '$baseUrl/api/v1/worker/schedule/weekly';
  static String get workerScheduleBreaks => '$baseUrl/api/v1/worker/schedule/breaks';
  static String workerScheduleBreakById(String id) => '$baseUrl/api/v1/worker/schedule/breaks/$id';
  static String get workerScheduleBlockedDates => '$baseUrl/api/v1/worker/schedule/blocked-dates';
  static String workerScheduleBlockedDateById(String id) => '$baseUrl/api/v1/worker/schedule/blocked-dates/$id';
  static String get workerScheduleCustomAvailability => '$baseUrl/api/v1/worker/schedule/custom-availability';
  static String get workerScheduleUpcoming => '$baseUrl/api/v1/worker/schedule/upcoming';

  // Job Communication
  static String workerJobMessages(String id) => '$baseUrl/api/v1/worker/jobs/$id/messages';
  static String workerJobMessagesRead(String id) => '$baseUrl/api/v1/worker/jobs/$id/messages/read';

  // Worker Emergency SOS
  static String get workerSos => '$baseUrl/api/v1/worker/sos';
  static String workerSosResolve(String id) => '$baseUrl/api/v1/worker/sos/$id/resolve';

  static String get workerAnalyticsDashboard => '$baseUrl/api/v1/worker/analytics/dashboard';
  static String get workerEarningsTransactions => '$baseUrl/api/v1/worker/earnings/transactions';

  // Customer Payments
  static String get createPaymentOrder => '$baseUrl/api/v1/payments/create-order';
  static String get verifyPayment => '$baseUrl/api/v1/payments/verify';
  static String get retryPayment => '$baseUrl/api/v1/payments/retry';
  static String get processRefund => '$baseUrl/api/v1/payments/refund';
  static String get paymentHistory => '$baseUrl/api/v1/payments/history';
  static String paymentReceipt(String paymentId) => '$baseUrl/api/v1/payments/$paymentId/receipt';
  static String get savedPaymentMethods => '$baseUrl/api/v1/payments/saved-methods';
  static String savedPaymentMethodDefault(String id) => '$baseUrl/api/v1/payments/saved-methods/$id/default';
  static String savedPaymentMethodById(String id) => '$baseUrl/api/v1/payments/saved-methods/$id';
  static String get reconcilePayment => '$baseUrl/api/v1/payments/reconcile';

  // Timeout setting
  static const Duration requestTimeout = Duration(seconds: 15);
}
