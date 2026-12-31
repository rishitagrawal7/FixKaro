# Cross-app findings (30 Dec 2026)

Source: `test/cross_app_journeys_test.dart` (customer, worker and admin screens on one fake server). Base: `main` 3fa214b.
"KNOWN BUG" checks in that file pass **only while the bug exists** (`knownBug`). After a fix the check fails: turn it into a normal `expect`. 15 tests carry such a check (16 checks).

Owner: A1 = Agent 1 (admin and core), CX = Codex (worker).

## High

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 1 | **Second booking.** The server makes the booking, the answer is lost, the app is restarted and the customer books again: two bookings. | `lib/features/booking/presentation/booking_summary_screen.dart:248` (key lives in screen state, `:75`) | A1 | Keep the key and the basket on the phone until the server answers; reuse it, or show the booking already made. | `F customer books / screen thrown away…` |
| 2 | **"Refund processed" when nothing was refunded.** A refund over the approval limit (default ₹2,000) by a normal admin is only sent for approval (202); the screen says it was processed. | `lib/features/admin/data/admin_repository.dart:740` (202 passes as success); `backend/src/controllers/admin.controller.ts:2423` | A1 | When `pendingApproval` is true say "Sent for approval. No money has moved yet." | `J5b` |
| 3 | **Failed load reads as "nothing".** Offline or 500 shows "No Payouts" (workers look paid up), "No Payments", "No Bookings Found". No Retry. | `lib/features/admin/data/admin_repository.dart:751`, `:722`, `:635` (errors become `[]`) | A1 | Let the error reach the screen; show the load-failed view with Retry (the cash screen already does). | `L admin payouts/payments/bookings / …` |

## Medium

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 4 | **Refund invisible.** After an admin refunds a finished booking the customer sees "Paid Online" and no refund. | `lib/features/booking/presentation/active_booking_tracking_screen.dart:1246` (refund shown only when cancelled) | A1 | Show the refund amount and status whenever the booking has one. | `J5` |
| 5 | **Private-looking note goes to the customer** (tickets raised in the app). The Resolve dialog's "Resolution notes" are what the customer reads, but the same text is headed "Internal Notes". | `lib/features/admin/presentation/admin_support_inbox_view.dart:229`, `:554` | A1 | Label the box "Reply to customer (they will see this)". | `J6` |
| 6 | **Second admin overwrites the reply.** Resolving an already resolved ticket replaces the first answer, with no warning. | `backend/src/controllers/support-safety.controller.ts:244` (no status check) | A1 | Refuse with 409 when already resolved; the app then reloads the ticket. | `A two admins answer the same ticket` |
| 7 | **Admin ticket list overflows** with a real 36-character ticket id. | `lib/features/admin/presentation/admin_support_inbox_view.dart:397` (PR #153 edits this file but not this line) | A1 | Short id, or `Expanded` with ellipsis. | `J6` |

## Low

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 8 | Restart after a lost answer opens a second support ticket. | `lib/features/profile/presentation/report_problem_sheet.dart:32` | A1 | Keep the key until the server answers. | `F customer raises a ticket / screen thrown away…` |
| 9 | Push for a job now given to someone else says "Check your internet" (tested for 403). | `lib/features/worker/presentation/worker_task_details_screen.dart:71` | CX | For 403/404 say the job is no longer yours and reload the list. | `P worker taps a push…` |
| 10 | A ticket **list** read that gets a server error says "It may still have gone through". | `lib/features/admin/presentation/admin_support_inbox_view.dart:145` | A1 | Use read wording for reads. | `L admin ticket error wording / serverError` |
| 11 | The worker sees "Paid" but not the UTR, so cannot match it in the bank (the server sends `providerReference`). | `lib/features/worker/presentation/worker_earnings_payout_screen.dart:549` | CX (PR #149 edits this file) | Show the UTR on a paid payout. | `J1` |

## Seen in code, not proven by a test

- Retry keys for payouts, cash and bookings in the lists are held in memory (`lib/features/worker/data/worker_repository.dart:443`, `:1401`). The tests throw the screen away but cannot kill the process, so a restart after a lost answer is **not** proven for these. CX / A1.
- The cash settle dialog can be closed while saving; a failure after that calls `setState` on a closed dialog (`lib/features/admin/presentation/admin_cash_collection_view.dart`). A1.
- Resolve ticket with too short a note or reason: the button does nothing and says nothing (`admin_support_inbox_view.dart:229`). A1.

## What held

Accept, set off, cash record, cash settlement, payout request, UTR payment, cancel, reschedule, decline, assign and a refund under the approval limit, each with: no network, server 500, lost answer, expired token, the screen reopened and a double tap. The fake server ended with the step done once, never twice; no success was shown for no network, 500 or a lost answer; no raw server text appeared.

Limits: full amounts only (two part settlements or part payouts are separate requests by design); "reopened" is not a killed process; no network is tested as a phone reports it, not the web. A second admin is refused on a paid payout, an over-settlement, an over-refund and a booking given to another worker (giving it to the same worker again is accepted).
