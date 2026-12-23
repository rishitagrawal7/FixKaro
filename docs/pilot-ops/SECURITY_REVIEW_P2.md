# Security review: second pass on the P2 findings

| | |
|---|---|
| Date | 2026-12-22 |
| Base | `origin/main` @ `f8e6635` (PR #40 merged) |
| Branch | `security-review-2` |
| Scope | Read-only. No code changes, no tests run, no `.env` read |
| Input | the 30 P2s in `SECURITY_REVIEW_FINDINGS.csv` (SR-08 to SR-37) |
| Output | `SECURITY_REVIEW_P2_FINDINGS.csv` |

For each finding I tried to disprove it by re-reading the code and checking three things:

- Is the route reachable in production?
- Does the role really hold the permission?
- Does a later guard or constraint stop the attack?

A second reviewer independently re-traced SR-08 to SR-20; I re-traced SR-21 to SR-37 myself. Paths are relative to `backend/src/` unless they start with `lib/`, `android/` or `backend/`.

**Ranks:**
- **P1**: fix in pilot week 1.
- **P2**: fix after the pilot starts.
- **P3**: backlog.

**Result:**
- 2 findings go up to P1: SR-11 and SR-26.
- 9 stay at P2.
- 18 drop to P3, including SR-18, which was only partly disproved and stays SUSPECTED.
- 1 is dropped as unproven (SR-34).
- One sub-claim of SR-19 was refuted.

## One line per finding (ranked by pilot risk)

| Rank | ID | Was → now | Status | Where (corrected) | Verdict and the evidence that decided it |
|---|---|---|---|---|---|
| 1 | SR-11 | P2 → **P1** | CONFIRMED | `controllers/worker.controller.ts:2783-2913`; `services/step-up.service.ts:45-50`; flag default at `controllers/admin.controller.ts:3358` | **Corrected.** Step-up is *not* enforced: `login_step_up_enabled` defaults to OFF, so `requireStepUp` returns at once. A hijacked worker session (stolen phone or SIM swap) can add a UPI ID, make it the default and request a payout in one sitting. The payout still needs admin approval, but nothing tells the admin that the destination just changed. Money + auth → week 1. |
| 2 | SR-26 | P2 → **P1** | CONFIRMED | `deploy/staging/backup.sh:45-47`; `backend/POSTGRES_BACKUP_RESTORE_RUNBOOK.md:98-100` | **Worse than reported.** Only local dumps are pruned. Nothing ever deletes the bucket copies, so every backup is kept forever, including the phones and addresses of erased users. Dumps taken before `20261219100000_mask_aadhaar_numbers` keep full Aadhaar numbers forever. Same issue as DEPLOY_REVIEW_2 D-02. PII → week 1. |
| 3 | SR-13 | P2 | CONFIRMED | `controllers/worker.controller.ts:1791-1836` (open-pool read at `:1759-1778`) | Raw audit `newState` (dispute text, reschedule and cancel reasons, admin adjustment reasons) goes to the assigned worker *and* to any matching verified worker on an open-pool job. No phone number or address was traced in it, so it stays P2. |
| 4 | SR-25 | P2 | CONFIRMED | `controllers/auth.controller.ts:252`; `controllers/worker.controller.ts:225` | Every OTP request logs the full phone number at info level. Logs are kept only in local json-file storage (20 MB × 5), but they are PII and the fix is one line. |
| 5 | SR-17 | P2 | CONFIRMED | `routes/inventory.routes.ts:13-18`; `middleware/auth.middleware.ts:247` | These routes sit outside the admin RBAC hook and the postponed-module 404, so they are live even with `ADVANCED_MODULES=false`. SUPPORT and CONTENT can create parts and adjust stock. Data integrity only, no cash. |
| 6 | SR-33 | P2 | CONFIRMED | `lib/`, `android/` (no FLAG_SECURE anywhere) | OTP, KYC and bank screens can be captured by screen-recording malware and appear in the recent-apps thumbnail. |
| 7 | SR-19 | P2 | CONFIRMED, one sub-claim refuted | `utils/rbac.helper.ts:332-334, 361-363` (phone), `:379-381` (no-role ADMIN) | A founder phone number is hard-coded as SUPER_ADMIN, and an ADMIN with no role rows counts as super. **Refuted:** "a customer token on that phone passes". `checkIsSuperAdmin` returns false for any role other than ADMIN or SUPER_ADMIN (`:312-314`), and phone login refuses ADMIN accounts. |
| 8 | SR-21 | P2 | CONFIRMED | `controllers/admin.controller.ts:5879-5883` | The admin access token has no `sid`, so logout or revoke leaves it working for up to 15 minutes. |
| 9 | SR-12 | P2 → P3 | partly dropped | `controllers/workers-360.controller.ts:482-505, 725-742` | `isVerified` is never read by payout code, so "verify bank method" moves no money. The hold release by OPS is real. **New detail:** verify updates `where: { id: methodId }` without checking that the method belongs to `:id`. |
| 10 | SR-10 | P2 | CONFIRMED | `controllers/cash-collection.controller.ts:344-361` | Two concurrent voids write two DEBIT rows. The worker balance only reads CREDIT rows and non-voided settlements (`services/worker-balance.service.ts:156-185`), so the effect is on reports, not money. FINANCE or ADMIN only. |
| 11 | SR-23 | P2 | CONFIRMED | `controllers/admin.controller.ts:5780-5790` | Per-account lockout: anyone who knows an admin's identifier can keep that admin locked out. |
| 12 | SR-20 | P2 | CONFIRMED | `controllers/warranty.controller.ts:195-221` | Claim status changes have no state machine. Gated by `disputes:edit`, and Prisma rejects bad enum values. |
| 13 | SR-30 | P2 → P3 | CONFIRMED | `android/app/build.gradle.kts:93-96` | Mitigated by `scripts/release/build_apks.ps1:103-132`, which blocks a build with no signing key. Only a raw `flutter build` falls back to debug signing. |
| 14 | SR-08 | P2 → P3 | CONFIRMED | `controllers/customers-360.controller.ts:306-379` | `walletBalancePaise` is never spent by booking or payment code. It is a display number. |
| 15 | SR-09 | P2 → P3 | CONFIRMED | `controllers/booking.controller.ts:1416-1421, 1753-1758` | Replay needs the victim's own key for cancel or reschedule. Closed by the SR-01 fix. |
| 16 | SR-14 | P2 → P3 | CONFIRMED, cited line fixed | `controllers/worker.controller.ts:2541, 3863-3903, 6712-6732` | Another user's bucket file is blocked by `refuseOthersFiles` (`utils/storage-urls.ts:75-96`). What remains is an external image URL, which leaks the admin's IP. |
| 17 | SR-15 | P2 → P3 | CONFIRMED | `controllers/worker.controller.ts:3567-3603` | After an unassign, writes are blocked by the status check at `:3653`. Only read access to expenses remains. |
| 18 | SR-16 | P2 → P3 | partly wrong | `controllers/coupon.controller.ts:146-157, 192-195` | There is no per-user targeting in the Coupon model, so "targeted coupons leak" is wrong. Left: unauthenticated code enumeration on validate. |
| 19 | SR-18 | P2 → P3 | SUSPECTED | `utils/storage-urls.ts:86-101` | No reflecting endpoint was found, and object paths contain an uploader UUID. Not proven. |
| 20 | SR-22 | P2 → P3 | CONFIRMED | `controllers/admin.controller.ts:5831` | The TOTP secret is encrypted with `JWT_SECRET`. Mainly operational: rotating `JWT_SECRET` breaks every admin's 2FA. |
| 21 | SR-24 | P2 → P3 | CONFIRMED | `services/qr-login.service.ts`, `services/web-session-policy.ts` | QRLjacking needs the victim to type a code an attacker reads out to them. A web session can only read data and hold bookings. |
| 22 | SR-27 | P2 → P3 | CONFIRMED | `app.ts:191-203` | Bearer tokens only, no cookies, so a localhost origin gets nothing it could not get with curl. |
| 23 | SR-28 | P2 → P3 | CONFIRMED | `middleware/auth.middleware.ts:222` | Echoes "Invalid JWT signature" and similar. Reveals nothing secret. |
| 24 | SR-29 | P2 → P3 | CONFIRMED | `backend/package.json` (zod 3.x) | Bounded by the 1 MB body limit. |
| 25 | SR-31 | P2 → P3 | CONFIRMED | `android/app/src/main/res/xml/network_security_config.xml:11-16` | Only localhost and LAN IPs are allowed, and the release base URL is https. |
| 26 | SR-32 | P2 → P3 | CONFIRMED | `lib/core/network/api_config.dart:7-10` | Needs a mistaken release build. |
| 27 | SR-35 | P2 → P3 | CONFIRMED | `lib/features/profile/services/customer_fcm_service.dart:71` | An FCM token prefix and a workerId, not secrets. |
| 28 | SR-36 | P2 → P3 | CONFIRMED | `scripts/release/build_apks.ps1` (no `--obfuscate`) | Hardening only. |
| 29 | SR-37 | P2 → P3 | CONFIRMED | `pubspec.lock` | A discontinued transitive package with no advisory. |
| 30 | SR-34 | P2 → **dropped** | not proven | `lib/core/services/firebase_crash_reporting.dart:20-26` | No caller passes PII. Keep it only as a lint idea. |

## Top 5 with fix prompts

### SR-11 (config + Agent 2 backend)

1. **Founder first (no code):** turn on `login_step_up_enabled` in Admin → Feature flags before inviting workers.
2. **Agent 2:** in `backend/src/controllers/worker.controller.ts` add-payment-method and set-default handlers (around `:2783-2913`):
   - Write an audit row `WORKER_PAYOUT_DESTINATION_CHANGED` with only the last 4 digits.
   - Send the worker a push and an SMS.
   - In the payout request handler, refuse a payout to a destination added less than 24 hours ago (`PAYOUT_DESTINATION_COOLING`), and show "new destination" in the admin payout approval list.
   - No schema change: use `createdAt`.
   - Add tests.

### SR-26 (Agent 2 backend / ops scripts)

In `deploy/staging/backup.sh`, after a successful upload, delete bucket objects under `postgres/` older than `BACKUP_BUCKET_KEEP_DAYS` (default 30, with `aws s3 ls` and `aws s3 rm`). Then, in the same change:
- Document in `backend/POSTGRES_BACKUP_RESTORE_RUNBOOK.md` that an erasure is complete only once the backups older than it have expired.
- Add a one-time note to delete every dump taken before `20261219100000_mask_aadhaar_numbers` once the migration is verified.
- Do not touch the live database.

### SR-13 (Agent 2 backend)

In `backend/src/controllers/worker.controller.ts:1791-1836`, map timeline entries to `{ action, createdAt, actorRole }` only, with no `newState`, `reason` or `actorId`. For open-pool viewers (not the assigned worker), return no timeline. Add a test that a non-assigned worker gets no audit details.

### SR-25 (Agent 2 backend)

At `backend/src/controllers/auth.controller.ts:252` and `backend/src/controllers/worker.controller.ts:225`, log `phoneLast4: phone.slice(-4)` instead of `phone`. Then grep `backend/src` for any other `log.*({ phone` and fix those the same way.

### SR-17 (Agent 2 backend)

In `backend/src/routes/inventory.routes.ts:13-17`:
- Add `requireAdvancedModules` to every `/api/v1/admin/inventory/*` route, because inventory is listed as postponed (`backend/src/routes/admin.routes.ts:266`).
- Narrow `requireRole('ADMIN','STAFF')` to `requireRole('ADMIN')`. There is no `inventory` RBAC module yet, so do not invent one.
- Add tests that SUPPORT gets 403 or 404, and that the routes give 404 while `ADVANCED_MODULES=false`.
