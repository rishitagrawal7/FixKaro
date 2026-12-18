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
| 7 | ~~P2~~ | ~~No daily SMS cap~~ **Fixed in backend-pilot-3** (see below) | `services/rate-limit.service.ts` `otpDailyCapDenial`, `prisma/pilot_config.json` `otpDailyCaps` | done |
| 8 | ~~P2~~ | ~~SMS gateway retries after a timeout~~ **Fixed in backend-pilot-3**: one attempt only | `services/sms.service.ts` | done |
| 9 | ~~P2~~ | ~~OTP attempt counter wrote an absolute value~~ **Fixed in backend-pilot-3**: counted in the database | `controllers/auth.controller.ts`, `controllers/worker.controller.ts` | done |
| 10 | P2 | Dead duplicate OTP handler with no IP limit or cooldown | `controllers/worker-auth.controller.ts:85-135` (not imported anywhere) | S (delete) |
| 11 | P2 | No self-service "download my data" for customers or workers; the privacy centre has no routes | `routes/worker.routes.ts:326` | M |
| 12 | P2 | Admin privacy requests are kept only in memory | `routes/admin.routes.ts:3539` | M |
| 13 | P2 | Erasure: audit rows that copy a professional's name from other writers (only adjustments were handled) | `services/account-erasure.service.ts` | S |

## QA follow-ups left open (independent review of this branch: no blockers)

| # | Risk | Where | Suggested fix |
|---|---|---|---|
| Q1 | Low. If storing a successful answer fails, the claim is freed and a retry runs the handler again. Settle and confirm are protected by their own locks and unique keys. The customer request route (`customerRequestCashCollectionHandler`) answers a repeat with `alreadyRequested` and never creates a second row, so no double effect, but the repeat's body differs from the first | `services/request-idempotency.service.ts:102`, `controllers/cash-collection.controller.ts:387` | Store the answer inside the same transaction as the money change, or accept the different body for a repeat |
| Q2 | ~~Low~~ | ~~Reusing a settle key for another worker or amount returned the other settlement~~ **Fixed in backend-pilot-3**: 409 `IDEMPOTENCY_KEY_REUSED` | `controllers/cash-collection.controller.ts`, `services/request-idempotency.service.ts` | done |
| Q3 | ~~Low~~ | ~~A broken limiter SQL fell back to the racy path outside production~~ **Fixed in backend-pilot-3**: it throws | `services/rate-limit.service.ts` | done |
| Q4 | Low. A deletion refused after files were already removed (a blocker that appeared between the check and the transaction) used to answer 400, which gave the step-up proof back. **Fixed here:** it now answers 409, so the proof stays used. Not covered by a test, because it needs a race between the check and the transaction | `services/account-erasure.service.ts:271-304`, `controllers/customer-profile.controller.ts:271`, `controllers/worker.controller.ts:5111` | A test with an injected late blocker (needs a hook in `eraseAccount`) |

## Added in backend-pilot-3

### Open after the independent review of backend-pilot-3 (no blockers)

| # | Risk | Where | Suggested fix |
|---|---|---|---|
| P3-1 | Low. Anyone can request codes for someone else's number; about 10 requests (60 s apart) use up that number's day cap and block its SMS login for 24 h. The sender's IP and device are charged first, so a single address is stopped by its own cap, but several addresses are not | `services/rate-limit.service.ts` `otpDailyCapDenial` | A per-(phone, IP) sub-cap and an admin reset of a phone's counter |
| P3-2 | Low. A claim left by a crashed request answers 409 to a different body for its 24 h life (the key really was used) | `services/request-idempotency.service.ts` | Documented; shorten the TTL if it matters |
| P3-3 | Low. A 2 MB avatar limit is checked after up to 5 MB is read (30 uploads a minute per person, signed in) | `routes/upload.routes.ts` | Check `content-length` early |
| P3-4 | Low. If `prisma/migrations` is missing from the image, `/ready` only detects stuck migrations | `routes/health.ts` | Log a warning once |
| P3-5 | Info. A development or test database without `rate_limit_records` now fails OTP and login routes loudly instead of using the memory counter: run `prisma migrate deploy` on old local databases | `services/rate-limit.service.ts` | none |

### What changed

| Item | Where | Test (`tests/pilot3_real_db.test.ts`) |
|---|---|---|
| An Idempotency-Key names one request: same key with another booking, worker, amount or method is refused (409 `IDEMPOTENCY_KEY_REUSED`), nothing changes; the same request replays the first answer | `services/request-idempotency.service.ts`, `controllers/cash-collection.controller.ts` | section 1 |
| The limiter's SQL failing is an error in every environment | `services/rate-limit.service.ts` | section 2 |
| `/ready` reports a skipped or failed migration (503), cached 5 s, nothing leaked | `routes/health.ts` | section 3 |
| Truecaller: timeout `TRUECALLER_TIMEOUT_MS` (default 4000, so a login takes at most about 12 s, under the app's 15 s limit), the profile read retried once, the code exchange never retried, 503 `TRUECALLER_UNAVAILABLE` with `Retry-After` (was 502) | `services/truecaller.service.ts`, `controllers/truecaller-auth.controller.ts`, `controllers/step-up.controller.ts`, `config/env.ts` | section 4 |
| Worker photo upload kind `avatar` | `routes/upload.routes.ts` | section 5 |
| Hard daily SMS caps per phone, device and IP; one SMS attempt only; OTP attempts counted in the database | `services/rate-limit.service.ts`, `config/pilot-settings.ts`, `prisma/pilot_config.json`, `services/sms.service.ts`, auth and worker controllers | section 6 |

### `/ready` and the staging health checks

`/health` is unchanged: it only says the process is up. `/ready` now also answers 503 when the database cannot be read, a migration folder shipped in this build (`prisma/migrations`) is not applied, or a migration is stuck half-done. It returns only `{status, service, timestamp}` in that case, never a migration name. If `prisma/migrations` cannot be found in the container, only the stuck-migration check runs.

- **Why it matters:** `backend/deployment/entrypoint.sh` runs `prisma migrate deploy` only when `AUTO_MIGRATE_ON_BOOT=true` (default off; `deploy/staging/migrate.sh` is the intended step). If that step is skipped or fails, the server used to start and serve on the old schema.
- **Compose** (`deploy/staging/docker-compose.yml:123-128`): the backend health check calls `/ready` every 15 s after a 60 s start period, 10 retries. A skipped migration now leaves the container unhealthy after about 3.5 minutes, and `caddy` (`depends_on: backend: service_healthy`) does not start on a first deploy.
- **Caddy** (`deploy/staging/Caddyfile:49-52`): `health_uri /ready` every 30 s. While the schema is behind, the upstream is marked down and Caddy answers 503 to users instead of passing requests to the old schema.
- **Recovery:** run `deploy/staging/migrate.sh`. No restart is needed: the cached answer expires within 5 s, `/ready` turns 200, and the next compose and Caddy checks pass.
- **Rolling out this build:** a build with the new migration must not receive traffic before `migrate.sh` has run; with this change that is enforced by the check, not by remembering the order.

### Worker avatar: contract for the Flutter side (do not edit `lib/` here)

1. Upload: `POST /api/v1/uploads/avatar`, body = the raw image bytes, `Content-Type: image/jpeg`, `image/png` or `image/webp`, `Authorization: Bearer <worker token>`. No `bookingId`. The existing `WorkerApiClient.uploadFile('avatar', bytes)` already has this shape.
2. Limits: images only (no PDF), at most 2 MB (413 `FILE_TOO_LARGE`), the file's first bytes must match its type (415 `UNSUPPORTED_FILE`), 30 uploads per minute, worker role only (403 otherwise).
3. Answer: `201 {success:true, data:{url}}`. The URL is a short-lived signed link (15 minutes) to `avatars/<userId>/<uuid>.<ext>`. Do not store it as is.
4. Save: send that same `url` as `avatarUrl` in the registration call (`POST` worker profile) or `PATCH /api/v1/worker/profile`, or call `POST /api/v1/worker/profile/photo` with `{photoUrl}`. The server stores the plain reference and refuses a URL from another person's folder (403 `FILE_NOT_YOURS`).
5. Show: every profile response signs `avatarUrl` again, so always display the URL the latest response returned.
6. Registration order: the photo can be uploaded right after OTP login (the worker role exists then), before the profile is saved.
7. Erasure deletes the stored file with the account.

### Truecaller outage behaviour (for the app's messages)

503 `TRUECALLER_UNAVAILABLE` (header `Retry-After: 30`) means Truecaller did not answer in time or failed; the person should use OTP. 401 `TRUECALLER_VERIFICATION_FAILED` means Truecaller refused the code. The authorization code and the verifier are redacted from request logs (`app.ts` redact list) and are not in any answer. The OTP login path does not call Truecaller.

### Daily SMS caps

`prisma/pilot_config.json` → `otpDailyCaps`: `perPhone` 10, `perDevice` 20, `perIp` 60 per 24 hours (1 to 1000; a missing or invalid value uses these defaults, never "no limit"). Applies to customer and worker login OTP and the step-up OTP. The device is the `x-device-id` header when present. Answer: 429 `DAILY_OTP_LIMIT` with `Retry-After`. The file is read on every call, so an edit applies at once. Under `NODE_ENV=test` the caps are off unless `TEST_ENFORCE_OTP_DAILY_CAPS=true`, because the shared test database keeps 24-hour counters.

Not audited: wallet controller internals, coupon evaluation internals, YouPI internals, anything in `lib/`.
