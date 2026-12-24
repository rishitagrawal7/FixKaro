# Admin access P0s: trace

Date: 2026-12-24, `origin/main` @ `6de36a4`. Static reading; nothing was run. Fix prompt: `FIX_PROMPTS.md` S0.

## A-01: admin web cannot call the API

| | |
|---|---|
| Flow | `https://staging-admin.<domain>` -> preflight `OPTIONS https://staging-api.<domain>/api/v1/admin/auth/login` -> browser blocks the POST |
| Cause | `backend/src/app.ts:216-226` `allowedHeaders` lacks `x-device-id`, `x-device-label` (sent on every call, `api_client.dart:66-68`) and `x-step-up-proof` |
| Not the cause | Origin: `CORS_ORIGINS` lists both web origins (`bootstrap_server.sh:241`). Caddy `connect-src` allows the API (`deploy/staging/Caddyfile`) |
| Owner | Backend (Agent 2). No Flutter or deploy-config change |
| Fix | Add the three headers |
| Proof | OPTIONS preflight test (S0). On the server: admin sign-in works in a browser |
| Also hits | Customer web (same headers), so `STAGING_RUNBOOK.md` step 10.1 "sign in on the web with your phone" fails too. Mobile apps are not affected. `smoke.sh` does not notice (R5) |

## LA-02: no admin can sign in on a production database

| Step | What happens |
|---|---|
| Runbook 10.1: phone sign-in creates a user | Role is `CUSTOMER` (and the web route is blocked by A-01) |
| 10.2a `assign-super-admin.ts` | Needs that user; links `AdminUser` + `SUPER_ADMIN` but never sets `User.role` |
| 10.2b `npm run admin:set-password` | Lists only role `ADMIN`/`STAFF`: says no admin accounts found |
| 10.3 `POST /api/v1/admin/auth/login` | Filters role `ADMIN`/`STAFF` (`admin.controller.ts:5757`): 401 |
| Other path: `seed_gwalior_pilot.ts` | Creates a password admin but refuses `NODE_ENV=production` and non-test database names |

Owner: backend (Agent 2). Fix and test: S0. It blocks first-admin creation: it *is* that step.

## TOTP enrolment

- Enrol: admin web -> Settings -> Governance -> Security -> *Setup 2FA* (`/api/v1/admin/governance/totp/setup` then `/verify`).
- Needs a signed-in ADMIN/STAFF, so **both** bugs block it on the web. No separate TOTP defect seen in this read.
- After verify, all sessions are revoked: sign in again with the 6-digit code.
- `admin_totp_required` is OFF by default. Turn it on only after every admin has enrolled (the server refuses otherwise). Lost phone: `npm run admin:reset-2fa -- <phone>` on the server.

## Related, not a P0

`docs/STAGING_SETUP.md` tells you to run `seed_gwalior_pilot.ts`; its guard refuses that on the staging server (`NODE_ENV=production`). Enter pincodes and services in the admin web after S0.
