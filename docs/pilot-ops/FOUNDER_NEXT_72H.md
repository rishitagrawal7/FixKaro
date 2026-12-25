# Founder: next 72 hours

Date: 2026-12-24. In order. Never paste keys into chat, git or screenshots.

**Before you start:** have Agent 2 do `FIX_PROMPTS.md` **S0**, review and merge it. Without it you cannot sign in to the admin web (steps 1 and 4).

## 1. Server (unblocks everything)
| Do | With |
|---|---|
| Generate `DATA_ENCRYPTION_KEY`, 2 backups | `FOUNDER_STEP_BY_STEP.md` section 5 |
| Create the Mumbai server (dry run first, then `-Apply`; it costs money) | `scripts\cloud\lightsail_create.ps1 -SshCidr <your-ip>/32 -Domain <domain>` |
| DNS: `staging`, `staging-admin`, `staging-api` | `docs/STAGING_RUNBOOK.md` |
| Env file, web build, backup, migrate, start | `deploy/staging/bootstrap_server.sh`; `deploy\staging\build-web.ps1`; `FOUNDER_STEP_BY_STEP.md` section 6 |
| First admin (after S0 is deployed) | `STAGING_RUNBOOK.md` step 10 |

**Done:** `https://staging-api.<domain>/ready` says ready; `scripts\staging\smoke.ps1 -Domain <domain>` exits 0; you sign in at `https://staging-admin.<domain>`; `./restore-test.sh` passes; pincodes and services entered in admin.
Do **not** run `seed_gwalior_pilot.ts` on the server (it refuses).

## 2. Truecaller (optional: phone OTP works without it)
Do: `FOUNDER_STEP_BY_STEP.md` section 4 and `docs/TRUECALLER_SETUP.md` (6 credentials; #3 and #6 wait for Play signing). Put the client IDs in `android/local.properties` and `staging.env`; turn on `login_truecaller_enabled`.
**Done:** tests T01-T02 in `REAL_PHONE_TEST_PLAN.md` pass on a phone. If Truecaller is slow, leave the flag OFF and continue.

## 3. FCM (job alerts)
Do: `FOUNDER_STEP_BY_STEP.md` section 3 (`google-services.json` for the worker app); put `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY` in `staging.env`; restart the backend; rebuild the worker app.
**Done:** a test booking rings on a worker phone with the app closed.

## 4. TOTP (2-step for admin)
Do: admin web > Settings > Governance > Security > **Setup 2FA**; scan, confirm, save the recovery codes; sign in again. Every admin enrols; only then turn on `admin_totp_required`.
**Done:** sign-in asks for the 6-digit code. Lost phone: `node ops/scripts/reset-admin-2fa.js <phone>` inside the server's backend container.

## 5. Legal fields
Do: fill every `[[FILL]]` in `docs/legal/` (Privacy 16, Terms 13, Data deletion 8, others 3); get CA/lawyer answers (`PUBLIC_LAUNCH_FACTCHECK.md`, `docs/legal/OPEN_QUESTIONS.md`); publish the pages; create the support and privacy mailboxes.
**Done:** `git grep "\[\[FILL" docs/legal` shows no unfilled field; public URLs open without sign-in.

## Also start now (slow, outside this list)
- SMS for real production: MSG91 and DLT registration. Staging's stand-in gateway is refused in production. Fees and lead time are **UNVERIFIED**.
- Release keystore with 2 offline backups (`FOUNDER_STEP_BY_STEP.md` section 1) before steps 2 and 3 need its SHA-1.

## Before inviting anyone
`scripts\release\go_nogo.ps1` (see `LAUNCH_DAY_RUNBOOK.md`) **and** the open gates in `LAUNCH_BLOCKERS_TRACKER.md`. A script "GO" does not cover those.
