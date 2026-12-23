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
| 8 | P2 | The SMS gateway client retries after a timeout or a 5xx, so one login can send 2 to 3 paid SMS. Left as it is: the retry is a deliberate, tested design (delivery over cost). The daily caps count requests, not retries. Decision needed | `services/sms.service.ts:83-109`, `:133-146`, `tests/production_guard.test.ts` | S |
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

## Added in backend-pilot-4 (pilot-day operability)

### Item 0: session-refresh deadlock (VERIFIED, fixed)

Reproduced on the code before the fix with `tests/refresh_deadlock_real_db.test.ts`: 50 rounds of 40 devices of one person refreshing at once, repeated. **Before: 2 of 6 runs failed** with a 500 (Postgres 40P01 in the "stolen token" sweep `refreshToken.updateMany({userId})`). **After: 0 of 12 runs** (24 000 refreshes). Cause: several statements that change many of one person's sessions locked the rows in different orders. Fix (`controllers/auth.controller.ts`): one helper `revokeAllRefreshTokens` and the session trim lock the rows in id order (`ORDER BY id FOR UPDATE`) and a deadlock victim is retried up to four times after a short random pause. The test is probabilistic on old code (about one run in three fails); it is a guard, not a deterministic proof.

### Endpoints

| Endpoint | Module (RBAC) | What it does |
|---|---|---|
| `GET /api/v1/admin/diagnostics/pilot-health` | dashboard | The runbook stop triggers as numbers: `triggers[]` with `key, label, value, unit, threshold, breached, window, note, sample`, plus `anyBreached`, `breachedKeys`, `info` (bookings, logins, ready history, cap hits, open tickets and SOS, pending web-booking holds) and the active `thresholds`. Read-only, counts only (no names, phones, ids or amounts). |
| `GET /api/v1/admin/cash-collection/reconciliation?date=YYYY-MM-DD` (or `from`, `to`, at most 31 India days) `&format=json\|csv` | cash_collection | Per worker per India day: jobs completed, cash jobs, cash expected, customer-confirmed, worker-confirmed, mismatches (count, kinds, paise), worker-only confirmations, unconfirmed over 24 h, the worker's unsettled cash over 24 h. Phones masked; spreadsheet formulas escaped; a CSV download is written to the export log. |

Both are admin or staff only; a customer or worker token is refused.

### Config keys (`prisma/pilot_config.json` → `pilotHealth`; a missing or invalid value uses the default)

| Key | Default | Meaning |
|---|---|---|
| `cashMismatchPerDay` | 2 | Cash mismatches today above this trip `cash_mismatch_today` |
| `cashMismatchRupeesPerDay` | 500 | Rupees of mismatch today above this trip `cash_mismatch_amount_today` (the runbook's "over 500 rupees") |
| `cancelFailPctFirst20` | 30 | Cancelled plus payment-failed share of the first 20 real bookings |
| `cancelFailPctLast24h` | 30 | The same, for bookings made in the last 24 hours |
| `cancelFailMinSample` | 5 | Fewer bookings than this cannot trip the two cancel triggers |
| `workerComplaintsPerDay` | 3 | Customer tickets about a booking plus disputes opened today |
| `loginFailPct15m` | 20 | Truecaller and OTP failure rate over 15 minutes, each separately |
| `loginMinAttempts15m` | 5 | Fewer attempts than this cannot trip a login trigger |
| `cashUnconfirmedAfterHours` | 2 | A customer's "I handed over the cash" with no worker confirmation after this many hours counts as a mismatch |

### Definitions (what each number counts)

- **Failed booking:** status `PAYMENT_FAILED`. **Cancelled:** `CANCELLED`. Test bookings are excluded. "First 20" is the first 20 real bookings ever created.
- **Cash mismatch:** a completed cash job where the worker-confirmed amount differs from what was due, or the customer pressed "handed over" (audit `CUSTOMER_CASH_HANDOVER_REQUESTED`) and the worker has not confirmed after `cashUnconfirmedAfterHours`. A worker confirmation with no customer confirmation ("worker-only") is **reported but not counted** as a mismatch, because many customers will never press the button; read it in the reconciliation report.
- **Login failure, Truecaller:** audit `TRUECALLER_LOGIN_FAILED` against `TRUECALLER_LOGIN_SUCCEEDED`. **OTP:** codes sent in the last 15 minutes that were tried wrongly and are still open or used up by the attempt limit, against codes used correctly. This is an approximation from the OTP table (there is no per-attempt log). UNVERIFIED against a real SMS outage.
- **Ready history:** `/ready` answers are kept in memory of the one server process (last 500). After a restart it starts empty; with several servers each shows its own.
- **P0 trigger:** `p0_manual` is never breached by the code; it shows the open SOS count as a hint.

### Runbook mapping: trigger, field to read, switch to flip (`docs/pilot-ops/PILOT_WEEK1_OPS.md` section 4, `LAUNCH_DAY_RUNBOOK.md`)

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](pilot-ops/STOP_THRESHOLDS.md).

| Runbook stop trigger | `pilot-health` field | What to do |
|---|---|---|
| Safety, double charge, data exposed | `p0_manual` (+ `info.support.openSos`) | `maintenance_mode` ON, or `new_bookings_enabled` OFF, hard stop `emergency_disable_bookings` ON |
| Cash mismatch over 500 rupees | `cash_mismatch_amount_today` (and `cash_mismatch_today`) | Open the reconciliation report for the day; `new_bookings_enabled` OFF until it is explained (`docs/ops/CASH_SOP.md`) |
| Cancellations over 25 to 30 percent | `cancel_fail_first20`, `cancel_fail_last24h` | Pause the affected pincode or `new_bookings_enabled` OFF; check payment failures (`online_payments_enabled` OFF, cash only) |
| 3 or more worker complaints or no-shows a day | `worker_complaints_today` (no-shows in its `note`) | Pause the worker in Admin; review tickets |
| Truecaller failing | `login_fail_truecaller_15m` | `login_truecaller_enabled` OFF (falls back to OTP) |
| OTP failing over 15 minutes | `login_fail_otp_15m`, `info.otpDailyCapHits` | Check the SMS provider; if cap hits are high check abuse; WhatsApp fallback |
| Server not ready | `info.ready` (`notReady`, `changes`) | Check migrations (`/ready` is 503 when one is missing) and the container logs |
| Web login or step-up misbehaving | not measured here | `login_qr_web_enabled` or `login_step_up_enabled` OFF |

### Concurrency tests (`tests/pilot4_races_real_db.test.ts`, VERIFIED on fixkaro_test_b)

Two workers accepting one booking (20 rounds): exactly one wins, the other gets 409 `JOB_ALREADY_CLAIMED`. Cash confirmed four times at once: one record, one audit row. Three settlements with different keys that exceed the cash in hand: only 30 000 paise settled. Customer cancel against worker accept (40 rounds): never a 500, always one consistent end state. Expired web hold refused; a hold expiring right now never makes two bookings. Same booking key five times in parallel plus a retry: one booking. **None of these failed on the old code**: the protections already existed (row locks, atomic claims, idempotency). They are regression guards, and no race bug was found in these paths.

### Open after the independent review of backend-pilot-4 (no blockers)

Fixed here: the money report asked the database once per job (now one grouped query); a customer who paid in full online and also in cash is now a mismatch; a range with more than 20 000 jobs says `truncated: true` instead of silently dropping the latest days; the other places that end several of one person's sessions (admin and staff login trims, worker login trim, staff deactivation, force-logout of a worker) now use the same ordered, retrying helpers as the refresh code.

| # | Risk | Where | Suggested fix |
|---|---|---|---|
| P4-1 | Low. The CSV download is a GET with `format=csv`, so RBAC checks it as `cash_collection:view`, not `export`. Staff with a custom view-only permission set can bulk-download. The preset money roles already have every action | `routes/admin.routes.ts:142` (`resolveModuleAndAction`) | Treat `format=csv` on this path as the export action |
| P4-2 | Low. No index on `otp_verifications.created_at` or `bookings.created_at / completed_at`; fine at pilot size | `services/pilot-health.service.ts`, `cash-reconciliation.service.ts` | Additive indexes in pilot 5 |
| P4-3 | Low. The OTP failure rate counts a code tried wrongly and then replaced by a resend as a failure; a burst of typos can trip it once there are 5 attempts | `services/pilot-health.service.ts` | A per-attempt log, or count per phone |
| P4-4 | Info. `cash_mismatch_amount_today` shows a rupee total to anyone with `dashboard:view` (an aggregate, no personal data) | `services/pilot-health.service.ts` | Accepted |
| P4-5 | Info. The ready history keeps the last 500 answers: polled faster than every 2 s it covers less than 15 minutes | `services/readiness-history.ts` | Keep as is |

### Answer: where SMS retries happen

On the server, in `services/sms.service.ts` (generic gateway: up to 3 tries on a non-OK answer or a 5 s timeout; MSG91: 2 tries on a timeout or 5xx). If the gateway accepted the message but its answer was slow or a 5xx, the retry sends a second one, so one login can cost 2 to 3 messages. Flutter does not retry a timed-out request (`worker_api_client.dart:650-663` and `api_client.dart:130-140` retry only after a 401 token refresh); extra messages from the app are the person tapping "resend".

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
| Hard daily SMS caps per phone, device and IP; OTP attempts counted in the database | `services/rate-limit.service.ts`, `config/pilot-settings.ts`, `prisma/pilot_config.json`, auth and worker controllers | section 6 |

### `/ready` and the staging health checks

`/health` is unchanged: it only says the process is up. `/ready` now also answers 503 when the database cannot be read, a migration folder shipped in this build (`prisma/migrations`) is not applied, or a migration is stuck half-done. It returns only `{status, service, timestamp}` in that case, never a migration name. If `prisma/migrations` is missing or cannot be read, the server logs one warning (`[ready] prisma/migrations was not found...`) and `/ready` judges the database alone (reachable, nothing stuck): a build problem does not keep a healthy server out of rotation forever, and nothing about it is sent to the caller. The Dockerfile copies it (`backend/Dockerfile:38`, `COPY --from=builder /app/prisma ./prisma`, runner `WORKDIR /app`, and `backend/.dockerignore` does not exclude it), and the check reads `process.cwd()/prisma/migrations`, which is `/app/prisma/migrations`.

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

### Flutter contract: Truecaller 503

**Server (done):** when Truecaller is slow or down, `POST /api/v1/auth/truecaller/verify`, `POST /api/v1/worker/auth/truecaller/verify` and the step-up verify answer **HTTP 503**, header `Retry-After: 30`, body `{"success":false,"error":{"code":"TRUECALLER_UNAVAILABLE","message":"Truecaller is not responding right now. Please use your phone number instead.","requestId":"..."}}`. It was 502 before. A refused code is still 401 `TRUECALLER_VERIFICATION_FAILED`.

**Flutter (to do, nothing changed in `lib/` here):**
1. `lib/features/auth/truecaller/truecaller_login.dart:199-205`: the `catch (e)` after `verify(...)` maps every other error to `TruecallerRejected`, so a 503 shows "Truecaller could not verify you". Add a branch before the last line: `if (e is ApiException && e.code == 'TRUECALLER_UNAVAILABLE') return const TruecallerUnavailable();` and a new `TruecallerUnavailable` outcome class next to `TruecallerRejected` (`:161`).
2. `lib/features/auth/truecaller/truecaller_login_section.dart:50-70`: add `case TruecallerUnavailable(): _messageKey = 'truecaller.unavailable';`. Offer OTP login as the next step; do not retry automatically. Optionally disable the Truecaller button for the 30 s of `Retry-After`.
3. `lib/core/l10n/strings_common.dart`: add `'truecaller.unavailable'` next to `'truecaller.rejected'` (English at `:71`, Hindi at `:481`), for example "Truecaller is not responding right now. Please log in with OTP." / "Truecaller अभी जवाब नहीं दे रहा। कृपया OTP से लॉगिन करें।".
4. `lib/core/network/api_client.dart:271-286` builds `ApiException(code, message, statusCode, requestId)` from the JSON error and does not keep headers. The code and status are enough; only if the app wants the 30 s from `Retry-After` does it need to read `response.headers['retry-after']` there.
5. `lib/features/auth/truecaller/truecaller_wiring.dart:22-40` (worker flow) throws a fixed `ApiException(statusCode: 401)` when `signInWithTruecaller` returns false, using `WorkerRepository.lastLoginErrorCode` (`worker_repository.dart:212-238`) as the code. That already carries `TRUECALLER_UNAVAILABLE`, so step 1 works for the worker app; the customer flow (`truecaller_wiring.dart:1-21`) rethrows the real `ApiException`.
6. Tests to add in `test/truecaller_login_test.dart`: a fake `verify` that throws `ApiException(code: 'TRUECALLER_UNAVAILABLE', statusCode: 503)` gives `TruecallerUnavailable`, and the section shows the new message.

### Flutter contract: worker photo upload (avatar)

The photo is picked but never uploaded today.
1. `lib/features/worker/presentation/worker_registration_screen.dart:66-75` (`_pickPhoto`) keeps only a local path in `_avatarPath` (`:38`). At `:116-121` `_submit` passes that local path as `avatarUrl` to `WorkerRepository.completeRegistration`, and `lib/features/worker/data/worker_repository.dart:355` drops it (`avatarUrl.startsWith('http') ? avatarUrl : null`), so the photo is lost.
2. Change `_submit` (before `:116`): if `_avatarPath` is not empty, read the bytes (`await File(_avatarPath).readAsBytes()`, already resized by `pickImage(maxWidth: 800, imageQuality: 85)` at `:68-72`, so well under 2 MB) and call `WorkerApiClient`'s `uploadFile('avatar', bytes)` (`lib/features/worker/data/worker_api_client.dart:637-648`; add a thin `WorkerRepository.uploadAvatar(bytes)` wrapper). It returns the signed URL string (`data.url`). The content type is chosen by `uploadContentType(bytes)` (`lib/core/network/upload_content_type.dart`); JPEG, PNG and WebP work.
3. Pass that URL as `avatarUrl` to `completeRegistration`; `worker_repository.dart:314-355` already sends it as `avatarUrl` in the registration body (`worker_api_client.dart:170-181`) once it starts with `http`.
4. Failure handling: 413 `FILE_TOO_LARGE` (over 2 MB), 415 `UNSUPPORTED_FILE` (not a JPEG, PNG or WebP image), 403 `FORBIDDEN` (not a professional token), 503 `UPLOADS_UNAVAILABLE` (storage not set up), 429 (more than 30 uploads a minute). Registration must not be blocked by a failed photo: show a message and continue without `avatarUrl`, or let the person retry from the profile screen.
5. Profile screen: `POST /api/v1/uploads/avatar` then `PATCH /api/v1/worker/profile` with `{avatarUrl}` (or `POST /api/v1/worker/profile/photo` with `{photoUrl}`). Always show the `avatarUrl` from the latest profile response, because the server signs it again on every response (links last 15 minutes).
6. Tests: a registration widget test where the fake API client records `uploadFile('avatar', ...)` before `completeRegistration`, and one where the upload throws `ApiException(statusCode: 413)` and registration still completes.

### Truecaller outage behaviour (for the app's messages)

503 `TRUECALLER_UNAVAILABLE` (header `Retry-After: 30`) means Truecaller did not answer in time or failed; the person should use OTP. 401 `TRUECALLER_VERIFICATION_FAILED` means Truecaller refused the code. The authorization code and the verifier are redacted from request logs (`app.ts` redact list) and are not in any answer. The OTP login path does not call Truecaller.

### Daily SMS caps

`prisma/pilot_config.json` → `otpDailyCaps`: `perPhone` 10, `perDevice` 20, `perIp` 300 per 24 hours (the per-address default is high because mobile networks share addresses between many people) (1 to 1000; a missing or invalid value uses these defaults, never "no limit"). Applies to customer and worker login OTP and the step-up OTP. The first refusal of each cap in each 24 hours writes one admin audit row `OTP_DAILY_CAP_HIT` with `{cap: phone|device|ip, limit, windowHours}` (no phone number, device id or address) and one server log line. The device is the `x-device-id` header when present. Answer: 429 `DAILY_OTP_LIMIT` with `Retry-After`. The file is read on every call, so an edit applies at once. Under `NODE_ENV=test` the caps are off unless `TEST_ENFORCE_OTP_DAILY_CAPS=true`, because the shared test database keeps 24-hour counters.

### Security fixes (backend-security-1)

- **SR-01 idempotency keys** are now private to the signed-in person and the route (`<userId>:<route>:<key>`). Another customer reusing a key gets their own result, never someone else's saved answer. Same person, same route, same key replays as before. Bookings made before this release keep their old unscoped key, so a replay of an old key from the app will not match and makes a new booking: keys only live seconds to minutes in the app, so this is a short window right after deploy.
- **SR-06** `GET /api/v1/customer/verify-worker/:id` answers 501 `WORKER_VERIFICATION_UNAVAILABLE` until it can answer from real records. The app should not show a "verified professional" badge from this call.
- **SR-02/03/07 refunds:** `POST /api/v1/payments/refund` over the founder limit (`refundApprovalLimitPaise`, default Rs 2,000) is not paid; it answers 202 `PENDING_APPROVAL` and creates an approval. Amount must be a whole number of paise. Approving an over-limit refund or payout adjustment needs the founder (403 `FOUNDER_APPROVAL_REQUIRED` for any other admin; rejecting is still allowed). Approving a request is decided once (the second try gets 409 `ALREADY_DECIDED` or the same "already approved" answer, and never pays twice). An approved refund goes through the payment gateway like every other refund; if it cannot be paid (no captured gateway payment, UPI payment, gateway refused) the approval becomes `APPROVED_PENDING` and nothing is written as PROCESSED. **Ops step:** follow the `next` text on the approval. A gateway refusal: use Money Hub Retry only, **no bank transfer until Razorpay shows no refund**. A refund already in progress: wait. Bank transfer only when the gateway cannot send it at all (UPI or no gateway payment). A timeout or unclear answer is **not** a failure: the refund stays PENDING with a `PENDING_RECONCILE` note, blocks a second refund, and is settled by the Razorpay webhook or `POST /api/v1/admin/money-hub/refunds/:id/reconcile` (same idempotency key, never pays twice). If it stays unconfirmed, check the Razorpay dashboard; never pay by hand.
- **SR-04** marking a booking paid and approving a price change need the payments-approve permission (finance, admin, founder); operations staff get 403 `MONEY_APPROVAL_REQUIRED`. Mark-paid only moves a waiting (CREATED or AUTHORIZED) payment; a price change is approved once, only for its own booking, and not by the person who asked for it.
- **SR-05 admin 2-step login:** flag `admin_totp_required`, OFF by default. **Order matters: enrol first, then turn on.** (1) Every admin and staff member (all staff roles) sets up the authenticator app (Governance > 2-step). (2) The founder turns on the flag. It refuses (409) until the founder is enrolled (`TOTP_NOT_ENROLLED`) and every active account with a password is enrolled (`TOTP_STAFF_NOT_ENROLLED`, with the count). A staff account created later cannot sign in until the flag is turned off and they enrol. While it is on nobody can switch off their own 2-step. **Lost phone:** there is no in-app recovery for the founder while the flag is on; the only way back is a server-side database change (set `admin_totp_required` off), so store the recovery codes and keep server access safe.

Not audited: wallet controller internals, coupon evaluation internals, YouPI internals, anything in `lib/`.
