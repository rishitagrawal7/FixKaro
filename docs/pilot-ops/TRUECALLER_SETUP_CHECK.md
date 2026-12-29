# Truecaller login: setup check (customer + partner)

Read from code at main @ `aafcf7c`, 2026-12-24. Names only, no values. `.env` files and `local.properties` were not opened. No test was run. Longer background: [`../TRUECALLER_SETUP.md`](../TRUECALLER_SETUP.md).

## Blocker found: the partner button cannot show on main

- The partner app never loads feature flags. Only `lib/main.dart:93` (customer) and `lib/customer_web_main.dart:27` call `FeatureFlagService.instance.refresh()`.
- Unloaded flags fall back to `false` (`feature_flag_service.dart`, `truecaller_login_section.dart:59`), so **Continue with Truecaller** and the partner step-up Truecaller option stay hidden even with the flag ON.
- The fix is on `flutter-contracts-2a` (PR #83, `WorkerStartup.loadRemoteFlags()`), **not merged**. Merge it and rebuild before testing T02.
- Customer app, smaller risk: flags load without waiting and the login screen reads them once when it opens. If the button is missing on first launch, reopen the login screen.

## Names

| What | Exact name | Where it goes |
|---|---|---|
| Android build, customer | `TRUECALLER_CLIENT_ID_CUSTOMER` | `android/local.properties`, or Gradle `-PTRUECALLER_CLIENT_ID_CUSTOMER=`, or env `ORG_GRADLE_PROJECT_TRUECALLER_CLIENT_ID_CUSTOMER` |
| Android build, partner | `TRUECALLER_CLIENT_ID_WORKER` | same three ways |
| Manifest placeholder / meta-data | `TRUECALLER_CLIENT_ID` / `com.truecaller.android.sdk.ClientId` | filled per flavor by `android/app/build.gradle.kts:33-80`; admin flavor is empty |
| Server env | `TRUECALLER_CLIENT_ID_CUSTOMER`, `TRUECALLER_CLIENT_ID_WORKER` | staging/pilot server: `deploy/staging/staging.env`; local: the backend's own env |
| Server env, optional | `TRUECALLER_TIMEOUT_MS` (default 4000, range 200-15000) | same |
| Server env, tests only | `TRUECALLER_API_BASE` (default is Truecaller's server) | do not set on the pilot server |
| Server env, already needed | `JWT_SECRET` (also signs the Truecaller state) | same |
| Feature flag | `login_truecaller_enabled` (default OFF) | Admin → Feature Flags → **Login with Truecaller** |
| Related flag | `login_step_up_enabled` (default OFF) | Truecaller re-check for payout and account deletion |
| Flutter plugin | `truecaller_sdk: ^1.2.0` | `pubspec.yaml:54` |
| Packages to register | `in.fixkaro.customer`, `in.fixkaro.worker` | Truecaller console, with SHA-1 |

There is no Truecaller client secret and no `--dart-define` for it.

## Server routes (all POST)

| Use | Customer | Partner |
|---|---|---|
| Get single-use state (5 min) | `/api/v1/auth/truecaller/state` | `/api/v1/worker/auth/truecaller/state` |
| Exchange and sign in | `/api/v1/auth/truecaller/verify` | `/api/v1/worker/auth/truecaller/verify` |
| Step-up (signed in) | `/api/v1/auth/step-up/truecaller/state` and `/verify` (both roles) | same |

- `verify` body: `authorizationCode`, `state`, `codeVerifier` (nothing else is accepted).
- The server calls Truecaller `/v1/token` (PKCE), then `/v1/userinfo`; it requires `phone_number_verified` and an Indian number.
- `404 LOGIN_METHOD_UNAVAILABLE` = flag OFF **or** that app's client ID is missing on the server.
- Limits per 10 minutes: state 30 per IP, verify 20 per IP and 10 per number.
- Apps read flags from `GET /api/v1/config/flags`.

## Verified by tests only, never on a device

| Area | Tested by (exists in repo, not run for this check) | Stand-in used |
|---|---|---|
| State signing, replay, roles, sessions, audit | `backend/tests/truecaller_login_real_db.test.ts` | fake Truecaller client |
| HTTP exchange, timeout, outage | `backend/tests/pilot3_real_db.test.ts` | local stand-in server |
| Step-up | `backend/tests/session_stepup_real_db.test.ts`, `test/step_up_test.dart` | fake |
| App outcomes and messages | `test/truecaller_login_test.dart` | fake SDK gateway |

**Never verified:**
- The real SDK code (`TcSdkGateway`): no test uses it.
- A real Truecaller consent screen, the console registration, client ID and SHA-1 match.
- That Truecaller's live `/v1/token` and `/v1/userinfo` answer as the stand-in does.
- R8 release build with the SDK, `singleTask` return from the consent screen, dual-SIM.
- No PASS for T01/T02 is recorded anywhere in `docs/`.

## Steps

1. **Merge PR #83** (partner flag loading). Without it, do only the customer part.
2. Get SHA-1 fingerprints for the key that signs the APK you will install:
```powershell
cd android; .\gradlew signingReport
```
3. In the Truecaller Android console, add credentials for `in.fixkaro.customer` and `in.fixkaro.worker` with those SHA-1s (debug, release, and later Play App Signing).
4. Laptop: add `TRUECALLER_CLIENT_ID_CUSTOMER` and `TRUECALLER_CLIENT_ID_WORKER` lines to `android/local.properties`. Do not commit it.
5. Server: add the same two names to `deploy/staging/staging.env`, then recreate the backend (ask before doing this on a live server):
```powershell
docker compose --env-file staging.env up -d backend
```
6. Build the APKs (your server address in place of the placeholder), and check no "`TRUECALLER_CLIENT_ID_...` is not set" warning appears:
```powershell
scripts\release\build_all.ps1 -ApiBaseUrl https://<your-api-host>
```
7. Install on a phone with Truecaller signed in. Turn **Login with Truecaller** ON. Force-close and reopen the apps.
8. Run T01 (customer), T02 (partner), T03 (phone without Truecaller), T04 (roles do not cross) from [`DEVICE_TEST_PLAYBOOK.md`](DEVICE_TEST_PLAYBOOK.md).
9. Check Admin → Audit Logs for `TRUECALLER_LOGIN_SUCCEEDED` / `TRUECALLER_LOGIN_FAILED`; the reason says which step failed (`CODE_REJECTED`, `PROVIDER_UNAVAILABLE`, `STATE_...`, `NUMBER_NOT_VERIFIED`).
10. If anything fails, turn the flag OFF. OTP login is unaffected.
