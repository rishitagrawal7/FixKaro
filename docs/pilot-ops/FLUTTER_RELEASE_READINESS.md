# Flutter release readiness (customer and worker apps)

Branch `flutter-release-readiness`, from main `ef74711`. CI did not run (GitHub Actions is blocked on billing until about 1 Jan). Every check below was run locally with Flutter 3.50.4, the version CI uses.

## 1. Agent 1 journey items (docs/pilot-ops/PILOT_JOURNEY_AUDIT.md)

| ID | Status | What changed | Where |
|---|---|---|---|
| PJ-01 (P0) | FIXED (app side) | Every 25 s, while the app is in front and the worker is signed in and online, it refreshes the jobs. Only one request runs at a time. A new offer plays a sound and vibrates, and shows a "New job" bar. The poll pauses in the background and runs at once on return. FCM push setup is still the founder's (F). | `worker_job_poller.dart:58`, `worker_main_navigation.dart:37` |
| PJ-03 | PARTIAL | The poll notices a job that is cancelled, moved to another worker or given a new time, and tells the worker. The server still sends the worker no push for these (Agent 2). | `worker_job_poller.dart` (`diffWorkerJobs`) |
| PJ-05 | FIXED (app side) | An ASSIGNED job this phone has not accepted shows an Accept button above the normal trip buttons. The trip buttons are never hidden, because the server checks KYC and the cash limit before its "already accepted" answer. The server does not say whether a job was accepted, so the phone remembers its own accepts; a server flag is Agent 2. | `worker_repository.dart:820`, `worker_task_details_screen.dart:1379` |
| PJ-09 | FIXED (app side) | "Mark Paid" is hidden on cash bookings in both admin views, with a pointer to Cash Collection instead. | `admin_bookings_view.dart:361`, `admin_bookings_center_view.dart:649` |
| PJ-10 | NOT-DONE | It needs an admin "void" endpoint and the cash collection's id from the server (Agent 2). | – |
| PJ-12 | FIXED | "Payment due" is hidden for every paid status, including the server's `Paid in Cash`. After the server accepts "I paid in cash", the screen shows "waiting for the professional to confirm" instead of asking for the money again; this is remembered on the phone across restarts. | `booking_model.dart:636`, `active_booking_tracking_screen.dart:817`, web tracking view |
| PJ-11 | NOT-DONE (backend) | The server does not record a cash claim when a PENDING row already exists (Agent 2). | – |
| PJ-16 | FIXED | When the server refuses a status change that was queued offline, the job is put back to the server's state, the earnings it credited are taken back, and the job shows "needs attention". Only a 4xx refusal rolls back; a 5xx or a network error does not. | `worker_repository.dart:776`, `worker_offline_sync_service.dart:314` |
| PJ-17 | FIXED (app side) | The booking key now stays with the checkout (items, address, slot, coupon and payment method) and is kept on the phone until the booking succeeds. A retry after a 2G timeout, or after the app was killed, reuses it. The server-side duplicate check is Agent 2. | `cart_repository.dart:190`, `review_order_screen.dart:66` |
| PJ-19 | NOT-DONE (backend) | The search cannot match phone numbers until the server supports it (Agent 2). | – |
| PJ-22 | FIXED (app side) | Event codes now show as translated words; an unknown code shows "Job update". "Mark read" is remembered on the phone, because the server does not keep read marks yet. | `worker_repository.dart:2533`, `:1185` |
| PJ-23 | FIXED (app side) | No ID photo or KYC submit until the worker ticks a consent box, which has privacy and terms links next to it. The consent time is kept on the phone; storing it on the server is Agent 2. | `worker_kyc_screen.dart:490`, `widgets/worker_consent.dart` |
| PJ-43 | FIXED | A disclosure explains why location is used and when, before the system location prompt. It is asked once, and "Not now" means no tracking. | `worker_location_service.dart:357` |
| PJ-24 | NOT-DONE (founder) | The legal text is still marked as a draft. | – |

## 1b. Privacy items for Agent 1 (docs/pilot-ops/PRIVACY_DATAFLOW_AUDIT.md)

| ID | Status | What changed | Where |
|---|---|---|---|
| PV-03 | FIXED (app side) | Privacy and terms links on worker login, registration and profile, and on the customer checkout sign-in. The customer settings screen already had them. The consent checkbox before ID upload is under PJ-23. | `core/widgets/legal_consent.dart` (`LegalLinks`) |
| PV-04 | FIXED | A reason dialog comes before the notification prompt (both apps) and before the customer location prompt; the worker location disclosure is PJ-43. "Not now" means no system prompt. The customer app no longer asks for notifications before sign-in. | `legal_consent.dart` (`explainPermission`), both FCM services, `location_service_platform.dart`, `main.dart` |
| PV-08 | PARTIAL | Customer sign-up (OTP and Truecaller) needs "I am 18 or older" ticked, on both sign-in screens. It is kept on the phone. The server check and storing it are Agent 2. Workers already give a date of birth, which is checked on the phone. | `customer_login_screen.dart`, `customer_auth_gate.dart` |
| PV-10 | FIXED | Customer login links open the in-app text instead of https://fixkaro.in/privacy and /terms, which are not served. | `customer_login_screen.dart` |
| PV-20 / PV-21 | FIXED | The release build is HTTPS only (R1). There is no location foreground service in customer or admin (R7). | Android manifests |
| PV-13, PV-23, PV-24 | NOT-DONE | Grievance Officer contact (needs the founder's details), the Unsplash fallback image, and iOS usage strings. | – |

## 2. Release-build findings

| # | Finding | Status | Fix / where |
|---|---|---|---|
| R1 | Release builds allowed plain http to 10.0.2.2, localhost and two LAN IPs: the debug allowlist sat in `src/main`. | CONFIRMED, fixed | `src/main/res/xml/network_security_config.xml` is now HTTPS only. The allowlist moved to `src/debug/res/xml/`. |
| R2 | `API_BASE_URL` was used as given in release builds, so a release build could point at localhost or plain http. | CONFIRMED, fixed | In a phone release build an unsafe override is ignored and production is used (`api_config.dart:11`). |
| R3 | `debugPrint` writes to logcat in release, including the start of the FCM token, server errors and booking ids. | CONFIRMED, fixed | `configureReleaseLogging()` in all 3 entry points (`startup_guard.dart:10`). The token log line was removed. |
| R4 | Customer cold start waited for the profile request before the first frame, which on 2G means a long splash screen. | CONFIRMED, fixed | Capped at 3 s; the request finishes in the background (`main.dart:40`). |
| R5 | A start-up that throws (bad Firebase config, storage) left a white screen. | CONFIRMED, fixed | `runGuardedStartup` shows a screen with the error in plain words and Retry. Retry during a slow first start waits for it, so start-up never runs twice. Firebase init has an 8 s limit and the app runs without push if it fails (`startup_guard.dart:19`). |
| R6 | Android 12+ copies app data to a new phone even with `allowBackup="false"`. | CONFIRMED, fixed | `data_extraction_rules.xml` excludes everything. Encrypted tokens cannot be restored anyway. |
| R7 | The customer and admin apps asked for background location (foreground service) that only the worker uses. | CONFIRMED, fixed | The FGS permissions are worker-only, and geolocator's service is removed from customer and admin. |
| R8 | R8 keep rules covered Razorpay only. | SUSPECTED risk, rules added | Truecaller SDK and plugin, geolocator, Crashlytics line numbers, `dontwarn` for Play Core (`proguard-rules.pro`). Firebase, Maps and image_picker ship their own rules. Dart code (http, JSON) is not touched by R8. |
| R9 | The worker app label had no Hindi version, and the admin label was hard-coded. | CONFIRMED, fixed | `src/{customer,worker,admin}/res/values-hi/strings.xml`. The icon is still the same for all apps (founder asset). |
| R10 | Flutter 3.50.4 requires Gradle 9.3.1, but the wrapper pins 9.1.0. | CONFIRMED, not changed | `android/gradle/wrapper/gradle-wrapper.properties:5`. Bump it before the first 3.50.4 release build; it needs a download and a device check. |
| R11 | A release build fails by design without `android/key.properties` and a Maps key (gradle `doFirst`). Debug builds also need `google-services.json`. | Expected | No key or config files were created. |
| R12 | Plugins that apply the Kotlin Gradle Plugin (firebase_core, firebase_crashlytics, flutter_image_compress_common, truecaller_sdk) are flagged for a future Flutter break. | Note | Upgrade the plugins later. |
| R13 | `versionCode`/`versionName` come from `pubspec.yaml` `version: 1.0.0+1` for every flavor. | OK | Bump `+N` for each Play upload. The flavors have separate application ids, so they do not clash. |

Exported components: only `MainActivity` (the launcher) is exported in `src/main`. The merged manifest from plugins could not be checked without an APK (see section 4).

### Permissions, per app

| Permission | Customer | Worker | Why |
|---|---|---|---|
| INTERNET, ACCESS_NETWORK_STATE | yes | yes | The API; offline banners and the sync queue |
| ACCESS_FINE / COARSE_LOCATION | yes | yes | Customer: address pin. Worker: live location while on the way |
| POST_NOTIFICATIONS | yes | yes | Push on Android 13+ |
| CAMERA | yes | removed | Customer: QR sign-in on a computer. Worker photos use the system camera, which needs no permission |
| FOREGROUND_SERVICE (+_LOCATION) | removed | yes | Worker location with the screen off |
| WAKE_LOCK | (added by firebase_messaging) | same | Push delivery |

## 3. Low-end phone pass

- **Cold start:** R4 and R5 above. Worker background services already start after the first frame, each with a time limit.
- **Images:** network photos are now decoded at the size shown (`cacheWidth`), not at full camera resolution. This applies to service tiles, job photo strips, chat images and the home banner thumbnail.
- **Rebuilds:** a job refresh that changes nothing no longer notifies listeners (`worker_repository.dart:2558`), so the 25 s poll does not rebuild the job feed or the home screen (the comparison ignores order). The job feed already uses `ListView.builder`, and the customer tracking poll updates only its own widget.
- **Layout:** 10 busy screens were tested at 360x640 with 1.3x and 1.5x text (`test/low_end_layout_test.dart`). At 1.5x, the cart (`cart_screen.dart:281`) and checkout (`checkout_screen.dart:630`, plus the address badge) overflowed; both are fixed.
- **2G and offline:**
  - Requests time out after 15 s.
  - Booking has a 20 s limit, one submit at a time, and the same key on retry (PJ-17).
  - Worker accept is deduplicated while in flight. A timeout says "could not reach server", and the next poll shows the real state.
  - A refused offline action is rolled back (PJ-16).

## 4. Build verification

- `flutter build apk --debug --flavor customer` with 3.50.4 stops in two places:
  - The Gradle version check (R10).
  - With that check skipped, the Google Services step, because `google-services.json` is not in the checkout. That is correct: it is gitignored and was not created or copied here.
- A Gradle run that skipped only that step failed later inside the Android plugin's resource mapping.
- **No APK was produced, so there was no aapt/apkanalyzer inspection and there are no APK sizes.** To run it on the founder's machine, where `google-services.json` exists:
  `flutter build apk --debug --flavor customer -t lib/main.dart` and `--flavor worker -t lib/worker_main.dart`,
  then `aapt2 dump badging build/app/outputs/flutter-apk/app-customer-debug.apk` (package, permissions, minSdk) and `flutter build apk --analyze-size --target-platform android-arm64` (release, needs signing).

## 5. Device-only tests for the founder (in order)

| T | Test | Pass when |
|---|---|---|
| T1 | Worker: online, app in front, push off. Admin assigns a job. | Within 25 s: sound, "New job" bar, the job shows Accept. |
| T2 | Worker accepts an auto-offer, then waits 6 minutes. | The job stays theirs (not taken back). |
| T3 | Customer cancels an accepted job. | Within 25 s the worker sees "no longer yours". |
| T4 | FCM push: one test push to each phone, foreground and background. | Notification arrives; tapping it opens the job. |
| T5 | Truecaller 1-tap login on a phone with Truecaller (customer and worker client IDs set). | Signs in; with no Truecaller app, OTP is offered instead. |
| T6 | Worker KYC: tick consent, take the ID photo with the camera, submit. | The photo uploads; without the tick, the buttons stay disabled. |
| T7 | Worker first trip: tap "On the way". | The disclosure shows, then the system prompt. Location updates with the screen off, with a notification. |
| T8 | Customer map picker with the release Maps key. | The map shows tiles (not grey); the pin sets the address. |
| T9 | Release build on a real phone with `API_BASE_URL` pointing at staging over https. | Works; an http or LAN URL falls back to production. |
| T10 | Cash job: worker confirms cash. | The customer card turns "Paid in Cash" with no "Payment due". |
| T11 | Phone in Hindi, large font (Settings, font size max), 360-wide phone. | Labels show in Hindi; no clipped buttons on the cart, checkout or job screens. |
| T12 | 2G or airplane mode during "Place booking", then retry. | Exactly one booking. |
