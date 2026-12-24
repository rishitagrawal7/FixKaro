# Review: backend-contracts-1 @ `b4232c2`

Base `aafcf7c`, 2026-12-24. Read-only: **no tests run, CI not run**. "Fails without the fix" is judged by reading the code.

## Verdict: FIX FIRST

The branch's own changes hold up. The founder refund limit can still be passed by splitting a refund. That hole is also on main; the branch does not close it.

No schema change. gitleaks on `origin/main..b4232c2`: no leaks.

## Must fix

**F1 (money): split refunds pass the founder limit.**
- `backend/src/controllers/admin.controller.ts:2343` compares only this request with `refundApprovalLimitPaise`. `alreadyRefunded` is computed at `:2320` and not used in that check.
- `admin.controller.ts:4956` (financial adjustment refund) does the same.
- Effect: a non-founder admin refunds up to the limit again and again, up to the whole payment, with no founder approval.
- The customer path already does it right: `refundNeedsFounder(..., totalReservedRefundedPaise)`.
- Fix: use `refundNeedsFounder` with the reserved + processed total in both places (inside the payment lock, or two parallel requests still slip through). Add a test: two under-limit refunds that together exceed the limit.

## Checked and holding

| Item | Result |
|---|---|
| Verify with Gateway | Fail-closed: no answer 502, not paid 409, amount differs 409; only a captured INR payment on that order marks it paid (`money-hub.controller.ts:1411-1457`). One ledger row even if the webhook also runs |
| `amountPaise` / `differencePaise` / `diffPaise` | Sent as the contract asks, `amountRupees: 0` beside them |
| Manual request (`POST approvals/requests`) | Client cannot inject paise fields; approving a ₹0 one moves no money |
| Approve twice | Status is claimed with one conditional update; money runs once |
| Price approvals | Founder only; stale price is refused, bulk is all-or-nothing |
| Booking price change + UPI money owed back | One transaction |
| Customer credit | Goes to the wallet, same records as the direct path |
| Payout | Only the worker still on the booking is credited |

## Tests

By reading, each new test would fail on main. Not covered:
- F1 (cumulative limit).
- The real Razorpay lookup (`razorpay.service.ts`, `findCapturedPayment`): every test replaces the gateway.
- The ₹0 manual request.

## Should fix (not blockers)

1. `admin.routes.ts:4751`: booking override `MARK_PAID` still marks a gateway payment CAPTURED without asking the gateway. It has no gateway payment ID, so a later refund is advised as a bank transfer for money that may never have arrived. Same on main; it goes around the new Verify rule.
2. `admin.routes.ts:249` and `:1695`: bulk price requests made before this branch now show an amount, but Approve always ends `APPROVED_PENDING` ("price has changed"). Reject them and request again.
3. A second, **different** partial refund while one waits returns the first approval's ID; the new amount is not recorded. The check and the insert are also not atomic.
4. Verify with Gateway on a cancelled booking records the money but the reply does not say "refund required" (audit log only).
5. `admin.routes.ts:1406-1445`: the manual request still swallows a database error and answers 201.
