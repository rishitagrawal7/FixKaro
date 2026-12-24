# Backend authorization audit

2026-12-24, `origin/main` 50def94. Static reading: no backend test, server or database was run, so "today" results are predicted from code. Owner for every item: **Agent 2**. Paths are under `backend/src/`. BCC = `controllers/bookings-command-center.controller.ts`, MH = `controllers/money-hub.controller.ts`, ADM = `controllers/admin.controller.ts`, AR = `routes/admin.routes.ts`, WC = `controllers/worker.controller.ts`, BC = `controllers/booking.controller.ts`.

**1 P0, 12 P1.** Nothing here is fixed on `main`; the branch that carries a fix is named.

## The matrix

[AUTHZ_MATRIX.csv](AUTHZ_MATRIX.csv): 1,035 route registrations, extracted from the source by parser.

- `roles` is computed from the code's own role presets, route guards and the admin path hook. It does not include extra checks inside a handler, or per-account custom permissions.
- `ownership`, `validation`, `idempotency`, `rateLimit`, `audit`, `touches` are **pattern signals, not proof**. "NONE SEEN" or "no compare seen" means read the handler. The findings below were read by hand.
- `audit = yes` only means a write is attempted; several writes fail silently (P2-7).
- The open backend branches add no new route. `handler_changed_on_branch` shows which of them change a route's handler.

Counts: 54 routes need no sign-in (auth, public config, catalog, health, webhooks, dev routes off in production).

## P0

### M1. Staff can force a finished paid job open and refund it in full
- **Where:** BCC:861 (force), :722 (cancel), :1167 (bulk). **Who:** STAFF, OPS, ADMIN; none of them needs a payments permission.
- **Disproof tried:** the hook only asks for `bookings:create`, which STAFF gets through `bookings:manage`; force has no money check and no transition check; cancel's "completed" check reads the forced status.
- **Limits:** needs a staff account and a captured online payment. On a cash-only pilot it still corrupts job state and earnings.
- **Test that fails today:** COMPLETED booking with CAPTURED payment, STAFF token. `POST /api/v1/admin/bookings-center/:id/force-status {"targetStatus":"ASSIGNED","reason":"abc"}` then `POST .../cancel {"reason":"xx"}`. Expected 409, no refund. Today 200, 200, refund sent.

## P1: money first

| ID | Problem and place | Who | Disproof result | Test that fails today (expected → today) | Branch |
|---|---|---|---|---|---|
| M2 | Payout status has no state guard; a PAID payout can be set FAILED and requested again (ADM:2548-2620) | FINANCE, ADMIN | only live batch items are protected; no database constraint | PATCH `/api/v1/admin/payouts/:id/status {"status":"FAILED","reason":"x"}` on PAID: 409 → 200, balance returns | none |
| M4 | "Verify with Gateway" asks no gateway; mark-paid/failed work from any state (MH:1314-1413, AR override MARK_PAID) | FINANCE, ADMIN | only UPI bookings refused; no second person | verify-gateway on a FAILED payment: 409 → CAPTURED | `contracts-1` (verify only) |
| M5 | Founder limit checks one refund at a time (ADM:2341); Money Hub approve has none (MH:428) | FINANCE, ADMIN | cap stops at payment total, not at the limit | limit L, payment 2L, refund L twice as ADMIN: second 202 → 200 | `journey-1` (Money Hub only) |
| M6 | Live prices changed without price approval (`controllers/catalog-pricing.controller.ts:271`; ADM:1307) | CONTENT, ADMIN | hook maps catalog to `services`, which CONTENT may edit | PATCH `/api/v1/admin/catalog/services/:id {"basePricePaise":100}` as CONTENT: 403 → 200 | none |
| M8 | Hand-made payout batch takes amount and bank from the request and never reduces the balance (MH:575-645) | two FINANCE/ADMIN | second approver exists; no balance check, no payout row | batch equal to balance, mark paid: available 0 → unchanged | none |
| M3 | Bulk ASSIGN moves a completed job, and its earning, to another worker (BCC:1194-1198; AR REASSIGN_WORKER) | STAFF, OPS, ADMIN | balance follows current worker; payout still needs a second step | bulk ASSIGN a COMPLETED job to W2: refused → W2 credited | `fix-v2` guards single reassign only |
| M7 | Approved over-limit customer credit is paid to the worker (AR:1604-1615) | normal use | founder approval does not change the routing | approve CUSTOMER_CREDIT: wallet up → worker balance up | `contracts-1` |
| O1 | Worker closes the customer's dispute and lifts own payout hold (WC:6305-6339) | the worker | dispute tickets carry the worker's id; only that id is checked | customer disputes, worker POSTs `/api/v1/worker/sos/<ticketId>/resolve`: 404 → 200 RESOLVED | none |
| E1 | Founder-only hook reads the raw URL; `%66eature-flags` reaches the route as "unknown module", which ADMIN may use | non-founder ADMIN | router decoding confirmed with a small Fastify probe; `controls` and governance roles have their own founder check, but emergency flags (ADM:3514) and `PATCH /admin/settings` (AR:938) only ask for ADMIN | PATCH `/api/v1/admin/%66eature-flags/<emergency key> {"enabled":false}` as role-limited ADMIN: 403 → 200 | none |
| O2 | Arrival reply tells any worker the distance before checking assignment, so three tries locate the home (WC:5982-6051) | any worker with a booking id | no limiter; job details hide the house from the same worker | unassigned worker POSTs far point to `/jobs/:id/arrive`: 403 → 422 with `distanceMeters` | none |
| O3 | Customer reads every worker ticket on the booking, including SOS with GPS (BC:2556-2568) | the customer | no category or creator filter | worker raises SOS; customer GETs `/api/v1/bookings/:id/disputes`: not listed → listed | none |
| O4 | Repeating onboarding adds skills to a VERIFIED worker without review (WC:556-576) | verified worker | dispatch reads the same list; no later approval | verified plumber posts electrical to `/worker/onboarding`: PENDING → stays VERIFIED | none |

## P2

1. OPS credits any wallet amount, self-approved (`controllers/customers-360.controller.ts:306`); no spend path found on `main`.
2. Earning adjustment can name the wrong worker (ADM:5215-5240). Fixed on `contracts-1`.
3. Approval says executed when nothing was written (AR:1620-1631).
4. Two parallel cash-settlement voids write two ledger debits (`cash-collection.controller.ts`, void handler).
5. No second factor on money or destructive admin actions; login 2-step exists but `admin_totp_required` is off by default (ADM:3375). Founder step: enrol, then turn it on.
6. An ADMIN with no role rows counts as founder, and one founder phone number is hard-coded as founder (`utils/rbac.helper.ts:330-380`).
7. Audit rows silently lost where `reason` is passed to `AuditLog` (BCC:1034, :1090, :1521; catalog price change :321).
8. Full phone numbers in logs (`controllers/auth.controller.ts:295`, WC:226).
9. CORS allows any localhost origin in production (`app.ts:185-214`). Fixed on `backend-admin-s0`. The listed headers also block admin web (see `GATES_ON_MAIN.md`).
10. A replaced worker can still add proof, expenses and checklist items (WC:3563-3599). `fix-v2` replaces this check.
11. Dispute and rating access follows the audit actor, not the assigned worker (BC:2537-2610, WC:4033-4042). `fix-v2` covers the rating only.
12. Workers get the raw audit timeline, the street before accepting, and the full address and chat after the job ends (WC:1787-1838, :1033, :2204).
13. Availability check reveals other people's booking references (BC:1347-1398); no-show reply returns the new worker's internal record (BC:1735).
14. Server SOS reports SMS and WhatsApp delivered when nothing is sent (`services/sos-alert.service.ts:14-24`); no app screen on `main` calls it.

## Checked and found safe on `main`

Razorpay and YouPI webhooks (signature, replay, amount); `/payments/verify` ownership; order amounts computed by the server; one pending refund per payment; Money Hub self-approval blocked; payout batch self-approval and double batching; cash confirm and settle locks; STAFF/OPS refused on mark-paid and price approval in bookings-center; platform controls founder-only; OTP limits and single use; QR and Truecaller sign-in; refresh token reuse detection; address, booking, support and payout-method ownership; upload owner and type checks; dev routes and mock tokens off unless `NODE_ENV` is not production (default is production).

Not audited in depth: most read-only admin screens, the rate-limit and account-erasure internals.

## Fix prompts for Agent 2, in order

Common to all: add the failing test first, run it, keep the change small, no schema change without founder approval.

1. **M1, M3.** In BCC force-status and bulk FORCE_STATUS, refuse any change out of COMPLETED, CANCELLED or DISPUTED and refuse COMPLETED as a target; use `transitionBookingStatus` with a conditional update. Apply `refundNeedsFounder` in both cancel routes and bulk CANCEL. Send bulk ASSIGN and override REASSIGN_WORKER through fix-v2's locked reassign.
2. **M2, M8.** Give `adminUpdatePayoutStatusHandler` the rules of `updateWorkerPayoutStatusHandler`: final states stay final, conditional `updateMany`, UTR required for PAID. Remove `items` from manual batches, or check balance and verified method under the worker lock and create the linked payout row. Note `tests/item1_pilot_critical_mutations_smoke.test.ts` expects the old FAILED to PAID path.
3. **M4, M5, M7.** Merge the verify-gateway and credit fixes from `contracts-1` and the limit fix from `journey-1` (they conflict in money-hub and admin routes). Make mark-paid, mark-failed and override actions conditional on CREATED/AUTHORIZED. Call `refundNeedsFounder` with the amount already refunded.
4. **M6.** Require `pricing:edit` for any price field on catalog, add-on, area-price, import and scheduled-price routes, and the same approval as `updateServicePriceHandler`.
5. **E1.** In the admin hook use `request.routeOptions.url` instead of `request.url` (also the module-flag guard in `app.ts:262-290`), deny unknown modules for non-founders, and give emergency flags and settings their own founder check.
6. **O1, O3.** Let SOS resolve only tickets with a `WORKER_TRIGGERED_SOS` audit row by the caller. Show customers only tickets listed in `CUSTOMER_OPENED_DISPUTE` rows, with a field whitelist.
7. **O2, O4.** Move the assignment and status check above the distance reply. Changing skills in onboarding sets PENDING.
