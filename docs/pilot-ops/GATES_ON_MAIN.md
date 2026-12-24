# Launch gates on `main`

2026-12-24, `origin/main` 50def94. Read from code, not PR text. Nothing run. A1 app, A2 backend, A3 server/scripts.
BE = `backend/src/`, W = `lib/features/worker/`. "Pilot" = blocks a cash-only pilot with known partners.

| Gate | State | Evidence on `main` | Fix on | Owner | Pilot |
|---|---|---|---|---|---|
| First admin | **OPEN** | `backend/scripts/assign-super-admin.ts:41-76` never sets the user's role (tracker LA-02) | `backend-admin-s0` (MERGE-OK, no PR) | A2 | **YES** |
| Admin web CORS | **OPEN** | `BE app.ts:216-226` lacks `x-device-id`, `x-device-label`, `x-step-up-proof` | `backend-admin-s0` | A2 | **YES** |
| Approval amount guard (#80) | CLOSED | `lib/features/admin/presentation/admin_approval_engine_view.dart:18-44` | merged | A1 | no |
| "Verify with Gateway" | **OPEN** | `BE controllers/money-hub.controller.ts:1406-1417` marks CAPTURED without asking | `backend-contracts-1` (FIX FIRST, no PR) | A2 | no, never press it |
| Refund founder limit | PARTIAL | enforced `BE routes/admin.routes.ts:1516-1528`; Money Hub approve (`money-hub.controller.ts:428`) has none | `backend-journey-1` (no PR) | A2 | no |
| Worker appointment time | CLOSED | `W domain/worker_task_model.dart:146-195` | merged | A1 | no |
| Unclaimed-booking alert | **OPEN** | none on `main` | `fix-v3` (FIX FIRST: no screen shows it) | A2 + A1 | no, watch Bookings by hand |
| Reassign / unassign | **OPEN** | unassign asks for a forbidden status `BE controllers/admin.controller.ts:623`; reassign unchecked `bookings-command-center.controller.ts:576` | `fix-v2` (MERGE-OK, no PR) | A2 | **YES** |
| Cancel after arrival | **OPEN** | customer cancel `BE controllers/booking.controller.ts:1758` has no arrival check (only no-show `:1706`) | `fix-v1` (MERGE-OK, no PR) | A2 | **YES** |
| Account deletion | **OPEN** | files deleted before the database step `BE services/account-erasure.service.ts:286-289`; rate-limit rows not cleared (PV-01). No web deletion page | `backend-journey-1`; web page: none | A2, A1 | **YES** (deletion bug) |
| 18+ and consent withdrawal | PARTIAL | customer tick only `lib/core/widgets/legal_consent.dart:39-80`; no server age check; no withdraw screen | none | A1, A2 | no |
| Personal data in logs | **OPEN** | full phone logged `BE controllers/auth.controller.ts:295`, `worker.controller.ts:226` (redaction covers `body.phone` only) | server: none; app crash text: #97 | A2, A1 | no, fix before public |
| Job alert: FCM and poll | PARTIAL | 25 s poll only while the app is open and online `W presentation/worker_main_navigation.dart:37-53`; FCM keys not set up | founder keys | Founder, A3 | no, phone the partner |
| SOS honesty | CLOSED (apps) | `W presentation/widgets/worker_emergency_sheet.dart:8-9`; unused server stub still reports success `BE services/sos-alert.service.ts:14-24` | merged | A2 | no |
| Truecaller button on cold start | **OPEN** | flag read once `lib/features/auth/truecaller/truecaller_login_section.dart:58-68` | #97 (head 74e1839, not re-reviewed) | A1 | no, flag off |
| Update check | CLOSED | `lib/core/services/app_config_service.dart:122-141`; bump `lib/core/config/app_version.dart:3` and publish `storeUrl` per release | merged | A1, Founder | no |
| Copy P0s | **OPEN** | police check claimed `lib/core/l10n/strings_customer.dart:70`, `strings_customer_web.dart:131,478`; background-checked `strings_common.dart:258`; "5% GST" `:308` | none (#88 is the plan only) | A1, Founder | **YES** |
| Payout/earnings ₹0 states | **OPEN** | load error swallowed `W presentation/worker_earnings_view.dart:47`, zeros `:67-70`, `:92-101` (month = week × 4) | #97 (not re-reviewed) | A1 | no |
| Price change apply/audit | **OPEN** | says executed even if not written `BE routes/admin.routes.ts:1623-1631`; audit rows lost (`reason` is no column) `bookings-command-center.controller.ts:1034,1090` | apply: `contracts-1`, `journey-1`; audit: none | A2 | no, do not adjust prices |
| Paid bill lowered | PARTIAL | app blocks on one screen `admin_bookings_center_view.dart:560-575`; server does not `bookings-command-center.controller.ts:936,1050` | none | A2 | no in cash pilot |
| Monitoring and alerts | PARTIAL | `deploy/staging/monitoring/monitor.sh`; not installed, alert keys not set | #102 adds checks | A3, Founder | no, install with server |
| Scripts fail closed | CLOSED | `scripts/tests/failclosed_tests.sh` (3254b40); not run by `.github/workflows/ci.yml` | #90 (daily check) | A3 | no |

## Bottom line

1. **5 of 22 closed, 5 partial, 12 open.**
2. Founder first: server, domain, SMS (MSG91/DLT) and keys; without them no real user can sign in (`FOUNDER_DECISIONS_ONE_SHEET.md` D1-D3).
3. Then merge `backend-admin-s0` (first admin, CORS) and `backend-journey-1` (deletion bug, refund limit); neither has a PR, and `journey-1` still has review 2's open items.
4. Then `fix-v1` (cancel after arrival) and `fix-v2` (reassign), then fix the false claims in app copy. `fix-v3` waits for a screen that shows its alert.
5. Conflicts to expect: `journey-1` with `contracts-1` (money hub, admin routes); #90 and #102 with `main` (`scripts/tests/mutants.json`).
