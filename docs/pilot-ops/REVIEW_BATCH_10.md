# Review batch 10: PR #118, #120

2026-12-25. Read-only, against `main` 97f0745 (both merge cleanly). No backend test or real server; CI not run. Flutter and fake-server script tests ran in a throwaway clone.

| PR | Head reviewed | Verdict |
|---|---|---|
| #118 `go-nogo-gates` | `e9903ce` | **MERGE-OK**; fix 1 before using `-AskAdminToken` on a live host |
| #120 `flutter-lowend-1` | `a0cf8ea` | **FIX FIRST** |

## #118: MERGE-OK

Groups `gates env gonogo`: 69 passed. Gate requests are GET/OPTIONS only; the token is not printed, stored or put in process arguments; redirects are not followed; localhost, 127.x and [::1] never give a GO.

| # | Severity | Where | Problem | Fix |
|---|---|---|---|---|
| 1 | should-fix | `scripts/release/go_nogo.ps1:182-194` | The admin token is sent to the API host even when preflight and smoke already FAILED (e.g. a mistyped `-ApiBaseUrl`) | Prompt and send only after both PASS, showing the host |
| 2 | should-fix | `deploy/staging/bootstrap_server.sh:478`, `docs/NEXT_STEPS_FOR_ME.md:90`, `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md:23` | These commands lack `-AskAdminToken`, so they now always end NO-GO | Add the switch |
| 3 | should-fix | `deploy/staging/server_env_check.sh:57-59` vs `LAUNCH_GATES.md` row 13 | A missing key fails pilot preflight, but the doc says gate 13 does not block the pilot. `FIREBASE_STORAGE_BUCKET` is for uploads, not push | Decide: block or warn; fix the label |
| 4 | should-fix (test) | `launch_gates.ps1:124`, `scripts/tests/fake_gates.mjs` | Removing `hideTest=false` keeps all 25 gate tests green (checked); an OPS account named "Test ..." would be hidden | Fake hides the row without the parameter |
| 5 | note | `go_nogo.ps1:153-156` | With `-AllowWrites` the test booking is created before the launch gates run | Run gates first |

**Effect on the 25-31 Dec plan:** pilot mode will also need `FIREBASE_STORAGE_BUCKET` in `staging.env`, not only the three push keys.

## #120: FIX FIRST

Merged with `main`: 1340 tests pass, 1 fails, the same `release_readiness_test.dart` start-up test that already failed on `main` at 55b1be3. Analyze: 125 issues vs 121 on `main`. Its two network test files pass (21); they fail when reads are not retried (2) or "outcome unknown" is never set (4). Other new tests were not mutated.

**Blocker**

1. `lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:899-920`: after "I paid in cash" on web, **Pay online stays active**. The server only treats CONFIRMED cash as paid, so the customer can pay again and the pending cash row turns `PAID_ONLINE`. Mobile hides both buttons. Fix: hide both when `hasRecorded`, and add a test.

**Should fix**

2. `lib/features/booking/data/review_photo_upload_service.dart:43-60` (older): review photos upload as picked; Android keeps GPS and the server does not strip it.
3. `lib/features/worker/services/worker_photo_service.dart:51-63` (older): returns the original, with EXIF, when compression fails or does not shrink it. No test checks EXIF. So #120 does **not** close GPS stripping (audit U-04).
4. `lib/features/worker/data/worker_repository.dart:1587-1596`: a job expense with no answer can be recorded twice; no screen lists expenses to check. Show them after an unknown result; Agent 2 adds idempotency.

**Notes:** the booking screen's own 20 s timeout still says "no internet, try again" (`booking_summary_screen.dart:410-417`); the battery button does not clear "background restricted" (`worker_reliability_screen.dart:69-70`); Hindi small-screen tests are skipped in CI (`test/small_screen_overflow_test.dart:88,130`).

**Held:** only GETs are retried; booking and cash retries reuse their key; 5 MB and 2 MB limits match the server; no new permission or exported component in `MainActivity.kt` (read, not built).
