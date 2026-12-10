# FixKaro Security Scan Report

**Branch:** `security-scan` (branched from `security-hardening` / `32b65cb`)  
**Target Scope:** Local backend (`http://127.0.0.1:<ephemeral>`) + local PostgreSQL `fixkaro_test_b` + `backend/src` + `lib/` + git history (no external hosts or live DBs touched).

---

## 1. Tools & Versions Run

| Tool | Version | Scope Scanned |
|---|---|---|
| **Semgrep** (`pip`) | `1.187.0` | `backend/src` (142 TS files, 114 rules: `p/owasp-top-ten`, `p/nodejs`, `p/typescript`, `p/jwt`, `p/secrets`) & `lib/` (414 Dart files, 40 rules: `p/owasp-top-ten`, `p/secrets`) |
| **Gitleaks** (`winget`) | `8.30.1` | Working tree (`gitleaks dir`) & full 152-commit history (`gitleaks git`) |
| **npm audit** | `npm` (`--omit=dev`) | `backend/package-lock.json` production dependencies |
| **osv-scanner** (`winget`) | `2.7.1` | `backend/package-lock.json` (265 packages) & `pubspec.lock` (146 packages) |
| **flutter pub outdated** | Flutter SDK | Direct runtime packages (`--no-dev-dependencies`) |
| **Custom Local HTTP DAST + Vitest Abuse Suite** | `vitest 3.2.7` / `tsx` | Local Fastify server on `127.0.0.1` + `fixkaro_test_b` (`security_scan_abuse_headers.test.ts`). *Note: Docker / OWASP ZAP container (`ghcr.io/zaproxy/zaproxy:stable`) was not installed on this host, so an authenticated local HTTP DAST probe script was used as the closest alternative.* |

---

## 2. Findings & Triage Table

| ID | Severity | Status | Evidence & Triage |
|---|---|---|---|
| **SAST-1** | High (`ERROR`) | **Fixed** (`b92eb01`) | `backend/src/utils/crypto.ts:175`: `createDecipheriv('aes-256-gcm', key, iv)` lacked explicit `authTagLength: 16`. Fixed by enforcing `authTag.length === 16` and `{ authTagLength: 16 }`. Re-scanned with Semgrep: 0 findings. |
| **SAST-2** | High (`ERROR`) | **Fixed** (`b92eb01`) | `backend/src/utils/totp.helper.ts:167`: `createDecipheriv('aes-256-gcm', key, iv)` lacked explicit `authTagLength: 16`. Fixed by enforcing `tag.length === 16` and `{ authTagLength: 16 }`. Re-scanned with Semgrep: 0 findings. |
| **SAST-3** | Medium (`WARNING`) | **Fixed** (`b92eb01`) | `backend/src/routes/admin.routes.ts:1167`: `targetPath.startsWith(exportsDir)` lacked trailing `path.sep` (prefix collision hardening). Updated to `startsWith(exportsDir + path.sep)`. |
| **SAST-4** | Low (`WARNING`) | **False Positive** | `lib/core/network/api_config.dart:15`: Semgrep Nginx `$host` rule triggered on Dart string `'http://$host:3000'` gated strictly by `host == 'localhost' \|\| host == '127.0.0.1'`. |
| **SEC-1** | Info | **False Positive** | `gitleaks git` (108 hits across 152 commits): 62 `gcp-api-key` hits are public Firebase client keys (`firebase_options.dart`, `google-services.json`), 33 are test fixtures, 13 are CI/`env.example` placeholders and `'osm_internal_v1'` label. 0 leaked private keys or live secrets. |
| **DEP-1** | High | **Accepted / Deferred** | `zod 3.25.76` (`GHSA-mrhx-c7xc-m3w5`, fixed in `4.6.6`): breaking major v3 → v4 upgrade. Mitigated in runtime by Fastify `bodyLimit: 1048576` (1 MB). |
| **DEP-2** | Critical/Medium (dev) | **Accepted / Deferred** | `vitest 3.2.7`, `@vitest/mocker 3.2.7`, `tinypool 1.1.1` (devDependencies only, never shipped in prod; fixed in Vitest 4.x breaking upgrade). `pubspec.lock`: 0 vulnerabilities. |
| **ABUSE-1** | High | **Fixed** (`4abcbbd`, `10dfd76`) | Non-UUID `:id` params caused Postgres `P2023` `500 DATABASE_ERROR` on `GET /api/v1/worker/jobs/:id`, `POST /api/v1/worker/jobs/:id/arrive`, `GET /api/v1/worker/jobs/:id/checklist`, `GET /api/v1/admin/bookings/:id`, `GET /api/v1/admin/workers/:id`, `GET /api/v1/admin/customers/:id`, and `PATCH /api/v1/admin/payouts/:id/status`. Fixed globally in `backend/src/app.ts` (`P2023`→400, `P2025`→404, `P2002`→409, Zod/validation→400) + `adminUpdatePayoutStatusHandler` rethrow; verified across 11 `:id` routes in `item1_global_error_id_sweep.test.ts` and `security_scan_abuse_headers.test.ts` (11/11). |
| **HDR-1** | Info | **Verified** (`4abcbbd`) | Verified `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, `Permissions-Policy`, `Content-Security-Policy`, `Strict-Transport-Security` (prod), hostile CORS rejection, sanitized error responses, and `/health` secrecy. |

---

## 3. What Automated Scanning Cannot Cover & Recommended Manual Pen-Test Scope

Automated SAST/DAST/SCA scanners cannot reliably verify:
- **Multi-step business logic flaws** (e.g., payout timing races across external IMPS/UPI rails, collusive worker–customer coupon/referral farming).
- **Real Android/iOS binary & runtime checks** (APK reverse engineering, ProGuard/R8 obfuscation strength, SSL pinning, Frida/Xposed hook resistance, Android Keystore hardware-backing).
- **Cloud infrastructure & IAM** (AWS/GCP security groups, S3 bucket ACLs, RDS TLS/encryption, Redis AUTH, WAF rules, CI/CD secrets).
- **Social engineering & operational abuse** (phishing ops staff, SIM-swap OTP bypass).

**Recommended Pre-Launch Manual Pen-Test Scope:**
1. Grey-box API + mobile client assessment of OTP/auth, booking payment/refunds, and worker payout flows on staging.
2. Android APK (`in.fixkaro.customer`, `in.fixkaro.worker`) & Admin Web (`Flutter Web`) client-side storage/tampering review.
3. Cloud/IAM configuration & webhook IP/signature verification review with live Razorpay/MSG91/S3 staging accounts.
