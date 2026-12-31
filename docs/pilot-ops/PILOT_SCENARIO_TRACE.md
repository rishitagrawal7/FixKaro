# Pilot scenario trace (cash on service)

2026-12-30, `origin/main` **3fa214b**. Static read of app call -> route -> controller -> database write. Nothing run on a device. SMS, FCM, Firebase Storage and production settings are unverified. Customer web is closed; online payment is off.

**9 WORKS, 1 BREAKS.** "WORKS" means the code path is complete, not that it was tested.

`B` = `backend/src`, `W` = `lib/features/worker`.

| # | Scenario | Result | App | Backend |
|---|---|---|---|---|
| 1 | Book (cash) | WORKS | `lib/features/cart/presentation/review_order_screen.dart:173`; `lib/features/booking/data/booking_repository.dart:564` | `B/routes/booking.routes.ts:37`; `B/controllers/booking.controller.ts:279, 558, 659` |
| 2 | Accept | WORKS | `W/data/worker_repository.dart:896` | `B/routes/worker.routes.ts:219`; `B/controllers/worker.controller.ts:1064` |
| 3 | Start with PIN/OTP | WORKS | `W/data/worker_repository.dart:1031, 1070`; `lib/features/booking/presentation/active_booking_tracking_screen.dart:129-131` | `worker.controller.ts:1444`, check `:1582-1620`; issued `booking.controller.ts:723, 1101` |
| 4 | Complete | WORKS, needs Firebase Storage | `W/presentation/worker_task_details_screen.dart:2343` (photo required); `worker_repository.dart:1132` | `B/services/worker-balance.service.ts:76-99`; `B/services/file-storage.service.ts:49-52` throws if Storage is unset |
| 5 | Cash collected | WORKS | `worker_task_details_screen.dart:1658, 1716`; `W/data/worker_api_client.dart:306` | `worker.routes.ts:405`; `worker.controller.ts:8950`; `B/controllers/cash-collection.controller.ts` (`confirmCashCollection`) |
| 6 | Payout with UTR | WORKS when a balance exists | `worker_repository.dart:1421`; `lib/features/admin/presentation/admin_payments_payouts_view.dart:153-184` | `worker.routes.ts:193`; `B/controllers/admin.controller.ts:2595`; `B/services/payout-status.service.ts:17-29`; balance `worker-balance.service.ts:189-207` |
| 7 | Cancel | WORKS | `booking_repository.dart:1061-1067` | `booking.controller.ts:1765-1880` |
| 8 | Refund (cash) | WORKS | `lib/features/admin/presentation/admin_cash_refunds_dialog.dart:76, 127` | `B/controllers/pilot-ops.controller.ts:359-361` |
| 9 | Dispute | **BREAKS** at the office reply | `booking_repository.dart:1159-1169`; `admin_disputes_incidents_view.dart:208, 583, 597` | filing works (`booking.controller.ts:2392`); note posts to `admin.controller.ts:4794-4811`, which only knows demo disputes: 404 |
| 10 | Worker no-show | WORKS | `lib/features/booking/presentation/booking_tracking_sheet.dart:793, 852`; `booking_repository.dart:1097-1100` | `booking.controller.ts:1678`; `B/services/worker-dispatch.service.ts:424` |

## What to know

- **9, dispute:** admin sees "Not saved: the server did not store the note" (backend, BACKEND_QUEUE Q04). The customer gets no written reply (backend route, then app). The "Issue Refund" button only marks the ticket resolved and sends no money (app). The resolution summary goes only to the audit log (backend). **Workaround:** phone the customer and record it outside the app.
- **6, payout:** the balance is earnings minus cash the worker still holds. On cash-only jobs that is normally ₹0, so there is nothing to pay out: collect commission instead. Payouts matter for compensation and online money.
- **8, refund:** online refunds were not traced.

## Older detailed list

The 24 Dec findings list is in [PILOT_SCENARIO_TRACE.csv](PILOT_SCENARIO_TRACE.csv) (read at `ae398c6`). It was **not** re-checked row by row and many rows are since fixed; use BACKEND_QUEUE.md for backend work.
