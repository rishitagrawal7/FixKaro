# Review batch 13: money and safety PRs

2026-12-31. Read-only. `origin/main` = `11175df`. No code changed, no backend tests, no backend branch touched.
`B` = `backend/src`, `A` = `lib/features/admin/presentation`, `W` = `lib/features/worker`.
**S** = should fix, **N** = note. "Checked" = I re-read the code; other findings come from a reviewer agent's code reading. No blocker found.

All five PRs were **already merged**, so "FIX FIRST" means: follow-up PR before relying on that flow. Do not revert.

| PR | Head | Verdict |
|---|---|---|
| #163 money double-credit | `d469838` | **FIX FIRST** (follow-up: M1) |
| #157 payment gates | `0d6b4b4` | **MERGE-OK**, follow-up P1 |
| #158 worker queue recovery | `a07ecb0` | **MERGE-OK** |
| #153 admin web | `9272ea7` | **MERGE-OK** |
| #159 smooth states | `aa922db` | **MERGE-OK** |

## CI

**Main is red today.** `test/admin_banners_content_shell_test.dart:31` hard-codes `endDate: '2026-12-31'`, so from 31 Dec the "Live" banner reads Expired (line 211 fails; reproduced locally). No PR in this list caused it. Fix: build fixture dates from `DateTime.now()`. Related app behaviour (`A/admin_content_manager_view.dart:558-561`): a date-only end date shows Expired for the whole of its last day.

| PR | Own PR run | Run after merge to main |
|---|---|---|
| #163 | red: Flutter 1777 pass, 1 fail (the banner test) | red: Flutter 1 fail (1895 pass) |
| #157 | green | red: Flutter 1 fail (1895 pass) |
| #158 | green | green |
| #159 | green | red: backend `cross_app_lifecycle_e2e.test.ts:166` (quote: "Invalid address"); the next main commit was green, so probably flaky |
| #153 | not looked up | green |

The failing test name was read for #163's run; the other one-failure runs (also #154, #160, #162, open #164) were matched by count only.

## #163: money once

**Holds:** the key is claimed in the same transaction as the money row; scope is user + route + key; a changed amount gets 409 on adjustments, cash refunds, credit notes and expenses; compensation locks the booking; the daily limit is cumulative (IST, under a worker lock); credit note capped, 404 for unknown invoice; no migration. No way found to credit or refund twice by resending the same key.

| # | Sev | Finding | Where | Test that fails now |
|---|---|---|---|---|
| M1 | S, new | **Checked.** Any earlier admin adjustment on the booking counts as "compensation". ₹50 adjustment on an assigned job, cancel, ₹150 compensation: 409 `COMPENSATION_ALREADY_CREDITED`, worker underpaid, approval route refuses too. Count only compensation credits (key or tag), and handle pre-deploy rows. | `B/services/money-idempotency.service.ts:27-46` | adjust on ASSIGNED, cancel, compensate: 201 and two credits |
| M2 | S, old | Adjustment screen sends no key; only a 3-minute log check outside the transaction. Two taps together, or a retry after 3 minutes, credit twice (also in #164). | `B/controllers/admin.controller.ts:5000-5025`; `lib/features/admin/data/admin_repository.dart:8786-8805` | two parallel keyless `CUSTOMER_CREDIT`: one wallet credit |
| M3 | S, old | `/admin/payments/:id/refund` has no key or duplicate check: a repeated **partial** refund sends real money twice. | `B/controllers/admin.controller.ts:2446-2480` | same partial refund twice with one key: one `PaymentRefund` |
| M4 | N | A replayed key that went to approval always says "pending", even after reject or `APPROVED_PENDING`; that key can never credit. | same file `:4941-4945` | route, reject, resend |
| M5 | N | One compensation per booking for life; a reopened and reassigned booking cannot pay the second worker. Founder decision. | service `:42-46` | cancel, reopen, reassign, cancel |
| M6 | N | Cash-refund and credit-note screens send no key: a resent partial amount is recorded twice, up to the cap. | `lib/features/admin/data/admin_money_hub_repository.dart:69, 440` | key present and reused |

Its 9 tests would fail before the fix (by reading). Not covered: M1, `CUSTOMER_CREDIT`, replay after approval, `sent`/`failed`/`none`, credit-note 404.

The current app works with this backend. In **#164** add `COMPENSATION_ALREADY_CREDITED` to the "already recorded" case (`A/admin_bookings_center_view.dart`, near `:644`); today it tells the admin to add it in Refund Policy, which refuses.

## #157: payment gates

**Holds:** both places that call the gateway's create-order, `/payments/retry`, YouPI and online booking creation all refuse while the gate is closed; webhooks and verify still record money already taken.

| # | Sev | Finding | Where | Test that fails now |
|---|---|---|---|---|
| P1 | S | **Checked.** Order opened, then "I paid cash", then the old checkout is paid: cash row turns `PAID_ONLINE`, no duplicate audit (only `CONFIRMED` is audited), reconciliation shows nothing. The customer may have paid twice, silently. YouPI too. | `B/controllers/payment.controller.ts:83-90`; `B/services/cash-reconciliation.service.ts:125-134` | claim, then signed `payment.captured`: one review audit and one mismatch |
| P2 | S, old | Flags fail **open**: a missing row or lookup error means online payments ON. | `B/services/feature-flag.service.ts:23-31` | lookup throws: create-order 503 |
| P3 | N | Same-key replay can return a retired order with the old amount. The app sends no key here. | `payment.controller.ts:300-304, 646-650` | raise total, replay |
| P4 | N | App drops the 409/503 reason and still shows "Pay Online" after a cash claim. | `lib/features/booking/data/booking_repository.dart:758-761` | 409 shows the cash message |

Untested: emergency flag, missing row, YouPI, claim-versus-order race, P1.

## #158: offline queue and Truecaller tests: MERGE-OK

**Holds:** an old queued start or complete becomes a notice with an empty payload and is never replayed; codes are removed from disk; the notice is kept per worker across restart and session expiry; earnings come back only from a complete server ledger; an account switch stops replay. The Truecaller test fix is correct.

| # | Sev | Finding | Where |
|---|---|---|---|
| Q1 | N | After one recovery, "this month" is dated by the last completion, so a new month shows no figure although the server sends one. | `W/domain/worker_profile_model.dart:380-386` |
| Q2 | N | A phone signed out at update time with an old queue loses the notice (nothing is replayed). | `W/services/worker_offline_sync_service.dart`, `_saveNotices` |

Test for Q1: recovered profile, move the clock a month, refresh profile: month figure shown.

## #153 and #159: MERGE-OK

No lost button or confirm dialog, no real data replaced by zero or stale values. Old, not from these PRs: the ledger balance row can cut off the credit total on a narrow screen or at 1.3 text scale (`A/admin_money_hub_view.dart:518-528`; test: pump at 360 dp, expect no overflow). Money-hub tabs are behind a dropdown below about 2000 px. No test covers money screens at 360 dp.

## Open branches

| PR | Conflicts with main |
|---|---|
| #164 admin follow-up (`8c383f4`) | none; fine beside #153. Not reviewed on its own merits. |
| #146 core hardening (`3bd426f`) | none; edits worker and money-hub repositories. New head not reviewed. |
| #122 flutter-fixes-5 (`d56023c`) | `lib/core/l10n/strings_common.dart` |
| #129 deploy-hardening-2 (`494bb2a`) | `scripts/ci/run_script_tests.sh`, `scripts/tests/mutants.json` |

## Deploy order

#113 and #131 are **already in main**. None of #113, #131, #157, #163 adds a migration.

1. Fix the banner test so CI is green.
2. Set and read back: `online_payments_enabled` OFF (or `emergency_disable_payments` ON). Do not rely on defaults (P2).
3. Deploy the backend from one main commit (has #113, #131, #157, #163).
4. Then merge and ship the admin app with **#164** (app first would not break, but the old backend ignores its compensation key).
5. Then worker and customer apps.

M1 and P1 are backend-only follow-ups; M2, M3, M6 need app keys first, then the server can require them.

## Batch 12 findings on main

| Finding | Status |
|---|---|
| #139-1 old queued start/complete dropped | FIXED (#158) |
| #139-2 2xx counted as success | PARTLY: accept, decline, cancel, payout fixed; expense and progress open |
| #139-3 invented ₹150 no-show | PARTLY: a server error now surfaces; the made-up fallback remains (`W/data/worker_repository.dart:2612-2650`) |
| #139-4 photo tick on failed attach | OPEN |
| #139-5, -6 | not rechecked |
| #141-1 refund shown as "not sent" | OPEN on main (server now sends `refundStatus`; fix in open #164) |
| #141-2 lost reply drops compensation | OPEN on main (#164) |
| #141-3 failed load looks empty | OPEN (#164) |
| #141-4 compensation credited twice | FIXED (#163), see M1 |
| #141-5 capture without payment id; #141-6 UTR reuse | OPEN / not rechecked |
| #146-1 cart wiped on expiry | not on main (expiry logout leaves the cart); #146 still open |
| #146-2 refund request key | server unchanged and accepts a body key; app sends it only in #164 |
| #146-3 to -5 | belong to open #146 |
| #127-3 web refresh error swallowed | FIXED (view shows it) |
| #128-1 / -3 cash claim vs "Pay online" (web) | OPEN (#122) |
| #124-3 "Ledger entry saved" | OPEN |
| #124-4, #127-4, #128-5 | not rechecked |
| #129-1 runtime `CREATE TABLE` | OPEN; #129-2 to -4 OPEN (#129) |

## CROSS_APP_FINDINGS on main

Judged by the "known bug" checks in `test/cross_app_journeys_test.dart`, which pass only while the bug exists (they passed in CI).

- **OPEN:** 1 second booking, 2 false "Refund processed", 3 failed load reads as empty, 4 refund invisible, 5 note shown to customer, 6 reply overwritten, 7 ticket list overflow, 8 second ticket, 9 job-gone reads as no internet, 10 ticket error wording, 11 worker cannot see UTR.
- **FIXED:** none. #164 targets 2 and 3.
- "Seen in code" items: not rechecked.

Not verified anywhere: live flags and database, real gateway behaviour, any run of the backend.
