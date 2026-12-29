# Review batch 11: PR #124, #127, #128, #129

Reviewed 2026-12-26, written 2026-12-29. Read-only. No PR head had moved. No backend test, Docker or server run; CI not run. Flutter and fake-docker script tests ran in a throwaway clone.

| PR | Head reviewed | State | Verdict |
|---|---|---|---|
| #129 `deploy-hardening-2` | `494bb2a` | open | **FIX FIRST** |
| #127 `flutter-journeys-1` | `69f8963` | merged | **FIX FIRST** (follow-up PR) |
| #128 `flutter-customer-p0` | `78df113` | merged | **FIX FIRST** (follow-up PR) |
| #124 `flutter-admin-money-2` | `35922a5` | merged | **FIX FIRST** (follow-up PR) |

Reviewed and tested against `main` 7d7053f. `main` is now `05bcc4b` (#113, #131, #132 added): the #127 worker finding, #128 items 1-3, the #129 blocker and #124 items 1, 3 and 4 were re-checked there and are **still open** (item 2 is now labelled "Recorded only; not paid automatically": see `FIX_PROMPTS_11.md`); the other rows were not re-checked. #129 still merges cleanly. Tests were not re-run on the new `main`. Line numbers are at the reviewed heads.

**Tests (on 7d7053f):** 1418 Flutter tests pass and 1 fails (`release_readiness_test.dart`, start-up Retry screen, failing since before these PRs); analyze 125 issues. New test files pass alone (40, 18, 9, 11); one combined run of the four had a failure I did not trace. #129 script groups `image local env deploy bootstrap`: 52 passed.

**Breaking the fixes:** reporting a failed admin action as success fails 4 tests; "Retry Payout" opening Reject fails 1; offering online pay with the flag off fails 1; the old worker repository fails 4. Swapping in the old cart review screen or booking repository only broke compilation, so that proves nothing either way.

## #129: FIX FIRST

| Severity | Where | Problem | Fix |
|---|---|---|---|
| **blocker** | `backend/src/controllers/b17-app-control-extended.controller.ts:602-604`, called `:623`, `:639` | `CREATE TABLE IF NOT EXISTS config_lifecycle` runs per request; `fixkaro_app` has no CREATE, so Config Lifecycle returns 500 (by reading). The PR's own doc calls this a merge blocker | Delete the helper (a migration makes the table) |
| should-fix | `backend/Dockerfile:20-49`; `docs/MIGRATION_RUNBOOK.md`, `docs/DATA_ENCRYPTION.md` | The image no longer has `scripts/encrypt_bank_accounts.ts`, which key rotation and rollback need | Compile it into `ops/`; update both docs |
| should-fix | `deploy/staging/image_checks.sh:42` | A missing `/app/ops` still passes; the admin CLI and reset scripts are not asserted | `[ -r ]` checks for the three files |
| should-fix (test) | `scripts/tests/scripts_tests.sh` (`dbroles`) | Fake docker and SQL greps only; real rights are never proven | In `local_check.sh`: as `fixkaro_app`, INSERT works, CREATE TABLE is refused. Run docker-smoke on the fixed head |

**Notes:** `db_roles.sh:24-26` rewrites `staging.env` by truncating it (use temp file and `mv`); first upgrade of a live server takes table locks without `lock_timeout` (`:47-70`); `npm run admin:reset-2fa` no longer works in the container (use `node ops/scripts/reset-admin-2fa.js`; also in the founder plan). **Held:** passwords are generated, not printed or committed; image non-root and pinned; migrations run as owner; nothing found that stops a first bootstrap.

## #127: FIX FIRST

1. **blocker** `lib/features/worker/data/worker_repository.dart:1086-1095` and `:1158-1204`: offline or on timeout, **any start OTP or PIN is accepted**, the worker sees "OTP verified successfully!" or "Task marked COMPLETED!", and earnings are credited locally. Fix: a "queued, not verified" result; no earnings until the server accepts; an offline journey test.
2. `customer_web_chat_view.dart:130-156`: chat without a booking shows messages as sent; nothing is sent.
3. `booking_repository.dart:740-743`: web refresh swallows errors, so "could not refresh" never shows.
4. `test/support/fake_backend.dart:95-118, 193-197, 256-260`: looser than the server: no auth or roles, always 201 for web bookings the server only holds (202), accepts any progress value.

Removed for real: fake confirm start and completion, web booking test fallbacks, local-first cancel, reschedule and address save.

## #128: FIX FIRST

1. `lib/features/customer_web/**`: web never uses `offerOnlinePayment`; online pay shows with the flag off, and beside a pending cash claim. Blocker if web opens.
2. `strings_customer.dart:16`, `:1110`: cash balance shows **"₹₹150"**.
3. `extra_work_quotes_card.dart:179-191`: ignores a pending cash claim.
4. `home_screen.dart:1396-1411`: "PIN not served" SnackBar is hidden behind the open sheet.
5. Flag-off tests cover only the payment selector card; tracking, summary, list and extra work are unguarded.

**Notes:** "no professional online, we will assign one" also shows when nobody has the skill; "Call us" has no button until a support number is published. **Held:** cart custom time sends the chosen time; no 9:00 fallback; unserved PIN still blocked.

## #124: FIX FIRST

1. `admin_bookings_center_view.dart:474-482`: cancel toasts success when the refund failed (`refundAmountPaise: 0` ignored).
2. same file `:446`, `:478`: "Worker Compensation" is collected but never paid.
3. `admin_workers_360_view.dart:302`: "Ledger entry saved" for a bonus or penalty that changes no ledger or balance.
4. `admin_money_hub_view.dart:604-605`: Verify with Gateway drops the server's "refund it" warning.

**Notes:** wallet adjust, refund request and mark-paid have no stable retry key. **Held:** request fields match the backend; payout Reject sends a reason; Retry Payout sends `PROCESSING`.

**Pilot (cash), do first:** #127 item 1, #128 items 2 and 3, #124 items 2 and 3. Until then, do not use Worker Compensation or Workers 360 bonus/penalty.
