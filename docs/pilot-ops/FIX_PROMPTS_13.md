# Fix prompts, review batch 13

From `REVIEW_BATCH_13.md` (main `11175df`). `B` = `backend/src`, `A` = `lib/features/admin/presentation`.

**Order:** 1 first (CI is red). 2 and 5, 6 can run together. 3 after #164 is merged. 4 after 2.
**Founder decision, not in any prompt:** one cancellation compensation per booking (today), or per booking and worker (review M5).

## 1. Agent 1: make CI green (do first)

```
Branch: new from origin/main.
test/admin_banners_content_shell_test.dart:31 hard-codes endDate '2026-12-31', so line 211
("Live") fails from 31 Dec 2026. Build every fixture date from DateTime.now() (past, running,
future). Look for other hard-coded near dates in test/ that decide a status.
A/admin_content_manager_view.dart:558-561: a date-only end date must stay Live through that whole
day. Test: end date = today shows Live, yesterday shows Expired.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; report GitHub CI result; no merge.
```

## 2. Agent 2: compensation and payment safety

```
Branch: new from origin/main. No schema change or migration. Source: REVIEW_BATCH_13 M1, P1, P2.
M1 B/services/money-idempotency.service.ts:27-46: only a compensation credit blocks another
   compensation. An ordinary admin adjustment (before or after cancel) must not. Tag or key new
   compensation credits; for old rows use the booking's cancel time. No-show fee still counts.
P1 B/controllers/payment.controller.ts:83-90: capture after "I paid cash" (pending cash row) keeps
   the money, writes a DUPLICATE_PAYMENT_CAPTURED review audit, and
   B/services/cash-reconciliation.service.ts:125-134 lists it even when due is 0. Make the YouPI
   hold (youpi.controller.ts:94-99) cover the handover claim too.
P2 B/services/feature-flag.service.ts:23-31: for the PAYMENTS gate a lookup error means closed
   (503). Ask before changing what a missing row means.
Tests (fail before): adjust, cancel, compensate = 201; second compensation = 409; claim then signed
payment.captured = one audit and one mismatch; flag lookup throws = create-order 503.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state SHA); gitleaks; scope check; push ONCE; report
GitHub CI result; no merge; no deploy.
```

## 3. Agent 1: admin app keys (after #164 is merged)

```
Branch: new from origin/main.
One retry key per dialog, kept across retries, sent as body idempotencyKey:
a) Refund Policy adjustment (lib/features/admin/data/admin_repository.dart:8786-8805).
b) Payment refund (same file :740-749).
c) Cash refund owed and credit note (admin_money_hub_repository.dart:69, :440).
d) A/admin_bookings_center_view.dart (near :644): COMPENSATION_ALREADY_CREDITED means "already in
   the worker's balance"; never tell the admin to add it again.
e) A/admin_money_hub_view.dart:518-528: wrap the ledger balance text so no total is cut at 360 dp.
Tests (fail before): each dialog sends the same key twice after a lost reply; the new message;
no overflow at 360 dp with text scale 1.3.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; report GitHub CI result; no merge.
```

## 4. Agent 2: honour those keys on the server

```
Branch: new from origin/main after prompt 2. No schema change or migration.
B/controllers/admin.controller.ts:
M2 createFinancialAdjustment (~:5000-5025): lock the booking or customer row and repeat the
   duplicate check inside the transaction; a key replays the first result.
M3 adminInitiateRefundHandler (~:2446-2480): accept body idempotencyKey; same key, same refund;
   same key with another amount = 409.
M4 (~:4941-4945): a replay of a routed key reports the real approval state, never "pending" after
   a decision.
Keys stay optional until the admin app from prompt 3 is live.
Tests (fail before): two parallel keyless CUSTOMER_CREDIT = one credit; same partial refund twice =
one PaymentRefund; rejected approval replay is not "pending".
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state SHA); gitleaks; scope check; push ONCE; report
GitHub CI result; no merge; no deploy.
```

## 5. Codex: worker app

```
Branch: new from origin/main.
Q1 lib/features/worker/domain/worker_profile_model.dart:380-386: after an earnings recovery, a new
   month must show the server's monthEarnings, not nothing. Never show last month's figure.
Q2 worker_offline_sync_service.dart _saveNotices: an old queue loaded while signed out must keep
   its "enter the code again" notice for the next sign-in of that worker if the owner is known;
   if not known, show a generic "refresh your jobs" notice. Never replay, never store codes.
Tests (fail before): move the clock one month, refresh, month figure shown; signed-out upgrade
with a queued start shows a notice after sign-in and sends nothing.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; report GitHub CI result; no merge.
```

## 6. Agent 5: customer app

```
Branch: new from origin/main.
P4 lib/features/booking/data/booking_repository.dart:750-761: do not swallow the create-order
refusal; show the cash-claim message on 409 CASH_CLAIM_PENDING and "online payment is off, pay
cash" on 503. Hide "Pay Online" after the customer has said they paid cash
(active_booking_tracking_screen.dart:383, 917); web tracking and My Bookings are PR #122's work,
do not duplicate it. Hindi and English.
Tests (fail before): each refusal shows its message; no Pay Online after a cash claim.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; report GitHub CI result; no merge.
```
