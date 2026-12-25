# FixKaro Founder Step-by-Step Guide (Windows, Zero/Low Budget)

**Audience:** Founder (student, Windows laptop, near-zero budget).  
**Rule:** Follow the exact order in [`FOUNDER_CRITICAL_PATH.md`](./FOUNDER_CRITICAL_PATH.md). External portal steps cite the official portal/docs checked on **2026-12-18**; any UI label, price, quota, or review time not confirmed from an official page is marked **`UNVERIFIED`**. Never commit or print passwords, `.env` files, keystores, or `google-services.json`.

---

## 1. Release Keystore + 2 Offline Backups (Do First)

One upload keystore signs both `in.fixkaro.customer` and `in.fixkaro.worker`. See [`docs/RELEASE_KEYSTORE.md`](../RELEASE_KEYSTORE.md).

1. **Create the keystore** (from repo root in PowerShell):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\release\make_keystore.ps1 -WriteKeyProperties
   ```
   - Enter a strong keystore password (min 12 chars, hidden input, typed twice) and key password.
   - It writes `%USERPROFILE%\fixkaro-keys\fixkaro-upload.jks` (outside git) and `android\key.properties` (git-ignored) and prints your **Release SHA-1 / SHA-256** (`scripts/release/make_keystore.ps1:21-26,71-98`).
2. **Copy the Release SHA-1** into your notes (public value — safe to paste in Google Cloud / Firebase / Truecaller).
3. **Back up immediately to 2 places** (`docs/RELEASE_KEYSTORE.md:22-36`):
   - Copy `fixkaro-upload.jks` to an encrypted USB/external drive at home.
   - Attach `fixkaro-upload.jks` to a password-manager vault entry (*"FixKaro upload key"*) + save both passwords + alias `fixkaro-upload`. Never email or WhatsApp it.
4. **How Play App Signing uses it** *(Google Play Console docs, checked 2026-12-18: `https://play.google.com/console`)*:
   - You sign `.aab` locally with your **upload key**. Google Play re-signs APKs delivered to users with Google's **App Signing key**.
   - Play App Signing SHA-1 is therefore *different* from your upload SHA-1 (you will copy it in Step 7).
5. **Verify:**
   ```powershell
   keytool -list -v -keystore "$env:USERPROFILE\fixkaro-keys\fixkaro-upload.jks" -alias fixkaro-upload
   git check-ignore -v android/key.properties
   ```
   - Expect `fixkaro-upload` SHA-1 printed, and `git check-ignore` to output `.gitignore:22:android/key.properties`.

---

## 2. Google Maps API Key Restriction + Billing Budget Alert

Full reference: [`docs/KEY_RESTRICTION_CHECKLIST.md`](../KEY_RESTRICTION_CHECKLIST.md).

### A. Monthly Billing Budget Alert *(Google Cloud Billing docs, checked 2026-12-18: `https://console.cloud.google.com/billing`)*
1. Open `https://console.cloud.google.com/billing` → select your **Billing Account**.
2. Left menu → **Budgets & alerts** → **+ Create budget**.
3. Name: `FixKaro-Pilot-Budget` → Scope: select project `fixkaro-ff614` (`KEY_RESTRICTION_CHECKLIST.md:1`) → Time range: **Monthly** → Amount: **Specified amount** (e.g. your safe student cap; free Maps tier exact credit `UNVERIFIED` here).
4. Set **Threshold rules** to `50%`, `90%`, `100%` → enable email alerts to Billing Admins → **Save**.

### B. Restrict Maps SDK Key *(Google Cloud Credentials docs, checked 2026-12-18: `https://console.cloud.google.com/apis/credentials`)*
1. Open `https://console.cloud.google.com/apis/credentials` → open your Maps API key (or **+ Create Credentials → API key**).
2. **Application restrictions → Android apps → + Add an item** for each row (`KEY_RESTRICTION_CHECKLIST.md:14-22,64`):
   - `in.fixkaro.customer`, `in.fixkaro.worker`, `in.fixkaro.admin` × **debug SHA-1** (from `cd android; .\gradlew signingReport`).
   - `in.fixkaro.customer`, `in.fixkaro.worker`, `in.fixkaro.admin` × **release SHA-1** (from Step 1).
   - *(Later, after Step 7)* add **Play App Signing SHA-1** for all three.
3. **API restrictions → Restrict key** → select **Maps SDK for Android** (`maps-android-backend.googleapis.com`) only (`KEY_RESTRICTION_CHECKLIST.md:65`) → **Save** (takes up to 5 minutes).
4. **Verify:** Set `$env:GOOGLE_MAPS_API_KEY = "<your key>"` and run a release/staging build (`deploy/staging/build-android.ps1:23-25`); map tiles load on a phone.

---

## 3. Firebase Worker App (`in.fixkaro.worker`) + `google-services.json`

Needed for worker push job offers & Crashlytics (`KEY_RESTRICTION_CHECKLIST.md:17,20,70-74`). *(Firebase Android setup docs, checked 2026-12-18: `https://console.firebase.google.com/`)*

1. Open `https://console.firebase.google.com/` → open project `fixkaro-ff614` (`KEY_RESTRICTION_CHECKLIST.md:1`).
2. Click gear icon → **Project settings** → **Your apps** → **Add app → Android** (if `in.fixkaro.worker` is not already listed).
3. Enter Android package name: `in.fixkaro.worker`.
4. Add **SHA-1** certificates (Debug SHA-1 from `.\gradlew signingReport`, plus **Release SHA-1** from Step 1; later add Play App Signing SHA-1 from Step 7 via **Add fingerprint**).
5. Click **Download `google-services.json`** *(re-download every time you add a new SHA-1!)*.
6. Save the file strictly at:
   ```text
   android\app\src\worker\google-services.json
   ```
   *(Already ignored by `.gitignore:108,115`.)*
7. **Verify (never skip):**
   ```powershell
   git check-ignore -v android/app/src/worker/google-services.json
   git status --short
   ```
   - `git check-ignore` must exit `0` (`android/app/src/*/google-services.json`), and `git status` must NOT show `google-services.json`.

---

## 4. Truecaller Developer Account & 6 App Registrations

Full flow & test cases: [`docs/TRUECALLER_SETUP.md`](../TRUECALLER_SETUP.md). *(Truecaller OAuth SDK docs, checked 2026-12-18: `https://sdk-console-noneu.truecaller.com/login`)*

1. Sign up / log in at `https://sdk-console-noneu.truecaller.com/sign-up` (or `/login`) with a team email (`TRUECALLER_SETUP.md:14`).
2. Click **Create Project** → name `FixKaro` → pick business category (`UNVERIFIED` exact dropdown label).
3. Click **Add Credential → Android** and register all **6** `(package, SHA-1)` combinations (`TRUECALLER_SETUP.md:16-23`; admin app `in.fixkaro.admin` is NOT registered):
   - **#1 & #4 (Debug):** `in.fixkaro.customer` and `in.fixkaro.worker` with Debug SHA-1 (`cd android; .\gradlew signingReport` → `customerDebug` / `workerDebug` `SHA1`).
   - **#2 & #5 (Release / Upload):** `in.fixkaro.customer` and `in.fixkaro.worker` with Release SHA-1 (from Step 1).
   - **#3 & #6 (Play App Signing — after Step 7):** Play Console → select app → **Release → Setup → App integrity** (or *Play App signing*) → copy **App signing key certificate → SHA-1** for both apps.
4. **Where Client IDs go in this repo** (`TRUECALLER_SETUP.md:34-36`, `android/app/build.gradle.kts:33-35,66,72`, `android/app/src/main/AndroidManifest.xml:25-26`):
   - **Local Android builds** (`android/local.properties`, git-ignored — do NOT edit `AndroidManifest.xml`, it already reads `${TRUECALLER_CLIENT_ID}`):
     ```properties
     TRUECALLER_CLIENT_ID_CUSTOMER=<customer_client_id>
     TRUECALLER_CLIENT_ID_WORKER=<worker_client_id>
     ```
   - **Backend server** (`deploy/staging/staging.env` / production env): set `TRUECALLER_CLIENT_ID_CUSTOMER=...` and `TRUECALLER_CLIENT_ID_WORKER=...`.
   - **Enable flag:** Admin web → App Control → `login_truecaller_enabled` = `ON` (`TRUECALLER_SETUP.md:43`).
5. **Verify:** Install release/internal build on a phone with Truecaller installed (`REAL_PHONE_TEST_PLAN.md` T01–T02). *(Quotas, cost, and review time: `UNVERIFIED` — not stated in Truecaller docs.)*

---

## 5. `DATA_ENCRYPTION_KEY` Generation + 2 Backups

Required 32-byte key (`production-guard.ts:56-57`); without it encrypted bank details cannot be decrypted (`docs/STAGING_RUNBOOK.md:61-65`, `docs/MIGRATION_RUNBOOK.md:25-45`).

1. **Generate on Windows PowerShell** (or on Linux server with `openssl rand -base64 32`):
   ```powershell
   [Convert]::ToBase64String([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
   ```
2. **Back up immediately in 2 separate places** (before pasting into server `staging.env`):
   - Password manager entry (*"FixKaro DATA_ENCRYPTION_KEY"*).
   - Offline encrypted USB drive / sealed paper backup.
   - **Never** commit it to git or print it in logs/screenshots.

---

## 6. AWS Lightsail Mumbai + Domain + HTTPS

Follow [`docs/STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md) in this exact order. Estimated cost: ~$13–16/mo (`STAGING_RUNBOOK.md:9-15`). *(AWS Lightsail docs, checked 2026-12-18: `https://lightsail.aws.amazon.com`)*

1. **Create instance:** `https://lightsail.aws.amazon.com` → check top-right region is **Mumbai (`ap-south-1`)** → **Create instance** → **Linux/Unix** → **OS Only → Ubuntu 24.04 LTS** → **$12 plan (2 GB, 2 vCPU)** → name `fixkaro-staging` → **Create instance**.
   - *Verify:* Instance status turns **Running**.
2. **Static IP + Firewall:** Instance → **Networking** → **Create static IP** / attach to `fixkaro-staging` → **IPv4 Firewall**: keep **SSH (22)** but restrict it to **your IP** (and do the same in the IPv6 firewall, or turn IPv6 off), **Add another rule → HTTP (80)**, **HTTPS (443)** → **Save**.
   - *Verify:* Networking tab shows attached static IP and ports `22, 80, 443` only.
3. **Automatic snapshots:** Instance → **Snapshots** → turn ON **Automatic snapshots** (`STAGING_RUNBOOK.md:31`).
4. **DNS A records:** At your domain registrar, add 3 **A** records pointing to the static IP: `staging`, `staging-admin`, `staging-api` (`STAGING_RUNBOOK.md:33-34`).
   - *Verify (Windows PowerShell):* `nslookup staging-api.<your-domain>` returns your Lightsail static IP.
5. **Backup bucket:** Lightsail → **Storage → Create bucket** → Mumbai → **$1 plan** → **Permissions → Access keys → Create access key** (copy secret once).
6. **Server setup + env (`STAGING_RUNBOOK.md:40-69`):** SSH via browser console, install Docker, clone repo, `cd deploy/staging`, copy `staging.env.example` → `staging.env` and `backup.env.example` → `backup.env`, fill generated secrets + Step 5 `DATA_ENCRYPTION_KEY`, `chmod 600 staging.env backup.env`.
7. **Build & upload web apps from Windows (`STAGING_RUNBOOK.md:70-75`):**
   ```powershell
   .\deploy\staging\build-web.ps1 -Domain <your-domain> -RazorpayKeyId rzp_test_xxxxxxxx
   scp -i <key.pem> -r deploy\staging\web ubuntu@<static-ip>:~/fixkaro/deploy/staging/
   ```
8. **Backup → Migrate → Start (`STAGING_RUNBOOK.md:77-90`, `AUTO_MIGRATE_ON_BOOT=false`):**
   ```bash
   chmod +x backup.sh restore-test.sh migrate.sh
   mkdir -p backups && chmod 750 backups
   docker compose --env-file staging.env up -d postgres redis sms-stub
   ./backup.sh && ./migrate.sh --yes-destructive && ./migrate.sh --dry-run   # --yes-destructive: first install, empty database
   docker compose --env-file staging.env up -d --build
   ```
   - *Verify:* `curl -fsS https://staging-api.<your-domain>/ready` returns `200` (`{"status":"ready",...}`).
9. **Admin, zones, smoke test & restore test (`STAGING_RUNBOOK.md:92-123`):** Create super-admin, add Gwalior pincodes (`474001`), set Razorpay test webhook, run `smoke.mjs` (`SMOKE TEST PASSED`) and `./restore-test.sh` (`RESTORE TEST PASSED`), add daily `crontab -e` job.

---

## 7. Play Console Personal Account + 12-Tester 14-Day Closed Test

*(Google Play Console docs, checked 2026-12-18: `https://play.google.com/console`)*

1. **Create Personal Developer Account:** Open `https://play.google.com/console` → choose **Personal** account → pay **US$25 one-time fee** (credit/debit card; prepaid cards not accepted) → complete identity verification (government ID + matching legal name/address/phone/email). *(Verification review time: `UNVERIFIED`.)*
2. **Prepare Store & Compliance Forms from `docs/playstore/`** (do not retype — copy from):
   - Store copy: [`docs/playstore/LISTING_TEXT.md`](../playstore/LISTING_TEXT.md)
   - Data safety: [`docs/playstore/DATA_SAFETY_ANSWERS.md`](../playstore/DATA_SAFETY_ANSWERS.md)
   - Permissions & Foreground service text: [`docs/playstore/PERMISSIONS_JUSTIFICATION.md`](../playstore/PERMISSIONS_JUSTIFICATION.md) + `<= 60s` location demo video ([`docs/PLAY_STORE_CHECKLIST.md`](../PLAY_STORE_CHECKLIST.md))
   - Content rating: [`docs/playstore/CONTENT_RATING_NOTES.md`](../playstore/CONTENT_RATING_NOTES.md)
3. **Build & Upload AABs** (`in.fixkaro.customer` and `in.fixkaro.worker`):
   - Run `flutter build appbundle --release --flavor customer` and `--flavor worker` (`docs/LAUNCH_CHECKLIST.md`).
   - Upload to **Closed testing** track (Internal testing does NOT count for the 14-day rule).
4. **Copy Play App Signing SHA-1:** In Play Console → each app → **Release → Setup → App integrity** → copy **App signing key certificate SHA-1** → paste into **Maps key** (Step 2), **Firebase** (Step 3), and **Truecaller #3/#6** (Step 4).
5. **12-Tester 14-Day Closed Test (Personal account requirement):**
   - Add **15–20 testers** (email list / Google Group) so you stay safely above the **12-tester minimum**.
   - Share the Play Console **opt-in link**; ensure at least 12 testers opt in and stay opted in continuously for **14 consecutive days** on the **Closed testing** track.
   - After 14 days, complete the production-access questionnaire and submit for review. *(Production review time: `UNVERIFIED`.)*
