# Review batch 12: money and safety PRs

Read-only review, 2026-12-30. No code changed, no backend tests, no backend branch touched. CI not run.

`origin/main` = `3ad65b2`.

| PR | Head reviewed | State | Verdict |
|---|---|---|---|
| #139 codex-worker (offline OTP/PIN bypass) | `f98172a` | merged | **MERGE-OK**, follow-ups |
| #141 flutter-admin-ops-2 | `be55688` | merged | **FIX FIRST** (follow-up PR) |
| #146 flutter-core-hardening | `2589091` | open | **FIX FIRST** |

No blocker found. Severity: **S** = should fix, **N** = note. "Verified" = I read the code myself; other findings rest on a reviewer agent's code reading.

Path prefixes: `W` = `lib/features/worker`, `A` = `lib/features/admin/presentation`, `B` = `backend/src`.

## Tests run (local)

| What | Result |
|---|---|
| Full Flutter suite on main `3ad65b2` | **1625 passed, 4 failed** |
| #139 test files, with fix | 168 passed |
| `test/worker_pilot_p0_test.dart`, #139 lib files reverted | 2 passed, **7 failed** |
| #141 test files, with fix / reverted | 27 passed / 12 passed, 15 failed |
| #146 test files, with fix / reverted | 34 passed / 2 files do not compile, 6 tests fail |

"Reverted" = the PR's `lib/` files (not l10n) put back to the PR base. Later PRs' edits to those files go too, so read reverted failures as a guide, not proof for each test.

**Main is red.** The 4 failures repeat when the two files run alone:

- `test/truecaller_fallback_widget_test.dart`: 3 tests ("default off and enabled production choice…", "one-tap usable reveals fallback…", "one-tap notUsable reveals fallback…"). "A foundation debug variable was changed by the test."
- `test/release_readiness_test.dart`: "a start-up that throws shows a clear screen with Retry". The fourth error block in that run is "A Timer is still pending".

Both look like test-setup faults, not app faults. Not traced to a commit.

## #139: offline OTP/PIN bypass: MERGE-OK

**Holds:** travel, arrive (including override), start, complete, cash and availability return false on offline, timeout, 5xx and an unacknowledged 200. No local status or earnings change. Nothing calls `enqueueAction`. A lost reply then retry is safe (`B/controllers/worker.controller.ts:1518`; cash `ALREADY_CONFIRMED`, `B/controllers/cash-collection.controller.ts:671`). Missing, zero or non-integer `cashDuePaise` throws.

| # | Sev | Finding | Where |
|---|---|---|---|
| 1 | S | **Verified.** Old build's queued start/complete is dropped silently (marked synced). Earnings credited locally are not reversed. Affects only phones with an old queue. Fix before updating them: wipe the code, keep the job as failed "enter code again", refresh earnings. | `W/services/worker_offline_sync_service.dart:293-300` |
| 2 | S | Accept, decline, cancel, payout request, job expense and job progress still count any 2xx as success; a non-JSON 200 becomes `{}`. Use `_requireJobActionAcknowledgement`. | `W/data/worker_api_client.dart:569-585, 383-390, 472-486, 499-502, 814-818` |
| 3 | S (old) | No-show flow invents a ₹150 credit and eligibility when the server does not answer. | `W/data/worker_repository.dart:2488-2527`; `W/presentation/worker_customer_no_show_screen.dart:95-100` |
| 4 | S (old) | Completion photo shows a tick even if `attachJobProof` failed. | `W/presentation/worker_task_details_screen.dart:2110-2112`; repo `:1638-1640` |
| 5 | N | Old queued en-route/arrived still replays, with no age limit. | sync service `:370-379, 418-427`; `B/controllers/worker.controller.ts:6120-6139` |
| 6 | N | Every 4xx on start/complete reads as "wrong code", including lockout. | repo `:135-140, 1072, 1134` |

**Tests:** offline, timeout, acknowledgement, availability, legacy discard and malformed cash fail without the fix. The legacy-discard test locks in the silent drop in #1. No tests for #2 to #4.

**Not checked:** whether the server blocks a second payout after an app restart (the retry key lives in memory only).

## #141: admin money screens: FIX FIRST

No path found where the new code itself pays or refunds twice.

| # | Sev | Finding | Where |
|---|---|---|---|
| 1 | S | **Verified.** An unconfirmed refund shows as "No refund was sent: check Refunds". The backend says do **not** pay by hand (`B/utils/refund-outcome.ts:14`). Risk: customer refunded twice. A short (partial) refund is not flagged, only `== 0`. | `A/admin_bookings_center_view.dart:555-556`; `B/controllers/bookings-command-center.controller.ts:816-830`; `B/services/booking-cancellation.service.ts:85-118` |
| 2 | S | Lost reply on cancel silently drops the worker compensation; retry says the booking is already cancelled. | view `:547-569`; controller `:802-806`; 15s timeout `lib/core/network/api_config.dart:371` |
| 3 | S | Payments, payouts, reconciliation and adjustments still look empty when the load fails. | `lib/features/admin/data/admin_repository.dart:735, 764, 794, 8774`; `A/admin_money_hub_view.dart:111-120` |
| 4 | S | Worker compensation credit has no idempotency key (3-minute audit lookup only; cancel route ignores `cancelled:false`). **Can credit twice.** | `B/controllers/admin.controller.ts:4949-4973`; command-center `:816` |
| 5 | N | CAPTURED payment without `gatewayPaymentId` leaves only an audit row, nothing in Refunds. | `B/services/booking-cancellation.service.ts:63-66` |
| 6 | N | Same payout UTR can be used again. | `B/controllers/admin.controller.ts:2659-2665` |

**OK:** compensation is in paise, one `WORKER_EARNING` ledger row, wrong worker refused, double tap disabled, 202 shown as waiting, payout PAID is a conditional update, founder-only Approve enforced on the server (`B/routes/admin.routes.ts:1540-1561`), refund retry reuses row and gateway key.

**Tests:** money tests fail without the fix. The Config Lifecycle refused-list test (`test/admin_ops2_test.dart:176`) would pass on old code. The `refundFails` fake returns 0 for both failed and unconfirmed, so #1 is untested.

## #146: core hardening: FIX FIRST

| # | Sev | Finding | Where |
|---|---|---|---|
| 1 | S | **Verified, new in this PR.** Session expiry wipes the cart and the saved checkout key. A booking that was saved but whose reply was lost can be **booked twice** after sign-in. Cart is lost on re-verify; on web, one tab can empty another user's cart. Fix: keep cart and key on server-ended sessions; clear on explicit logout or a different user. | `lib/features/profile/data/profile_repository.dart:19-20`; `lib/features/auth/data/auth_repository.dart:165-170`; `lib/features/cart/data/cart_repository.dart:213-214` |
| 2 | S | Admin refund sends the retry header, but that route reads a body `idempotencyKey` the app never sends: **two refund requests, both approvable up to the cap.** Same ignored header on cash refund owed, credit note (no cap) and worker job expense. | `B/controllers/money-hub.controller.ts:357, 380`; `A/admin_money_hub_view.dart:1957-1961`; `B/controllers/pilot-ops.controller.ts:171-175`; money-hub `:934-957`; `B/controllers/worker.controller.ts:3689`; comment in `lib/core/network/change_guard.dart:9-10` overclaims |
| 3 | S (old) | A network blip signs the admin out. Drop that hook. | `lib/features/admin/data/admin_base_repository.dart:9`; `A/admin_shell.dart:375, 397` |
| 4 | N | A blocked worker is told "sign in again". | `W/data/worker_api_client.dart:670, 782-783`; `lib/core/network/api_client.dart:266, 273` |
| 5 | N (old) | Queued worker actions are purged on session expiry. | `W/data/worker_repository.dart:73-75` |

**Header is honoured** on booking create/reschedule/cancel, the four Razorpay handlers, cash request/confirm, cash settle, worker payout and warranty.

**OK:** no false customer or worker sign-outs, the guard cannot stick, keys change when amount or account changes, push routing and admin permission removal are safe.

**Tests:** new tests fail without the change. Nothing covers the cart on expiry, admin `_endSession`, the blocked-worker message, or the backend honouring the key.

**Merge conflict with main:** `lib/app.dart` (import block: keep both `first_run_intro.dart` and `offline_host.dart`) and `lib/main.dart`. `main.dart` must end with `SessionEnded.watch(...)`, `FriendlyErrorView.install()`, `runApp(const FixKaroApp(showIntro: true))`. The wrong side loses the first-run intro or the session-ended and error screens, and no test catches it.

**Before merge:** fix #1, send the body key for refunds (#2), resolve the conflict. #3 is worth including.

## Collisions with open branches

| Branch | With #146 (`2589091`) |
|---|---|
| `flutter-fixes-5` (#122) | Conflicts in `android/app/src/admin/AndroidManifest.xml`, `admin_operations_alerts_panel.dart`, `customer_payment_status_view.dart`, web my-bookings and tracking views. All but the manifest also conflict with main itself. |
| `codex-worker-2`, `flutter-worker-gaps`, `backend-serviceability`, `deploy-hardening-2` | none |

#139 and #141 are already merged. Not merge-checked against #146: `backend-complaint-privacy`, `backend-alerts-sources`, `backend-config-lifecycle`.

## Double pay, refund, job or wrong amount

| Risk | Finding |
|---|---|
| Refund twice | #141-1 (admin told nothing was sent); #146-2 (two requests) |
| Pay worker twice | #141-4 |
| Book twice | #146-1 |
| Wrong amount shown | #139-1 (local earnings not reversed); #139-3 (invented ₹150) |
| Complete a job twice | none found |

## REVIEW_BATCH_11 on current main

| Finding | Status |
|---|---|
| #127-1 offline OTP/PIN | FIXED (#139) |
| #127-2 web chat fake send | FIXED |
| #127-3 refresh errors swallowed | PARTLY: web My Bookings still swallows (`customer_web_my_bookings_view.dart:70`) |
| #127-4 fake backend in tests | OPEN (partial) |
| #128-1 web online pay with flag off | FIXED |
| #128-1 cash claim vs "Pay online", flag on | OPEN (#122, unmerged): `customer_web_tracking_view.dart:885-906`, My Bookings `:808` |
| #128-2 `₹₹` | FIXED |
| #128-3 extra-work card ignores cash claim | OPEN (#122) |
| #128-4 PIN message hidden | FIXED |
| #128-5 flag-off tests | PARTLY |
| #124-1 cancel success when refund failed | PARTLY (see #141-1) |
| #124-2 worker compensation unpaid | FIXED, with #141-2 and #141-4 |
| #124-3 "Ledger entry saved" | OPEN (`admin_workers_360_view.dart:303`) |
| #124-4 refund warning dropped | OPEN (`admin_money_hub_view.dart:605`) |
| #129-1 runtime `CREATE TABLE config_lifecycle` | OPEN (`b17-app-control-extended.controller.ts:602-604, 623, 639`) |
| #129-2, -3, -4 | OPEN (fix on unmerged `deploy-hardening-2`, #129) |
