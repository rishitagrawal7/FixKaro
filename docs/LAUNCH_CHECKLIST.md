# FixKaro Production & Staging Launch Checklist

This document covers environment provisioning, third-party integrations, Android release signing, database backup/restore, monitoring/alerts, rollback, and day-1 smoke verification.

---

## 1. Environment Variables by Service

### 1.1 Core Runtime & Network (Backend API)
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `NODE_ENV` | Runtime mode (`production` / `staging`) | Literal `production` | Backend Secret Manager / ECS / Cloud Run env |
| `PORT` | HTTP listen port | `3000` | Backend env |
| `HOST` | Bind interface | `0.0.0.0` | Backend env |
| `LOG_LEVEL` | Pino log level | `info` | Backend env |
| `CORS_ORIGIN` / `CORS_ORIGINS` | Allowed frontend origins (no `*` in prod) | Comma-separated origins, e.g. `https://fixkaro.in,https://admin.fixkaro.in` | Backend env |
| `TRUST_PROXY` | Proxy hop count for `X-Forwarded-For` (`true` blocked in prod) | `1` (or VPC CIDR) | Backend env |
| `ADVANCED_MODULES` | Gate postponed enterprise routes | `false` | Backend env |

### 1.2 Persistence & Rate Limiting (PostgreSQL + Redis)
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `DATABASE_URL` | PostgreSQL 15 connection string (`sslmode=require` in prod) | `postgresql://user:pass@host:5432/fixkaro?schema=public&sslmode=require` | Backend Secret Manager |
| `REDIS_URL` | Redis for multi-instance rate limiting | `openssl rand -base64 32` for Redis AUTH | Backend Secret Manager |

### 1.3 Authentication & Encryption
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `JWT_SECRET` | HMAC-SHA256 access/refresh token signing (`>=32` chars) | `openssl rand -base64 48` | Backend Secret Manager |
| `ACCESS_TOKEN_EXPIRY` | Access token TTL | `15m` | Backend env |
| `REFRESH_TOKEN_EXPIRY_DAYS` | Refresh token TTL | `7` | Backend env |
| `OTP_EXPIRY_SECONDS` | OTP validity window | `300` | Backend env |
| `MAX_OTP_ATTEMPTS` | Max OTP verify attempts per challenge | `3` | Backend env |
| `FIELD_ENCRYPTION_KEY` | AES-256-GCM key for bank/Aadhaar/PAN PII | `openssl rand -base64 32` (back up offline!) | Backend Secret Manager |
| `SIGNED_URL_SECRET` | HMAC-SHA256 secret for private file upload/download URLs | `openssl rand -hex 32` | Backend Secret Manager |

### 1.4 Payment Gateway (Razorpay)
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `PAYMENT_GATEWAY_PROVIDER` | Selects gateway (`razorpay` in prod) | `razorpay` | Backend env |
| `RAZORPAY_KEY_ID` | Razorpay live/test key ID | Razorpay Dashboard → Account & Settings → API Keys | Backend Secret Manager & Flutter `--dart-define` |
| `RAZORPAY_KEY_SECRET` | Razorpay server secret | Razorpay Dashboard → API Keys | Backend Secret Manager |
| `RAZORPAY_WEBHOOK_SECRET` | Verifies `x-razorpay-signature` webhooks | Razorpay Dashboard → Webhooks → Secret (`openssl rand -hex 24`) | Backend Secret Manager |

### 1.5 SMS OTP Gateway (MSG91 / Twilio / Kaleyra)
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `SMS_PROVIDER` | Selects provider (`production` in prod; `dev`/`dev_test` rejected) | `production` | Backend env |
| `SMS_GATEWAY_URL` | Provider REST endpoint | Provider console | Backend env |
| `SMS_API_KEY` | Provider auth key | Provider console | Backend Secret Manager |
| `SMS_SENDER_ID` | DLT-registered 6-char sender ID | `FIXKRO` (after TRAI DLT approval) | Backend env |
| `OPS_EMERGENCY_PHONE` | Ops hotline notified on Worker SOS | `+9118003495276` | Backend env |
| `SOS_WHATSAPP_ENABLED` | Enable WhatsApp channel for Worker SOS | `true` / `false` | Backend env |
| `SOS_MAX_RETRIES` | Max delivery retry attempts on SOS | `3` | Backend env |

> These three settings alert nobody today: the sender is a stub (`SOS-01`) and the current app does not call it. Do not rely on them.

### 1.6 Business Rules & Pilot Controls
| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `REFERRAL_REWARD_PAISE` | Referral credit in paise | `5000` (₹50) | Backend env |
| `UNPAID_EXPIRY_MINUTES` | Unpaid booking auto-expiry | `15` | Backend env |
| `PILOT_ZONE_ALLOWED_PINCODES` | Optional CSV allowlist for pilot | e.g. `474001,474002,474003,474004,474005,474006,474009,474011` | Backend env |

### 1.7 Pilot Seed Variables & PILOT PLACEHOLDERS (One-Time Setup)
> [!WARNING]
> **PILOT PLACEHOLDERS:** All service prices, Gwalior `474xxx` pincodes, express-supported zones, express fee (`10000` paise), and `GWALIOR50` coupon in `backend/prisma/seed_gwalior_pilot.ts` are **PILOT PLACEHOLDERS** for initial setup. Edit `backend/prisma/pilot_config.json` (or point `PILOT_CONFIG_PATH` to a custom JSON file) before running the seed in staging/production — no code changes required.

| Variable | Purpose | How to Generate / Value | Where It Goes |
|---|---|---|---|
| `PILOT_CONFIG_PATH` | Optional path to JSON overriding `pilot_config.json` | Default: `backend/prisma/pilot_config.json` | One-time seed CLI env |
| `PILOT_ADMIN_PHONE` | Initial pilot admin phone (`+91...`) | Ops team phone | One-time seed CLI env |
| `PILOT_ADMIN_EMAIL` | Initial pilot admin email | Ops team email | One-time seed CLI env |
| `PILOT_ADMIN_PASSWORD` | Initial pilot admin password (`>=12` chars) | `openssl rand -base64 18` | One-time seed CLI env |

---

## 2. Third-Party Service Setup Steps

1. **Razorpay:**
   - Complete KYC on Razorpay Dashboard and enable live mode.
   - Generate Live `RAZORPAY_KEY_ID` and `RAZORPAY_KEY_SECRET`.
   - Configure Webhook URL `https://<api-domain>/api/v1/webhooks/razorpay` subscribed to `payment.captured`, `payment.failed`, `refund.processed`, and set `RAZORPAY_WEBHOOK_SECRET`.
2. **SMS (DLT + Provider):**
   - Register Entity ID, Sender ID (`FIXKRO`), and OTP template on TRAI DLT portal.
   - Configure `SMS_GATEWAY_URL`, `SMS_API_KEY`, and `SMS_SENDER_ID` in secret manager.
3. **FCM (Firebase Cloud Messaging):**
   - Create Firebase project for Customer (`com.fixkaro.customer`) and Worker (`com.fixkaro.worker`).
   - Download `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) and run `flutterfire configure`.
   - Store Firebase Admin SDK service account credentials in Backend Secret Manager.
4. **Private Object Storage (AWS S3 / GCS):**
   - Create private bucket (Block All Public Access = ON, AES-256 SSE = ON).
   - Grant backend IAM role `s3:PutObject`, `s3:GetObject`, `s3:DeleteObject` scoped to `kyc/*` and `proofs/*`.
5. **KYC Vendor (DigiLocker / Karza / Cashfree Verification):**
   - Provision API credentials for Aadhaar/PAN/Bank penny-drop verification and wire into worker KYC verification job (until wired, Admin Panel manual KYC review queue is used).
6. **Payout Rails (RazorpayX / Cashfree Payouts):**
   - Enable RazorpayX current account / virtual account, whitelist backend NAT IPs, and wire payout transfer webhook to update `PayoutRequest` (`PROCESSING` → `PAID` / `FAILED`).

---

## 3. Android Signing & Release Build Steps

> Use `scripts/release/make_keystore.ps1` and `docs/RELEASE_KEYSTORE.md` (backups, template). Steps 1-2 below are the manual equivalent.

1. **Generate Upload Keystore (once, store securely offline):**
   ```bash
   keytool -genkey -v -keystore fixkaro-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias fixkaro
   ```
2. **Create `android/key.properties` (never commit):**
   ```properties
   storePassword=<KEYSTORE_PASSWORD>
   keyPassword=<KEY_PASSWORD>
   keyAlias=fixkaro
   storeFile=/path/to/fixkaro-upload.jks
   ```
3. **Build Customer, Worker & Admin Release AABs/APKs:**
   ```bash
   # Customer & Worker require a valid, restricted GOOGLE_MAPS_API_KEY (via env, local.properties, or -PGOOGLE_MAPS_API_KEY)
   # and android/key.properties (never commit any API key or keystore to git).
   flutter build appbundle --release --flavor customer -t lib/main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in --dart-define=RAZORPAY_KEY_ID=rzp_live_... --dart-define=UPI_MERCHANT_VPA=<MERCHANT_VPA> --dart-define=UPI_MERCHANT_NAME=FixKaro
   flutter build appbundle --release --flavor worker -t lib/worker_main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in --dart-define=RAZORPAY_KEY_ID=rzp_live_... --dart-define=UPI_MERCHANT_VPA=<MERCHANT_VPA> --dart-define=UPI_MERCHANT_NAME=FixKaro
   flutter build appbundle --release --flavor admin -t lib/admin_main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in
   ```
   > [!IMPORTANT]
   > Release APK compile & packaging verified with a temporary debug keystore + non-production Maps key placeholder (removed after verification):
   > - `app-customer-release.apk`: **81.0 MB** (`--flavor customer -t lib/main.dart`)
   > - `app-worker-release.apk`: **68.5 MB** (`--flavor worker -t lib/worker_main.dart`)
   > - `app-admin-release.apk`: **74.3 MB** (`--flavor admin -t lib/admin_main.dart`)
   > For production, generate a restricted Google Maps API key (Android app SHA-1 + package name restricted) and a real upload keystore (`android/key.properties`), and **never commit either to git**.
4. **Build Customer Web & Admin Web:**
   ```bash
   flutter build web --release --wasm --no-web-resources-cdn -t lib/customer_web_main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in --dart-define=RAZORPAY_KEY_ID=rzp_live_...
   flutter build web --release -t lib/admin_main.dart --dart-define=API_BASE_URL=https://api.fixkaro.in
   ```

### 3.1 Required & Optional `--dart-define` Flags

| Flag | Required For | Default | Description |
|---|---|---|---|
| `API_BASE_URL` | All release APKs & Web builds | `http://127.0.0.1:3000` (dev) | Backend API base URL (e.g. `https://api.fixkaro.in`) |
| `RAZORPAY_KEY_ID` | Customer APK & Customer Web | `""` | Razorpay public key ID (`rzp_live_...` / `rzp_test_...`) |
| `ADVANCED_MODULES` | Admin Web (optional) | `false` | Set `false` for pilot; gates postponed enterprise admin routes |
| `UPI_MERCHANT_VPA` | Customer payments (optional) | `pay.fixkaro@icici` | UPI merchant VPA shown in QR/intent fallback |
| `UPI_MERCHANT_NAME` | Customer payments (optional) | `FixKaro Home Services` | Merchant display name for UPI |
| `SUPPORT_PHONE` / `SUPPORT_WHATSAPP` / `SUPPORT_EMAIL` | Optional overrides | `+9118003495276` / `+919876543210` / `support@fixkaro.in` | Customer/Worker support contact details (`SUPPORT_24X7` bool also supported) |
| `DEV_BYPASS_AUTH` / `USE_EMULATOR_LOOPBACK` | Dev only | `false` | Never set in release (`DEV_BYPASS_AUTH` is hard-disabled when `kReleaseMode`) |
| `GOOGLE_MAPS_API_KEY` (Gradle property / env) | Android Customer & Worker release builds | — | Required by `android/app/build.gradle.kts` for `customer` & `worker` release flavors (`-PGOOGLE_MAPS_API_KEY=...` or env) |

---

## 4. Database Backup & Restore Procedure

The repository includes verified backup/restore scripts in `backend/scripts/`:

1. **Create Backup:**
   ```bash
   cd backend
   npm run db:backup
   ```
2. **Verify Backup Integrity:**
   ```bash
   npm run db:verify-backup -- --file=backups/<filename>.dump
   ```
3. **Restore to Target DB (requires explicit confirmation flag):**
   ```bash
   npm run db:restore -- --file=backups/<filename>.dump --target-db=<target_db_name> --confirm-target-db=<target_db_name>
   ```
4. **Automated Schedule:** Enable daily `pg_dump` snapshots + WAL archiving (7-day PITR minimum) on managed RDS/Cloud SQL.

---

## 5. Monitoring & Alerts

- **Health & Readiness Probes:** Poll `GET /health` (liveness) and `GET /ready` (DB connectivity) every 15s.
- **Critical Alerts (PagerDuty / Slack):**
  - HTTP `5xx` rate > 1% over 5 minutes
  - `503 RATE_LIMIT_STORE_UNAVAILABLE` (DB/Redis rate-limit store failure)
  - Webhook signature verification failures spike (`401`/`400` on `/api/v1/webhooks/razorpay`)
  - Booking accept lock contention / p95 latency > 500ms
  - PostgreSQL connections > 80% of `max_connections` or disk < 20% free

---

## 6. Rollback Plan

1. **Application Rollback:** Re-deploy previous immutable container image tag (takes < 2 minutes); never run destructive down-migrations in production.
2. **Database Safety:** All migrations are additive/backward-compatible. If a release introduces a bad code path, roll back the API container first; keep the schema intact.
3. **Emergency Kill-Switches:** Use Admin Panel → App Controls (or env `MAINTENANCE_MODE=true` / `EMERGENCY_DISABLE_BOOKINGS=true`) to halt new bookings immediately without downtime.

---

## 7. Day-1 Staging Smoke-Test Script

Run against staging before promoting to production:
```bash
BASE_URL=https://staging-api.fixkaro.in TEST_PHONE=+919999999999 bash backend/scripts/day1_smoke_test.sh
```

---

## 8. Pre-Launch Verification Summary & Open Gaps (Nov 28, 2026)

- [x] **Migrations synchronized:** 36 Prisma migrations verified on `fixkaro_test_b` and `fixkaro_test` (after clean reset).
- [x] **Advisory-locked scheduler verified:** `runWithAdvisoryLock` executes the full job body inside the `pg_try_advisory_xact_lock` transaction; 2-process contention test (`cross_process_advisory_lock.test.ts`, 4/4) proves second process skips while first is working.
- [x] **Pilot-critical admin routes smoke-tested (real DB):** 27/27 GET routes return `200` for `ADMIN` and `403` for `CUSTOMER` (`item3_pilot_critical_routes_smoke.test.ts`); 0 `500`s, 0 missing columns.
- [x] **Admin module feature flags verified:** All pilot-critical modules ON (including `/api/v1/admin/feature-flags` fix); 16 non-critical modules OFF (`docs/ITEM7_ADMIN_MODULE_FLAGS.md`).
- [x] **Failed refunds alerting & retry:** `REFUND_FAILED` alert in `/api/v1/admin/alerts`, FAILED filter + Retry UI in Money Hub (`item5_failed_refunds_alert_retry.test.ts` 6/6, `item5_failed_refunds_test.dart` 5/5).
- [x] **Worker App field-readiness (Batches 1–8 & Phase 3 Proof):** Hindi+English ARB localization, offline replay + conflict handling, GPS arrival radius + manual override, server checklist wiring, masked call + completion PIN + cash-limit block + earnings PDF, payout idempotency, skill re-approval, account deletion guard, and end-to-end journey proof tests (`phase3_worker_journey.test.ts`, `phase3_worker_journey_test.dart`, `phase3_offline_replay_test.dart`).
- [ ] **Customer Web SEO (pre-launch risk):** Only a single global meta description exists in `web/index.html`; no per-route meta descriptions. Add static prerendered landing pages + `sitemap.xml` + `robots.txt` before public organic launch.
- [ ] **External providers live-wired:** Razorpay, SMS OTP, FCM push, KYC vendor, Payout rails, and S3 are still mocked in dev/test.
- [ ] **Physical device smoke tests:** Not run (no Android/iOS device or emulator in verification environment).
