# Review: backend-journey-1, the parts not reviewed before

- Head: `7449c81` (`origin/backend-journey-1`, unchanged since the partial review). Base: `origin/main` @ `aafcf7c`.
- Read-only. **No backend test was run** (shared test DB). "Test would fail without the fix" below is from reading the test, not from a run.
- Line numbers are from the branch head, under `backend/`.

## Verdict: FIX FIRST

The branch's own money diff is a real improvement and adds no new problem I found. FIX FIRST is for the list asked: several items are bypassable or absent. Those are **already on main**, so merging this branch makes nothing worse.

Only two of the asked items are in this diff (Money Hub founder limit; approval "executed" only on a real write). The rest were checked in the branch tree as it stands.

## Fix first

| # | Where | Problem |
|---|---|---|
| 1 | `src/routes/admin.routes.ts:1521-1522` | **Founder refund limit bypass.** The inbox compares only the request's own `amountPaise` with the limit. `payment.controller.ts:734` counts what was already refunded and routes a small over-total refund to the inbox, where a second non-founder admin can approve it. `executeApprovedRefund` checks no limit. Use `refundNeedsFounder(..., alreadyRefunded)` here. |
| 2 | `src/controllers/admin.controller.ts:2341` | `POST /api/v1/admin/payments/:paymentId/refund` checks the limit per request. Repeated under-limit refunds on one payment never reach the founder. Same shape at `:4934-4938` (financial adjustments). |
| 3 | `src/controllers/booking.controller.ts:1788-1800`, `:1830-1840` | **Cancel-after-arrival guard is dead code.** `BookingStatus` has no `WORKER_ARRIVED`; arrival only writes an audit row (`worker.controller.ts:6088`) and the status stays `ASSIGNED` or `WORKER_EN_ROUTE`. A customer can cancel with the worker at the door: fee kept if EN_ROUTE, **full refund and no fee if ASSIGNED**. Reschedule (`:1445`) has the same gap for ASSIGNED. Use `findArrival`, as the no-show path does. The app hides the button (client only). |
| 4 | `tests/master-25-issues.test.ts:97` | The test for that guard mocks a booking with `status: 'WORKER_ARRIVED'`, which the database cannot hold, so it passes while the guard does nothing. |
| 5 | `src/controllers/booking.controller.ts` (cancel, reschedule), `src/routes/admin.routes.ts:4580-4596` | **Worker is not notified** of a customer cancel, admin cancel, override cancel or reschedule; on reassign the old worker is not told. Worker pushes exist only for assign and dispatch. The worker app finds out only by polling. No test. |
| 6 | `src/controllers/auth.controller.ts:295`, `src/controllers/worker.controller.ts:226` | **Full phone number in info logs** on every OTP request. The redact list covers `body.phone`, not a top-level `phone`. No test. |
| 7 | no server code | **No 18+ check on the server.** The 18+ declaration is in the Flutter sign-up only; worker `dateOfBirth` is stored with no age test. |
| 8 | no server code | **No consent withdrawal** endpoint for customers or workers. `TERMS_CONSENT` is only recorded; account deletion is the only way out. |

## Also found (fix soon)

- `src/routes/admin.routes.ts:1627-1645`: an approved price cut after a UPI payment does not record the money owed (`oweUpiAfterOverride` runs only on the direct override). `backend-contracts-1` adds it.
- `src/routes/admin.routes.ts:1510`: the price limit uses the `oldTotalPaise` saved when the request was made, not today's total.
- `src/routes/admin.routes.ts:4609`: the override price limit is per change, so several small changes pass it.
- `src/routes/admin.routes.ts:4620-4657`: if saving the price approval fails, the error is swallowed and the reply still says "routed for approval".
- `src/routes/admin.routes.ts:1650-1652`: if the downgrade to `APPROVED_PENDING` fails it is swallowed; the row stays `APPROVED` (the reply correctly says not executed).
- `src/routes/admin.routes.ts:4595`: override reassign takes any `workerId` and keeps the old arrival codes.
- `src/controllers/money-hub.controller.ts:1479`: a worker bonus or penalty of any size is `APPROVED` by one admin. `payoutBatchApprovalLimitPaise` is saved but never enforced.
- `src/services/idempotency.service.ts:27`: the key is scoped to caller + route **pattern**, not the booking. The same key on a second booking returns the first one's saved answer and does nothing. Add the params to the scope.

## What holds up (in this diff)

| Change | Tried | Result | Test without the fix |
|---|---|---|---|
| Money Hub approve counts earlier refunds (`money-hub.controller.ts:457-463`) | split, two approvals at once | Holds: payment row lock, `PENDING` counted | `security1_real_db.test.ts:563` expects 403; old code gives 200 |
| Retry honours the limit (`:539-545`) | retry after another refund used the limit | Holds; founder-approved refunds may be retried by anyone | `:590`, same |
| Adjustment and price approval: `executed` only after the write (`admin.routes.ts:1605-1645`) | forced DB failure | Holds: `APPROVED_PENDING`, `executed: false` | `:616` uses DB triggers; old code says executed |
| Idempotency by caller (already on main) | second customer reuses a key | Holds | `:147`, `:167` |

Payout batch approval is unchanged by this branch: one transaction, maker-checker, success only after commit.
