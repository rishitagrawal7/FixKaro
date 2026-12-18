> **DRAFT: pending CA/lawyer review (DPDP Act). Detail is in `docs/playstore/DATA_SAFETY_ANSWERS.md` and `docs/playstore/PERMISSIONS_JUSTIFICATION.md`. Not for submission until reviewed.**

# FixKaro — Google Play Console Data Safety & Submission Reference

This document provides the exact answers and declarations required when filling out the **Data Safety form** on Google Play Console for:
- **Customer App:** `in.fixkaro.customer`
- **Worker / Partner App:** `in.fixkaro.worker`

---

## 1. Google Play Data Safety Questionnaire Responses

### A. Data Collection and Security
- **Does your app collect or share any of the required user data types?** &rarr; **Yes**
- **Is all of the user data collected by your app encrypted in transit?** &rarr; **Yes** (enforced via HTTPS/TLS 1.2+ and Android `network_security_config.xml`)
- **Do you provide a way for users to request that their data is deleted?** &rarr; **Yes** (In-app deletion in Profile &rarr; Delete Account, and web deletion endpoint)
- **Account Deletion URL:** [to be completed: public page hosting `docs/legal/DATA_DELETION.md`; not yet published]

---

### B. Data Types Collected & Declared Purposes

| Data Type | Customer App | Worker App | Collected / Shared | Purpose | Ephemeral? |
|---|:---:|:---:|---|---|:---:|
| **Location (Approximate)** | Collected | Collected | Collected | App functionality, service dispatch | No |
| **Location (Precise)** | Collected (optional, to fill an address) | Collected (while on an active job) | Collected | Customer: address entry. Worker: live tracking & ETA while on a job | No |
| **Name** | Collected | Collected | Collected | Account management, service delivery | No |
| **Phone Number** | Collected | Collected | Collected | Phone OTP authentication, order communications | No |
| **Physical Address** | Collected | Collected | Collected (shared with assigned worker) | Service fulfillment | No |
| **Payment Info (Purchase history/Transaction IDs)** | Collected | Collected | Collected | Razorpay order tracking & billing receipts | No |
| **Photos** | Collected (Optional) | Collected | Collected | Review photos (Customer); ID documents, profile photo and job proof (Worker) | No |
| **Government ID** | Not collected | Collected (Aadhaar: last 4 digits only; PAN, licence, voter ID, passport as entered) | Collected | Identity verification | No |
| **Date of birth, gender** | Not collected | Collected | Collected | Registration, 18+ check | No (stored; cleared on account deletion) |
| **Bank account / UPI ID** | Not collected | Collected | Collected | Payouts (bank numbers encrypted) | No (stored; deleted on account deletion) |
| **Device or other IDs (FCM Token)** | Collected | Collected | Collected | Push notifications, fraud prevention, session security | No |

---

## 2. Permissions Declared in `AndroidManifest.xml`

### Customer App (`in.fixkaro.customer`):
- `INTERNET`: Network API communication with `https://api.fixkaro.in`
- `ACCESS_NETWORK_STATE`: Connectivity monitoring
- `ACCESS_FINE_LOCATION` & `ACCESS_COARSE_LOCATION`: Service address selection & map geocoding
- `POST_NOTIFICATIONS`: Booking status updates & technician arrival alerts
- `CAMERA`: scan the QR code for "Log in on a computer" (customer app only)
- Also merged in from SDKs: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `WAKE_LOCK`, `NFC`, `READ_BASIC_PHONE_STATE`, Truecaller and Firebase receive permissions (see `docs/playstore/PERMISSIONS_JUSTIFICATION.md`)

### Worker App (`in.fixkaro.worker`):
- `INTERNET`, `ACCESS_NETWORK_STATE`, `POST_NOTIFICATIONS`
- `ACCESS_FINE_LOCATION` & `ACCESS_COARSE_LOCATION`: Live navigation & dispatch
- `ACCESS_BACKGROUND_LOCATION`: **not declared** in the manifest. Location is collected by a foreground service (type location) with a visible notification during an active job.
- `FOREGROUND_SERVICE` & `FOREGROUND_SERVICE_LOCATION`: Android 14+ compliant foreground location notification during transit

---

## 3. Play Store Listing Asset Requirements Checklist

- [ ] **App Icon:** 512 &times; 512 px, 32-bit PNG with alpha
- [ ] **Feature Graphic:** 1024 &times; 500 px, JPG or 24-bit PNG (no alpha)
- [ ] **Phone Screenshots:** Minimum 2, maximum 8 (16:9 or 9:16 aspect ratio, min 1080px)
- [ ] **Privacy Policy URL:** [to be completed after the reviewed policy is published; do not use the draft page]
- [ ] **Contact Email:** [to be confirmed]
