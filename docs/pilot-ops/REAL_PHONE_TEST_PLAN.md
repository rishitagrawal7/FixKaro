# FixKaro Real-Phone Test Plan (2 Android Phones + 1 Laptop)

**Purpose:** Pre-soft-launch verification checklist for Tier-2/3 India pilot on real Android hardware and web. Every claim below is anchored to verified `file:line` references from `origin/main` (`9e2215a`). Items not implemented or not verifiable from source alone are marked **`UNVERIFIED`** or **`NOT IMPLEMENTED`**.


**2026-12-23:** T25-T37 added from [`PILOT_JOURNEY_AUDIT.md`](PILOT_JOURNEY_AUDIT.md) §8 (checked against `main` @ `2cd384a`). T01-T24 are unchanged. Run them in the §3b order. Daily read-only server check: `scripts\ops\pilot_daily.ps1` (it replaces running `smoke.ps1` alone).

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
| `login_qr_web_enabled` | `false` | QR login panel on Customer Web + "Scan to log in on web" in Customer App Profile | `admin.controller.ts:3357`, `web_qr_login_panel.dart:27`, `profile_screen.dart:398-401` |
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
| **T03** | **No-Truecaller Message** | Phone B (no Truecaller app installed); Customer & Worker apps logged out. | 1. Open Customer Login and Worker Login on Phone B.<br>2. Observe login area below OTP button. | Truecaller button is **not** shown; `truecaller_unavailable_message` displays `tr('truecaller.not_available')` (`truecaller_login_section.dart:90-95`). *(Note: `strings_common.dart:48` is `'qr.err_mismatch'`; check `truecaller.not_available` in Hindi & English.)* OTP login works normally. | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T04** | **Role Rejection (Customer ↔ Worker)** | Phone A; Worker number in Truecaller / OTP on Customer app, and Customer number on Worker app. | 1. Attempt Truecaller (and OTP) login on Customer app using Worker phone.<br>2. Attempt Truecaller (and OTP) login on Worker app using Customer phone. | 1. Customer app rejects with `PHONE_REGISTERED_AS_WORKER` (`auth.controller.ts:443-445`, `truecaller_login_section.dart:68-70`).<br>2. Worker app rejects with `PHONE_REGISTERED_AS_CUSTOMER` (`worker.controller.ts:400-402`, `truecaller_login_section.dart:66-67`). | `login_truecaller_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T05** | **Remembered Device / `REVERIFY_REQUIRED`** | Phone A logged in (`device_install_id` sent as `x-device-id`, `step_up_coordinator.dart:51-81`, `api_client.dart:55,209`). | 1. Kill & reopen Customer/Worker app.<br>2. *(Optional new-device check)* Log in with same phone on Phone B, then refresh/use Phone A if session bound to different `deviceId`. | Same device reopens logged in without re-OTP (`session.service.ts:14,31-54`). Mismatched `deviceId` triggers `401 REVERIFY_REQUIRED` (`auth.controller.ts:578-593`). | None (core session) | `[ ] PASS` `[ ] FAIL` | |
| **T06** | **Step-Up on Bank Method & Payout (Worker)** | Phone A logged into Worker app (`worker_earnings_payout_screen.dart`). | 1. Add/update bank or UPI payout method (`POST/PATCH /worker/payments/methods`, `worker.routes.ts:185-186`).<br>2. Request a payout (`POST /worker/payouts/request`, `worker.routes.ts:190,193`). | `StepUpCoordinator` catches `403 STEP_UP_REQUIRED` (`step_up_coordinator.dart:14-47`), opens `StepUpDialog` (`step_up_dialog.dart:58-237`) with Truecaller 1-tap or OTP fallback, sends `x-step-up-proof` (300s TTL, `step-up.controller.ts:127-130`), and completes action. | `login_step_up_enabled = ON` (`login_truecaller_enabled = ON` for 1-tap) | `[ ] PASS` `[ ] FAIL` | |
| **T07** | **Step-Up on Account Delete (Customer & Worker)** | Phone A logged into Customer (`profile_screen.dart:1437-1505`) and Worker (`worker_profile_view.dart:961-1010`). *(Use disposable test accounts.)* | 1. Customer: Profile -> Delete Account -> confirm.<br>2. Worker: Profile -> Delete Account -> confirm. | Both trigger `requireStepUp('DELETE')` (`customer-profile.routes.ts:35-36`, `worker.routes.ts:262`) via `StepUpDialog`. If active bookings/cash due/open tickets exist, backend blocks deletion (`account-erasure.service.ts:43-112`); otherwise erases PII and logs out (`account-erasure.service.ts:254-290`). | `login_step_up_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T08** | **QR Web Login: Scan, Number Match, Approve** | Laptop on Customer Web login modal (`customer_web_auth_modal.dart:412`); Phone A logged into Customer app. | 1. Laptop shows QR + 3-digit `matchCode` (`web_qr_login_panel.dart:52-94`).<br>2. Phone A: Profile -> Scan QR (`profile_screen.dart:398-401`, `qr_scan_screen.dart:11-66`).<br>3. Enter 3-digit code on `QrConfirmScreen` (`:69-197`) -> tap Approve. | Laptop polls `POST /auth/qr/pairings/poll` every 2s (`qr_login.dart:46-125`), signs in with 7-day web session (`qr-login.controller.ts:125-145`). Wrong code 3x locks pairing (`QR_LOCKED`, `qr-login.service.ts:166-174`). | `login_qr_web_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T09** | **QR Web Login: Deny & Expiry** | Laptop shows QR modal; Phone A on `QrConfirmScreen`. | 1. Tap `Not me` (`qr_confirm_deny_btn`, `qr_scan_screen.dart:176`).<br>2. Generate new QR on Laptop and wait >120s (`PAIRING_TTL_SECONDS = 120`, `qr-login.service.ts:8`). | 1. Deny pops `QrConfirmScreen` without approving.<br>2. After 120s, Laptop transitions to `QrWebState.expired` with Refresh button (`web_qr_login_panel.dart:73-79`); scanning expired QR shows `QR_INVALID_OR_EXPIRED` (`qr_scan_screen.dart:101-114`). | `login_qr_web_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T10** | **Held Web Booking (`PENDING_APP_CONFIRM`)** | Laptop signed in via QR Web Login (`ck: 'web'`); Phone A logged into Customer Android app. | 1. On Laptop Customer Web, submit a booking (`POST /api/v1/bookings`).<br>2. On Phone A: open **Profile → Bookings to confirm** (`profile_screen.dart:406-414`, `Key('profile_web_bookings_entry')` → `PendingWebBookingsScreen`).<br>3. Test **Confirm booking** (`web_holds.confirm`); repeat with a second web booking and tap **Not me** (`web_holds.reject`); test waiting >15 min for expiry (`HOLD_TTL_MINUTES = 15`). | 1. Web returns `202 PENDING_APP_CONFIRM` (`booking_repository.dart:588-590`, `web-booking-hold.controller.ts:6-10,38-88`) and shows inline prompt (`user_message.dart:8`, `customer_web_booking_view.dart:764-776`).<br>2. App lists active holds (`GET /api/v1/customer/web-bookings`); **Confirm** creates booking once (`x-idempotency-key: webhold-<id>`, `:119-141`); **Not me** rejects (`:143-150`); >15m expires (`:91-105`); >3 pending returns `429 TOO_MANY_PENDING` (`:6-10,38-88`). | `login_qr_web_enabled = ON` (no separate hold flag; gated by `clientKind === 'web'`) | `[ ] PASS` `[ ] FAIL` | |
| **T11** | **Booking Happy Path (Quote → Book → Accept → Arrive → Start → Complete)** | Phone A (Customer) & Phone B (Worker, online & in service area). | 1. Customer: select service -> `BookingSummaryScreen` -> verify quote (`_loadQuote`, `:163-194`) -> Confirm Booking (`_handleConfirmBooking`, `:226-392`).<br>2. Worker: `WorkerTaskDetailsScreen` -> Accept (`:1345-1371`) -> Start Transit (`:1393-1412`) -> Arrived (`:1440-1486`) -> Start with 4-digit OTP (`:1825-1920`) -> Complete with 1–3 `AFTER_PHOTO`s + 4-digit PIN (`:1922-2230`). | Quote matches breakdown; booking created once with `X-Idempotency-Key` (`:235`); worker transitions `accepted` -> `onTheWay` -> `inProgress` -> `completed`. *(Note: `BEFORE_PHOTO` upload is `NOT IMPLEMENTED` in `worker_task_details_screen.dart:1964` — only `AFTER_PHOTO` exists.)* | None | `[ ] PASS` `[ ] FAIL` | |
| **T12** | **Cash Confirm (Customer & Worker, Double-Tap, Offline)** | Completed unpaid/cash booking on Phone A (Customer `active_booking_tracking_screen.dart:884,910-924`) and Phone B (Worker `worker_task_details_screen.dart:1557-1595`). | 1. Enable Airplane Mode on Phone A -> tap "Paid in Cash" -> confirm.<br>2. Reconnect Phone A -> double-tap "Paid in Cash" rapidly.<br>3. On Phone B (Worker): Airplane Mode -> tap `Confirm Cash Received` (`:1519`); then reconnect & double-tap -> confirm. | 1. Offline Customer fails `recordCashPaymentOnBackend`, does **not** mark `'Settled in Cash'`, keeps same `X-Idempotency-Key` for retry (`cash_payment_recorder.dart:18-39`, `booking_repository.dart:733-748`).<br>2. Online double-tap is blocked by `_cashRecorder.isRunning` (`:884`).<br>3. Offline Worker fails `fetchCashDuePaise` (`worker_repository.dart:397-402`, snackbar `:1560-1563`); online double-tap guarded by `_inFlightActions.add('cash:$taskId')` (`:410-411`) and reuses `_cashKeys['$taskId:$amountPaise']` (`:412-420`, `worker_api_client.dart:304-310`). | None | `[ ] PASS` `[ ] FAIL` | |
| **T13** | **Offline / Airplane Mode on Worker App (Multi-Action Queue)** | Phone B (Worker) with an active `inProgress` job. | 1. Turn on Airplane Mode -> observe `worker_main_navigation.dart:346-371` offline banner.<br>2. Enqueue multiple distinct actions offline (e.g. `UPDATE_JOB_STATUS` + `CREATE_EXPENSE` + `ATTACH_PROOF`, `worker_offline_sync_service.dart:334-367`).<br>3. Turn off Airplane Mode and watch sync. | Red offline banner appears (`worker_main_navigation.dart:346-371`); Jobs tab badge shows pending count (`:437-458`); queue deduplicates only identical `(actionType, targetId)` entries (`worker_offline_sync_service.dart:212-214`), backs off on `0`/`408` (`:294`), marks `409`/`422` conflict (`:295-298`), and re-runs if new actions arrive mid-pass (`:321-322`). *(`WorkerPendingSyncBanner` at `worker_pending_sync_banner.dart:5-6` remains unused.)* | None | `[ ] PASS` `[ ] FAIL` | |
| **T14** | **Reschedule & Cancel** | Confirmed booking (before `WORK_IN_PROGRESS` / `WORKER_ARRIVED`) on Phone A (Customer). | 1. Open Reschedule (`reschedule_booking_modal.dart:54-156`) -> pick future slot -> Confirm.<br>2. Cancel a confirmed booking (`active_booking_tracking_screen.dart:364-403`).<br>3. Try cancel when `WORKER_EN_ROUTE` vs `WORK_IN_PROGRESS`. | Reschedule updates slot; past IST dates rejected (`PAST_DATE_NOT_ALLOWED`, `booking.controller.ts:1467-1477`). Cancel succeeds before arrival (charges `cancellationFeePaise` if `WORKER_EN_ROUTE`, `:1863,1895`) and is blocked (`CANCELLATION_NOT_ALLOWED`, `:1787-1800`) once arrived/in progress. | None | `[ ] PASS` `[ ] FAIL` | |
| **T15** | **Admin Session List & Revoke (Customer, Worker, Staff)** | Laptop on Admin Web; Phone A Customer & Worker logged in. | 1. Admin Web → Customers (`admin_customers_view.dart:618-623`) → `admin_customer_sessions_btn` → inspect list, revoke one (`Sign out`) or all (`Sign out everywhere`) with reason.<br>2. Admin Web → Workers (`admin_workers_view.dart:117-122`) → `admin_worker_sessions_btn` → revoke with reason.<br>3. Staff force-logout: `POST /api/v1/admin/staff/:id/force-logout` (`admin.routes.ts:546`). | `AdminUserSessionsDialog` (`admin_user_sessions_dialog.dart:8-138`) calls `GET/PATCH /api/v1/admin/{customers,workers}/:id/sessions[/revoke]` (`admin.routes.ts:518-523`, `admin-user-sessions.controller.ts:10-80`), deletes `refreshToken` rows, marks `webLoginPairing` `DENIED` on revoke-all, audits `ADMIN_SESSION_REVOKED*`, and Phone A loses session on next refresh. | None | `[ ] PASS` `[ ] FAIL` | |
| **T16** | **Home / Background Interruptions (`singleTask`)** | Phone A during Truecaller consent sheet & active tracking (`active_booking_tracking_screen.dart:82-96`); Phone B during `onTheWay` GPS tracking (`worker_location_service.dart:154-282`). | 1. Press Android Home / switch apps mid-Truecaller consent, then return to app.<br>2. Press Home while Customer tracking is active for 30s, then return.<br>3. Press Home while Worker is `onTheWay`, then observe battery/GPS behaviour. | `android:launchMode="singleTask"` (`AndroidManifest.xml:30`) resumes existing activity cleanly without duplicate stack (**`UNVERIFIED`** on real Truecaller callback delivery across `singleTask`, `docs/LOGIN_ARCHITECTURE.md:60`). Worker foreground notification stays active; `Timer.periodic(15s)` skips `getCurrentPosition` unless `backupPollNeeded` (>30s since `_lastStreamFixAt`, `worker_location_service.dart:154-155,223-230,258-282`). | `login_truecaller_enabled = ON` (for step 1) | `[ ] PASS` `[ ] FAIL` | |
| **T17** | **Permissions Prompts (Notifications, Location, Camera)** | Freshly installed Customer (Phone A) and Worker (Phone B) apps (Android 13+). | 1. Cold-launch Customer & Worker apps (`customer_fcm_service.dart:30-38`, `worker_fcm_service.dart:49-105`).<br>2. Trigger location detect (`location_service_platform.dart:21-61`) and worker transit (`worker_location_service.dart:342-370`).<br>3. Customer: open QR scanner (`qr_scan_screen.dart:19,51-56`). Worker: open KYC camera (`worker_kyc_screen.dart:79-85`). | Notification & location prompts handle grant/deny (`WorkerPermissionDialog` on worker deny). Customer QR scanner shows camera or `qr.scan_no_camera`. **Watch:** `android/app/src/worker/AndroidManifest.xml:4-5` removes `CAMERA` permission (`tools:node="remove"`) — verify Worker KYC camera capture does not fail. | `login_qr_web_enabled = ON` (for QR camera) | `[ ] PASS` `[ ] FAIL` | |
| **T18** | **Hindi Language Switch, Validators & Errors** | Customer app (`profile_screen.dart:320-323,1082-1165`) and Worker app (`worker_language_voice_screen.dart:144-148`). | 1. Switch both apps to `Hindi (हिंदी)` and restart.<br>2. Submit blank/invalid Worker registration/OTP forms (`worker_validators.dart:6-82`).<br>3. Trigger a network/API error in Worker app (`worker_error_helper.dart:6-48`) and Customer Material date picker (`app.dart:39-41`). | Language persists across restart; both Customer (`app.dart:39-41`) and Worker (`worker_main.dart:78-80`) wire `locale` + `AppLocalizations` delegates; Worker validators (`worker_validators.dart:6-82`) and `WorkerErrorHelper.friendlyMessage` (`worker_error_helper.dart:6-48`) render in Hindi. | None | `[ ] PASS` `[ ] FAIL` | |
| **T19** | **Worker Cold Launch Offline / Slow 3G** | Phone B (Worker) in Airplane Mode or throttled 2G/3G. | 1. Force-stop Worker app, enable Airplane Mode, and launch app. | `runApp(const WorkerApp())` executes immediately (`lib/worker_main.dart:50`) before `unawaited(WorkerStartup.startBackgroundServices(...))` (`:53-58`); Firebase (`10s`), notifications (`20s`), and connectivity (`5s`) timeouts (`worker_startup.dart:11-52`) never block startup. | None | `[ ] PASS` `[ ] FAIL` | |
| **T20** | **Worker Honest "Unavailable" States (Tax & Job Receipt)** | Phone B (Worker) offline (Airplane Mode). | 1. Open **Tax & GST Document Center** (`worker_tax_document_screen.dart:47-51,91-109`).<br>2. Open **Digital Service Receipt** on a job (`worker_job_receipt_screen.dart:42-46,65-81`). | `fetchTaxDocuments`, `fetchTaxDocumentByYear`, `fetchJobReceipt` throw on failure (`worker_repository.dart:2198-2206`); both screens show `worker.data_unavailable` error + Retry UI instead of fabricated figures. | None | `[ ] PASS` `[ ] FAIL` | |
| **T21** | **Worker Registration Avatar Note & Photo Compression** | Phone B (Worker) on Registration, KYC, Support, and Job Completion. | 1. Pick avatar on `WorkerRegistrationScreen` (`:218-225`).<br>2. Pick large (>2 MB) camera/gallery photos in KYC (`worker_kyc_screen.dart:96`), Support (`worker_support_screen.dart:75`), and Complete Service (`worker_task_details_screen.dart:1960`). | 1. Registration displays `worker_registration_photo_note` (`photo_not_saved_yet`, `:218-225`).<br>2. KYC, Support, and Proof uploads call `WorkerPhotoService.bytesForUpload` / `compressForUpload` (`worker_photo_service.dart:9-51`, `<=500 KB`, `1024px`, EXIF stripped). | None | `[ ] PASS` `[ ] FAIL` | |
| **T22** | **Force-Update Screen, Cart Explore & Completion Sheet Close** | Worker force-update triggered (or simulated); Customer empty Cart tab; Worker `Complete Service` sheet open. | 1. On Worker Force-Update (`worker_maintenance_screen.dart:65-90`), tap `worker_update_now` and `worker_check_again`.<br>2. On Customer Home → Cart tab (empty), tap `Explore Services` (`cart_screen.dart:223-234`, `home_screen.dart:218`).<br>3. On Worker `Complete Service` sheet, tap `completion_sheet_close` (`worker_task_details_screen.dart:2031-2036`). | 1. Force-update renders Update Now (`openStore`) and Check Again buttons.<br>2. Cart `Explore Services` switches back to Home tab (`_currentTabIndex = 0`).<br>3. Close button (`Icons.close_rounded`) dismisses sheet when idle and is disabled while `isSubmitting || isUploading`. | None | `[ ] PASS` `[ ] FAIL` | |
| **T23** | **Payment Buttons Disabled While In Flight** | Phone A (Customer) with an unpaid booking on `ActiveBookingTrackingScreen` / `CustomerPaymentStatusView`. | 1. Tap `tracking_pay_online` (`active_booking_tracking_screen.dart:861-862`) or `tracking_retry_payment` (`:354-355`) or `payment_status_retry` (`customer_payment_status_view.dart:116-120`) on slow network and try tapping again immediately. | `_payBusy` / `_retrying` disables the button (`onPressed: null`) while the payment call is in flight (`active_booking_tracking_screen.dart:47-58`, `customer_payment_status_view.dart:20-34`), preventing duplicate order creation. | None | `[ ] PASS` `[ ] FAIL` | |
| **T24** | **`NODE_ENV` & Feature-Flag Pre-Flight Checks** | Laptop with `scripts/release/preflight_release.ps1` and `scripts/dev/pilot_check.ps1` + the server check `deploy/staging/server_env_check.sh`. | 1. On the laptop run `preflight_release.ps1 -ApiBaseUrl <url> -ServerEnvChecked -ServerSshKey <key>` (it runs `server_env_check.sh` on the server over SSH; add `-ExpectMode staging` on a staging-mode server).<br>2. Run `pilot_check.ps1 -BaseUrl <url> -Staging` (read-only: health and flags, `pilot_check.ps1:34-47`; it writes nothing and ends `INCOMPLETE (read-only)`, exit 2. Add `-Phone <test> -AllowWrites` only on staging if you also want the booking run). | Confirms `NODE_ENV=production`, `TRUST_PROXY` valid, `DATA_ENCRYPTION_KEY` present, `DEV_SKIP_OTP` & `ADVANCED_MODULES` not `true`, `admin_module_*` / `emergency_*` / `maintenance_mode` / `payment_youpi_enabled` OFF, and `new_bookings_enabled` ON (`production-guard.ts:41-112`, `env.ts:14,145`). | All kill-switches OFF; `new_bookings_enabled = ON` | `[ ] PASS` `[ ] FAIL` | |
| **T25** | **New-Job Alert (FCM) on Every Worker Phone** | Server FIREBASE_* set (`FCM_SETUP_AND_T25.md` §2); APKs built with `google-services.json`; Phone B Worker online, VERIFIED, trade + pincode matching. | 1. Worker app on the dashboard, screen on. 2. Phone A books a cash job in B's trade and pincode. 3. Lock Phone B, then book a second job. | B gets the new-job alert within **30 s** in both cases and the job is in Jobs. Phone A gets "Booking Confirmed". Full steps and diagnosis: `FCM_SETUP_AND_T25.md` §4. | none | `[ ] PASS` `[ ] FAIL` | Fail → that worker is on the W-01 phone-call list (`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`) |
| **T26** | **Cancel After Arrival** | Phone B arrived (Arrived pressed within 300 m) on a booking from Phone A. | 1. On Phone A, tap Cancel. | Expected after fix PJ-02: refused ("contact support"). **Today the app allows it (known, PJ-02):** check that support gets the worker's call and records the ₹100 visit credit (`PILOT_POLICIES.md` P3). | none | `[ ] PASS` `[ ] FAIL` | Workaround W-07 |
| **T27** | **Worker Told of Cancel / Reschedule** | Booking assigned to Phone B. | 1. Phone A cancels. 2. On a second booking, Phone A reschedules. | Expected after fix PJ-03: Phone B gets a "cancelled" alert, then a "new time" alert, within 1 min. **Today: no alert (known):** support must phone the worker (W-08). | none | `[ ] PASS` `[ ] FAIL` | |
| **T28** | **Two Jobs on Different Days** | Phone B has accepted a job for tomorrow 10:00. | 1. Offer B a job today at 16:00 and tap Accept. 2. Try an overlapping slot. | Expected after fix PJ-04: step 1 succeeds, step 2 is refused. **Today step 1 gets `WORKER_ALREADY_BUSY` (known):** confirm Admin Dispatch board can assign it (W-10). | none | `[ ] PASS` `[ ] FAIL` | |
| **T29** | **Auto-Offer After a Decline** | Phone A booking offered to worker 1, who declines; worker 2 (Phone B) gets the offer. | 1. Do not touch Phone B for 6 min. | Expected after fix PJ-05: B sees Accept/Decline (not "accepted"), the offer is not taken away early, and the customer gets at most one "assigned" push. **Today it shows "accepted" and is reclaimed after 5 min (known):** W-09. | none | `[ ] PASS` `[ ] FAIL` | |
| **T30** | **Admin Assign / Unassign / Reassign** | Laptop Admin; worker A has just accepted a booking. | 1. Admin assigns worker B on the bookings screen. 2. Admin Unassign. 3. Admin Dispatch board reassign to worker C. | Expected after fixes PJ-06/07/08: step 1 refused or warns, with a push to A; step 2 works; step 3 checks C and tells both workers. **Today steps 1 and 2 misbehave (known):** use only the Dispatch board (W-11). | none | `[ ] PASS` `[ ] FAIL` | |
| **T31** | **Cash Repair (Confirm / Void / Mark Paid)** | A completed cash booking where the worker did not tap "Cash received". | 1. Admin tries to confirm cash for the worker. 2. Admin tries to void a wrong confirmation. 3. Admin taps "Mark paid" on a cash booking. | Expected after fixes PJ-09/10: steps 1 and 2 work, with an audit entry; step 3 is refused. **Today: no admin confirm or void, and "Mark paid" falsely says success (known):** W-03, W-04. | none | `[ ] PASS` `[ ] FAIL` | Never press "Mark paid" on a live cash booking |
| **T32** | **Money Hub vs Cash Collection** | 3 completed and cash-confirmed test bookings. | 1. Compare Admin Money Hub cash collected and commission with the Cash Collection screen. | Expected after fix PJ-13: they match to the rupee. **Today Money Hub shows ₹0 (known):** use the cash table in `DAY1_FOUNDER_SHEET.md` (W-05). | none | `[ ] PASS` `[ ] FAIL` | |
| **T33** | **Silent Worker Flagged** | Phone B accepts a booking, then goes offline. | 1. Wait until slot start + 20 min. | Expected after fix PJ-15: Admin shows the booking as late without searching. **Today no flag (known):** check the Dispatch board every 30 min (W-09). | none | `[ ] PASS` `[ ] FAIL` | |
| **T34** | **Slow-Network Duplicate Booking** | Phone A throttled to 2G (or with a weak signal). | 1. Book. 2. Kill the app at the spinner. 3. Reopen and book the same slot again. | Expected after fix PJ-17: exactly one booking, and the second attempt says "you already have this booking". **Today two bookings are possible (known):** W-13. | none | `[ ] PASS` `[ ] FAIL` | |
| **T35** | **Address Edit on an Active Booking** | Booking assigned to Phone B. | 1. On Phone A, edit that address's house number or pincode. | Expected after fix PJ-18: refused while the booking is active. **Today the edit goes through (known):** W-14. | none | `[ ] PASS` `[ ] FAIL` | |
| **T36** | **Founder 10 pm Lookup** | A booking made yesterday; you know only the customer's phone. | 1. Admin global search by phone. 2. Open that customer's booking and its history. | Found within 2 searches, and the booking detail shows the history. (Bookings search by phone is fixed by PJ-19; the general audit screen shows only 100 rows, PJ-20.) | none | `[ ] PASS` `[ ] FAIL` | W-15 |
| **T37** | **Legal & Consent Screens** | Fresh installs of both apps. | 1. Worker registration and KYC. 2. Customer login. | Privacy and terms links open the final text, with no `[[FILL]]`. The worker gives consent before uploading ID, and the consent time is stored (after fix PJ-23). | none | `[ ] PASS` `[ ] FAIL` | W-17; founder fills `docs/legal/*` |

---

## 3b. Printable Pass / Fail Sheet (pilot-critical first)

Print this page. "Known" tests (T26-T35) describe today's gap: they pass when the workaround in [`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`](PILOT_KNOWN_ISSUES_WORKAROUNDS.md) works, until the code fix lands. Money and time rules: [`PILOT_POLICIES.md`](PILOT_POLICIES.md).

**Must pass before inviting users**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T25 | New-Job Alert (FCM) on Every Worker Phone | | [ ] | [ ] | | |
| T01 | Truecaller 1-Tap Login (Customer) | | [ ] | [ ] | | |
| T02 | Truecaller 1-Tap Login (Worker) | | [ ] | [ ] | | |
| T03 | No-Truecaller Message | | [ ] | [ ] | | |
| T04 | Role Rejection (Customer ↔ Worker) | | [ ] | [ ] | | |
| T11 | Booking Happy Path (Quote → Book → Accept → Arrive → Start → Complete) | | [ ] | [ ] | | |
| T12 | Cash Confirm (Customer & Worker, Double-Tap, Offline) | | [ ] | [ ] | | |
| T23 | Payment Buttons Disabled While In Flight | | [ ] | [ ] | | |
| T24 | NODE_ENV & Feature-Flag Pre-Flight Checks | | [ ] | [ ] | | |

**Money and repair: pass, or run the known workaround**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T31 | Cash Repair (Confirm / Void / Mark Paid) | | [ ] | [ ] | | |
| T32 | Money Hub vs Cash Collection | | [ ] | [ ] | | |
| T26 | Cancel After Arrival | | [ ] | [ ] | | |
| T27 | Worker Told of Cancel / Reschedule | | [ ] | [ ] | | |
| T29 | Auto-Offer After a Decline | | [ ] | [ ] | | |
| T33 | Silent Worker Flagged | | [ ] | [ ] | | |
| T28 | Two Jobs on Different Days | | [ ] | [ ] | | |
| T30 | Admin Assign / Unassign / Reassign | | [ ] | [ ] | | |

**Field reliability**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T13 | Offline / Airplane Mode on Worker App (Multi-Action Queue) | | [ ] | [ ] | | |
| T14 | Reschedule & Cancel | | [ ] | [ ] | | |
| T19 | Worker Cold Launch Offline / Slow 3G | | [ ] | [ ] | | |
| T34 | Slow-Network Duplicate Booking | | [ ] | [ ] | | |
| T35 | Address Edit on an Active Booking | | [ ] | [ ] | | |
| T16 | Home / Background Interruptions (singleTask) | | [ ] | [ ] | | |
| T17 | Permissions Prompts (Notifications, Location, Camera) | | [ ] | [ ] | | |
| T21 | Worker Registration Avatar Note & Photo Compression | | [ ] | [ ] | | |
| T22 | Force-Update Screen, Cart Explore & Completion Sheet Close | | [ ] | [ ] | | |
| T20 | Worker Honest "Unavailable" States (Tax & Job Receipt) | | [ ] | [ ] | | |

**Founder tools, admin and security**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T36 | Founder 10 pm Lookup | | [ ] | [ ] | | |
| T15 | Admin Session List & Revoke (Customer, Worker, Staff) | | [ ] | [ ] | | |
| T05 | Remembered Device / REVERIFY_REQUIRED | | [ ] | [ ] | | |
| T06 | Step-Up on Bank Method & Payout (Worker) | | [ ] | [ ] | | |
| T07 | Step-Up on Account Delete (Customer & Worker) | | [ ] | [ ] | | |
| T37 | Legal & Consent Screens | | [ ] | [ ] | | |

**Optional for a mobile-only pilot (QR off)**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T08 | QR Web Login: Scan, Number Match, Approve | | [ ] | [ ] | | |
| T09 | QR Web Login: Deny & Expiry | | [ ] | [ ] | | |
| T10 | Held Web Booking (PENDING_APP_CONFIRM) | | [ ] | [ ] | | |

**Language**

| ID | Test | Phone / build | PASS | FAIL | Tester, date | Notes |
|---|---|---|---|---|---|---|
| T18 | Hindi Language Switch, Validators & Errors | | [ ] | [ ] | | |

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
| **T08–T10 (QR Web Login & Held Web Booking)** | **NO (GO with flag OFF)** if `login_qr_web_enabled` is kept `false` for mobile-only pilot; **YES (STOP)** if QR approves wrong user or a web booking confirms without app approval (`PENDING_APP_CONFIRM`). | Gate behind `login_qr_web_enabled = false` if web is not in pilot scope. |
| **T11–T12, T23 (Booking Happy Path, Cash Confirm & Payment Locks)** | **YES (STOP)** on any duplicate booking/payment, broken OTP/PIN completion, or offline/failed cash confirm marking `'Settled in Cash'`. | Core revenue & trust blocker. |
| **T13–T14, T19–T22 (Worker Offline Sync, Reschedule/Cancel, UX Fixes)** | **YES (STOP)** if offline actions are lost, startup blocks offline, fake tax/receipt numbers appear, or `Complete Service` sheet traps the worker. | Core field reliability blocker. |
| **T15–T17, T24 (Admin Revoke, `singleTask`, `CAMERA` Manifest, `NODE_ENV`/Flags)** | **YES (STOP)** if admin session revoke fails, `worker/AndroidManifest.xml:4-5` `CAMERA` removal breaks KYC photo capture, or `T24` flags/env fail. | KYC onboarding, security & incident-response blocker. |
| **T18 (Hindi Persistence, Validators & Errors)** | **NO (GO with minor copy fix)** if core booking/job flows work in Hindi; **YES (STOP)** if language fails to persist or crashes UI. | Core Hindi validators & error messages now wired. |
| **T25 (Job Alert)** | **YES (STOP)** for any worker phone that fails, unless that worker is on the W-01 phone-call list and the founder accepts manual dispatch. | Without push, workers never see jobs (PJ-01). |
| **T26–T35 (Known Gaps)** | **NO (GO with workaround)** if the matching W-workaround is briefed and works; **YES (STOP)** if T31 shows "Mark paid" moving money on a real booking or T32 cash cannot be reconciled by hand. | `PILOT_KNOWN_ISSUES_WORKAROUNDS.md`. |
| **T36–T37 (Founder Lookup, Legal)** | **YES (STOP)** if `docs/legal/*` still has `[[FILL]]` when inviting users; T36 NO if W-15 works. | Legal readiness. |

## SOS panel (T38)

Run **T38** in [`DEVICE_TEST_PLAYBOOK.md`](DEVICE_TEST_PLAYBOOK.md) before inviting anyone. The SOS button alerts nobody: it offers Call 112, Call FixKaro support and Share my location.
