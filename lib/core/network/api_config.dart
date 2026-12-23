import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  static const String productionBaseUrl = 'https://api.fixkaro.in';

  /// A phone release build may only talk to a public HTTPS server: never localhost, an emulator
  /// address or a private LAN address, and never plain http (the release network config blocks
  /// cleartext anyway, so such a build could not sign anyone in).
  static bool isSafeReleaseBaseUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    final h = uri.host.toLowerCase();
    if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local') || h == '10.0.2.2') return false;
    final ip = RegExp(r'^(\d+)\.(\d+)\.(\d+)\.(\d+)$').firstMatch(h);
    if (ip != null) {
      final a = int.parse(ip.group(1)!), b = int.parse(ip.group(2)!);
      if (a == 127 || a == 10 || a == 0 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31) || (a == 169 && b == 254)) {
        return false;
      }
    }
    return true;
  }

  /// The API_BASE_URL override, if this build may use it. In a phone release build an unsafe override
  /// is ignored and the production server is used.
  static String? usableOverride(String override, {required bool isRelease, required bool isWeb}) {
    if (override.isEmpty) return null;
    if (isRelease && !isWeb && !isSafeReleaseBaseUrl(override)) return null;
    return override;
  }

  static String get baseUrl {
    const override = String.fromEnvironment('API_BASE_URL');
    final usable = usableOverride(override, isRelease: kReleaseMode, isWeb: kIsWeb);
    if (usable != null) {
      return usable;
    }
    if (kIsWeb) {
      try {
        final host = Uri.base.host;
        if (host == 'localhost' || host == '127.0.0.1') {
          return 'http://$host:3000';
        }
      } catch (_) {}
      return 'https://api.fixkaro.in';
    }
    if (kReleaseMode) {
      return productionBaseUrl;
    }
    // For Android development with 'adb reverse tcp:3000 tcp:3000', localhost:3000 connects directly
    // to the development host. 10.0.2.2 is reserved specifically for the Android emulator without adb reverse.
    const isEmulator = bool.fromEnvironment('USE_EMULATOR_LOOPBACK', defaultValue: false);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android && isEmulator) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  // Auth endpoints
  static String get requestOtp => '$baseUrl/api/v1/auth/request-otp';
  static String get verifyOtp => '$baseUrl/api/v1/auth/verify-otp';
  static String get truecallerState => '$baseUrl/api/v1/auth/truecaller/state';
  static String get truecallerVerify => '$baseUrl/api/v1/auth/truecaller/verify';
  static String get webBookings => '$baseUrl/api/v1/customer/web-bookings';
  static String webBookingConfirm(String id) => '$baseUrl/api/v1/customer/web-bookings/$id/confirm';
  static String webBookingReject(String id) => '$baseUrl/api/v1/customer/web-bookings/$id/reject';
  static String get qrPairings => '$baseUrl/api/v1/auth/qr/pairings';
  static String get qrPoll => '$baseUrl/api/v1/auth/qr/pairings/poll';
  static String get qrPreview => '$baseUrl/api/v1/customer/qr/preview';
  static String get qrApprove => '$baseUrl/api/v1/customer/qr/approve';
  static String get stepUpTruecallerState => '$baseUrl/api/v1/auth/step-up/truecaller/state';
  static String get stepUpTruecallerVerify => '$baseUrl/api/v1/auth/step-up/truecaller/verify';
  static String get stepUpOtpRequest => '$baseUrl/api/v1/auth/step-up/otp/request';
  static String get stepUpOtpVerify => '$baseUrl/api/v1/auth/step-up/otp/verify';
  static String get refreshToken => '$baseUrl/api/v1/auth/refresh';

  /// Dev authentication bypass flag.
  /// Hard-locked to false in release/profile builds to prevent security leaks.
  static bool get isDevBypassAuthEnabled =>
      !kReleaseMode && kDebugMode && const bool.fromEnvironment('DEV_BYPASS_AUTH', defaultValue: false);
  static String get logout => '$baseUrl/api/v1/auth/logout';

  /// Photo and document uploads; see backend upload.routes.ts for the kinds.
  static Uri upload(String kind, {String? bookingId}) => Uri.parse('$baseUrl/api/v1/uploads/$kind')
      .replace(queryParameters: bookingId != null ? {'bookingId': bookingId} : null);
  static const Duration uploadTimeout = Duration(seconds: 60);

  static const String razorpayCheckoutScript = 'https://checkout.razorpay.com/v1/checkout.js';

  static String get adminLogin => '$baseUrl/api/v1/admin/auth/login';
  static String get adminChangePassword => '$baseUrl/api/v1/admin/auth/change-password';

  // Catalog endpoints
  static String get categories => '$baseUrl/api/v1/categories';
  static String get services => '$baseUrl/api/v1/services';
  static String serviceById(String id) => '$baseUrl/api/v1/services/$id';
  static String serviceAreaByPincode(String pincode) => '$baseUrl/api/v1/service-areas/$pincode';
  static String get checkServiceEligibility => '$baseUrl/api/v1/service-areas/check-eligibility';

  // Booking endpoints
  static String get bookingQuote => '$baseUrl/api/v1/bookings/quote';
  static String get bookings => '$baseUrl/api/v1/bookings';
  static Uri mapsAt(Object latitude, Object longitude) =>
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$latitude,$longitude');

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
  static String get devTestBooking => '$baseUrl/dev/test-booking';

  // Customer Address endpoints
  static String get customerAddresses => '$baseUrl/api/v1/addresses';
  static String customerAddressById(String id) => '$baseUrl/api/v1/addresses/$id';
  static String customerAddressDefault(String id) => '$baseUrl/api/v1/addresses/$id/default';

  // Payment endpoints
  static String get razorpayOrder => '$baseUrl/api/v1/payments/razorpay/order';

  // Customer Profile & Notification endpoints
  static String get customerProfile => '$baseUrl/api/v1/profile';
  static String get customerNotifications => '$baseUrl/api/v1/customer/notifications';
  static String get customerFcmToken => '$baseUrl/api/v1/customer/notifications/fcm-token';
  static String get customerFavorites => '$baseUrl/api/v1/customer/favorites';
  static String customerFavoriteById(String serviceId) => '$baseUrl/api/v1/customer/favorites/$serviceId';
  static String bookingReview(String id) => '$baseUrl/api/v1/bookings/$id/review';
  static String get customerSupportTickets => '$baseUrl/api/v1/customer/support/tickets';
  static String customerSupportTicketById(String id) => '$baseUrl/api/v1/customer/support/tickets/$id';

  // Coupon endpoints
  static String get coupons => '$baseUrl/api/v1/coupons';
  static String get validateCoupon => '$baseUrl/api/v1/coupons/validate';

  // Referral endpoints
  static String get myReferral => '$baseUrl/api/v1/referrals/me';
  static String get applyReferral => '$baseUrl/api/v1/referrals/apply';

  // Worker endpoints (session keys remain isolated in WorkerRepository)
  static String get workerRequestOtp => '$baseUrl/api/v1/worker/auth/request-otp';
  static String get workerVerifyOtp => '$baseUrl/api/v1/worker/auth/verify-otp';
  static String get workerTruecallerState => '$baseUrl/api/v1/worker/auth/truecaller/state';
  static String get workerTruecallerVerify => '$baseUrl/api/v1/worker/auth/truecaller/verify';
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
  static String get workerPayoutEligibility => '$baseUrl/api/v1/worker/payouts/eligibility';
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
  static String get workerAssignedJobs => '$baseUrl/api/v1/worker/jobs/assigned';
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

  // 5 Operational Features:








  // 4. Digital Worker ID & Verification Card


  // Next 5 Differentiating Features





  // 38. Worker Tax / GST Document Center
  static String get workerTaxDocuments => '$baseUrl/api/v1/worker/tax-documents';
  static String workerTaxDocumentByYear(String year) => '$baseUrl/api/v1/worker/tax-documents/$year';

  // 39. Digital Job Receipt / Service Document
  static String workerJobReceipt(String jobId) => '$baseUrl/api/v1/worker/jobs/$jobId/receipt';


  // 41. Customer Tips
  static String customerSubmitTip(String bookingId) => '$baseUrl/api/v1/bookings/$bookingId/tip';





  // 46. Customer Service Maintenance Calendar
  static String get customerMaintenanceCalendar => '$baseUrl/api/v1/customer/maintenance-calendar';
  static String customerMaintenanceReminder(String serviceId) => '$baseUrl/api/v1/customer/maintenance-calendar/$serviceId/reminder';

  // 47. Customer Service Passport
  static String get customerServicePassport => '$baseUrl/api/v1/customer/service-passport';

  // 48. Customer Saved Bundles
  static String get customerSavedBundles => '$baseUrl/api/v1/customer/saved-bundles';
  static String customerDeleteSavedBundle(String bundleId) => '$baseUrl/api/v1/customer/saved-bundles/$bundleId';

  // 49. Customer Preference Profile
  static String get customerPreferenceProfile => '$baseUrl/api/v1/customer/preference-profile';

  // 50. Customer Worker Verification & Trust
  static String customerVerifyWorker(String workerId) => '$baseUrl/api/v1/customer/verify-worker/$workerId';
  static String customerReportSuspiciousWorker(String workerId) => '$baseUrl/api/v1/customer/verify-worker/$workerId/report-suspicious';

  // 51. Admin Operations Command Center
  static String get adminOperationsCommandCenter => '$baseUrl/api/v1/admin/operations/command-center';

  // 52. Admin Dispatch Board & Assignment
  static String get adminDispatchBoard => '$baseUrl/api/v1/admin/dispatch/board';
  static String get adminDispatchAssign => '$baseUrl/api/v1/admin/dispatch/assign';

  // 53. Admin Disputes & Escalation Center
  static String get adminDisputesQueue => '$baseUrl/api/v1/admin/disputes/queue';
  static String adminDisputeAction(String id) => '$baseUrl/api/v1/admin/disputes/$id/action';

  // 54. Admin Financial Adjustments & Refunds
  static String get adminFinancialAdjustments => '$baseUrl/api/v1/admin/financial-adjustments';

  // 55. Admin System Health Monitor
  static String get adminSystemHealthMonitor => '$baseUrl/api/v1/admin/system/health-monitor';

  // Founder Control Layer (Phase 2.5)
  static String get adminControls => '$baseUrl/api/v1/admin/controls';
  static String adminBookingEconomics(String bookingId) => '$baseUrl/api/v1/admin/bookings/$bookingId/economics';
  static String adminBookingOverride(String bookingId) => '$baseUrl/api/v1/admin/bookings/$bookingId/override';
  static String get adminAlerts => '$baseUrl/api/v1/admin/alerts';

  // Phase 3: Admin Coupons & Cash Collection
  static String get adminCoupons => '$baseUrl/api/v1/admin/coupons';
  static String adminCouponById(String id) => '$baseUrl/api/v1/admin/coupons/$id';
  static String adminCouponRedemptions(String id) => '$baseUrl/api/v1/admin/coupons/$id/redemptions';
  static String get adminCashCollectionSummary => '$baseUrl/api/v1/admin/cash-collection/summary';
  static String get adminCashCollectionWorkers => '$baseUrl/api/v1/admin/cash-collection/workers';
  static String adminCashCollectionWorkerDetail(String workerId) => '$baseUrl/api/v1/admin/cash-collection/workers/$workerId';
  static String get adminCashCollectionSettle => '$baseUrl/api/v1/admin/cash-collection/settle';
  static String adminCashCollectionVoid(String settlementId) => '$baseUrl/api/v1/admin/cash-collection/settlements/$settlementId/void';










  // 65. Job Chat + Safe Photos
  static String workerJobMessagePhoto(String id) => '$baseUrl/api/v1/worker/jobs/$id/messages/photo';

  // 66. Extra Work Quotation
  static String workerExtraWorkQuotes(String id) => '$baseUrl/api/v1/worker/jobs/$id/extra-work-quotes';
  static String workerExtraWorkQuoteStatus(String id, String quoteId) => '$baseUrl/api/v1/worker/jobs/$id/extra-work-quotes/$quoteId/status';

  // 67. Material Request
  static String workerMaterialRequests(String id) => '$baseUrl/api/v1/worker/jobs/$id/material-requests';
  static String workerMaterialRequestStatus(String id, String requestId) => '$baseUrl/api/v1/worker/jobs/$id/material-requests/$requestId/status';



  // 70. Customer No-Show
  static String workerNoShowAttempt(String id) => '$baseUrl/api/v1/worker/jobs/$id/no-show-attempt';
  static String workerNoShowStatus(String id) => '$baseUrl/api/v1/worker/jobs/$id/no-show-status';
  static String workerNoShowResolve(String id) => '$baseUrl/api/v1/worker/jobs/$id/no-show-resolve';


  // Customer Payments
  static String get createPaymentOrder => '$baseUrl/api/v1/payments/create-order';
  /// UPI through YouPI (shown only when the payment_youpi_enabled flag is on).
  static String youpiStatus() => '$baseUrl/api/v1/public/youpi-status';
  static String get youpiSwitchToCash => '$baseUrl/api/v1/payments/youpi/switch-to-cash';
  static String get youpiCreateOrder => '$baseUrl/api/v1/payments/youpi/create-order';
  static String get verifyPayment => '$baseUrl/api/v1/payments/verify';
  static String get retryPayment => '$baseUrl/api/v1/payments/retry';
  static String get processRefund => '$baseUrl/api/v1/payments/refund';
  static String get paymentHistory => '$baseUrl/api/v1/payments/history';
  static String paymentReceipt(String paymentId) => '$baseUrl/api/v1/payments/$paymentId/receipt';
  static String get savedPaymentMethods => '$baseUrl/api/v1/payments/saved-methods';
  static String savedPaymentMethodDefault(String id) => '$baseUrl/api/v1/payments/saved-methods/$id/default';
  static String savedPaymentMethodById(String id) => '$baseUrl/api/v1/payments/saved-methods/$id';
  static String get reconcilePayment => '$baseUrl/api/v1/payments/reconcile';
  static String get cashCollectionRequest => '$baseUrl/api/v1/cash-collections/request';
  static String get cashCollectionConfirm => '$baseUrl/api/v1/cash-collections/confirm';

  // Timeout setting
  static const Duration requestTimeout = Duration(seconds: 15);
}
