# Launch gates on `main`

2026-12-30, `origin/main` **3fa214b**. Read from code; nothing run, no server checked. BE = `backend/src/`, W = `lib/features/worker/`. "Pilot" = blocks a cash-only pilot with known partners. Replaces the 24 Dec version (branch `gates-main`).

| Gate | State | Evidence on 3fa214b | What is left | Pilot |
|---|---|---|---|---|
| First admin | CLOSED | `BE services/first-admin.service.ts`; `BE cli/first-admin.ts` | run it on the server | no |
| Admin web CORS | CLOSED | `BE app.ts:229-231` | | no |
| Approval amount guard | CLOSED | `lib/features/admin/presentation/admin_approval_engine_view.dart:19-29` | | no |
| "Verify with Gateway" | CLOSED | `BE controllers/money-hub.controller.ts:1429-1441` | | no |
| Refund founder limit | CLOSED | `money-hub.controller.ts:466`; `BE controllers/admin.controller.ts:2456` | override cancel path (queue Q03) | no |
| Worker appointment time | CLOSED | `W domain/worker_task_model.dart:148, 193` | | no |
| Unclaimed-booking alert | CLOSED | `BE routes/admin.routes.ts:5010-5037`; `admin_operations_alerts_panel.dart:78, 144` | drops after 24 h (Q12) | no |
| Reassign / unassign | CLOSED | `admin.controller.ts:631-635`; `bookings-command-center.controller.ts:618-700` | notifications (Q14), overlap lock (Q09) | no |
| Cancel after arrival | CLOSED | `BE controllers/booking.controller.ts:1835, 1872` | | no |
| Account deletion | PARTIAL | rows first, files after commit (`BE services/account-erasure.service.ts`) | web deletion page hosting not verifiable; files by prefix (Q20) | **YES** (hosting) |
| 18+ and consent withdrawal | PARTIAL | server refuses age only if sent or required (`auth.controller.ts:199`); tick is local (`lib/core/widgets/legal_consent.dart:41-76`) | app does not send it; no withdraw screen | no |
| Personal data in logs | CLOSED (server) | `auth.controller.ts:301`, `worker.controller.ts:231` mask the phone | app crash text not checked | no |
| Job alert: FCM and poll | OPEN, not verifiable | poll and push code exist (`BE services/worker-dispatch.service.ts:604-605`) | founder: FCM keys; phone the partner until then | no |
| SOS honesty | CLOSED (apps) | app sends no alert | stub still says delivered (`BE services/sos-alert.service.ts:14-24`, used `worker.controller.ts:6298`) | no |
| Truecaller button on cold start | CLOSED | `lib/features/auth/truecaller/truecaller_login_section.dart:86-106` | | no |
| Update check | CLOSED | `lib/core/services/app_config_service.dart:128-141` | publish `storeUrl` per release | no |
| Copy P0s | CLOSED | no police or background-check claim in `lib/core/l10n` | unused "5% GST" key `strings_common.dart:342, 914` | no |
| Payout / earnings ₹0 states | CLOSED | `W presentation/worker_earnings_view.dart:54, 135, 157-170` | | no |
| Price change apply/audit | PARTIAL | applies (`admin.routes.ts:1686-1726`); audit rows lost (`reason` is no column) | Q05 | no |
| Paid bill lowered | PARTIAL | refused after cash confirmed (`bookings-command-center.controller.ts:1062, 1110`), not after online capture | Q06 | no in cash pilot |
| Monitoring and alerts | OPEN, not verifiable | `deploy/staging/monitoring/` scripts exist | install and set alert keys on the server | no |
| Scripts fail closed | CLOSED | `scripts/tests/failclosed_tests.sh` | not run by CI | no |

**Count:** 16 closed, 4 partial, 2 open (both need server or founder action).

**Also before launch (not old gates):** `flutter test` had 4 failures on `3ad65b2` (FIX_PROMPTS_12 3A/3B; not re-run on 3fa214b); complaint privacy #147 and serviceability #150 are not merged (BACKEND_QUEUE.md).
