# Google Play Store Readiness Checklist — FixKaro Partner (Worker App)

**Package ID:** `in.fixkaro.worker`  
**Build Entrypoint:** `lib/worker_main.dart` (`--flavor worker`)

---

## 1. AndroidManifest & Location Permissions

| Permission | Status | Purpose |
|---|---|---|
| `INTERNET`, `ACCESS_NETWORK_STATE` | Kept | API sync, job offers, and offline-queue replay |
| `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` | Kept | Arrival GPS radius verification (300 m configurable) & active job navigation |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION` | Kept | `GeolocatorLocationService` (`foregroundServiceType="location"`) active **only** while a worker is `WORKER_EN_ROUTE` or `WORK_IN_PROGRESS` |
| `ACCESS_BACKGROUND_LOCATION` | **Removed** | Not required: active-job telemetry runs via an explicit Foreground Service with persistent notification and stops automatically on arrival/completion |
| `POST_NOTIFICATIONS` | Kept | High-priority job offer, cancellation, and reminder notifications (Android 13+) |
| `WAKE_LOCK` | Kept | Required by Firebase Messaging & foreground location telemetry |

---

## 2. Play Console Foreground Service (`location`) Declaration & Demo Video Script

### Declaration Text (Play Console → App Content → Foreground Service Permissions)
> FixKaro Partner uses a `location` foreground service (`GeolocatorLocationService`) strictly while a verified service partner has accepted a booking and is actively en route (`WORKER_EN_ROUTE`) or performing service (`WORK_IN_PROGRESS`). A persistent Android notification is shown throughout tracking so the customer can see live arrival ETA and the worker can verify arrival within the job radius. Tracking stops automatically when the worker arrives, completes, or cancels the job, and never runs when idle or offline.

### Demo Video Script (≤ 60 seconds, 1080p screen recording)
1. **0:00–0:10:** Open FixKaro Partner app on Android, show Home dashboard (`Online`), and point out no location notification is active in the status bar while idle.
2. **0:10–0:25:** Accept an incoming job offer and tap **Start Travel (`On the Way`)**. Grant foreground Location permission when prompted (no background "Allow all the time" prompt).
3. **0:25–0:40:** Pull down the Android notification shade to show the persistent foreground service notification (*"FixKaro Partner — Active job tracking"*). Lock the screen or switch apps briefly to show active-job continuity.
4. **0:40–0:55:** Return to the job screen, tap **I Have Arrived**, and show the persistent location notification automatically disappearing once tracking stops.

---

## 3. Google Play Data Safety Form Answers (`in.fixkaro.worker`)

| Category / Data Type | Collected | Shared | Purpose | Encrypted in Transit | User Can Request Deletion |
|---|---|---|---|---|---|
| **Personal Info:** Name, Phone number, Address, Pincode | Yes | No (only masked/relevant job info shown to assigned customer) | Account management, KYC, job dispatch | Yes (TLS 1.2+) | Yes (In-app Request Account Deletion) |
| **Financial Info:** Bank Account / UPI ID, Payout history, Cash-in-hand | Yes | Yes (Payout/Payment processor only) | Worker payouts & cash settlement | Yes (TLS + AES-256-GCM at rest) | Yes (after settling active jobs/balances) |
| **Government IDs (KYC):** Aadhaar/PAN document images | Yes | Yes (KYC verification vendor only) | Partner identity verification & safety | Yes (Signed URL + TLS) | Yes |
| **Location:** Approximate & Precise location | Yes | Yes (Customer sees live ETA during active job only) | Arrival verification, dispatch proximity, SOS safety | Yes (TLS) | Yes |
| **Photos:** Before/After job proof photos | Yes | Yes (Customer & Admin support for job proof) | Quality assurance & dispute resolution | Yes (Signed URL + TLS) | Yes |
| **App Activity & Diagnostics:** Crash logs, FCM token | Yes | Yes (Firebase Crashlytics / FCM) | Crash safety & push notifications | Yes (TLS) | Yes |

- **Data Encrypted in Transit:** Yes (`https://` enforced via `network_security_config`).
- **Offline Queue & Local Tokens:** Encrypted at rest using `flutter_secure_storage` keys and purged on logout, account deletion, and 401 refresh failure.
- **Account Deletion Path:** Available in-app (**Profile → Request Account Deletion**) and blocked cleanly if active jobs or pending payouts exist.
