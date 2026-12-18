# FixKaro Flutter UX Audit (Tier-2/3 India Pilot)

**Scope:** Read-only code audit of Customer and Worker Flutter apps (`C:\FixKaro\anti-wt`, branch `flutter-ux-audit` from `origin/main` `418ec7b`) for low-end Android devices (2–3 GB RAM, 320–360dp screens), weak 2G/3G networks, and Hindi-first users. No code, tests, configs, or DBs were modified. Every finding cites exact verified `file:line` locations; uninspected files are explicitly marked **UNVERIFIED**.

---

## Executive Summary & Top 15 Findings

Overall, FixKaro has a strong foundation (`FixKaroLocalization` `tr()` maps across 95+ screens, 15s/60s HTTP timeouts, `userMessage()` error mapping, and `X-Idempotency-Key` on `BookingSummaryScreen`), **but 15 high-impact P0/P1 gaps create real pilot risks** on low-end Hindi Android devices over flaky networks:

| # | Sev | App | Location (`file:line`) | What the User Sees | Suggested Fix | Effort |
|---|---|---|---|---|---|---|
| 1 | **P0** | Customer | `lib/features/booking/presentation/active_booking_tracking_screen.dart:894-907`, `booking_repository.dart:733-747` | Tapping "Paid in Cash" immediately marks booking `'Settled in Cash'` and shows success snackbar even if offline/failed (unawaited call, no double-tap guard at `:869`). | `await recordCashPaymentOnBackend`, disable button + show spinner, show error + Retry on failure. | S (1–2h) |
| 2 | **P0** | Customer | `lib/features/booking/presentation/active_booking_tracking_screen.dart:843-856`, `lib/features/customer/presentation/customer_payment_status_view.dart:91-98` | Rapid taps on "Pay Online" / "Retry Payment" fire duplicate `/payments/create-order` calls; `:96` calls `navigator.pop()` without `context.mounted`. | Add `_isPaying` state to disable button + show spinner; check `if (context.mounted)` before pop. | S (1h) |
| 3 | **P0** | Worker | `lib/features/worker/services/worker_photo_service.dart:11-42` vs `worker_kyc_screen.dart:80-95`, `worker_support_screen.dart:60-74`, `worker_task_details_screen.dart:1930-1946` | `compressForUpload()` is dead code (0 callers). Upload sites call `file.readAsBytes()` on up to 1600px images, causing slow 3G uploads and OOM crashes on 2GB RAM phones. | Route all `ImagePicker` files through `WorkerPhotoService.compressForUpload()` (<=500KB) and stream multipart upload from `File`. | S (2–4h) |
| 4 | **P0** | Worker | `lib/worker_main.dart:35`, `lib/features/worker/services/worker_fcm_service.dart:52-60,83,91,94` | Cold launch blocks `runApp()` on OS notification permission dialog, `getInitialMessage()`, `getToken()`, and HTTP `registerFcmToken` — freezing startup 5–15s on weak 3G. | Fire-and-forget `WorkerFcmService.initialize()` after `runApp()`; defer `_fcm.requestPermission()` until post-login dashboard. | S (1–2h) |
| 5 | **P0** | Worker | `lib/features/worker/services/worker_location_service.dart:197-206,215,249-272` | Runs continuous `getPositionStream` (`enableWakeLock: true`, 10s/15m) **and** a redundant `Timer.periodic(15s)` calling `getCurrentPosition(high)` simultaneously, causing heavy battery drain & overheating. | Remove redundant `Timer.periodic` poll (or use only as stale-fix fallback >45s); make `enableWakeLock` optional. | S (1–2h) |
| 6 | **P0** | Worker | `lib/features/worker/services/worker_offline_sync_service.dart:212-235,263-315` | (a) Sync loop overwrites `queueNotifier.value` with pre-loop `currentQueue`, dropping actions enqueued mid-sync, and breaks on `0`/`408` without scheduling a `Timer` retry. (b) Dedup by `(actionType, targetId)` drops multi-item expenses/proofs/checklists. | Merge `queueNotifier.value` by `id` post-loop, schedule retry `Timer`, and include item discriminator / skip dedup for multi-item actions. | M (0.5d) |
| 7 | **P0** | Worker | `lib/features/worker/data/worker_repository.dart:2184-2312,2323-2327,2416-2431,2461-2465` | On network failure, `createMaterialRequest`, `updateMaterialRequestStatus`, and `sendJobChatPhoto` return fake success; `fetchTaxDocuments`/`fetchJobReceipt` return hardcoded mock figures (`184500.0`). | Propagate `ApiException` / return `null`/`false` so UI shows real error + Retry instead of fake success/numbers. | S (2h) |
| 8 | **P0** | Worker | `lib/features/worker/data/worker_repository.dart:404-412,1239,1345-1358`, `worker_task_details_screen.dart:1518-1582` | Double-tapping "Confirm Cash Received" stacks dialogs and fires duplicate `confirmCashCollection` (no `_inFlightActions` lock or `Idempotency-Key`); `createPaymentPayout` has no `Idempotency-Key`; `requestPayout` uses 10s bucketed key that changes on 30s timeout retry. | Add `_inFlightActions` locks + stable per-attempt UUID `Idempotency-Key` + button loading state. | M (0.5d) |
| 9 | **P0** | Worker | `lib/features/worker/presentation/worker_registration_screen.dart:120,184`, `worker_repository.dart:355` | Registration passes local `_avatarPath` without uploading; `WorkerRepository` discards non-`http` paths, silently dropping the worker's profile photo. | Upload `_avatarPath` via `api.uploadFile('avatar', ...)` before `completeOnboarding`. | S (1–2h) |
| 10 | **P0** | Worker | `lib/features/worker/domain/worker_validators.dart:6-79` | All **18** form validators (name, phone, OTP, address, pincode, age, services) are hardcoded in English, shown to Hindi workers on login/OTP/registration/profile. | Replace literals with `tr('worker.validators.*')` and add `en`/`hi` keys to `strings_worker.dart`. | S (1–2h) |
| 11 | **P0** | Customer | `lib/app.dart:22-31,48,50,74,76,106` | `MaterialApp` lacks `locale`, `localizationsDelegates`, and `supportedLocales` (system pickers/tooltips stay English), and maintenance/force-update/offline banner strings are hardcoded English. | Wire `locale` & `AppLocalizations` delegates (like `worker_main.dart:68-78`) and use `tr()` for `:48-106`. | S (45m) |
| 12 | **P0** | Worker | `lib/features/worker/data/worker_api_client.dart:665,671,677,683,783,791`, `worker_error_helper.dart:31` | Network/timeout/5xx client messages are hardcoded English and `WorkerErrorHelper.friendlyMessage` passes raw backend `error.message` through in English. | Map `ApiException.code` in `WorkerErrorHelper` via `tr('worker.err_*')` (matching `userMessage()`). | M (2–4h) |
| 13 | **P0** | Worker | `lib/features/worker/presentation/worker_maintenance_screen.dart:59-70`, `lib/worker_main.dart:90-96` | Force-update screen hides Retry (`if (!isForceUpdate)`) and has **no Update / Play Store button** and no back/logout/support — total dead end. | Add Play Store "Update Now" button via `url_launcher` + "Check Again" button. | S (1h) |
| 14 | **P0** | Worker | `lib/features/worker/presentation/worker_dashboard_view.dart:423,430` | Profile Completion card ("Select Services", "Add Address & City") calls `onNavigateToTab(2)` (Earnings tab) instead of index `4` (Profile tab). | Change `onNavigateToTab(2)` to `onNavigateToTab(4)`. | XS (10m) |
| 15 | **P0** | Worker | `lib/features/worker/presentation/worker_task_details_screen.dart:1921,2004-2015` | "Complete Service" bottom sheet sets `isDismissible: false` and has **no Close/Cancel button**; worker without PIN yet is trapped. | Add a Close `IconButton` in sheet header (disabled only while submitting/uploading). | XS (15m) |

---

## 1. Hard-Coded English Strings & Localization Setup

### Existing Localization Setup
- **Custom `FixKaroLocalization` (`lib/core/services/localization_service.dart:7-83`)**: Singleton with `ValueNotifier<String> currentLanguageNotifier` supporting `'English'` (`'en'`) and `'Hindi (हिंदी)'` (`'hi'`). Merges `commonStrings` (`strings_common.dart`, 769 lines) and app-specific maps: `strings_customer.dart` (2,190 lines), `strings_customer_web.dart` (1,885 lines), `strings_worker.dart` (1,726 lines), plus `status_labels.dart:1-49` and `user_message.dart:1-69`.
- **`gen-l10n` ARB (`lib/l10n/app_en.arb`, `app_hi.arb`)**: 97 keys each (100 lines), complete parity for those 97 keys.
- **Wiring disparity**:
  - **Worker (`lib/worker_main.dart:65-78`)**: `MaterialApp` wires `locale`, `localizationsDelegates`, `supportedLocales`, and `WorkerLanguageVoiceService` (`worker_language_voice_service.dart:18,39-69`).
  - **Customer (`lib/app.dart:19-31`)**: `MaterialApp` listens to `currentLanguageNotifier`, **but omits `locale`, `localizationsDelegates`, and `supportedLocales`** — so Material date/time pickers and tooltips stay English.

### Hardcoded English Inventory (Verified Offending Files)
95+ presentation files already use `tr()` extensively; the files below contain verified user-visible hardcoded English strings:

| File | Hardcoded Count | Errors / Toasts / Dialogs / Validators | `tr()` Calls | Sample `file:line` & User-Visible Copy |
|---|---|---|---|---|
| `lib/features/worker/domain/worker_validators.dart` | 18 | 18 | 0 | `:6` `'Please enter your full name'`, `:13` `'Please enter your mobile number'`, `:32` `'Please enter the OTP'`, `:54` `'Please enter your pincode'`, `:67` `'You must be at least 18 years old'` |
| `lib/features/profile/data/notification_repository.dart` | 18+ | 18+ | 2 | `:33` `'Location Permission Needed'`, `:81` `'PIN Code Lookup Failed'`, `:98` `'Address Saved'`, `:129` `'Address Action Failed'` |
| `lib/features/worker/presentation/worker_verification_summary_screen.dart` | 7 | 0 | 10 | `:38-47` `'Not Started'`, `'Partially Verified'`, `'Rejected / Action Required'`, `'Documents Pending'`, `'Verified'`, `:79` `'Upload documents to begin verification.'` |
| `lib/app.dart` | 5 | 5 | 1 | `:48` `'Under Scheduled Maintenance'`, `:74` `'Update Required'`, `:106` `'No internet connection. Changes will sync when reconnected.'` |
| `lib/features/worker/data/worker_api_client.dart` | 5 | 5 | 0 | `:665` `'The request timed out...'`, `:671` `'Unable to connect to server...'`, `:791` `'An unexpected server error occurred...'` |
| `lib/features/worker/services/worker_location_service.dart` | 3 | 3 | 10 | `:229` `'Location permission was revoked.'`, `:234` `'Device GPS hardware was turned off.'`, `:239` `'GPS Stream Error: $err'` |
| `lib/features/booking/data/review_photo_upload_service.dart` | 3 | 3 | 0 | `:26` `'Maximum 3 photos allowed.'`, `:38` `'Photo ... exceeds the 5 MB size limit.'`, `:45` `'Photo ... has an unsupported format...'` |
| `lib/features/profile/data/referral_repository.dart` | 3 | 3 | 0 | `:73` `'Please enter a referral code.'`, `:85` `'Failed to apply referral code...'`, `:91` English share text |
| `lib/features/worker/presentation/worker_maintenance_screen.dart` | 3 | 3 | 1 (`l10n`) | `:23-28,68` English fallbacks if `AppLocalizations` is null |
| `lib/features/profile/data/profile_repository.dart` | 2 | 2 | 0 | `:169` `'Your account has been deleted.'`, `:174` `'Could not delete your account. Please try again.'` |
| `lib/features/worker/presentation/worker_kyc_screen.dart` | 1 | 1 | 37 | `:236` `'KYC document expiring within 30 days (...). Please renew soon.'` |
| `lib/features/worker/presentation/worker_customer_no_show_screen.dart` | 1 | 1 | 15 | `:103` `'No-show resolved. ₹150 credited.'` (note: `worker.customer_no_show.no_show_resolved_150` exists in `strings_worker.dart:118`) |
| `lib/features/booking/data/coupon_repository.dart` | 1 | 1 | 0 | `:53` `'Please enter a valid coupon code.'` |
| `lib/features/booking/data/razorpay_web_checkout.dart` | 1 | 1 | 0 | `:30` English checkout error message |
| `lib/features/worker/presentation/worker_tasks_view.dart` | 1 | 1 | 27 | `:131` `'Ensure backend is running.'` (inside `if (kDebugMode)`) |
| `lib/core/l10n/strings_common.dart` | 1 | 1 | N/A | `:48` `'truecaller.not_available'` has Hinglish in `'en'` map (`'Truecaller app install karein...'`) |
| `lib/features/worker/presentation/worker_service_selection_grid.dart` | 1* | 0 | 0 | `:25` `service.name` from `WorkerServiceCategory` (model localization UNVERIFIED) |

*Additional P1/P2 fixes:* Convert `FixKaroNotificationEvent` titles/bodies (`notification_repository.dart:33-155+`, Effort M) and `profile_repository.dart:169,174` / `referral_repository.dart:73-91` / `coupon_repository.dart:53` / `review_photo_upload_service.dart:26-45` to `tr()` (Effort S).

---

## 2. Weak-Network / Offline Handling & Duplicate Submit

### Verified Good Patterns
- `lib/core/network/api_client.dart:127-174,195-237` (`api_config.dart:56,341`): 15s request timeout, 60s upload timeout, single-flight token refresh lock (`_refreshing`), offline refresh preserves session (`:214`).
- `lib/features/booking/presentation/booking_summary_screen.dart:62,235,385,394`: Reuses `X-Idempotency-Key` across timeouts/network errors and clears on terminal 4xx/success; `_isSubmitting` guards submit.
- `lib/features/profile/presentation/customer_login_screen.dart:35,96-160,249`: `_isSubmitting` guard, 30s OTP cooldown, and `userMessage()` mapping.

### Remaining Weak-Network / Duplicate-Submit Findings
*(See Top Findings #1, #2, #6, #7, #8, #9 for P0s.)*
- **[P1] Cart checkout (`ReviewOrderScreen`) does not cache `bookingId` across payment retry** — `lib/features/cart/presentation/review_order_screen.dart:172-261`. If `createBookingFromApi` succeeds and `processPayment` fails, retrying creates a duplicate booking instead of reusing `_createdBookingId` (unlike `booking_summary_screen.dart:152,295`). **Fix:** Cache `_createdBookingId` on state. **Effort:** S (1–2h).
- **[P1] Offline/connection errors masquerade as empty states** — `lib/features/booking/presentation/bookings_list_view.dart:122-145` leaves `_syncErrorMessage = null` on `SocketException`/`ClientException`, showing "No Bookings Found" with no Retry; `lib/features/worker/presentation/worker_earnings_payout_screen.dart:54-74` & `worker_repository.dart:1213-1284` swallow errors so the retry UI at `:346-359` is unreachable; `lib/features/worker/presentation/worker_kyc_screen.dart:70-76,103-112,203` swallows `fetchKycStatus` errors (shows `NOT_SUBMITTED`) and clears `_docImageFile` on upload failure. **Fix:** Surface `userMessage` / error state + Retry button, and keep `_docImageFile` on upload error. **Effort:** S–M.
- **[P1] Home catalog silently falls back to hardcoded mock data offline** — `lib/features/home/presentation/home_screen.dart:91-108` sets `_catalogError = null` on catch. **Fix:** Show an offline/cached-data banner with Retry. **Effort:** S (1h).
- **[P1] Raw `e.toString()` shown in Trust Worker Verification** — `lib/features/booking/presentation/trust_worker_verification_screen.dart:43-47`. **Fix:** Use `userMessage(e)`. **Effort:** XS (<30m).
- **[P1] Worker OTP Resend ignores API failure & resets 30s timer** — `lib/features/worker/presentation/worker_otp_screen.dart:118-129`. **Fix:** Check `bool ok = await resendOtp(...)` before resetting timer/showing success. **Effort:** S (<30m).
- **[P1] Extra Work Quotes & Material Requests lose input on failure and allow duplicate submits** — `lib/features/worker/presentation/worker_extra_work_quotes_screen.dart:134-182` & `worker_material_requests_screen.dart:133-179` call `Navigator.pop(ctx)` *before* the API call, skip empty-field validation, and lack loading guards on status update buttons. **Fix:** Validate inputs, keep sheet open with spinner until resolved, add per-item in-flight guards. **Effort:** M.
- **[P1] Worker Dashboard Accept / Reject / Refresh lack loading & error handling** — `lib/features/worker/presentation/worker_dashboard_view.dart:227-235,1276-1278,1297-1312` (`_UrgentTaskCard` has no `_isAccepting` state; Reject/Refresh are unawaited). **Fix:** Add `_isAccepting` and `await` + error feedback. **Effort:** S.
- **[P1] `startTransit` queues 4xx server refusals offline; `createExpense`/`attachProof`/`updateChecklist` never queue offline** — `lib/features/worker/data/worker_repository.dart:890-901,1371-1456`. **Fix:** Check `_isServerRefusal(e)` in `startTransit`; enqueue the three job-detail mutations on transient network errors. **Effort:** S.
- **[P1] `worker_api_client.dart` `uploadFile` throws `TypeError` on malformed response & `arriveAtLocation` override is unguarded** — `lib/features/worker/data/worker_api_client.dart:635-694` casts `response['data']['url'] as String` without null-check; `worker_task_details_screen.dart:1468-1475` leaves `manualOverride: true` call outside `try/catch`. **Fix:** Validate `data['url']` and wrap override in `try/catch`. **Effort:** S.
- **[P2] Field issue report sheet lacks double-tap guard** — `lib/features/worker/presentation/worker_task_details_screen.dart:846-866`. **Fix:** Add `isSubmitting` in `StatefulBuilder`. **Effort:** S.

---

## 3. Low-End Device Risks (Media, Lists, Startup, Background, Permissions)

*(See Top Findings #3, #4, #5 for P0s.)*
- **[P1] Pre-`runApp()` sequential storage & session awaits delay first frame** — `lib/main.dart:29-46,72` and `lib/core/services/storage_service.dart:27,45-61` await sequential `SharedPreferences` + Android Keystore `FlutterSecureStorage` reads/writes + `ProfileRepository.onLoginSuccess()` before `runApp()`; `lib/worker_main.dart:29,39` also awaits `FixKaroStorageService.init()` and `WorkerConnectivityService.initialize()`. **Fix:** Parallelize independent init with `Future.wait()` and move `onLoginSuccess()` post-first-frame. **Effort:** M (0.5–1d).
- **[P1] Missing `cacheWidth` / `cacheHeight` on `Image.network` and `Image.asset`** — `lib/core/widgets/fixkaro_service_image.dart:415,420,433,441`, `lib/features/home/presentation/home_screen.dart:421,552,1869`, `lib/features/booking/presentation/job_photos_card.dart:47`, `lib/features/worker/presentation/worker_job_chat_screen.dart:271`, `lib/features/worker/presentation/worker_task_details_screen.dart:1008,2045,2051`. Full-res textures decode into Skia RAM for 50–130px tiles. **Fix:** Set `cacheWidth` scaled by `devicePixelRatio` (e.g. 200–400px). **Effort:** S (2–3h).
- **[P1] `shrinkWrap: true` + `NeverScrollableScrollPhysics()` inside `SingleChildScrollView` defeats virtualization** — `lib/features/home/presentation/home_screen.dart:242,901-917` (`GridView.builder` for all filtered services) and `lib/features/profile/presentation/rewards_wallet_screen.dart:381-385,480-484` (unbounded referrals & refund transactions). (Smaller bounded lists in `cart_screen.dart:284-286`, `checkout_screen.dart:223-225`, `worker_dashboard_view.dart:754-759` are P2.) **Fix:** Convert to `CustomScrollView` + `SliverGrid.builder` / `SliverList.separated`. **Effort:** M.
- **[P1] `Timer.periodic(10s)` tracking pollers do not pause on `AppLifecycleState.paused`** — `lib/features/booking/presentation/active_booking_tracking_screen.dart:77-81` & `booking_tracking_sheet.dart:70,130` keep polling in background. **Fix:** Add `WidgetsBindingObserver` to pause/resume on lifecycle change. **Effort:** S (2–3h).
- **[P1] Customer app asks `POST_NOTIFICATIONS` permission on cold launch** — `lib/main.dart:66` -> `lib/features/profile/services/customer_fcm_service.dart:30-38`. **Fix:** Defer until first booking or post-login. **Effort:** S (1–2h).
- **[P2] Shared `AndroidManifest.xml` declares `FOREGROUND_SERVICE_LOCATION` & `WAKE_LOCK` for Customer flavor too** — `android/app/src/main/AndroidManifest.xml:6-9,50-54`. **Fix:** Move to worker-flavor manifest. **Effort:** S (1h).
- **[P2] Nested `MaterialApp` inside `MaterialApp.builder` for Maintenance/Force-Update** — `lib/app.dart:37,63`. **Fix:** Return `Scaffold` directly. **Effort:** S (30m).

---

## 4. Accessibility Basics (Tap Targets, Contrast, Font Scaling, Small Screens)

- **[P1] Sub-48dp tap targets in Cart & Worker Task Details** — `lib/features/cart/presentation/cart_screen.dart:548-575` (`minimumSize: Size.zero, shrinkWrap` on "Edit" ~24dp tall; `EdgeInsets.all(6)` around 18dp `-`/`+` icons = `30x30dp`); `lib/features/worker/presentation/worker_dashboard_view.dart:376-378` (`Transform.scale(scale: 0.85, child: Switch(...))` + missing semantic label, P2); `worker_task_details_screen.dart:396-401` (`minimumSize: Size.zero, shrinkWrap` on GPS "Enable", P2). **Fix:** Enforce >= 48x48dp hit targets via `ConstrainedBox` / default `minimumSize`. **Effort:** XS–S.
- **[P1] Low contrast (< 3:1) white/amber foregrounds on `softFawn` / `warningAmber`** — `lib/features/customer/presentation/customer_payment_status_view.dart:101-104` & `customer_login_screen.dart:254` (white on `softFawn` `#D5B572` ≈ 1.98:1); `worker_tasks_view.dart:307-310,515`, `worker_task_details_screen.dart:842-843,1859-1860,2237`, `worker_dashboard_view.dart:532` (white/amber on `warningAmber`/`softFawn`). **Fix:** Use `FixKaroTheme.carbonBlack` (`#201F14`) or darken background to `#B45309`. **Effort:** S.
- **[P1] Vertical & horizontal overflows on 320–360dp screens / 1.3x+ font scaling** —
  - `lib/features/worker/presentation/worker_task_details_screen.dart:1993-2212` (`_showCompletionSheet` `Column` lacks `SingleChildScrollView`, overflows when PIN keyboard opens).
  - `lib/features/auth/qr/qr_scan_screen.dart:146-188` (`QrConfirmScreen` `Column` + `Spacer` overflows with keyboard/320dp; `_row` `Text(value)` unwrapped).
  - `lib/features/worker/presentation/worker_dashboard_view.dart:754-797` (`GridView.count` `childAspectRatio: 1.18` clips/overflows at 1.3x–2.0x font scale).
  - `lib/features/worker/presentation/cash_upi_earnings_screen.dart:166-174` (`dataRowMaxHeight: 40` clips scaled text).
  - Unwrapped `Row`s: `customer_invoice_view.dart:50`, `worker_main_navigation.dart:354-367`, `worker_otp_screen.dart:199-225`, `worker_earnings_payout_screen.dart:410-434,495-507`, `worker_task_details_screen.dart:524-540,788-797,1100-1118`, `worker_extra_work_quotes_screen.dart:245-295`, `worker_dashboard_view.dart:697,1004`, `worker_tasks_view.dart:440-457`.
  - **Fix:** Add `SingleChildScrollView`, remove fixed `dataRowMaxHeight`/`childAspectRatio`, wrap `Row` children in `Expanded`/`Flexible` or `Wrap`. **Effort:** M.
- **[P2] Fixed small fonts & `VisualDensity.compact`** — `home_screen.dart:437,439`, `active_booking_tracking_screen.dart:1451`, `booking_summary_screen.dart:774`, `checkout_screen.dart:1040`; `worker_tasks_view.dart:150-164` (`TabBar(isScrollable: false)` truncates 4 tabs on 320dp) & `:220-264` (empty state lacks scroll). **Fix:** Use `isScrollable: true`, `SingleChildScrollView`, and >=48dp button heights. **Effort:** S.

---

## 5. Dead Ends & Confusing Flows

*(See Top Findings #13, #14, #15 for P0s.)*
- **[P1] Empty Cart "Explore Services" is a no-op when opened as a Home tab** — `lib/features/cart/presentation/cart_screen.dart:219-225`, `home_screen.dart:217-218` (`popUntil((r) => r.isFirst)` does nothing on root tab). **Fix:** Pass `onExplorePressed` callback to switch `_currentTabIndex` to `0`. **Effort:** XS (<30m).
- **[P1] Step-Up OTP dialog: no Resend OTP, empty-OTP submit, misleading fallback body, generic offline error** — `lib/features/auth/step_up/step_up_dialog.dart:106-110,159-185,212-223` hides send button once `_otpSent == true` without Resend, defaults unknown purpose to `'step_up.body_delete'`, and maps `0`/`408` to `generic_error`. **Fix:** Add Resend OTP with cooldown, validate OTP length, handle `0`/`408`. **Effort:** S (1h).
- **[P1] Web QR Login Panel has no Retry button on `QrWebState.failed`** — `lib/features/auth/qr/web_qr_login_panel.dart:73-79` shows Retry only on `expired`, not `failed`. **Fix:** Add Retry `TextButton` calling `_controller.start()`. **Effort:** XS (<15m).
- **[P1] Logged-in but unregistered worker skips registration on restart** — `lib/worker_main.dart:104-106` routes directly to `WorkerMainNavigation` when `isLoggedInNotifier.value == true` without checking `isRegistered`. **Fix:** Route to `WorkerRegistrationScreen` if `!isRegistered`. **Effort:** S.
- **[P1] Arrived → Start Job OTP cancel leaves CTA stuck on "Arrived at Location"** — `lib/features/worker/presentation/worker_task_details_screen.dart:1457-1482`, `worker_repository.dart:2074-2085`. Cancelling the OTP prompt leaves local status `onTheWay`, re-running GPS arrival on next tap. **Fix:** Track `arrived` state and switch CTA to `"Enter Start Job OTP"`. **Effort:** M.
- **[P1] `RangeError` crash in Payouts tab when `details.length < 4`** — `lib/features/worker/presentation/worker_earnings_payout_screen.dart:525` (`padLeft(4).substring(length - 4)` on original `m['details']` length). **Fix:** Guard `d.length <= 4`. **Effort:** XS.
- **[P2] `QrConfirmScreen` done state has no Done button** — `lib/features/auth/qr/qr_scan_screen.dart:150-151`. **Fix:** Add "Done" `FilledButton`. **Effort:** XS.
- **[P2] Worker Task Details shows "Task not found" without spinner/retry from notification** — `lib/features/worker/presentation/worker_task_details_screen.dart:127-137`. **Fix:** Show loading/retry state while `_loadDetails()` runs. **Effort:** S.

---

## UNVERIFIED Files & Areas

The following files were **not** read in full during this audit (only automated string scans or partial reads were performed where noted) and remain **UNVERIFIED**:
- **Localization tables**: `lib/core/l10n/strings_customer_web.dart` (key parity with `strings_customer.dart` UNVERIFIED), `l10n.yaml`, `test/l10n_test.dart`, `lib/features/worker/domain/worker_service_model.dart`.
- **Customer `booking` / `home` / `profile` / `auth`**: `lib/features/home/presentation/service_content.dart`, `lib/features/auth/truecaller/truecaller_wiring.dart`, `lib/features/booking/presentation/{address_form_sheet,booking_confirmation_screen,booking_receipt_dialog,chat_screen,extra_work_quotes_card,late_fee_notice,map_location_picker_screen,payment_history_screen,payment_method_selector_card,payment_receipt_screen,report_issue_sheet,reschedule_booking_modal,safety_sheet,select_address_screen,select_schedule_screen,service_details_screen,warranty_claim_sheet}.dart`, `lib/features/profile/presentation/{customer_support_screen,legal_pages,notifications_screen,refund_policy_screen}.dart`, and `lib/features/profile/data/notification_repository.dart` (lines >160).
- **Worker `presentation` / `services` / `domain`**: `worker_accessibility_screen.dart`, `worker_activity_view.dart`, `worker_certificates_screen.dart`, `worker_documents_screen.dart`, `worker_earnings_dashboard_screen.dart`, `worker_incentives_screen.dart`, `worker_job_chat_screen.dart` (beyond line 271), `worker_job_receipt_screen.dart`, `worker_language_voice_screen.dart`, `worker_performance_screen.dart`, `worker_profile_view.dart` (beyond scanned lines), `worker_referrals_screen.dart`, `worker_reviews_screen.dart`, `worker_schedule_calendar_screen.dart`, `worker_security_sessions_screen.dart`, `worker_service_areas_screen.dart`, `worker_support_screen.dart` (beyond line 74), `worker_tax_document_screen.dart`, `worker_accessibility_service.dart`, `worker_job_reminder_service.dart`, `worker_earnings_view.dart` (lines >300), `worker_customer_no_show_screen.dart` (lines >250), `worker_material_requests_screen.dart` (lines >250), and `worker_dashboard_view.dart:1081` timer disposal.
- **Core services**: `customer_connectivity_service.dart` lifecycle disposal and `ProfileRepository.onLoginSuccess()` runtime duration.
