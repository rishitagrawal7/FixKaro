# Fix prompts, review batch 12

Facts checked on `origin/main` `6eed8eb` (code same as `3ad65b2`; #151 is docs only). Paste one block per session. Order is by severity, except that prompt 1B and 4A must land for 1A and #129 to be complete.

| # | Owner | What |
|---|---|---|
| 1A | Agent 1 | #141 follow-up, app |
| 1B | Agent 2 | #141 follow-up, backend |
| 2 | Agent 1 | #146 before merge |
| 3A / 3B | Codex / Agent 1 (suggested) | Main is red |
| 4A / 4B / 4C | Agent 2 / deploy owner / Agent 1 | Open Batch 11 items |
| 5 | Codex (worker) | Old offline queue drops jobs silently |

## Already assigned or covered (no new prompt)

| Batch 11 item | Where |
|---|---|
| #127-4 fake backend too loose | Agent 1, `flutter-contract-tests` (taken from the branch name; not on origin yet) |
| #128-1 cash claim vs "Pay online", #128-3 extra-work card | Agent 1, #122 `flutter-fixes-5` (in prompt 4C so it gets finished) |
| #124-1 cancel / refund warning | prompt 1A |

`flutter-contract-tests` and `pilot-release-kit` are not on origin, so their contents are **not verified**. If Agent 3's kit already covers #129, drop 4B.

## Why main is red

| Test (on `3ad65b2`) | Owner | Root cause |
|---|---|---|
| Truecaller ×3 | Codex, #143 (`746954b`) | The tests reset `debugDefaultTargetPlatformOverride` in `addTearDown`, which runs after Flutter checks it. They fail at #143's own head `7f17dcc`: **not a merge-order problem**. |
| release-readiness start-up Retry ×1 | release-readiness commit `ef0043e` (23 Dec); no agent named in git | The retried start-up has not resumed when the test ends, so its 20 s watchdog timer is still pending. Fails since `ef0043e`, before #139 and #143. A real event-loop turn lets it finish (observed; the zone explanation is inferred). |

Both fixes below were tried in a scratch copy: the two files then pass (31 tests). The full suite was not re-run with them. #143's handoff reports a full pass; why that differs from here is not known (this run: Flutter 3.44.9).

## 1A. Agent 1: admin refund and compensation (app)

```
Branch: new, from origin/main. Follow-up to merged #141. App only; backend is Agent 2's prompt 1B.
a) lib/features/admin/presentation/admin_bookings_center_view.dart:540-572: when the refunded amount
   is below the expected refund (zero or short), or the cancel call times out, show
   "Refund status unknown, check before retrying". Never "No refund was sent".
b) Lost reply on cancel must not drop compensation: on retry, if the booking is already CANCELLED,
   still send the credit, with the same key.
c) Send idempotencyKey in the BODY: compensation "comp:<bookingId>"; refund request
   (admin_money_hub_view.dart:1957-1961) one key per dialog, reused on retry, new if amount changes.
d) Failed loads must not look empty: admin_repository.dart:735, :764, :794, :8774 and
   admin_money_hub_view.dart:111-120: show error with Retry.
Tests (must fail before): short refund and timeout show the unknown text; double tap and retry send
one key; retry after "already cancelled" still credits once; failed load shows an error.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

## 1B. Agent 2: money idempotency (backend)

```
Branch: new, from origin/main. No schema change or migration: MoneyIdempotencyKey already exists.
a) backend/src/controllers/admin.controller.ts:4935-4975 (financial adjustment): accept
   idempotencyKey; claim it in the same transaction as the credit, using the money-hub helper
   (money-hub.controller.ts:215-230). Replay returns the first result. A worker compensation
   must be credited at most once per booking, even without a key and after 3 minutes.
b) bookings-command-center.controller.ts:816-830: return refundStatus (none/sent/unknown/failed)
   beside refundAmountPaise (booking-cancellation.service.ts:85-118), and handle cancelled:false.
c) Honour a retry key on cash refund owed (pilot-ops.controller.ts:171-175), credit note
   (money-hub.controller.ts:934-957, also cap it) and worker job expense (worker.controller.ts:3689).
Tests (must fail before): same key twice = one ledger row; two parallel credits = one; second
compensation for a booking refused; unconfirmed refund reports unknown.
Confirm DATABASE_URL is local without printing it before DB tests.
Finish: independent QA of the final head (state SHA); changed tests, then full backend suite;
typecheck; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

## 2. Agent 1: #146 `flutter-core-hardening` (2589091), before merge

```
Branch: flutter-core-hardening. First merge origin/main; keep BOTH sides:
- lib/app.dart imports: keep first_run_intro.dart and offline_host.dart.
- lib/main.dart: SessionEnded.watch(...), FriendlyErrorView.install(),
  runApp(const FixKaroApp(showIntro: true)).
a) Session expiry wipes cart and checkout key (profile_repository.dart:19-20 ->
   auth_repository.dart:165-170 -> cart_repository.dart:213-214). A saved booking with a lost reply
   can then be booked twice. On server-ended sessions keep cart and key and resume after re-login.
   Clear them only on explicit logout or when a DIFFERENT user signs in.
   If the key cannot be kept, check My Bookings and ask "confirm again" before any new create.
b) Refunds: send idempotencyKey in the body of POST /admin/money-hub/refunds (the header is ignored
   there). Same change as prompt 1A(c): do it once. Fix the claim in change_guard.dart:9-10.
c) Also: admin_base_repository.dart:9 signs the admin out on a network blip; remove that hook.
Tests (must fail before): expiry then re-login keeps cart and sends the same key; another user gets
an empty cart; web second tab keeps its cart; first-run intro and session-ended screen both work.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

## 3A. Codex: 3 Truecaller tests (#143)

```
Branch: new, from origin/main. Test file only: test/truecaller_fallback_widget_test.dart.
Failing: "default off and enabled production choice...", "one-tap usable ...", "one-tap notUsable ..."
Error: "The value of a foundation debug variable was changed by the test."
Cause: debugDefaultTargetPlatformOverride is reset in addTearDown, after the framework's check.
Fix: delete the set and reset lines; add to each of these testWidgets calls
  variant: TargetPlatformVariant.only(TargetPlatform.android),
Keep flags.setForTesting and every expect. Do not delete, skip or loosen any test.
Also check why your run reported a full pass (state Flutter version and command).
Finish: the file passes alone and in `flutter test`; flutter analyze; gitleaks; scope check;
push ONCE; CI NOT run; no merge.
```

## 3B. Agent 1: release-readiness start-up Retry test

```
Branch: new, from origin/main. Test file only: test/release_readiness_test.dart.
Failing: "a start-up that throws shows a clear screen with Retry, not a blank one"
Error: A Timer is still pending (lib/core/services/startup_guard.dart:52).
Fix: after the Retry tap and its pump, add
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
Keep every expect. Do not delete, skip or loosen the test. Do not change startup_guard.dart.
Finish: the file passes alone and in `flutter test`; flutter analyze; gitleaks; scope check;
push ONCE; CI NOT run; no merge.
```

## 4A. Agent 2: #129-1 runtime CREATE TABLE (merge before #129)

```
Branch: backend-config-lifecycle (already open work; finish it, do not start another).
Finding: backend/src/controllers/b17-app-control-extended.controller.ts:602-604, called :623 and :639,
runs CREATE TABLE IF NOT EXISTS per request. The least-privilege role cannot, so the admin screen
returns 500.
Fix: no DDL at runtime; the existing migration creates the table. No new migration.
Test (must fail before): no CREATE TABLE or ALTER TABLE in backend/src; config lifecycle GET and PUT
work as the app role.
Confirm DATABASE_URL is local without printing it before DB tests.
Finish: independent QA of the final head (state SHA); changed tests; typecheck; gitleaks; scope check;
push ONCE; CI NOT run; no merge.
```

## 4B. Deploy owner: #129-2 to -4 (`deploy-hardening-2`, 494bb2a)

```
Needs 4A merged; then merge origin/main into the branch.
a) backend/Dockerfile: the image lacks scripts/encrypt_bank_accounts.ts (key rotation, rollback).
   Compile it into ops/; update docs/DATA_ENCRYPTION.md and docs/MIGRATION_RUNBOOK.md.
b) deploy/staging/image_checks.sh:42: a missing /app/ops still passes. Require the admin CLI, the
   two reset scripts and the encrypt script to be readable.
c) deploy/staging/local_check.sh: as fixkaro_app, INSERT works (rolled back); CREATE TABLE and
   UPDATE on _prisma_migrations are refused.
Fail closed. Never print passwords or open an env file. No deploy.
Test (must fail before): mutants for a missing ops file and a role with CREATE;
scripts/tests/failclosed_tests.sh; docker-smoke if Docker is available.
Finish: independent QA of the final head (state SHA); script tests; gitleaks; scope check;
push ONCE; CI NOT run; no merge.
```

## 4C. Agent 1: finish #122, plus admin and web leftovers

```
1) flutter-fixes-5 (#122, 4e8c13e): merge origin/main, keep both sides (conflicts: admin alerts panel,
   payment status view, web my-bookings and tracking views, worker_fcm_service.dart). This carries
   the cash-claim vs "Pay online" fixes (#128-1, #128-3).
2) New branch after #122:
a) #124-3 admin_workers_360_view.dart:303 says "Ledger entry saved" for a bonus or penalty that
   changes no ledger or balance: say what was really recorded.
b) #124-4 admin_money_hub_view.dart:605: Verify with Gateway drops the server's "refund it" warning;
   show the server message.
c) #127-3 customer_web_my_bookings_view.dart:70: pass throwOnError so a failed refresh shows its error.
d) #128-5: add flag-off tests (no online pay offered) for extra-work card, payment summary, web list.
Tests (must fail before) for a, b, c.
Finish: independent QA of each final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE per branch; CI NOT run; no merge.
```

## 5. Codex (worker): old offline queue must never drop silently

```
Branch: after codex-worker-2; from origin/main. Do this before updating any phone with an old build.
Finding: lib/features/worker/services/worker_offline_sync_service.dart:293-300 marks an old queued
start/complete (with OTP or PIN) and availability change as synced and removes it. The worker is not
told; earnings credited on the phone stay.
Fix, at queue load (works offline too):
- Never replay. Delete startJobOtp/completionPin from the stored payload at once.
- Keep the item as failed: "Not sent: <job ref> start/completion. Open the job and enter the code
  again." For availability: "Set your availability again."
- Keep it visible until the worker taps OK, across restarts and session expiry
  (worker_repository.dart:73-75 purges the queue: keep these notices for the same worker).
- Restore job status and earnings from the server when online; show "not confirmed" until then.
- If no screen lists failed items, add a banner on the worker dashboard. Hindi and English.
Tests (must fail before): old queue offline and online shows the notice, sends nothing, stores no
code, survives restart; earnings match the server after refresh. Update the legacy-discard test
in test/worker_pilot_p0_test.dart to expect the notice, not a silent drop.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

Until 3A and 3B are merged, `flutter test` on main has these 4 known failures.
