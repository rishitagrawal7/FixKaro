# FixKaro Production Account & Key Setup Guide

> **Security Notice:** Never commit live keys, secrets, `.jks` keystores, or `key.properties` to Git. Store backend secrets in your cloud secret manager / CI secrets and Android signing files in a secure offline vault.

---

## 1. Razorpay (Payments & Refunds)

- **Required Documents (India KYC):**
  - Business PAN & Certificate of Incorporation / Partnership Deed / Proprietorship proof (Udyam/Shop Act)
  - Founder/Director Aadhaar + PAN
  - Current Bank Account cancelled cheque / bank statement
  - GSTIN (if applicable) & live website/app privacy + refund policy URLs (use `docs/LEGAL_DRAFTS.md` once reviewed)
- **Cost:** Zero setup fee; ~2% + GST per domestic UPI/card transaction (UPI often 0% on select plans — confirm current MDR in Razorpay dashboard).
- **Expected Time:** 2–5 business days for KYC activation.
- **Repo Env Vars / Config Fed:**
  - Backend (`backend/.env` / secret manager):
    - `PAYMENT_GATEWAY_PROVIDER=razorpay`
    - `RAZORPAY_KEY_ID=rzp_live_...`
    - `RAZORPAY_KEY_SECRET=...`
    - `RAZORPAY_WEBHOOK_SECRET=...` (set when creating Webhook in Razorpay Dashboard → Settings → Webhooks → `https://<api-domain>/api/v1/webhooks/razorpay`)
  - Flutter build (`--dart-define`): `RAZORPAY_KEY_ID=rzp_live_...`
- **How to Verify:**
  - Call `GET /api/v1/admin/integrations/health` as Super Admin → Razorpay shows configured (masked key) and webhook test passes.
  - Perform a ₹1–₹10 live test booking in Gwalior pilot, verify `payment.captured` webhook marks booking `CONFIRMED`, then cancel before `WORKER_EN_ROUTE` to verify automated refund (`PaymentRefund` → `PROCESSED`).

---

## 2. SMS DLT & Transactional Gateway (India TRAI DLT)

- **Required Documents:**
  - Business PAN, GST/Shop Act/COI, Authorized Signatory ID + Letter of Authorization
- **Steps:**
  1. **Entity Registration:** Register on Jio DLT / Airtel DLT / Vilpower / BSNL DLT (~₹5,900 one-time incl. GST). Wait 2–4 days for Entity ID.
  2. **Header (Sender ID) Registration:** Register 6-char transactional header `FIXKRO` (matches `SMS_SENDER_ID=FIXKRO` in `backend/.env.example`). Wait 1–2 days.
  3. **Content Template Registration:** Register OTP template under *Service Implicit*:
     - Sample OTP Template:
       `Your FixKaro verification OTP is {#var#}. Valid for 5 minutes. Do not share this code with anyone. - FixKaro`
  4. **SMS Aggregator (MSG91 / Kaleyra / Textlocal / Twilio India):** Link Entity ID, Header `FIXKRO`, and Template ID; generate API key.
- **Cost:** ~₹5,900 DLT registration + ~₹0.15–₹0.25 per SMS.
- **Expected Time:** 3–7 business days total.
- **Repo Env Vars Fed:**
  - `SMS_PROVIDER=production`
  - `SMS_GATEWAY_URL=<aggregator send endpoint>`
  - `SMS_API_KEY=<aggregator api key>`
  - `SMS_SENDER_ID=FIXKRO`
- **How to Verify:**
  - Run `POST /api/v1/auth/request-otp` with a real phone number; confirm SMS arrives with `FIXKRO` header and `verify-otp` succeeds. Also check Admin → Integrations Health test-send.

---

## 3. Firebase / FCM (Push Notifications)

- **Required Documents:** Google account (no business KYC needed).
- **Cost:** Free (Spark/Blaze pay-as-you-go; FCM is free).
- **Expected Time:** 15–30 minutes.
- **Repo Files / Env Vars Fed:**
  - Android Customer (`in.fixkaro.customer`) & Worker (`in.fixkaro.worker`): `android/app/google-services.json` (both package names registered in the same Firebase project) + `lib/firebase_options.dart` (via `flutterfire configure`).
  - Backend: Firebase Admin service account credentials (if FCM server push is wired in production env).
- **How to Verify:**
  - Install release/profile APK on a physical Android device, log in as Customer and Worker, confirm `/api/v1/notifications` device token registration succeeds and a test job assignment triggers a push notification.

---

## 4. Google Maps API Key & Restrictions

- **Required Documents:** Google Cloud Billing account (credit/debit card).
- **Cost:** Pay-as-you-go with \$200/month free credit (sufficient for initial Gwalior pilot).
- **Expected Time:** 15–30 minutes.
- **Steps & Restrictions:**
  1. Enable **Maps SDK for Android**, **Geocoding API**, and **Places API** in Google Cloud Console.
  2. Create separate restricted keys:
     - **Android Key:** Restrict by Android app package (`in.fixkaro.customer`, `in.fixkaro.worker`) + release & debug SHA-1 fingerprints.
     - **Web Key (if Customer Web maps used):** Restrict by HTTP referrers (`https://fixkaro.in/*`, `https://*.fixkaro.in/*`).
     - **API Restriction:** Limit to only the enabled Maps APIs.
- **Repo Env Vars / Files Fed (`android/app/build.gradle.kts` lines 25–29):**
  - `GOOGLE_MAPS_API_KEY` or `MAPS_API_KEY` in `android/local.properties` or environment / Gradle `-PGOOGLE_MAPS_API_KEY=...` (injected into `manifestPlaceholders["GOOGLE_MAPS_API_KEY"]`).
- **How to Verify:**
  - Open Address Picker in Customer App and Arrival Map in Worker App on Android; confirm map tiles render without gray tiles or `AuthorizationFailure`.

---

## 5. Google Play Console

- **Required Documents (Organization or Individual):**
  - Organization: D-U-N-S Number (free, takes 5–14 days), COI/GST, Authorized Signatory ID, official domain email.
  - Individual: Government ID + phone verification (note: individual accounts require 12–20 closed testers for 14 days before production release!).
- **Cost:** \$25 USD one-time registration fee.
- **Expected Time:** 2–7 days (plus 14 days closed testing if individual account).
- **Repo Files Fed:**
  - `android/app/build.gradle.kts` defines `customer` (`in.fixkaro.customer`) and `worker` (`in.fixkaro.worker`) product flavors.
  - Build AABs:
    - `flutter build appbundle --release --flavor customer -t lib/main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in --dart-define=RAZORPAY_KEY_ID=rzp_live_...`
    - `flutter build appbundle --release --flavor worker -t lib/worker_main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in`
- **How to Verify:**
  - Upload `.aab` to **Internal Testing** track in Play Console; verify Pre-launch Report passes with 0 crashes and Play App Signing SHA-1 matches your Google Maps / Firebase SHA-1s.

---

## 6. Android Release Keystore

- **Required:** JDK `keytool`.
- **Cost:** Free.
- **Expected Time:** 5 minutes.
- **Steps:**
  1. Generate keystore outside the repo (e.g., `C:\Users\<you>\fixkaro-release.jks`):
     ```powershell
     keytool -genkey -v -keystore C:\secure\fixkaro-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias fixkaro
     ```
  2. Create `android/key.properties` (gitignored, consumed by `android/app/build.gradle.kts` lines 13–17 & 41–50):
     ```properties
     storePassword=<YOUR_STORE_PASSWORD>
     keyPassword=<YOUR_KEY_PASSWORD>
     keyAlias=fixkaro
     storeFile=C:\\secure\\fixkaro-release.jks
     ```
  3. Back up `fixkaro-release.jks` + passwords in an encrypted offline vault.
- **How to Verify:**
  - Run `flutter build appbundle --release --flavor customer` and confirm it signs with the `release` signing config without falling back to debug keys; verify SHA-1 via `keytool -list -v -keystore C:\secure\fixkaro-release.jks`.
