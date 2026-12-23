# Push notifications (FCM): founder setup and test T25

**Why this matters:** without working push, workers never see new jobs. That is PJ-01, a P0 in `PILOT_JOURNEY_AUDIT.md`. The worker app does not check for jobs on its own. Until every worker phone passes T25, use workaround W-01 (phone call + Dispatch board).

**Marks used here:**
- **VERIFIED-IN-CODE:** read in this repo's source.
- **UNVERIFIED:** Firebase console screens and wording change over time, so check them on the site.

## 1. What the code needs (VERIFIED-IN-CODE)

### Backend (server)

**Settings.** The backend reads these from `deploy/staging/staging.env`, declared in `backend/src/config/env.ts:61-64`:

| Setting | From the service-account JSON field | Used for |
|---|---|---|
| `FIREBASE_PROJECT_ID` | `project_id` | Push (`push.service.ts`: `https://fcm.googleapis.com/v1/projects/<id>/messages:send`) |
| `FIREBASE_CLIENT_EMAIL` | `client_email` | Signing in to Google (`google-auth.service.ts:12-18`) |
| `FIREBASE_PRIVATE_KEY` | `private_key` | Same. Written on **one line**, with `\n` where the line breaks are, inside double quotes. The code turns `\n` back into line breaks (`google-auth.service.ts:18`). |
| `FIREBASE_STORAGE_BUCKET` | your Firebase Storage bucket name | File uploads (KYC and job photos). Not needed for push, but the server's start-up check wants all four. |

**How it works:**
- Push is on only when the first three are set (`isPushConfigured()`, `push.service.ts:12`).
- The Google scopes requested are FCM and Cloud Storage (`google-auth.service.ts:23-24`).
- On a production server where any of the four is missing, the backend logs `FIREBASE_* is not fully set: push notifications and/or file uploads are OFF` at start (`backend/src/server.ts:56-57`).
- With push off, the new-job broadcast to workers is skipped silently (`worker-dispatch.service.ts:547-553`).

**What gets sent:**
- **Customer pushes:** "booking confirmed", and the status changes on the way, started, completed and cancelled. Each attempt is logged as a `NotificationDeliveryAttempt`, readable at `GET /api/v1/admin/communications/delivery-logs`.
- **Worker pushes:** a new job (to up to 20 eligible workers), an auto-offer, and an admin assign. **These are not logged anywhere** (PJ-01).

**Device tokens:**
- Each app registers its device token at login: customer `POST /api/v1/customer/notifications/fcm-token`, worker `POST /api/v1/worker/notifications/fcm-token`.
- **One token per user**: the last phone that registered wins (PJ-36). Each worker should use one phone.

### Apps (APKs)

- **Customer app:** starts Firebase from `lib/firebase_options.dart`.
- **Worker app:** starts Firebase from the Android `google-services.json` (`worker_fcm_service.dart:31` calls `Firebase.initializeApp()` with no options).
- **The build:**
  - The Android build applies the Google services plugin (`android/app/build.gradle.kts:7`), so it needs `android/app/google-services.json`.
  - That file must be the Firebase project's Android config, with app entries for **`in.fixkaro.customer`** and **`in.fixkaro.worker`** (`build.gradle.kts:61-70`). Add `in.fixkaro.admin` too, if the admin APK is ever built.
  - `google-services.json` is git-ignored (`.gitignore:25, 108, 115`): it stays on your build PC.
  - `scripts\release\build_apks.ps1 -CheckOnly` reports it if it is missing.
- **Android 13+** asks for the notification permission (`POST_NOTIFICATIONS`, `AndroidManifest.xml:9`). If the worker taps "Don't allow", no push will ever show.

**All three must be the same Firebase project:**
- the server's service account
- `google-services.json`
- `lib/firebase_options.dart`

A token from project A cannot be sent through project B's account. Compare the project ID in the three places yourself. Do not paste them anywhere.

## 2. Server setup (founder, once)

1. **Firebase console** (UNVERIFIED wording): Project settings → **Service accounts** → **Generate new private key**. This downloads a JSON file.
   - Treat it like a password.
   - Never put it in the repo, WhatsApp, email, chat, an AI assistant, or a screenshot.
2. **Copy the file to the server, never into the repo:**
   ```powershell
   scp .\fixkaro-sa.json ubuntu@<server>:~/fixkaro-sa.json
   ```
   Then delete the downloaded copy from your PC's Downloads folder, and keep the original only in your password manager or offline storage.
3. **On the server**, as the deploy user (not root, because the deploy scripts run as that user):
   - Open `~/fixkaro/deploy/staging/staging.env` in an editor (`nano`).
   - Fill `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL` and `FIREBASE_PRIVATE_KEY` from the JSON fields above. Put the key in double quotes, on one line, keeping the `\n` sequences exactly as they appear in the JSON.
   - Fill `FIREBASE_STORAGE_BUCKET`.
   - Do not echo or `cat` the values in the terminal.
4. **Lock the files and remove the copy:**
   ```bash
   chmod 600 ~/fixkaro/deploy/staging/staging.env
   shred -u ~/fixkaro-sa.json   # or rm, if shred is missing
   ```
   - `staging.env` is owner-only (mode 600), owned by the deploy user. The bootstrap and deploy scripts check this mode.
   - Making it root-only would break those scripts, which run as the deploy user.
5. **Restart only the backend so it reads the new values:**
   ```bash
   cd ~/fixkaro/deploy/staging && docker compose --env-file staging.env up -d backend
   ```
6. **Check the start-up log:**
   ```bash
   docker compose --env-file staging.env logs --tail 200 backend | grep -c "FIREBASE_\* is not fully set"
   ```
   This must print `0` for the latest start. If you see `1`, one value is missing.
   UNVERIFIED: whether Compose keeps the `\n` inside double quotes, or turns it into real line breaks. The code accepts both.

## 3. APK setup (founder or Agent 1, on the build PC)

1. Firebase console (UNVERIFIED wording): Project settings → **Your apps** → add the Android apps `in.fixkaro.customer` and `in.fixkaro.worker` if they are missing → download **`google-services.json`**.
2. Put it at `android\app\google-services.json`, then confirm git ignores it:
   ```powershell
   git check-ignore -v android/app/google-services.json
   ```
3. Build with `scripts\release\build_all.ps1` (or `build_apks.ps1`). Install the new APKs on every pilot phone.
4. On each phone, after the first login:
   - Allow **Notifications**.
   - Turn off battery optimisation for FixKaro Partner. UNVERIFIED: on Xiaomi, Realme, Oppo and Vivo this is usually under **Settings → Apps → FixKaro → Battery → No restrictions**, and also **Autostart: ON**.

## 4. Test T25: job alert on each worker phone

Run it on **every** worker phone before inviting users. Use a test customer account and a pincode/trade that matches the worker.

| Step | Do | Expected | Pass / Fail |
|---|---|---|---|
| 1 | Worker logs in, allows notifications, taps **Go Online**. Leave the app on the dashboard with the screen on. | – | |
| 2 | From a customer phone, book a cash job in the worker's trade and pincode. | The customer phone shows "Booking Confirmed" within 30 s. | [ ] [ ] |
| 3 | Watch the worker phone. | A new-job notification arrives within **30 s**, and the job shows in Jobs. | [ ] [ ] |
| 4 | Worker presses the home button and locks the phone. The customer books a second job. | The notification arrives within **30 s** on the locked screen. | [ ] [ ] |
| 5 | Admin → Communications → delivery logs (UNVERIFIED: visible only if that admin module is on). | The customer pushes from steps 2 and 4 show as delivered. | [ ] [ ] |
| 6 | Cancel both test bookings from Admin (no fee). Tell the worker by phone (W-08). | – | |

**Result:** only a PASS on steps 2-4 makes the worker phone "push OK". Otherwise the phone goes on the W-01 phone-call list.

### If it fails

| Symptom | Likely cause | Check or fix |
|---|---|---|
| The customer push fails too, and the backend log says `FIREBASE_* is not fully set` | Server values missing | Redo §2 steps 3-6. |
| Delivery log shows customer pushes as FAILED | Wrong key, a broken `\n` in the key, or a project mismatch | Re-copy the key exactly. Compare the project ID in all three places (§1). |
| The customer push works, but **no** worker push | Worker not eligible (not VERIFIED, offline, wrong trade or pincode, busy with another job, PJ-04, or over the ₹5,000 cash limit), or the worker app has no token | Check in Admin that the worker is VERIFIED, online, with the right trade and pincode, and no active job. Log out and back in on the worker app (this registers the token again). |
| Arrives with the screen on, but not when locked | Battery saver or autostart | §3 step 4. |
| Nothing on Android 13+ | Notification permission denied | Phone Settings → Apps → FixKaro Partner → Notifications → allow. |
| Worked on one phone, not another, for the same worker | One token per user: the last phone wins | Use one phone per worker, and log in again on that phone. |

**Never** paste the service-account JSON, the private key or a device token into a bug report or chat. Describe the symptom and the time instead.
