# Fix prompts, review batch 11

Re-verified against `origin/main` **114ab97** (fetched 2026-12-29; only docs changed since 05bcc4b). By reading code; no tests run for this pass. #129 rows are checked at its head 494bb2a.

**Nothing is fully fixed on main.**

| Finding | What | Status | Where | Note |
|---|---|---|---|---|
| #127-1 | Offline OTP/PIN accepted | OPEN | worker_repository.dart:1074-1095, :1140-1170 | fixed on unmerged flutter-worker-p0 (read, not run) |
| #129-1 | Runtime CREATE TABLE | OPEN | b17-app-control-extended.controller.ts:604 | #129 itself unmerged |
| #129-2 | Encrypt script missing from image | OPEN on 494bb2a | backend/Dockerfile:21-22 | not on main |
| #129-3 | Image check passes without ops/ | OPEN on 494bb2a | image_checks.sh:42 | not on main |
| #129-4 | Role rights never proven | OPEN on 494bb2a | scripts_tests.sh (dbroles) | not on main |
| #127-2 | Web chat fake send | OPEN | customer_web_chat_view.dart:135-152 |  |
| #127-3 | Web refresh errors swallowed | OPEN | booking_repository.dart:741 |  |
| #127-4 | Fake backend too loose | OPEN | test/support/fake_backend.dart |  |
| #128-1 | Web online pay with flag off | OPEN | lib/features/customer_web/** (no offerOnlinePayment) | #122 fixes the paid/cash-claim part only |
| #128-2 | ₹₹ balance | OPEN | strings_customer.dart:16, :1111 | no branch fixes it |
| #128-3 | Extra work ignores cash claim | OPEN | extra_work_quotes_card.dart:179 | fixed on #122 |
| #128-4 | PIN message hidden | OPEN (by reading) | home_screen.dart:1406-1410 | double tap now guarded |
| #128-5 | Flag-off tests missing | OPEN | test/ | flutter-customer-tests adds a tracking one |
| #124-1 | Cancel success, refund failed | OPEN | admin_bookings_center_view.dart:539-552 |  |
| #124-2 | Worker compensation unpaid | OPEN, now labelled | admin_bookings_center_view.dart:505, :547-552 | says "Recorded only"; not hidden |
| #124-3 | "Ledger entry saved" | OPEN | admin_workers_360_view.dart:303 |  |
| #124-4 | Refund warning dropped | OPEN | admin_money_hub_view.dart:605 |  |

## Overlap with open branches

| Branch | Head | Overlaps | Do |
|---|---|---|---|
| `flutter-worker-p0` (not in your list) | b66f351 | prompt 1: same fix | Finish and merge it first |
| `codex-worker-3` (local only; no codex branch on origin) | 9eed3ba | worker repository, task screen, fake backend, journeys test | Rebase after prompt 1; fcm service conflicts with #122 |
| `flutter-fixes-5` (#122) | 4e8c13e | prompt 4: web payment views, extra work card, fake backend | Review and merge before prompt 4 |
| `flutter-customer-tests` | 96d96d8 | prompt 4: customer strings, tests | Merge before prompt 4 |
| `flutter-admin-utr` | ef82a38 | prompt 5: money hub view, money contract test | Merge before prompt 5 |
| `flutter-worker-gaps` | 2273015 | docs only | No collision |

No textual conflict between these pairs except #122 with codex-worker-3 (`worker_fcm_service.dart`). Merged behaviour was not tested.

## Prompts, in order

### 1. Flutter worker (BLOCKER)

```
Branch: continue `flutter-worker-p0` (b66f351); merge origin/main into it. Do not start a second fix.
Finding: offline or timeout, any start OTP or completion PIN is accepted as verified and earnings are credited.
Where on main: lib/features/worker/data/worker_repository.dart:1074-1095 (startTask), :1140-1170
(completeTask); shown by lib/features/worker/presentation/worker_task_details_screen.dart:1985.
Safe behaviour: offline must NEVER mark an OTP or PIN verified. Do not queue OTP/PIN steps, do not change
job status or earnings, show "could not reach server, try again" and keep the dialog open.
Also drop any OTP/PIN step already queued by an older build without showing it as done.
Test (fails on main, passes after): with the status route down, type 0000 for start and for completion in the
real screen; no success text, job unchanged, earnings unchanged, error and retry visible.
The branch has a repository-level test (test/worker_pilot_p0_test.dart:33); add the screen-level one.
Scope: lib/features/worker/**, worker strings, tests.
Finish: independent QA of the FINAL head (state its SHA); run the changed tests and `flutter test`
(known failure: release_readiness start-up Retry); gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### 2. Backend (BLOCKER for #129)

```
Finding: CREATE TABLE IF NOT EXISTS config_lifecycle runs on every request. Under #129 the app role
fixkaro_app has no CREATE, so the admin Config Lifecycle screen returns 500.
Where: backend/src/controllers/b17-app-control-extended.controller.ts:602-604, called :623 and :639.
Safe behaviour: no DDL at runtime. Delete ensureConfigLifecycleTable and both calls; migration
20261125200000 already creates the table. No new migration, no schema change.
Check first whether branch backend-config-lifecycle already does this; if so, finish that one.
Test (fails before, passes after): a static test that no file in backend/src contains CREATE TABLE or
ALTER TABLE, plus the existing Config Lifecycle GET and PUT tests.
Run backend tests only on a local DATABASE_URL (confirm without printing it).
Order: merge this before #129.
Finish: independent QA of the FINAL head (state its SHA); run the changed tests and `flutter test`
(known failure: release_readiness start-up Retry); gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### 3. Deploy, on #129 (`deploy-hardening-2`, 494bb2a)

```
Needs prompt 2 merged first; then merge origin/main into the branch.
a) backend/Dockerfile:21-22: the image lacks scripts/encrypt_bank_accounts.ts (needed for key rotation and
rollback). Compile it into ops/; change docs/DATA_ENCRYPTION.md:30-40 and docs/MIGRATION_RUNBOOK.md:33-35
to node ops/scripts/encrypt_bank_accounts.js.
b) deploy/staging/image_checks.sh:42: a missing /app/ops still passes. Require dist/cli/first-admin.js,
ops/scripts/set-admin-password.js, reset-admin-2fa.js and encrypt_bank_accounts.js to be readable.
c) deploy/staging/local_check.sh: connected as fixkaro_app, INSERT works (rolled back), CREATE TABLE and
UPDATE on _prisma_migrations are refused.
Safe behaviour: fail closed; never print passwords; do not open or print any env file.
Test (fails before, passes after): add mutants to scripts/tests/mutants.json for a missing ops file and for a
role with CREATE; run scripts/tests/failclosed_tests.sh. Run docker-smoke locally if Docker is available,
otherwise say it was not run.
Finish: independent QA of the FINAL head (state its SHA); run the changed tests and `flutter test`
(known failure: release_readiness start-up Retry); gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### 4. Flutter customer

```
Branch: from origin/main AFTER #122 (flutter-fixes-5) and flutter-customer-tests are merged.
a) Web offers online pay with the flag off. Under lib/features/customer_web/presentation: views/
customer_web_booking_view.dart:2382-2411, customer_web_tracking_view.dart:880-915,
customer_web_my_bookings_view.dart:807,847, customer_web_booking_details_modal.dart:1280,
customer_web_payment_view.dart:77,437; customer_web_shell.dart:388.
Want: no online option unless FeatureFlagService.instance.offerOnlinePayment, not paid, no cash claim.
b) Double rupee sign: lib/core/l10n/strings_customer.dart:16,1111: remove the ₹ before {_amountDuePaise}.
c) extra_work_quotes_card.dart:179 ignores a cash claim (#122 fixes it: verify only).
d) home_screen.dart:1406-1410: "PIN not served" hides behind the sheet: show it inside the sheet.
e) customer_web_chat_view.dart:111-156: without a booking, disable sending and point to support.
f) booking_repository.dart:722-741: web refresh swallows errors; rethrow on request and show them.
g) test/support/fake_backend.dart: enforce auth and roles, 202 for web-session bookings, real progress values.
Tests (fail before, pass after): flag off on every web pay surface and on Android summary, list and extra
work: no online option; balance shows exactly one ₹; unserved PIN message visible; chat sends nothing.
Finish: independent QA of the FINAL head (state its SHA); run the changed tests and `flutter test`
(known failure: release_readiness start-up Retry); gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### 5. Flutter admin

```
Branch: from origin/main after flutter-admin-utr is merged.
a) lib/features/admin/presentation/admin_bookings_center_view.dart:539-552: cancel shows "Booking
cancelled" even when refundAmountPaise is 0 or short. Want: "Cancelled, refund NOT confirmed: check Refunds".
b) Same file :505,:543: Worker Compensation is only recorded. It is not payable today, so HIDE the field and
send 0 until the backend posts it to the ledger (founder decides if it should).
c) admin_workers_360_view.dart:303: "Ledger entry saved", but no ledger or balance changes. Want: hide the
bonus/penalty action (Money Hub adjustments are the real route).
d) admin_money_hub_view.dart:605: Verify with Gateway drops refundRequired. Want: show "Money arrived but
booking is cancelled. Refund it." and keep it on screen.
Never show success on a failed or unknown response.
Tests (fail before, pass after), in test/admin_money_contract_test.dart style: refund 0 shows the warning;
no compensation field and body carries 0; no bonus/penalty button; refundRequired true shows the warning.
Scope: lib/features/admin/**, admin strings, tests.
Finish: independent QA of the FINAL head (state its SHA); run the changed tests and `flutter test`
(known failure: release_readiness start-up Retry); gitleaks; scope check; push ONCE; CI NOT run; no merge.
```
