# FixKaro Real-Phone Test Plan (2 Android Phones + 1 Laptop)

**Purpose:** Pre-soft-launch verification checklist for Tier-2/3 India pilot on real Android hardware and web. Every claim below is anchored to verified `file:line` references from `origin/main` (`b470d28`). Items not implemented or not verifiable from source alone are marked **`UNVERIFIED`** or **`NOT IMPLEMENTED`**.

---

## 1. Test Rig & Accounts

- **Phone A (Truecaller-enabled Android):** Customer app + Worker app APKs installed; Truecaller app installed and signed in on a Customer phone number and (or separate SIM/profile) a Worker phone number.
- **Phone B (No-Truecaller Android):** Customer app + Worker app APKs installed; Truecaller **not** installed.
- **Laptop (Chrome):** Customer Web (`customer_web_main.dart`) + Admin Web (`admin_main.dart`).
- **Pre-seeded / test accounts:**
  - Customer phone (registered as `CUSTOMER`).
  - Worker phone (registered as `WORKER`, KYC verified).
  - Admin / Super-Admin credentials (do **not** record passwords or tokens in this document or bug reports).

---

## 2. Feature Flags to Switch On & How

All three auth/security flags default to `false` in `backend/src/controllers/admin.controller.ts:3354-3358` (`KNOWN_FLAG_KEYS`), `lib/features/auth/truecaller/truecaller_login.dart:9`, `lib/features/auth/qr/qr_login.dart:8`, and `backend/src/services/step-up.service.ts:6`.

| Flag Key | Default | What It Enables | Source Reference |
|---|---|---|---|
| `login_truecaller_enabled` | `false` | Truecaller 1-tap login button on Android Customer & Worker login + Truecaller option in Step-Up dialog | `admin.controller.ts:3356`, `truecaller_login_section.dart:31-32`, `step-up.controller.ts:107` |
| `login_qr_web_enabled` | `false` | QR login panel on Customer Web + "Scan to log in on web" in Customer App Profile | `admin.controller.ts:3357`, `web_qr_login_panel.dart:27`, `profile_screen.dart:398-413` |
| `login_step_up_enabled` | `false` | `STEP_UP_REQUIRED` (403) challenge for Bank/Payout/Delete actions | `admin.controller.ts:3358`, `step-up.service.ts:6,128-170` |

### How to Toggle Flags (from Admin Runbook & Admin UI)
1. **Before toggling:** Check `docs/ADMIN_RUNBOOK.md:3` and `docs/ITEM7_ADMIN_MODULE_FLAGS.md` — keep non-critical `admin_module_*` flags OFF unless required (`lib/core/config/admin_feature_flags.dart:1-66`).
2. **Via Admin Web UI (`lib/features/admin/presentation/admin_feature_flags_view.dart:34,50-119,140-209`):**
   - Sign in to Admin Web with an `ADMIN` / `SUPER_ADMIN` (or `config:manage`) account.
   - Open **Feature Flags** -> **Feature Controls** tab (`admin_feature_flags_view.dart:140-209`).
   - Toggle `login_truecaller_enabled`, `login_qr_web_enabled`, and `login_step_up_enabled` ON (`_handleToggle` calls `PATCH /api/v1/admin/feature-flags/:key`, `backend/src/routes/admin.routes.ts:556`, `admin.controller.ts:3478-3530`).
3. **Via API (alternative for ops):** `PATCH /api/v1/admin/feature-flags/:key` with `{ "enabled": true }` (requires `config:manage`, `admin.routes.ts:556`).
4. **Propagate to apps:** Cold-restart Customer & Worker apps and reload Customer Web so `FeatureFlagService` refreshes `GET /api/v1/config/flags` (`lib/core/services/feature_flag_service.dart:53-74`, `backend/src/routes/admin.routes.ts:553`).

---

## 3. Real-Phone Test Checklist

Mark `[x] PASS` or `[x] FAIL` and record device/OS/build + exact error in **Notes**.

| ID | Area & Case | Preconditions | Exact Steps | Expected Result | Required Flag(s) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| **T01** | **Truecaller 1-Tap Login (Customer)** | Phone A; Customer app logged out; Truecaller installed & signed in with Customer SIM. | 1. Open Customer Login (`customer_login_screen.dart:260`).<br>2. Tap `Continue with Truecaller` (`truecaller_login_section.dart:100`).<br>3. Approve Truecaller consent sheet. | Button disables with spinner while in flight (`truecaller_login_section.dart:103-106`); lands on Customer Home logged in (`truecaller_login.dart:170-208`). | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T02** | **Truecaller 1-Tap Login (Worker)** | Phone A; Worker app logged out; Truecaller signed in with Worker SIM. | 1. Open Worker Login (`worker_login_screen.dart:144`).<br>2. Tap `Continue with Truecaller`.<br>3. Approve Truecaller consent sheet. | Lands on Worker Dashboard logged in; `WorkerRepository.signInWithTruecaller` stores session (`truecaller_wiring.dart:24-41`). | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T03** | **No-Truecaller Message** | Phone B (no Truecaller app installed); Customer & Worker apps logged out. | 1. Open Customer Login and Worker Login on Phone B.<br>2. Observe login area below OTP button. | Truecaller button is **not** shown; `truecaller_unavailable_message` displays `tr('truecaller.not_available')` (`truecaller_login_section.dart:90-95`). *(Note: `strings_common.dart:48` shows Hinglish in `'en'` mode.)* OTP login works normally. | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T04** | **Role Rejection (Customer ↔ Worker)** | Phone A; Worker number in Truecaller / OTP on Customer app, and Customer number on Worker app. | 1. Attempt Truecaller (and OTP) login on Customer app using Worker phone.<br>2. Attempt Truecaller (and OTP) login on Worker app using Customer phone. | 1. Customer app rejects with `PHONE_REGISTERED_AS_WORKER` (`auth.controller.ts:443-445`, `truecaller_login_section.dart:68-70`).<br>2. Worker app rejects with `PHONE_REGISTERED_AS_CUSTOMER` (`worker.controller.ts:400-402`, `truecaller_login_section.dart:66-67`). | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T05** | **Remembered Device / `REVERIFY_REQUIRED`** | Phone A logged in (`device_install_id` sent as `x-device-id`, `step_up_coordinator.dart:51-81`, `api_client.dart:55,209`). | 1. Kill & reopen Customer/Worker app.<br>2. *(Optional new-device check)* Log in with same phone on Phone B, then refresh/use Phone A if session bound to different `deviceId`. | Same device reopens logged in without re-OTP (`session.service.ts:14,31-54`). Mismatched `deviceId` triggers `401 REVERIFY_REQUIRED` (`auth.controller.ts:578-593`). | None (core session) | `[ ] PASS` `[ ] FAIL` | |
| **T06** | **Step-Up on Bank Method & Payout (Worker)** | Phone A logged into Worker app (`worker_earnings_payout_screen.dart`). | 1. Add/update bank or UPI payout method (`POST/PATCH /worker/payments/methods`, `worker.routes.ts:185-186`).<br>2. Request a payout (`POST /worker/payouts/request`, `worker.routes.ts:190,193`). | `StepUpCoordinator` catches `403 STEP_UP_REQUIRED` (`step_up_coordinator.dart:14-47`), opens `StepUpDialog` (`step_up_dialog.dart:58-237`) with Truecaller 1-tap or OTP fallback, sends `x-step-up-proof` (300s TTL, `step-up.controller.ts:127-130`), and completes action. | `login_step_up_enabled = ON` (`login_truecaller_enabled = ON` for 1-tap) | `[ ] PASS` `[ ] FAIL` | |
| **T07** | **Step-Up on Account Delete (Customer & Worker)** | Phone A logged into Customer (`profile_screen.dart:1437-1505`) and Worker (`worker_profile_view.dart:961-1010`). *(Use disposable test accounts.)* | 1. Customer: Profile -> Delete Account -> confirm.<br>2. Worker: Profile -> Delete Account -> confirm. | Both trigger `requireStepUp('DELETE')` (`customer-profile.routes.ts:35-36`, `worker.routes.ts:262`) via `StepUpDialog`. If active bookings/cash due/open tickets exist, backend blocks deletion (`account-erasure.service.ts:43-112`); otherwise erases PII and logs out (`account-erasure.service.ts:254-290`). | `login_step_up_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T08** | **QR Web Login: Scan, Number Match, Approve** | Laptop on Customer Web login modal (`customer_web_auth_modal.dart:412`); Phone A logged into Customer app. | 1. Laptop shows QR + 3-digit `matchCode` (`web_qr_login_panel.dart:52-94`).<br>2. Phone A: Profile -> Scan QR (`profile_screen.dart:398-413`, `qr_scan_screen.dart:11-66`).<br>3. Enter 3-digit code on `QrConfirmScreen` (`:69-197`) -> tap Approve. | Laptop polls `POST /auth/qr/pairings/poll` every 2s (`qr_login.dart:46-125`), signs in with 7-day web session (`qr-login.controller.ts:125-145`). Wrong code 3x locks pairing (`QR_LOCKED`, `qr-login.service.ts:166-174`). | `login_qr_web_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T09** | **QR Web Login: Deny & Expiry** | Laptop shows QR modal; Phone A on `QrConfirmScreen`. | 1. Tap `Not me` (`qr_confirm_deny_btn`, `qr_scan_screen.dart:176`).<br>2. Generate new QR on Laptop and wait >120s (`PAIRING_TTL_SECONDS = 120`, `qr-login.service.ts:8`). | 1. Deny pops `QrConfirmScreen` without approving.<br>2. After 120s, Laptop transitions to `QrWebState.expired` with Refresh button (`web_qr_login_panel.dart:73-79`); scanning expired QR shows `QR_INVALID_OR_EXPIRED` (`qr_scan_screen.dart:101-114`). | `login_qr_web_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T10** | **QR Web Login: Held Web Booking Confirm in App** | Laptop signed in via QR Web Login (`ck: 'web'`). | Attempt to create a web booking and check Customer App for held-booking confirmation. | **NOT IMPLEMENTED / UNVERIFIED:** `docs/LOGIN_ARCHITECTURE.md:51` lists *"planned fix: web bookings wait for app confirmation"* as an open item; no held-booking routes/UI exist in `backend/src/` or `lib/features/customer_web/`. Verify whether web cash booking creates directly or is blocked by pilot policy. | `login_qr_web_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T11** | **Booking Happy Path (Quote → Book → Accept → Arrive → Start → Complete)** | Phone A (Customer) & Phone B (Worker, online & in service area). | 1. Customer: select service -> `BookingSummaryScreen` -> verify quote (`_loadQuote`, `:163-194`) -> Confirm Booking (`_handleConfirmBooking`, `:226-392`).<br>2. Worker: `WorkerTaskDetailsScreen` -> Accept (`:1345-1371`) -> Start Transit (`:1393-1412`) -> Arrived (`:1440-1486`) -> Start with 4-digit OTP (`:1825-1920`) -> Complete with 1–3 `AFTER_PHOTO`s + 4-digit PIN (`:1922-2230`). | Quote matches breakdown; booking created once with `X-Idempotency-Key` (`:235`); worker transitions `accepted` -> `onTheWay` -> `inProgress` -> `completed`. *(Note: `BEFORE_PHOTO` upload is `NOT IMPLEMENTED` at `worker_task_details_screen.dart:1964`.)* | None | `[ ] PASS` `[ ] FAIL` | |
| **T12** | **Cash Confirm (Customer & Worker, Double-Tap, Offline)** | Completed unpaid/cash booking on Phone A (Customer `active_booking_tracking_screen.dart:875-914`) and Phone B (Worker `worker_task_details_screen.dart:1518-1595`). | 1. Enable Airplane Mode on Phone A -> tap "Paid in Cash" -> confirm.<br>2. Reconnect Phone A -> double-tap "Paid in Cash" rapidly.<br>3. On Phone B (Worker): Airplane Mode -> tap `Confirm Cash Received` (`:1519`); then reconnect & double-tap -> confirm. | 1. Offline Customer shows error SnackBar (`could_not_reach_server`), does **not** mark `'Settled in Cash'`, keeps `X-Idempotency-Key` (`cash_payment_recorder.dart:24-35`, `booking_repository.dart:733-748`).<br>2. Online double-tap fires single in-flight request (`_cashRecorder.isRunning`).<br>3. Offline Worker fails `fetchCashDuePaise` with error (`:1560-1563`); online double-tap guarded by `_cashPromptOpen` (`:1533-1544`) + `_inFlightActions` (`worker_repository.dart:410-420`) with stable `X-Idempotency-Key` (`worker_api_client.dart:304-310`). | None | `[ ] PASS` `[ ] FAIL` | |
| **T13** | **Offline / Airplane Mode on Worker App** | Phone B (Worker) with an active `inProgress` job. | 1. Turn on Airplane Mode.<br>2. Observe `worker_main_navigation.dart:346-371` offline banner.<br>3. Toggle availability or add expense/status update (`worker_offline_sync_service.dart:203-256`).<br>4. Turn off Airplane Mode. | Red offline banner appears (`worker_main_navigation.dart:346-371`); Jobs tab badge shows pending count (`:437-458`); queue replays on reconnect (`worker_connectivity_service.dart:36-42`, `worker_offline_sync_service.dart:263-323`). *(Note: `WorkerPendingSyncBanner` at `worker_pending_sync_banner.dart:5-89` is unmounted.)* | None | `[ ] PASS` `[ ] FAIL` | |
| **T14** | **Reschedule & Cancel** | Confirmed booking (before `WORK_IN_PROGRESS` / `WORKER_ARRIVED`) on Phone A (Customer). | 1. Open Reschedule (`reschedule_booking_modal.dart:54-156`) -> pick future slot -> Confirm.<br>2. Cancel a confirmed booking (`active_booking_tracking_screen.dart:364-403`).<br>3. Try cancel when `WORKER_EN_ROUTE` vs `WORK_IN_PROGRESS`. | Reschedule updates slot; past IST dates rejected (`PAST_DATE_NOT_ALLOWED`, `booking.controller.ts:1467-1477`). Cancel succeeds before arrival (charges `cancellationFeePaise` if `WORKER_EN_ROUTE`, `:1863,1895`) and is blocked (`CANCELLATION_NOT_ALLOWED`, `:1787-1800`) once arrived/in progress. | None | `[ ] PASS` `[ ] FAIL` | |
| **T15** | **Admin Sessions Revoke** | Laptop on Admin Web (Super Admin); Customer/Worker or Staff session active. | 1. Staff force-logout: `POST /api/v1/admin/staff/:id/force-logout` (`admin.routes.ts:546`, `staff-access.controller.ts:721-765`).<br>2. Customer/Worker self-revoke others: `POST /customer/sessions/revoke-others` (`customer-profile.routes.ts:41`) or `worker.routes.ts:260`. | Target session `isActive` set to `false` and `STAFF_FORCE_LOGOUT` audited; revoked device loses access on next refresh/API call. *(Governance `DELETE /admin/governance/sessions/:id` at `governance.controller.ts:235-254` is memory-backed.)* | None | `[ ] PASS` `[ ] FAIL` | |
| **T16** | **Home / Background Interruptions (`singleTask`)** | Phone A during Truecaller consent sheet & active tracking (`active_booking_tracking_screen.dart:82-96`); Phone B during `onTheWay` GPS tracking (`worker_location_service.dart:163-283`). | 1. Press Android Home / switch apps mid-Truecaller consent, then return to app.<br>2. Press Home while Customer tracking is active for 30s, then return.<br>3. Press Home while Worker is `onTheWay`, then return. | `android:launchMode="singleTask"` (`AndroidManifest.xml:30`) resumes existing activity cleanly without duplicate stack. **`UNVERIFIED` on real Truecaller callback delivery across `singleTask` (`docs/LOGIN_ARCHITECTURE.md:60`).** Worker foreground notification stays active (`worker_location_service.dart:204-215`). | `login_truecaller_enabled = ON` (for step 1) | `[ ] PASS` `[ ] FAIL` | |
| **T17** | **Permissions Prompts (Notifications, Location, Camera)** | Freshly installed Customer (Phone A) and Worker (Phone B) apps (Android 13+). | 1. Cold-launch Customer & Worker apps (`customer_fcm_service.dart:30-38`, `worker_fcm_service.dart:52-60`).<br>2. Trigger location detect (`location_service_platform.dart:21-61`) and worker transit (`worker_location_service.dart:342-370`).<br>3. Customer: open QR scanner (`qr_scan_screen.dart:19,51-56`). Worker: open KYC camera (`worker_kyc_screen.dart:79-85`). | Notification & location prompts appear and handle grant/deny (`WorkerPermissionDialog` on worker deny, `worker_main_navigation.dart:372-411`). Customer QR scanner shows camera or `qr.scan_no_camera` on deny. **Watch:** `android/app/src/worker/AndroidManifest.xml:4` removes `CAMERA` permission — verify Worker KYC camera capture does not fail. | `login_qr_web_enabled = ON` (for QR camera) | `[ ] PASS` `[ ] FAIL` | |
| **T18** | **Hindi Language Switch & Persistence** | Customer app (`profile_screen.dart:320-323,1082-1165`) and Worker app (`worker_language_voice_screen.dart:144-148`). | 1. Switch language to `Hindi (हिंदी)` in Customer Profile and Worker Language screen.<br>2. Navigate booking/job screens and form validations.<br>3. Force-close & reopen both apps. | Language persists across restart (`localization_service.dart:31-44`, `worker_language_voice_service.dart:39-69`). Worker Material widgets follow `locale` (`worker_main.dart:67-80`); Customer `MaterialApp` omits `locale`/`localizationsDelegates` (`app.dart:19-28`) and `worker_validators.dart:6-79` shows English errors. | None | `[ ] PASS` `[ ] FAIL` | |

---

## 4. Bug Report Template

Copy one block per failure:

```markdown
### BUG-XXX: <Short Title>
- **Test Case ID:** T__
- **Device & OS:** <e.g., Redmi 9A / Android 11 / Truecaller vX / Chrome vY>
- **App & Build / Commit:** <Customer | Worker | Web | Admin> — `<git SHA>`
- **Flags Enabled:** `login_truecaller_enabled=__`, `login_qr_web_enabled=__`, `login_step_up_enabled=__`
- **Steps to Reproduce:**
  1. ...
  2. ...
- **Expected vs Actual:**
  - Expected: ...
  - Actual (exact text / status code / screenshot ref): ...
- **Severity:** P0 (Blocker) / P1 (High) / P2 (Medium)
- **Logs / Attachment (redact tokens/phones/secrets):**
```

---

## 5. Stop / Go Summary Table (Soft-Launch Gate)

| Failure Category | Blocks Soft Launch? | Gate Rule |
|---|---|---|
| **T01–T04 (Truecaller / OTP / Role Isolation)** | **YES (STOP)** if OTP login fails or Customer/Worker role cross-login succeeds; **NO (GO with flag OFF)** if only Truecaller `singleTask` fails and `login_truecaller_enabled` is kept `false` while OTP passes. | Never launch with broken role isolation or broken OTP. |
| **T06–T07 (Step-Up & Account Deletion)** | **YES (STOP)** if bank/payout/delete bypasses step-up when `login_step_up_enabled=ON` or deletes account with unpaid cash/active job. | Security & Play Store Data Deletion compliance blocker. |
| **T08–T10 (QR Web Login & Held Web Booking)** | **NO (GO with flag OFF)** if `login_qr_web_enabled` is kept `false` for mobile-only pilot; **YES (STOP)** if QR approves wrong user or held-booking risk (`docs/LOGIN_ARCHITECTURE.md:51`) is exposed with web bookings enabled. | Gate behind `login_qr_web_enabled = false` if web is not in pilot scope. |
| **T11–T12 (Booking Happy Path & Cash Confirm)** | **YES (STOP)** on any duplicate booking, broken OTP/PIN completion, or offline/failed cash confirm marking `'Settled in Cash'`. | Core revenue & trust blocker. |
| **T13–T14 (Worker Offline Sync, Reschedule, Cancel)** | **YES (STOP)** if offline actions are permanently lost on reconnect or terminal/in-progress jobs can be cancelled by customer without fee/guard. | Core field reliability blocker. |
| **T15–T17 (Admin Revoke, `singleTask`, Worker `CAMERA` Manifest)** | **YES (STOP)** if admin force-logout fails or `worker/AndroidManifest.xml:4` `CAMERA` removal breaks KYC photo capture on Android. | KYC onboarding & incident-response blocker. |
| **T18 (Hindi Persistence)** | **NO (GO with known P1s)** if core booking/job flows work in Hindi; **YES (STOP)** if language fails to persist or crashes UI. | Track `worker_validators.dart` & `app.dart` `locale` fixes as P1 fast-follow. |
