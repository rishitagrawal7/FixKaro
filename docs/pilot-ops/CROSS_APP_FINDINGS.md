# Cross-app findings (31 Dec 2026)

Source: `test/cross_app_journeys_test.dart` (customer, worker and admin screens on one fake server).
"KNOWN BUG" checks pass **only while the bug exists** (`knownBug`). After a fix the check fails: turn it into a normal `expect`. 9 tests carry one now.

Owner: A1 = Agent 1 (admin and core), CX = Codex (worker).

## Status

| # | Sev | Break | Status | Where / note | Test |
|---|---|---|---|---|---|
| 1 | High | Lost answer, app restarted, customer books again: two bookings | **FIXED by #146** (not merged) | `booking_summary_screen.dart`: asks before creating a different booking | `F customer books / screen thrown away…` |
| 2 | High | A refund over the approval limit said "processed" though nothing moved | **FIXED here** | `admin_repository.dart` `initiateRefund`: "processed" only on `PROCESSED` | `J5b` |
| 3a | High | Payouts or payments that fail to load read "No Payouts" / "No Payments" | **FIXED by #141-follow-up** (#164, not merged) | `admin_repository.dart` rethrows | `L admin payouts/payments / …` |
| 3b | High | Bookings list that fails to load read "No Bookings Found" | **FIXED here** | `admin_repository.dart` `fetchBookings` | `L admin bookings / …` |
| 4 | Medium | Refund on a finished booking is invisible to the customer | OPEN | `active_booking_tracking_screen.dart:1246` (shown only when cancelled). Left: the file is being changed on `claude-perf-data` and #122. A1 | `J5` |
| 5 | Medium | Reply the customer reads was headed "Internal Notes" | **FIXED here** | `admin_support_inbox_view.dart` (office-logged tickets still say internal) | `J6`, `J6b` |
| 6 | Medium | A second admin silently replaces the first ticket reply | **OPEN-backend** | B1 below | `A two admins answer the same ticket` |
| 7 | Medium | Admin ticket list overflowed with a real ticket id | **FIXED here** | `admin_support_inbox_view.dart` | `J6` |
| 8 | Low | Restart after a lost answer opens a second support ticket | OPEN | `report_problem_sheet.dart:32` (key lives in the sheet; not a one-liner). A1 | `F customer raises a ticket / screen thrown away…` |
| 9 | Low | Push for a job now someone else's says "Check your internet" (403) | OPEN | `worker_task_details_screen.dart:71`, also changed on `claude-perf-data`. CX | `P worker taps a push…` |
| 10 | Low | A failed ticket list read said "It may still have gone through" | **FIXED here** | `admin_support_inbox_view.dart` | `L admin ticket error wording` |
| 11 | Low | Worker saw "Paid" but no UTR | **FIXED here** | `worker_earnings_payout_screen.dart` | `J1` |
| 12 | Low | Resolve with too short a note or reason does nothing and says nothing | OPEN | `admin_support_inbox_view.dart`, Resolve dialog. A1 | none |
| 13 | Low | Cash settle dialog closed while saving: a late failure calls `setState` on it | OPEN | `admin_cash_collection_view.dart`, `_showSettleDialog`. A1 | none |

## Real restart (the tests cannot kill a process)

- **OPEN-device-only:** retry keys for payouts (`worker_repository.dart:1401`) and worker cash (`:443`) live in memory. See `REAL_PHONE_DEVICE_ONLY.md`.
- The server effect of a lost key is B2 and B3 below.

## Backend (not changed)

| ID | What can happen | Where | Contract wanted |
|---|---|---|---|
| B1 | Second resolve overwrites the reply the customer may have read | `backend/src/controllers/support-safety.controller.ts:266` | `POST /api/v1/admin/support-safety/tickets/:id/resolve` on a `RESOLVED` ticket: `409 TICKET_ALREADY_RESOLVED`, nothing changed |
| B2 | Part payout repeated after a restart makes a second request (a new key; same amount is blocked for 5 s only) | `backend/src/controllers/worker.controller.ts:3361`, `:3391` | `POST /api/v1/worker/payouts/request` while the same amount is `REQUESTED`/`PROCESSING`: `409 PAYOUT_ALREADY_PENDING` with that payout's id, unless `confirmSecond: true` [[DECIDE]] |
| B3 | Part cash settlement repeated after a restart is recorded twice (a new key per dialog) | `backend/src/controllers/cash-collection.controller.ts:248` | `POST /api/v1/admin/cash-collection/settle` with the same worker, amount and method as one in the last N minutes: `409 POSSIBLE_DUPLICATE_SETTLEMENT`, unless `confirmSecond: true`. N [[DECIDE]] |

Prompt for the backend agent:

```
FixKaro backend only (backend/). Branch from latest main, one PR, tests that fail first. No schema change or migration without approval.
1. support-safety.controller.ts ~266: resolving a ticket already RESOLVED returns 409 TICKET_ALREADY_RESOLVED and changes nothing (make the update conditional on status, so two admins cannot both win).
2. worker.controller.ts ~3391, payouts/request: ask the founder first. Proposal: if the same amountPaise is already REQUESTED or PROCESSING, return 409 PAYOUT_ALREADY_PENDING with its id unless confirmSecond is true. Keep the idempotency key behaviour.
3. cash-collection.controller.ts ~248, settle: ask the founder for the window N first. Same worker, amountPaise and method within N minutes under a new key returns 409 POSSIBLE_DUPLICATE_SETTLEMENT unless confirmSecond is true. Check inside the existing lock.
Return the error envelope used elsewhere. Do not touch Flutter; report the new codes so the apps can handle them.
```

## What held

Accept, set off, cash record, cash settlement, payout request, UTR payment, cancel, reschedule, decline, assign and a refund under the approval limit, each with: no network, server 500, lost answer, expired token, the screen reopened and a double tap. The fake server ended with the step done once; no success was shown for no network, 500 or a lost answer; no raw server text appeared.

Limits: full amounts only; "reopened" is not a killed process; no network is tested as a phone reports it, not the web. A second admin is refused on a paid payout, an over-settlement, an over-refund and a booking given to another worker.

## After #146 and #164 merge

`git apply docs/pilot-ops/cross_app_after_146_164.patch`, commit, delete the patch. It turns 5 `knownBug` tests into normal tests.
