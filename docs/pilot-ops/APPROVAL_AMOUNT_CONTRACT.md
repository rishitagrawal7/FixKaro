# Approval inbox: amount contract (Flutter ↔ backend)

Owner: backend = Agent 2. App side: PR #75 (`flutter-tests-1`), `approvalAmountProblem()` in
`lib/features/admin/presentation/admin_approval_engine_view.dart`.

## Status today (safe-fail)
Approve is **disabled** for refund/payout/price approvals until the backend sends the paise amount.
Reject still works. The app never sends an approve call for a blocked row.

Cause: `GET /api/v1/admin/approvals/requests` (`backend/src/routes/admin.routes.ts` ~1383-1393) sends
only `amountRupees: c.amountRupees || 0`. Real money approvals store paise in `conditionJson`, so every
row arrives as `amountRupees: 0` → blocked.

## Row shape the app reads (each item of `data[]`)
```json
{ "id": "APR-REF-…", "entityType": "PAYMENT_REFUND", "actionType": "EXCEPTIONAL_REFUND",
  "status": "PENDING_APPROVAL", "amountRupees": 0, "amountPaise": 250000 }
{ "id": "…", "entityType": "SERVICE_PRICE_CHANGE", "status": "PENDING_APPROVAL",
  "amountRupees": 0, "diffPaise": -5000 }
```
A real row carries one paise field: `amountPaise` (refund / payout adjustment), `differencePaise`
(ADJUST_PRICE, already positive) or `diffPaise` (SERVICE_PRICE_CHANGE, may be negative; the app uses its absolute value).
- Money row = `entityType` + `actionType` (upper-cased) contains `REFUND`, `PAYOUT`, `PRICE`,
  `COMPENSATION`, `WALLET` or `CREDIT`. Other rows are never blocked.
- Paise field, first one present wins: `amountPaise` → `differencePaise` (absolute) → `diffPaise` (absolute).
  Numbers or numeric strings. Integer paise.
- `amountRupees: 0` next to a paise field is ignored (mapper default).
- Blocked as **missing**: no paise field (rupees alone is not enough: the server acts on paise, `amountPaise` for refund/payout; ADJUST_PRICE uses `newTotalPaise`), or zero, negative, or not a number.
- Blocked as **mismatch**: `amountRupees` (non-zero) × 100 ≠ paise.

## Backend fix needed (Agent 2)
In the list mapper, copy from `conditionJson` (flat, top level, as written today):
- `amountPaise` (entityType `PAYMENT_REFUND`: refund-approval.service.ts, admin.controller.ts ~2352; `PAYOUT_ADJUSTMENT`: admin.controller.ts ~4946)
- `differencePaise` (ADJUST_PRICE)
- `diffPaise` (SERVICE_PRICE_CHANGE)

Send them unchanged (number). Either drop `amountRupees` or send `amountPaise / 100` exactly.
No schema change needed.

Also for Agent 2:
- `SERVICE_BULK_PRICE_CHANGE` has no money field (only percent/count), so it stays blocked by the PRICE match
  even after the fix. Send a paise figure for it, or tell the app to exclude it on purpose.
- The approval process handler (admin.routes.ts ~1500-1620) has no `SERVICE_PRICE_CHANGE` branch. Once `diffPaise`
  unblocks those rows, Approve may only change the status without applying the price: check this before sending `diffPaise`.
- The list defaults a missing `actionType` to `EXCEPTIONAL_REFUND`, so a non-money row stored without one
  is treated as money and blocked (safe-fail).

The card shows the amount the guard checked: `amountRupees` if non-zero, else paise / 100.
