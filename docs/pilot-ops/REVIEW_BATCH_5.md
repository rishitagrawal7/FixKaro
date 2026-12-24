# Review batch 5 (2026-12-24)

Read-only review against `origin/main` d8e5885. Docs only; CI not run; no backend tests (shared DB).

## Verdicts

| Branch @ head | Verdict | Why |
|---|---|---|
| `flutter-contracts-2b` @6debae7 | **FIX FIRST** | F1 (money) |
| `flutter-contracts-2c` @94a9de7 | **FIX FIRST** | contains 2b, so F1 applies; its own two commits are fine |
| `flutter-contracts-2a` @0e00095 | MERGE-OK | F2 stays open; no worse than `main` |
| `flutter-pilot-polish` @5019add | MERGE-OK | F3, F4 before pilot |
| `fix-t2` @4090861 | MERGE-OK | |
| `fix-forward-64` @56dde6d | MERGE-OK | |

`flutter-pilot-polish` is built on 2a, so merging it also merges 2a.

## Findings

**F1. Admin price change can lose money owed to a customer (2b, 2c).**
- The new dialog in `lib/features/admin/presentation/admin_bookings_center_view.dart` (about lines 590-615) sends a real `adjustedTotalPaise` to `POST /api/v1/admin/bookings-center/:id/price-adjust`.
- `backend/src/controllers/bookings-command-center.controller.ts:936` (apply) and `:1050` (approve) never call `oweUpiAfterOverride`. Lowering a bill already paid by UPI records no refund owed.
- On `main` the button sends the current total under a key the server ignores (same file, lines 714-719), so 2b newly makes this reachable.
- A non-super-admin change is saved as PENDING, and the app has no call to the approve route.
- Fix: the backend records UPI owed on apply and approve (and checks the cash pending amount), then merge 2b. Or hide the button until it does.

**F2. Partner Truecaller button stays hidden on a cold start (2a).**
- `lib/worker_main.dart:41` loads flags without waiting; `lib/features/auth/truecaller/truecaller_login_section.dart:61` reads the flag only once, in `initState`.
- A signed-out partner lands on the login screen first, so the button appears only if the screen is built again.
- Found by reading the code; not run on a device.
- This corrects `TRUECALLER_SETUP_CHECK.md`: merging the flag loading alone does not fix T02 for partners.

**F3. Crash redaction has gaps (polish), `lib/core/utils/redact_pii.dart:245`.**
Ran the function on sample strings. Left unchanged:
- `(987) 654-3210`, `phone=98765.43210`
- `code: 4821`, `password was hunter2`
- names and addresses without a label, and bare latitude/longitude pairs

**F4. Update button has no link by default (polish).**
- The server's default app config has no `storeUrl`, `latestAppVersion` or `support.grievanceOfficer`.
- A forced update then shows text only (`lib/core/widgets/app_status_views.dart:91`, `worker_maintenance_screen.dart:69`).
- Publish `storeUrl` (https) before ever turning on forced update. The grievance section stays hidden in release until published.

## Per branch

- **2a:** address errors are now thrown and every caller catches them; completion confirm, support categories, certificate and review fields match the server.
- **2b:** list paging ends correctly; bonus retry keeps one idempotency key; refund states are separated; "Total Paid" counts captured payments only.
- **2c own commits (9b4257a, 94a9de7):** assignment now uses the dispatch route and shows the server's reason; 2FA turns on only after a code is verified; unsaved ticket notes are no longer reported as saved; the removed verify-worker screen breaks no test or build.
- **polish:** update link must be https; report-a-problem keeps one idempotency key per sheet; `TECHNICAL` is a valid category.
- **fix-t2:** output shows booking references only; unknown age counts as late. Age is measured from creation, not confirmation.
- **fix-forward-64:** staging results now exit 2; rollback refuses an image it cannot prove; the CORS smoke check is preflight only.

## Checks run

| Branch | Tests on branch | Same new tests without the fix |
|---|---|---|
| 2a | Flutter: 1 failure | fail |
| 2b | Flutter: 1 failure | fail |
| 2c | Flutter: 1 failure | fail |
| polish | Flutter: 1 failure | files do not compile, so this shows little about behaviour |
| fix-t2 | scripts 88/88, fail-closed 98/98 | ops group: 5 tests fail |
| fix-forward-64 | scripts 107/107, fail-closed 114/114 | smoke, server_env_check, bootstrap, rollback, go_nogo and build_all tests fail |

- The Flutter failure on 2c and polish is `test/release_readiness_test.dart` ("a start-up that throws shows a clear screen with Retry"); it also fails on `main`. For 2a and 2b only the count was captured.
- gitleaks on each branch range: no leaks. No `.env`, schema, migration, keystore, CI or `backend/` files changed.

## Not reviewed here

- Already reviewed, head unchanged: `backend-contracts-1` b4232c2, `backend-admin-s0` 511e504, `backend-journey-1` 7449c81. `flutter-tests-1` f80e73d adds only docs and a merge of `main` since a091415.
- `flutter-contracts` bf5dfe1: already on `main`.
- Docs only: `public-launch-docs-2`, `launch-day-runbook`, `launch-docs`, and my own docs branches.
