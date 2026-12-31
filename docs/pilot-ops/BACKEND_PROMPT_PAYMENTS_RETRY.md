# Backend agent prompt: payments/retry ignores the payment flags

Paste everything below the line.

---

Branch `backend-payments-retry-gate` from `origin/main`, one PR. `go_nogo.ps1` looks for this exact branch name in the
merge commit, so do not rename it. Backend only; no schema change, no migration.

**Bug.** `POST /api/v1/payments/retry` (`backend/src/routes/payment.routes.ts:46-50`, `retryPaymentOrderHandler`,
`backend/src/controllers/payment.controller.ts:553-630`) calls `gateway.createOrder` without checking
`emergency_disable_payments` or `online_payments_enabled`. A cash-only pilot has `online_payments_enabled` OFF, so a
customer can still get a live gateway order.

**Fix.** The retry route, and every other route that creates or hands out a gateway order, must refuse when
`emergency_disable_payments` is ON or `online_payments_enabled` is OFF. Use the same check as
`payment.controller.ts:214` and `youpi.controller.ts:150`: `checkOperationalGate(prisma, 'PAYMENTS')`, answering 503
`PAYMENTS_SUSPENDED` in the same error shape.
- Put it before the idempotency replay and before the "active payment already exists" return, so an old order id is not
  handed out either. Check where line 214 sits relative to these in `createRazorpayOrderHandler` and fix that too if needed.
- Search for every `createOrder(` caller (and any other gateway order path) and list each in the PR with gated yes/no.
- Do NOT gate `verify` or the webhook: money already paid must still be recorded. Cash booking, job completion and
  payout are unaffected.

**Tests (must fail before the fix and pass after; show both runs in the PR).** For the retry route and each other gated
route: (a) `emergency_disable_payments` ON, (b) `online_payments_enabled` OFF: 503 `PAYMENTS_SUSPENDED`, `createOrder`
not called, no Payment row written; (c) both allow: still 200 (control); (d) a replayed idempotency key and an existing
CREATED payment are refused while off.

Payment change: run the relevant tests and one QA review. Confirm `DATABASE_URL` is local without printing it.
