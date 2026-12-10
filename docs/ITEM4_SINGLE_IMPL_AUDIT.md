# Item 4: Single-Implementation Audit

| Feature | Implementation Location | Status |
|---|---|---|
| Assignment timeout / re-dispatch | `backend/src/services/worker-dispatch.service.ts` (`reassignBookingToNextCandidate`) called from `booking.controller.ts` | Single implementation (note: background scheduler added in Item 6) |
| Auto-refund | Inline in `backend/src/controllers/booking.controller.ts` cancellation flow | Single implementation |
| Refund retry (`FAILED` state) | `PaymentRefund` records with `status: 'FAILED'` retried via `backend/src/controllers/money-hub.controller.ts` admin API | Single manual path; no duplicate |
| Unpaid-booking expiry job | `expireUnpaidBookingsHandler` in `backend/src/controllers/booking.controller.ts` (`POST /api/v1/bookings/expire-unpaid`) | Single implementation (background scheduler added in Item 6) |
| Crashlytics service | `lib/core/services/crash_reporting_service.dart` (`CrashReportingService` + `_NoOpCrashReportingService`) | Single implementation |
| Web meta SEO service | `web/index.html` + `AdminCmsAndSeoView` in `lib/features/admin/presentation/admin_b16_app_control_view.dart` | Single implementation |
| Customer tickets + warranty claims | `backend/src/controllers/customer-support.controller.ts` + `backend/src/controllers/warranty.controller.ts` + `lib/features/booking/presentation/warranty_claim_sheet.dart` | Single implementation each |
| Analytics service | `lib/core/services/analytics_service.dart` (`AnalyticsService` + `_NoOpAnalyticsService`) | Single implementation |
