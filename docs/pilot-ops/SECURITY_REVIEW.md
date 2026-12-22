# FixKaro security review (pre-pilot)

- Date: 2026-12-22
- Base: `origin/main` @ `761db2b` (reviewed at `ec616e0`, then re-checked against PR #39; none of PR #39 touches a P1)
- Branch: `security-review`
- Scope: a read-only review of backend/ (Fastify + Prisma) and the Flutter apps.
- Not done: no code was changed, no tests were run, no `.env` file was read, and no account or cloud action was taken.
- Machine-readable list: `SECURITY_REVIEW_FINDINGS.csv` (same IDs).

Severity:
- **P0**: blocks inviting real users.
- **P1**: fix in pilot week 1.
- **P2**: later.

Status:
- **CONFIRMED**: the route → guard → handler → query path was traced.
- **SUSPECTED**: plausible, not fully traced.

Every P0/P1 below was re-traced in an independent second pass by a different reviewer than the one who found it (see "Second pass"). Paths are relative to `backend/src/` unless they start with `lib/`, `android/` or `backend/`.

## Verdict

**GO for a closed pilot with invited users.** No P0 was found. Seven P1s are open. Most need an insider (an ADMIN/OPS staff account) or a rare collision, so none blocks a small invited pilot. Fix SR-01 to SR-07 in week 1, before any public launch.

## P1 findings (fix in week 1)

### SR-01: Idempotency keys are global (booking, payment, warranty). CONFIRMED
- **Where:**
  - `controllers/booking.controller.ts:340-374`: `booking.findUnique({ where: { idempotencyKey } })` has no customer filter.
  - `services/idempotency.service.ts:19-44`: the stored `userId` is never compared. Callers are `payment.controller.ts:190,370,566,683` and `warranty.controller.ts:97`.
  - The client builds guessable keys: `lib/features/cart/presentation/review_order_screen.dart:76-77` (`idemp_cart_<epochMs>_<itemCount>`).
- **Exploit:**
  - Two customers who check out in the same millisecond with the same item count collide. The second one gets the first one's booking back, and no booking of their own.
  - An attacker can also spray keys near "now" to read other customers' booking id, reference, schedule and totals.
- **Fix:**
  - Scope every key as `${userId}:${route}:${key}`, the same way `worker.controller.ts:3294` already does for payouts.
  - Treat a hit owned by another user as a miss.
  - Generate client keys with `Uuid().v4()`.

### SR-02: `/api/v1/payments/refund` skips the founder refund-approval limit. CONFIRMED
- **Where:** `routes/payment.routes.ts:52-56` (`requireRole('ADMIN')` only) and `controllers/payment.controller.ts:669-886`.
- **Compare:** `adminInitiateRefundHandler` (`controllers/admin.controller.ts:2333-2345`) routes any refund over `refundApprovalLimitPaise` to approval.
- **Exploit:** any non-super ADMIN can POST `{bookingId}` and refund the full captured amount through Razorpay at once, with no maker-checker.
- **Note:** the amount is still capped at what was captured (`payment.controller.ts:725-728`). This finding is a bypass of an internal control, not theft.
- **Fix:** either delete the route and point `ApiConfig.processRefund` at `/admin/payments/:id/refund`, or add the same limit routing and super-admin check. Also make `amountPaise` `.int()`, because `BigInt(1.5)` causes a 500 today.

### SR-03: An approved over-limit refund never pays the customer, and an approval can run twice. CONFIRMED
- **Where:** `routes/admin.routes.ts:1505-1541` and `:1492-1500` / `:1576-1585`.
- **Refund exploit:**
  - Approving an `APR-REF` writes a `PaymentRefund` with status `PROCESSED` and a fake id `appr_rfnd_<ts>`.
  - It never calls the gateway and never re-checks the refundable balance.
  - The customer is told they were refunded but receives nothing, and the fake row uses up the refundable balance.
- **Double-run exploit:**
  - The "already approved" check and the final status write are not atomic.
  - Two admins who approve at once both run the effect. For `PAYOUT_ADJUSTMENT` that writes two `WORKER_EARNING` CREDIT rows.
  - Whether that second credit can be withdrawn is SUSPECTED, not traced.
- **Fix:**
  - First claim the approval with `updateMany({ where: { ruleId, approvalStatus: 'PENDING_APPROVAL' } })` and stop if count is 0.
  - Then reuse money-hub `refundablePayment` + `sendRefunds`, so the gateway is actually called.
  - Use deterministic ledger ids.
  - Require super-admin for approvals over the limit.

### SR-04: OPS can mark any booking paid and apply any price adjustment. CONFIRMED
- **Where:** `controllers/bookings-command-center.controller.ts:1463-1490` (mark-paid) and `:1032-1075` (price-adjust approve).
- **Guard:** only the admin hook maps these routes to module `bookings`, and both OPS and STAFF (via `bookings:manage`) have them.
- **Exploit:**
  - Mark-paid sets every non-YouPI payment of the booking to `CAPTURED`, including FAILED or REFUNDED ones, with no amount check.
  - Approve applies any `adjId` to any booking. It does not check the PENDING status, the booking match, or that requester and approver are different people, and it returns success even on error.
- **Fix:**
  - Require `payments:approve` (FINANCE or ADMIN).
  - Only move CREATED or AUTHORIZED payments, and check the amount.
  - Make approve conditional on `{ id: adjId, bookingId: id, status: 'PENDING' }` with requester ≠ approver.

### SR-05: Admin 2FA is optional. CONFIRMED
- **Where:** `controllers/admin.controller.ts:5823-5824`. TOTP is checked only `if (totp?.isEnabled)`.
- **Exploit:**
  - A phished or reused admin password is enough to open the full admin console, including refunds, payouts, KYC images and customer PII.
  - The lockout (5 tries, then 15 minutes, `:5785`) slows guessing but does nothing against a known password.
- **Fix:** refuse login for ADMIN and SUPER_ADMIN (and FINANCE) until TOTP is enrolled. Allow a first-login enrolment-only token.

### SR-06: Customer "verify worker" returns fabricated trust data. CONFIRMED
- **Where:** `controllers/customer-profile.controller.ts:584-612`. The route `routes/customer-profile.routes.ts:60` has `requireAuth` only.
- **Exploit:**
  - Any workerId or userId, including unknown, suspended or unverified ones, gets `isIdentityVerified: true` and `POLICE_CLEARED_AND_SKILL_TESTED`, with a made-up rating and job count.
  - An impostor at the door could have their code shown as "verified".
- **Mitigation:** `trust_worker_verification_screen.dart` is not navigated to from anywhere today, so this is P1, not P0.
- **Fix:**
  - Read the real `verificationStatus`, rating and job count.
  - Answer only for the worker assigned to one of the caller's bookings. Otherwise return 404.

### SR-07: Approvals and money actions are open to any ADMIN without the founder. CONFIRMED (design gap)
- **Where:** `routes/admin.routes.ts:1435` and `:1609` (`requireRole('ADMIN')`, maker ≠ checker only).
- **Exploit:** two non-super ADMIN accounts, or one ADMIN acting on a STAFF member's request, can approve over-limit refunds and payout adjustments that the 202 message says need the founder.
- **Fix:** require `isSuperAdmin` to approve anything over `refundApprovalLimitPaise`.

## P2 findings (later)

### Authorization and money

| ID | Finding | Where | Status |
|---|---|---|---|
| SR-08 | OPS wallet adjust has no cap, is self-approved, and writes a lost-update absolute balance. The balance is not spendable anywhere today, which is why this is P2. | `controllers/customers-360.controller.ts:306-372` | CONFIRMED |
| SR-09 | The older idempotency service also runs before the ownership check on cancel and reschedule. Fixed together with SR-01. | `controllers/booking.controller.ts:1416,1753` | CONFIRMED |
| SR-10 | Two concurrent cash-settlement voids write the DEBIT ledger row twice. Cash-in-hand is recomputed correctly. | `controllers/cash-collection.controller.ts:344-361` | CONFIRMED |
| SR-11 | Payout destination change: step-up is enforced, but there is no cooling period, no notification and no audit. | `controllers/worker.controller.ts:2783-2913` | CONFIRMED |
| SR-12 | OPS can verify a worker's bank method and release payout holds, with no maker-checker. | `controllers/workers-360.controller.ts:482,725` | CONFIRMED |
| SR-13 | The job timeline returns raw audit `newState` to the worker, including admin adjustment reasons. | `controllers/worker.controller.ts:1832` | CONFIRMED |
| SR-14 | KYC `documentUrl`, proof `fileUrl` and `photoUrl` are not checked against our bucket (`photoUrl` accepts http). | `controllers/worker.controller.ts:2508-2542, 3854-3922, 6707` | CONFIRMED |
| SR-15 | A worker who was unassigned keeps access to expenses, proof and checklist, because `ADMIN_WORKER_UNASSIGNED` is not in the list. | `controllers/worker.controller.ts:3580-3599` | CONFIRMED |
| SR-16 | `GET /coupons` and `/coupons/validate` are unauthenticated and list targeted coupons. | `controllers/coupon.controller.ts:146-157,192` | CONFIRMED |
| SR-17 | Inventory admin routes sit outside the admin hook, so SUPPORT and CONTENT can adjust stock. | `routes/inventory.routes.ts:13-18` | CONFIRMED |
| SR-18 | The storage-URL hook signs any own-bucket path that appears in a JSON reply, which makes a signing oracle for a known path. | `utils/storage-urls.ts` (onSend) | CONFIRMED |
| SR-19 | A founder phone number is hard-coded as SUPER_ADMIN, and an ADMIN with no role rows counts as super. Not exploitable today, because the role rows are seeded. | `utils/rbac.helper.ts:332,366` | CONFIRMED |
| SR-20 | The warranty claim status has no state machine. The route is permission-gated. | `controllers/warranty.controller.ts:195-221` | CONFIRMED |

### Auth and sessions

| ID | Finding | Where | Status |
|---|---|---|---|
| SR-21 | The admin access token has no `sid`, so logout or revoke leaves it valid for up to 15 minutes. | `controllers/admin.controller.ts:5879-5883` | CONFIRMED |
| SR-22 | The TOTP secret is encrypted with `JWT_SECRET` (key reuse). | `controllers/admin.controller.ts:5831` | CONFIRMED |
| SR-23 | The admin lockout is per account, so anyone who knows an admin's identifier can keep that admin locked out. | `controllers/admin.controller.ts:5780-5790` | CONFIRMED |
| SR-24 | QR login is open to social engineering (QRLjacking). The browser location shows "not available" unless `TRUSTED_PROXY_GEO` is set. This is mitigated by the deny-by-default web allowlist and held bookings. | `services/qr-login.service.ts`, `services/web-session-policy.ts` | CONFIRMED |

### Data protection and config

| ID | Finding | Where | Status |
|---|---|---|---|
| SR-25 | The full phone number is logged at info level. Redaction covers `body.phone` only. | `controllers/auth.controller.ts:252`, `controllers/worker.controller.ts:225` | CONFIRMED |
| SR-26 | Backups keep erased users' PII for up to 12 months, and there is no step to re-apply erasures after a restore. | `backend/POSTGRES_BACKUP_RESTORE_RUNBOOK.md:98-100` | CONFIRMED |
| SR-27 | CORS accepts any `http://localhost:*` origin in production. The API is bearer-only with no cookies, so the risk is low. | `app.ts:191-203` | CONFIRMED |
| SR-28 | JWT verify errors are echoed to the client. | `middleware/auth.middleware.ts:222` | CONFIRMED |

### Dependencies

| ID | Finding | Where | Status |
|---|---|---|---|
| SR-29 | `npm audit --omit=dev`: zod <4.6.6 can exhaust memory on oversized constrained arrays. The 1 MB body limit (`app.ts:87`) bounds it. | `backend/package.json` | CONFIRMED |

The only other production advisory is semver ReDoS, which is reachable only with developer-controlled input. vitest, tinypool and ws (critical/high) are dev-only and not shipped.

### Flutter / Android

| ID | Finding | Where | Status |
|---|---|---|---|
| SR-30 | A release build falls back to debug signing when `key.properties` is missing. | `android/app/build.gradle.kts:93-96` | CONFIRMED |
| SR-31 | The cleartext allowlist (localhost and LAN IPs) ships in the release `network_security_config`. | `android/app/src/main/res/xml/network_security_config.xml:11-16` | CONFIRMED |
| SR-32 | `API_BASE_URL` can be set to `http://` in a release build without any check. | `lib/core/network/api_config.dart:7-10` | CONFIRMED |
| SR-33 | No FLAG_SECURE on the OTP, KYC and payout screens. | `lib/`, `android/` | CONFIRMED |
| SR-34 | Crashlytics `log` and `recordError` calls have no PII scrubbing. No leaking caller was found. | `lib/core/services/firebase_crash_reporting.dart:20-26` | SUSPECTED |
| SR-35 | `debugPrint` writes an FCM token prefix and a workerId in release builds. | `lib/features/profile/services/customer_fcm_service.dart:71`, `lib/features/worker/data/worker_repository.dart:624-640` | CONFIRMED |
| SR-36 | Release builds don't use `--obfuscate --split-debug-info`. Nothing in the scripts or docs sets it. | `scripts/`, `DEPLOYMENT.md` | SUSPECTED |
| SR-37 | `google_maps_flutter_ios` is discontinued (transitive). `flutter pub outdated` shows 47 minor or patch updates, with no known advisory among them. | `pubspec.lock` | CONFIRMED |

## Checked and found OK

### Auth
- **JWT:** HS256 is pinned, the signature is compared timing-safe, and tokens bound to a session die with it.
- **Role checks:** a role from the token is cross-checked against `isActive` and the live admin roles.
- **OTP:**
  - The code is 6 digits and stored only as a hash.
  - 3 tries per code, 3 sends per 10 minutes per phone, 10 verifies per 10 minutes per phone, and per-IP caps.
  - Errors reveal nothing about the account until after the OTP is verified.
- **Refresh tokens:** rotation is a single atomic SQL statement, and reuse revokes every session.
- **Truecaller:**
  - State is HMAC-signed, expires, can be used once (unique key) and is tied to one app.
  - PKCE is used, `phone_number_verified` is required, and only IN numbers are accepted.
  - Admin and staff accounts cannot use phone login.
- **QR login:**
  - Secrets are stored as hashes, the 3-digit match code allows 3 tries (counted atomically), the 120 s TTL is consumed once, and a per-IP pending cap applies.
  - Web sessions are deny-by-default (`web-session-policy.ts`), and bookings made from the web are held until the app confirms them.

### Config
- `NODE_ENV` defaults to production.
- `production-guard.ts` refuses to start with any of these: `DEV_SKIP_OTP`, wildcard CORS, a weak or default `JWT_SECRET`, dev Razorpay keys or provider, `TRUST_PROXY=true`, a test DB, a DB without TLS, the dev SMS provider, a missing `DATA_ENCRYPTION_KEY`, `ADMIN_UNSAVED_TOOLS`.
- Dev tokens (`adm_console_direct_session`, `wrk_mock_session_token`) are refused in production.
- Dev routes are registered only when `NODE_ENV` is not production.
- Demo OTP skip (+919999000001-03) needs every one of: not production, `DEV_SKIP_OTP`, a `fixkaro_test_*` DB, and one of the 3 phones.
- Seeds are locked to test DBs, and the pilot admin password comes from env.
- Rate limits are DB- or Redis-backed in production, and `TRUST_PROXY=1` is set in the compose and staging files.
- Security headers and HSTS are set, and 5xx/Prisma errors are hidden in production.

### Money
- **Razorpay:** verify uses a timing-safe HMAC, a server-side amount, an ownership check and a `FOR UPDATE` lock. The webhook uses the raw body and deduplicates events.
- **YouPI:** the webhook is HMAC-signed with a time window, and each UTR can be used once.
- **Cash:** confirm is done by the assigned worker with the amount set by the server, and settle is capped and idempotent.
- **Refunds and pricing:**
  - Cancel refunds are capped and use a unique index.
  - Pricing is computed on the server, and the address must belong to the caller.
  - Coupons are row-locked.
- **Payouts and referrals:**
  - Worker payouts are locked, and the destination must belong to the worker.
  - Referral self-abuse is blocked.

### Authorization
- Every `/api/v1/admin/*` route sits behind the auth + RBAC default-deny hook.
- Customer resources (bookings, addresses, tickets, warranty claims, favorites) and worker resources (jobs, payouts, payment methods, chat) are ownership-scoped.
- Uploads are checked by magic bytes, capped at 5 MB, use UUID paths and are private. Signed URLs last 900 s, and a hook refuses another user's file.

### Data protection
- Aadhaar numbers are stored and shown as the last 4 digits only.
- Bank numbers are encrypted with AES-GCM using `DATA_ENCRYPTION_KEY`.
- Erasure deletes stored files, sessions, documents, bank details, addresses and chat, and removes the phone number everywhere.

### Flutter
- Tokens are kept in `flutter_secure_storage`.
- No secrets or dev tokens are in the app.
- `allowBackup=false`, and only the launcher activity is exported.
- There are no deep links.
- Release builds default to `https://api.fixkaro.in` and are minified.
- OTPs are never copied to the clipboard.

## Second pass (trying to disprove each P0/P1)

| ID | Result |
|---|---|
| SR-01 | Held. Lines re-read, and the Flutter key format was confirmed. The impact is collision plus booking metadata (no address in the booking replay); `GET /bookings/:id` is still ownership-checked. |
| SR-02 | **Narrowed.** The first claim, "skips the `payments:refund` permission", is moot: the ADMIN preset already has `payments:*` (`utils/rbac.helper.ts:90-97`). What holds is the bypass of the approval limit and maker-checker. |
| SR-03 | Held: the gateway is never called and the row is written as PROCESSED. Whether the duplicated worker credit can be withdrawn stays SUSPECTED. |
| SR-04 | Held. Both handlers were re-read, and the module mapping is at `routes/admin.routes.ts:157`. |
| SR-05 | Held. No other enforcement of `TOTP_REQUIRED` exists. |
| SR-06 | Held, then **downgraded from P0 to P1**: no Flutter screen navigates to it today. |
| SR-07 | Held (`:1435`, `:1609`). |
| Wallet adjust | Proposed as P1, **downgraded to P2** (SR-08): `walletBalancePaise` is not used by booking, payment or pricing. |

No P0 survived.

## Launch go/no-go

| Gate | Status |
|---|---|
| P0s open | **0** |
| Production boot guard (dev OTP, demo phones, secrets, CORS, proxy) | Pass, by code trace |
| Customer↔customer IDOR on bookings, addresses, tickets, uploads | Pass |
| Worker↔worker payout and bank IDOR | Pass |
| P1s before public launch | SR-01 to SR-07 |
| **Decision** | **GO for a closed, invited pilot.** Enrol TOTP for every admin by hand before inviting users, until SR-05 is enforced in code. Keep OPS staff accounts to trusted people until SR-04 and SR-07 are fixed. |

## Fix prompts

### Agent 2 (backend)

1. **SR-01.** In `backend/src/services/idempotency.service.ts` and the booking idempotency path (`booking.controller.ts:340-374`), scope idempotency keys per user. Store and look up `${userId}:${route}:${key}`. Treat a key owned by another user as a miss, and never return another user's booking. Do not change the Prisma schema; prefix the stored value instead. Add tests: two users with the same key get two bookings.
2. **SR-02 / SR-03 / SR-07.**
   - Make `POST /api/v1/payments/refund` use the same limit and approval routing as `adminInitiateRefundHandler`, and make `amountPaise` an int.
   - In `routes/admin.routes.ts` approval processing:
     - Claim the approval first with a conditional `updateMany` on PENDING.
     - Execute refunds through money-hub `refundablePayment` + `sendRefunds`, not a fake PROCESSED row.
     - Use deterministic ledger ids.
     - Require super-admin over `refundApprovalLimitPaise`.
   - Add tests for double-approve and for an approved refund that calls the gateway.
3. **SR-04.**
   - In `bookings-command-center.controller.ts`, put `mark-paid` and `price-adjust/:adjId/approve` behind `requirePermission('payments:approve')`.
   - In mark-paid, only move CREATED or AUTHORIZED payments.
   - Approve only `{ id: adjId, bookingId: id, status: 'PENDING' }` where the requester is not the approver, and return 500 on error.
   - Add tests.
4. **SR-05.** In `adminLoginHandler`, refuse login for ADMIN, SUPER_ADMIN and FINANCE without enabled TOTP. Return `TOTP_ENROLMENT_REQUIRED` with a short-lived token that can only call the TOTP enrol endpoints. Add tests.
5. **SR-06.** `verifyAssignedWorkerHandler`:
   - Return real `verificationStatus`, rating and completed-job count.
   - Answer only when the worker is assigned to one of the caller's bookings; otherwise 404.
   - Remove the hard-coded badges.
   - Add tests.
6. **SR-25 / SR-28** (small).
   - Log `phoneLast4`, not `phone`, in `auth.controller.ts:252` and `worker.controller.ts:225`.
   - Return a fixed "Authentication failed" message at `auth.middleware.ts:222`.

### Agent 1 (Flutter)

1. **SR-01.** In `lib/features/cart/presentation/review_order_screen.dart:76` and `lib/features/booking/presentation/booking_summary_screen.dart:71-75`, generate the idempotency key once per checkout with a CSPRNG UUID (the `uuid` package if already present, else `Random.secure()` 16 bytes hex). Do not use time or item count. Keep it stable across retries.
2. **SR-31 / SR-32.**
   - Move the cleartext `domain-config` into `android/app/src/debug/res/xml/network_security_config.xml`, and keep main HTTPS-only.
   - In `lib/core/network/api_config.dart`, when `kReleaseMode`, reject a non-https `API_BASE_URL` and fall back to `https://api.fixkaro.in`.
3. **SR-30.** In `android/app/build.gradle.kts`, fail release tasks with a GradleException when `key.properties` is missing, instead of falling back to debug signing.
4. **SR-33 / SR-35.**
   - Add FLAG_SECURE (MainActivity method channel) on OTP entry, KYC capture and payout/bank screens.
   - Wrap the `debugPrint` calls in `customer_fcm_service.dart:71` and `worker_repository.dart:624-640` in `kDebugMode`.
