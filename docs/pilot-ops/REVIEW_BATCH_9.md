# Review batch 9: PR #107, #106, #102

2026-12-25. Read-only review against `main` 55b1be3. No backend test or script was run; CI not run. Flutter tests ran in a throwaway clone.

| PR | Head reviewed | State | Verdict |
|---|---|---|---|
| #107 `flutter-admin-alerts` | `69f8761` | already merged | **MERGE-OK**, follow-ups |
| #106 `flutter-copy-p0-main` | `9745b2a` | open | **FIX FIRST** |
| #102 `observability-1` | `c438229` | already merged | **MERGE-OK**, fix 1-3 before relying on SOS alerts |

## #106: FIX FIRST (paths under `lib/`)

**Blocker**

1. `features/admin/presentation/admin_payments_payouts_view.dart:158`: "Retry Payout" sends `PROCESSING`, but the dialog now asks to **reject** the payout (title and button already said Reject on `main`; the body used to be right). Confirming re-queues a failed payout. `test/copy_p0_test.dart:160` asserts this source text. Fix: a third "retry" case for title, body and button, with a widget test that taps Retry. Retry itself has no server state guard (audit M2).

**Should fix, same PR**

2. `core/l10n/strings_common.dart:195`, `:720`: "could not verify, so nothing is confirmed" also shows on a network drop, when the webhook may still capture the payment. The "Do not pay again" string (`strings_customer.dart:125`) is never reached. Say "not confirmed yet; do not pay again".
3. Police check still claimed (`strings_customer.dart:70`, `:1144` `profile.faq3_a`; "background-checked" in `strings_common.dart:262`). Nothing in the backend does it.
4. `strings_customer.dart:788`, `:1862`: "60-Min Priority Service" still shows on the wide home layout (`home_screen.dart:779`).
5. "Automated refund processing" (`strings_customer.dart:994`) contradicts the new "not automatic" text; web says refunds take 24-48 hrs (`strings_customer_web.dart:819`), the policy screen 5-7 business days.
6. `strings_worker.dart:422`, `:1326`: worker referral still promises a bonus; no backend code pays one.
7. `strings_customer_web.dart:277`, `:1196`: cancel dialog says "a charge applies" above a notice saying "free" for unpaid bookings.

**Notes:** TDS wording still says deducted and "Verified TDS Partner" (`strings_worker.dart:638`, `:848`); "Warranty & Guarantee" and "Instant Gateway" remain (`strings_customer_web.dart:375`, `:661`). The banned-word test checks only listed keys, so it cannot catch 3-5.

**Checked:** changed Hindi matches English; placeholders intact; "a few minutes" fits the 10-minute windows; no "Tax Invoice" or fake number. Merged with `main`: 1222 tests pass, 1 fails, and it fails on `main` too (`release_readiness_test.dart`, start-up Retry screen); analyze 121 issues, same as `main`. With the old strings the PR's tests fail (8 failures).

## #107: MERGE-OK

Its 7 tests pass on `main`. A mutant that says "Normal" when a source failed is caught (3 tests fail). Row fields match the fix-v3 alert shape.

| # | Severity | Where | Problem | Fix |
|---|---|---|---|---|
| A1 | should-fix | `backend/src/routes/admin.routes.ts:4872-5000` | Each query in `/admin/alerts` swallows its error and still returns 200, so the panel can say "Normal" while a source failed on the server | Return the failed source names; show "Not checked" |
| A2 | should-fix (older) | same route, `WORKER_SOS` row | The message is the ticket description: worker id, GPS and free text, shown to every role that sees the Dashboard | Send a short line; keep details on the SOS screen |
| A3 | note | `admin_operations_alerts_panel.dart` | No timer: a new SOS appears only on refresh | Poll every minute while open |

## #102: MERGE-OK, follow-ups (`deploy/staging/monitoring/`, unchanged on `main`)

1. `monitor.sh:159-196`, `install_monitoring.sh:57`: no timeout on docker calls and none on the oneshot units. One hung call stops every later run, SOS included. Add `timeout`, `TimeoutStartSec`, and check SOS first.
2. `monitor.sh:199`: SOS alerts are read from `audit_logs`, written after the incident row (`customer-sos.controller.ts:35-56`). If that write fails, the SOS is saved and never alerted. Count incidents.
3. `scripts/tests/failclosed_tests.sh:257`: the SOS query is faked by the test shim; a misspelled action keeps tests green. Assert the query.

**Notes:** digest, self-test and status share state files without a lock; a broken second channel passes the self-test; a bad threshold value stops all modes; `LOG_LEVEL=warn` makes error counts read 0; email address and chat id are visible in `ps`.

**Checked:** messages carry counts and fixed text only; no cloud or destructive command; with no channel set, alerts stay unsent and are retried. Set `HEARTBEAT_URL` until item 1 is fixed.
