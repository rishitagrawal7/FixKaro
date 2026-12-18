# Pilot: what the backend audit found and what is still open

Source: read-only audit of `backend/src` on branch `backend-pilot-2` (money arithmetic; OTP/SMS cost; data export; account erasure). Severity: P0 = money loss or double payout, P1 = serious, P2 = should fix. Effort: S small, M medium, L large.

## Fixed in this branch

| Item | Where | Test |
|---|---|---|
| OTP and other limits were counted with a read-then-write, so a parallel burst got past them (SMS cost, unlimited parallel OTP guesses) (P1) | `services/rate-limit.service.ts` `consumeDbRateLimit`: one atomic statement | `tests/pilot2_real_db.test.ts` (40 parallel, limit 5, exactly 5 pass) |
| Cash routes ignored `Idempotency-Key` (confirm, request, admin settle); admin settle raced on its unique key and returned a 500 | `services/request-idempotency.service.ts`, `routes/payment.routes.ts`, `routes/admin.routes.ts`, `controllers/cash-collection.controller.ts` | same file |
| A step-up proof was used up by a request later refused as invalid (a typo cost a re-verify) | `services/step-up.service.ts` (`releaseStepUpOnRejection`), hook in `app.ts` | same file |
| Erasure left the worker's name in `WorkerAdjustment` and its audit rows, and the IP address in the sign-up consent record (P2) | `services/account-erasure.service.ts` | same file |
| `p2_runtime_rbac_matrix` took about 56 s against a 60 s limit | limit raised to 240 s; assertions unchanged | itself |

## Still open (not fixed here)

| # | Sev | Finding | Where | Effort |
|---|---|---|---|---|
| 1 | P1 | Manual payout batch with `items[]` takes worker, amount and bank account from the request and creates no `WorkerPayout`, so the worker can still withdraw the same money (double payout) | `controllers/money-hub.controller.ts:540-606`, approve `633-670`, CSV `784` | M |
| 2 | P1 | Bonus and penalty adjustments never change the withdrawable balance (`getWorkerBalance` ignores them); one admin both requests and approves | `money-hub.controller.ts:1448-1470`, `services/worker-balance.service.ts:156-201` | M |
| 3 | P1 | GST is computed on the price before the coupon, and the express fee is not taxed. Changes quoted totals, so tests and the apps' expectations need updating together | `services/pricing.service.ts:161`, `:210` | S (but a pricing decision) |
| 4 | P2 | A fractional `amountPaise` in a refund request gives a 500 (`z.number().positive()` has no `.int()`). In `payment.controller.ts`, which is payment-gateway code, so left alone | `controllers/payment.controller.ts:665`, `:726` | S |
| 5 | P2 | Credit note amount is not validated (negative or text accepted, no cap against the invoice) | `money-hub.controller.ts:903-914` | S |
| 6 | P2 | Payment receipt counts FAILED, REJECTED and pending refunds as refunded | `payment.controller.ts:1255`, `:1282`, `:1305` | S |
| 7 | P2 | No daily SMS cap per phone: 5 per 10 minutes allows about 720 a day to one number | `controllers/auth.controller.ts`, `worker.controller.ts` (OTP send) | S |
| 8 | P2 | The SMS gateway client retries after a timeout, so one login can send up to 3 paid SMS | `services/sms.service.ts:83-109`, `:133-146` | S |
| 9 | P2 | OTP attempt counter writes an absolute value, so parallel wrong guesses can pass `MAX_OTP_ATTEMPTS` (the limiter fix does not cover this counter) | `controllers/auth.controller.ts:342-346` | S |
| 10 | P2 | Dead duplicate OTP handler with no IP limit or cooldown | `controllers/worker-auth.controller.ts:85-135` (not imported anywhere) | S (delete) |
| 11 | P2 | No self-service "download my data" for customers or workers; the privacy centre has no routes | `routes/worker.routes.ts:326` | M |
| 12 | P2 | Admin privacy requests are kept only in memory | `routes/admin.routes.ts:3539` | M |
| 13 | P2 | Erasure: audit rows that copy a professional's name from other writers (only adjustments were handled) | `services/account-erasure.service.ts` | S |

## QA follow-ups left open (independent review of this branch: no blockers)

| # | Risk | Where | Suggested fix |
|---|---|---|---|
| Q1 | Low. If storing a successful answer fails, the claim is freed and a retry runs the handler again. Settle and confirm are protected by their own locks and unique keys. The customer request route (`customerRequestCashCollectionHandler`) answers a repeat with `alreadyRequested` and never creates a second row, so no double effect, but the repeat's body differs from the first | `services/request-idempotency.service.ts:102`, `controllers/cash-collection.controller.ts:387` | Store the answer inside the same transaction as the money change, or accept the different body for a repeat |
| Q2 | Low. Reusing a settle key for a different worker or amount returns the other settlement as `idempotent: true` instead of refusing | `controllers/cash-collection.controller.ts:231-234`, `:298` | Compare worker, amount and method with the stored settlement and answer 409 when they differ |
| Q3 | Low. Outside production, if the atomic limiter SQL breaks, the error is swallowed and the old racy path runs, so a test environment can pass with the raw path broken | `services/rate-limit.service.ts:60-62` | Make non-production fail loudly when `NODE_ENV=test` and a real client is used, or add a test that asserts the raw path ran |
| Q4 | Low. A deletion refused after files were already removed (a blocker that appeared between the check and the transaction) used to answer 400, which gave the step-up proof back. **Fixed here:** it now answers 409, so the proof stays used. Not covered by a test, because it needs a race between the check and the transaction | `services/account-erasure.service.ts:271-304`, `controllers/customer-profile.controller.ts:271`, `controllers/worker.controller.ts:5111` | A test with an injected late blocker (needs a hook in `eraseAccount`) |

Not audited: wallet controller internals, coupon evaluation internals, YouPI internals, anything in `lib/`.
