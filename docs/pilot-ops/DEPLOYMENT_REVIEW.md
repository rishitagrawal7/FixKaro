# FixKaro Deployment & Staging Adversarial Review

**Scope:** Adversarial paper review of `deploy/staging/*`, `backend/Dockerfile`, `backend/deployment/entrypoint.sh`, `backend/package.json`, `backend/src/{app,server,config/env,routes/health,middleware/rate-limit.middleware,utils/production-guard}.ts`, `scripts/release/*`, and runbooks (`docs/STAGING_RUNBOOK.md`, `docs/MIGRATION_RUNBOOK.md`) on `origin/main` (`621cceb`). No Docker, DB, or backend commands were run; runtime behaviour on Ubuntu/Lightsail is marked **`UNVERIFIED`** where not executed.

---

## 1. Ranked Findings (P0 / P1 / P2)

### P0 — Will Break First Run or Cause Irreversible Data Loss

1. **`DATA_ENCRYPTION_KEY` empty in `staging.env.example` & omitted in `STAGING_RUNBOOK.md`**
   - **Location:** `deploy/staging/staging.env.example:43`, `deploy/staging/docker-compose.yml:110`, `backend/src/utils/production-guard.ts:56-57`, `docs/STAGING_RUNBOOK.md:50-60`
   - **Effect:** `docker-compose.yml:110` fails fast if `DATA_ENCRYPTION_KEY` is unset/empty, and `production-guard.ts:56` refuses startup unless it is 32 bytes. `STAGING_RUNBOOK.md:50-60` only tells the operator to generate `POSTGRES_PASSWORD`, `JWT_SECRET`, and `SMS_API_KEY`, so first `docker compose up` aborts immediately.
   - **Fix:** Generate `openssl rand -base64 32` for `DATA_ENCRYPTION_KEY` in `staging.env` and back it up offline before first boot (`docs/MIGRATION_RUNBOOK.md:25`).

2. **Destructive Aadhaar masking migration runs automatically on container boot (`entrypoint.sh`)**
   - **Location:** `backend/deployment/entrypoint.sh:4`, `backend/Dockerfile:57`, `backend/prisma/migrations/20261219100000_mask_aadhaar_numbers/migration.sql:1-12`, `docs/MIGRATION_RUNBOOK.md:22-23,30`
   - **Effect:** `entrypoint.sh` executes `npx prisma migrate deploy` automatically before `node dist/server.js`. Migration `20261219100000_mask_aadhaar_numbers` permanently overwrites 12-digit Aadhaar numbers to `XXXXXXXX1234` (`migration.sql:6-12`). Deploying a new image without taking a verified backup first destroys pre-migration numbers, and image rollback cannot restore them. Similarly, `20261214090000_encrypt_bank_and_persist_reviews` requires a separate `encrypt_bank_accounts.ts --apply` backfill after image deploy (`docs/MIGRATION_RUNBOOK.md:30-36`), leaving a brief unencrypted window while maintenance mode does not block admin (`MIGRATION_RUNBOOK.md:45`).
   - **Fix:** Always run `./backup.sh` + `./restore-test.sh` before `docker compose up -d --build` on any existing DB; ideally run `prisma migrate deploy` as an explicit pre-start job rather than inside the serving container entrypoint.

3. **`backup.sh` `./backups` host bind-mount permission failure on Linux (`UID 70` vs `ubuntu`)**
   - **Location:** `deploy/staging/backup.sh:12,18-19`, `deploy/staging/docker-compose.yml:47`
   - **Effect:** `backup.sh:12` runs `mkdir -p backups` as the host user (`ubuntu`, UID 1000, mode `0755`), then runs `pg_dump ... -f "/backups/${FILE}"` inside `postgres:16-alpine` (where `postgres` runs as UID `70`). On first run on Linux, `pg_dump` will fail with `Permission denied` (`UNVERIFIED` on live Linux host).
   - **Fix:** Stream `pg_dump` to stdout and redirect on host (`docker compose --env-file staging.env exec -T postgres pg_dump -U fixkaro -d fixkaro --format=custom --no-owner --no-privileges > "backups/${FILE}"`) or `chown 70:70 deploy/staging/backups`. Same ownership applies to `restore-test.sh:19,27`.

4. **First-time Docker Compose `restore-test.sh` / `backup.sh` `pg_restore` vs `staging.env` / `go_nogo.ps1` release gate mismatches**
   - **Status (later change):** this review is a snapshot; `go_nogo.ps1` is now read-only by default for non-local URLs and runs the booking run only with `-AllowWrites` (see `LAUNCH_DAY_RUNBOOK.md`). The line numbers below refer to the old script.
   - **Location:** `scripts/release/go_nogo.ps1:38-48,55-58`, `scripts/dev/pilot_check.ps1:8,35,42`, `scripts/release/preflight_release.ps1:123-151`
   - **Effect:**
     - `go_nogo.ps1:38-42` calls `scripts/dev/pilot_check.ps1` without `-Phone` when omitted, causing `pilot_check.ps1:42` to always `FAIL`.
     - `go_nogo.ps1:44` unconditionally runs `backend/scripts/backup_now.ps1` against the **local** DB even when checking staging/prod.
     - `go_nogo.ps1:46-48` relies on a self-reported `-ServerRestoreTested` `[datetime]` parameter with no automated check.
     - `preflight_release.ps1:123-151` checks `DEV_SKIP_OTP` in `ServerEnvFile`, but does **not** check `DATA_ENCRYPTION_KEY` or `ADVANCED_MODULES=false` in `ServerEnvFile`, nor `new_bookings_enabled=true` on `/api/v1/config/flags`.
   - **Fix:** Pass `-Phone` to `go_nogo.ps1`, skip local `backup_now.ps1` for remote targets (verify `restore-test.sh` output instead), and add `DATA_ENCRYPTION_KEY` + `ADVANCED_MODULES` checks to `preflight_release.ps1`.

### P1 — Security, Reliability & Operational Risks

5. **Contradictory Keystore Instructions (`STAGING_RUNBOOK.md` vs `RELEASE_KEYSTORE.md` & `make_keystore.ps1`)**
   - **Location:** `docs/STAGING_RUNBOOK.md:114-115` vs `docs/RELEASE_KEYSTORE.md:10-15,47` and `scripts/release/make_keystore.ps1:8-9,21-23,62-64`
   - **Effect:** `STAGING_RUNBOOK.md:114-115` tells the founder to create `android\upload-keystore.jks` *inside* the repo with alias `upload`, whereas `make_keystore.ps1` and `RELEASE_KEYSTORE.md` forbid any path inside a git checkout and use `%USERPROFILE%\fixkaro-keys\fixkaro-upload.jks` with alias `fixkaro-upload`.
   - **Fix:** Follow `make_keystore.ps1` + `RELEASE_KEYSTORE.md` exclusively (outside git repo).

6. **Caddy Healthcheck Uses `/health` (Liveness) Instead of `/ready` (DB Readiness)**
   - **Location:** `deploy/staging/Caddyfile:49-52`, `backend/Dockerfile:54` vs `deploy/staging/docker-compose.yml:116`, `backend/src/routes/health.ts:10-52`
   - **Effect:** `/health` returns `200 ok` even when PostgreSQL is unreachable (`health.ts:10-17`). Caddy's `health_uri /health` and Dockerfile's `HEALTHCHECK` consider the backend healthy before Postgres is reachable; only `docker-compose.yml:116` checks `/ready`.
   - **Fix:** Point `Caddyfile:50` `health_uri` and `Dockerfile:54` to `/ready`.

7. **Postgres Self-Signed TLS (`sslmode=require`) Without CA Verification**
   - **Location:** `deploy/staging/docker-compose.yml:8-24,33-39,53-54,102`, `backend/src/utils/production-guard.ts:90-91`
   - **Effect:** Postgres is isolated on `networks: [internal]` (port `5432` is never published to the host, `:53-54`), and `pg-certs` generates a 10-year self-signed cert so `sslmode=require` satisfies `production-guard.ts:90-91`. Traffic is encrypted on the Docker bridge, though `sslmode=require` does not verify server identity (acceptable on single-host Docker `internal` network; for managed PG on prod, use `sslmode=verify-full` + CA cert).

8. **Rate-Limit IP Accuracy Depends Strictly on `TRUST_PROXY: "1"`**
   - **Location:** `deploy/staging/docker-compose.yml:104`, `backend/src/app.ts:71-81`, `backend/src/middleware/rate-limit.middleware.ts:34-47`
   - **Effect:** Behind Caddy (`1` reverse-proxy hop), `TRUST_PROXY: "1"` configures Fastify's hop function `hop < 1` (`app.ts:78`), so `request.ip` resolves the client IP from `X-Forwarded-For`. If Cloudflare or an ALB is later added in front of Caddy without updating `TRUST_PROXY` to `"2"` (or trusted CIDRs), rate limits will key on Caddy/proxy IP and throttle all users together.

9. **PowerShell 5.1 Script Pitfalls (`go_nogo.ps1`, `make_keystore.ps1`, `preflight_release.ps1`)**
   - **Location:** `scripts/release/go_nogo.ps1:29-30`, `scripts/release/make_keystore.ps1:29,53-54,78-86`, `scripts/release/preflight_release.ps1:59`
   - **Effect:** `go_nogo.ps1` lacks `$ErrorActionPreference = 'Stop'`; `make_keystore.ps1` converts `SecureString` via `SecureStringToBSTR` without `ZeroFreeBSTR` in `finally`, and runs `keytool -v` (which writes to stderr) while `$ErrorActionPreference = 'Stop'`, which can throw in Windows PowerShell 5.1. `preflight_release.ps1:59` runs `git check-ignore` under `$ErrorActionPreference = 'Stop'`.
   - **Fix:** Temporarily set `$ErrorActionPreference = 'Continue'` around native stderr commands and call `ZeroFreeBSTR` in `finally`.

10. **`sms-stub.mjs` Has Unauthenticated `GET /last`**
    - **Location:** `deploy/staging/sms-stub.mjs:40-43`, `deploy/staging/docker-compose.yml:79-80`
    - **Effect:** Bound to `127.0.0.1:8025` on host (`docker-compose.yml:80`), so external internet cannot reach it, but any local process/container on the `internal` network can read OTPs via `GET /last?to=...` without `Authorization`. Acceptable for staging-only stub; never deploy `sms-stub` or `DEPLOY_ENV=staging` to production (`production-guard.ts:96-97`).

### P2 — Hardening, Disk & Rollback Gaps

11. **No Docker Log Rotation Configured**
    - **Location:** `deploy/staging/docker-compose.yml:26-143`
    - **Effect:** Default Docker `json-file` driver has no `max-size` / `max-file`, risking filling the 60 GB Lightsail SSD over time (even though `app.ts:88-127` redacts auth/OTP/bank/KYC fields from Pino logs).
    - **Fix:** Add `logging: { driver: "json-file", options: { "max-size": "20m", "max-file": "5" } }` to services.

12. **`scripts/pilot/` Does Not Exist & Two Divergent Staging Docs**
    - **Location:** `docs/STAGING_SETUP.md` vs `docs/STAGING_RUNBOOK.md`
    - **Effect:** `scripts/pilot/` does not exist (pilot script is `scripts/dev/pilot_check.ps1`); `docs/STAGING_SETUP.md` describes an older generic S3/PG15/fixed-domain setup (`FIELD_ENCRYPTION_KEY`, `day1_smoke_test.sh`), while `docs/STAGING_RUNBOOK.md` matches `deploy/staging/`.
    - **Fix:** Treat `docs/STAGING_RUNBOOK.md` as canonical for Lightsail staging.

13. **`backend/Dockerfile` Keeps DevDependencies in Runner Image**
    - **Location:** `backend/Dockerfile:14,36,40-41`
    - **Effect:** Copies all `node_modules` (including `vitest`, `puppeteer-core`, `autocannon`) so `tsx` can run `scripts/*.ts` inside the container. Safe functionally, just larger image (~extra 100+ MB) and slower build on 2 GB RAM Lightsail.

14. **Rollback Data-Loss Window**
    - **Location:** `docs/MIGRATION_RUNBOOK.md:45-46`, `docs/STAGING_RUNBOOK.md:139-149`
    - **Effect:** Rolling back after `encrypt_bank_accounts.ts` requires running `--revert` in the new image before starting the old image; rolling back a schema migration via `pg_restore` drops all writes since the pre-deploy dump.

---

## 2. First Deploy Step List (with Verify Commands)

*(Based on `docs/STAGING_RUNBOOK.md:21-109` + fixes for P0 findings above; `UNVERIFIED` on live Lightsail until executed.)*

1. **Provision Lightsail Mumbai (`ap-south-1`) + Static IP + Firewall (22/80/443) + DNS A records (`staging`, `staging-admin`, `staging-api`) + Daily Snapshots + $1 Backup Bucket:**
   - Verify DNS: `nslookup staging-api.<domain>` returns the Lightsail static IP.
2. **Install Docker & clone repo on server:**
   - Verify: `docker --version && docker compose version` exits `0`.
3. **Create `deploy/staging/staging.env` and `deploy/staging/backup.env` (`chmod 600`), including `DATA_ENCRYPTION_KEY=$(openssl rand -base64 32)` (and back up `DATA_ENCRYPTION_KEY` offline):**
   - Verify keys exist without printing values: `grep -E '^(STAGING_DOMAIN|POSTGRES_PASSWORD|JWT_SECRET|SMS_API_KEY|DATA_ENCRYPTION_KEY)=' deploy/staging/staging.env | cut -d= -f1`
4. **Build Customer & Admin Web (`build-web.ps1`) on PC and `scp` to `~/fixkaro/deploy/staging/web/`:**
   - Verify on server: `ls -lh ~/fixkaro/deploy/staging/web/customer/main.dart.wasm ~/fixkaro/deploy/staging/web/admin/main.dart.wasm`
5. **Fix `./backups` ownership before backup/start (P0 #3):** `mkdir -p ~/fixkaro/deploy/staging/backups && sudo chown 70:70 ~/fixkaro/deploy/staging/backups`
   - Verify: `stat -c '%u:%g %a' ~/fixkaro/deploy/staging/backups` shows `70:70`.
6. **Start stack:** `cd ~/fixkaro/deploy/staging && docker compose --env-file staging.env up -d --build`
   - Verify: `docker compose --env-file staging.env ps` (all services `healthy`/`running`) and `curl -fsS https://staging-api.<domain>/ready` returns `{"status":"ready",...,"database":"connected"}`.
7. **Bootstrap Super Admin & Pincodes (`STAGING_RUNBOOK.md:78-88`), set Razorpay Test webhook (`:90-92`), run smoke test:**
   - Verify: `node deploy/staging/smoke.mjs --api https://staging-api.<domain> --phone +91XXXXXXXXXX --pincode 474001` prints `SMOKE TEST PASSED`.
8. **Run first backup, restore test, and install daily cron (`02:30 IST`):**
   - Verify: `./backup.sh && ./restore-test.sh` prints `RESTORE TEST PASSED`.
