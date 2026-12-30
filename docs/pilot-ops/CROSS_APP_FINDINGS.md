# Cross-app findings (30 Dec 2026)

Source: `test/cross_app_journeys_test.dart` (customer, worker and admin screens on one fake server). Base: `main` 3fa214b.
"KNOWN BUG" checks in that file pass **only while the bug exists** (`knownBug`). After a fix the check fails: turn it into a normal `expect`. 15 tests carry such a check (16 checks).

Owner: A1 = Agent 1 (admin and core), CX = Codex (worker).

## High

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 1 | **Second booking.** The server makes the booking, the answer is lost, the app is restarted and the customer books again: two bookings. | `lib/features/booking/presentation/booking_summary_screen.dart:248` (key lives in screen state, `:75`) | A1 | Keep the key and the basket on the phone until the server answers; reuse it, or show the booking already made. | `F customer books / app killed…` |
| 2 | **Failed load reads as "nothing".** Offline or 500 shows "No Payouts" (workers look paid up), "No Payments", "No Bookings Found". No Retry. | `lib/features/admin/data/admin_repository.dart:751`, `:722`, `:635` (errors become `[]`) | A1 | Let the error reach the screen; show the load-failed view with Retry (the cash screen already does). | `L admin payouts/payments/bookings / …` |

## Medium

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 3 | **Refund invisible.** After an admin refunds a finished booking the customer sees "Paid Online" and no refund. | `lib/features/booking/presentation/active_booking_tracking_screen.dart:1246` (refund shown only when cancelled) | A1 | Show the refund amount and status whenever the booking has one. | `J5` |
| 4 | **Private-looking note goes to the customer.** The Resolve dialog's "Resolution notes" are what the customer reads, but the same text is headed "Internal Notes". | `lib/features/admin/presentation/admin_support_inbox_view.dart:229`, `:554` | A1 | Label the box "Reply to customer (they will see this)". | `J6` |
| 5 | **Second admin overwrites the reply.** Resolving an already resolved ticket replaces the first answer, with no warning. | `backend/src/controllers/support-safety.controller.ts:244` (no status check) | A1 | Refuse with 409 when already resolved; the app then reloads the ticket. | `A two admins answer the same ticket` |
| 6 | **Admin ticket list overflows** with a real 36-character ticket id. | `lib/features/admin/presentation/admin_support_inbox_view.dart:397` (PR #153 edits this file but not this line) | A1 | Short id, or `Expanded` with ellipsis. | `J6` |

## Low

| # | Break | Where | Owner | Fix | Test |
|---|---|---|---|---|---|
| 7 | Restart after a lost answer opens a second support ticket. | `lib/features/profile/presentation/report_problem_sheet.dart:33` | A1 | Keep the key until the server answers. | `F customer raises a ticket / app killed…` |
| 8 | Push for a job now given to someone else says "Check your internet". | `lib/features/worker/presentation/worker_task_details_screen.dart:71` | CX | For 403/404 say the job is no longer yours and reload the list. | `P worker taps a push…` |
| 9 | A failed ticket **list** read says "It may still have gone through", and offline it shows the client error "Failed host lookup". | `lib/features/admin/presentation/admin_support_inbox_view.dart:105` | A1 | Use the read wording; never print the client's message. | `L admin ticket error wording / …` |
| 10 | The worker sees "Paid" but not the UTR, so cannot match it in the bank (the server sends `providerReference`). | `lib/features/worker/presentation/worker_earnings_payout_screen.dart:86` | CX (PR #149 edits this file) | Show the UTR on a paid payout. | `J1` |

## Seen in code, not proven by a test

- Payout retry key is held in memory only (`lib/features/worker/data/worker_repository.dart:1417`): after a restart a repeated **part** withdrawal can create a second request. CX.
- The cash settle dialog can be closed while saving; a failure after that calls `setState` on a closed dialog (`lib/features/admin/presentation/admin_cash_collection_view.dart`). A1.
- Resolve ticket with too short a note or reason: the button does nothing and says nothing (`admin_support_inbox_view.dart:229`). A1.

## Held up under every failure

Accept, set off, cash record, cash settlement, payout request, UTR payment, cancel, reschedule, decline, assign, refund: offline, 500, lost answer, expired token, restart and double tap never made a second payout, refund, settlement or cancellation, never showed success on a failure and showed no raw server text. Two admins on a payout, settlement, refund or assignment: the second is refused.
