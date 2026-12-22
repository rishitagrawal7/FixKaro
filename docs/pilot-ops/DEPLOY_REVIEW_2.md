# Deploy path review 2

| | |
|---|---|
| Date | 2026-12-22 |
| Base | `origin/main` @ `f8e6635` |
| Branch | `security-review-2` |
| Scope | Read-only. No Docker runs, no `.env` read, no cloud action |

Files reviewed:
- `deploy/staging/`: docker-compose.yml, Caddyfile, backup.sh, restore-test.sh, migrate.sh, staging.env.example, backup.env.example
- `backend/`: Dockerfile, .dockerignore, deployment/entrypoint.sh
- `scripts/`: staging/smoke.sh and smoke.ps1, release/go_nogo.ps1 and preflight_release.ps1
- the runbooks that drive them

Agent 3's work on `launch-automation` is out of scope (setup_local_secrets.ps1, build_all.ps1, bootstrap_server.sh). See the requirements list at the end.

The machine-readable list is `DEPLOY_REVIEW_2_FINDINGS.csv`.

**Severity:**
- **P0**: blocks the first real-user deploy.
- **P1**: fix in week 1.
- **P2**: later.

**Status:**
- **CONFIRMED**: traced.
- **SUSPECTED**: not fully traced.

## Verdict

- No P0.
- Two P1s, both cheap.
- The stack itself is sound: Postgres is never published, the container runs as non-root, NODE_ENV and TRUST_PROXY are forced, logs rotate, and backups are fresh-checked and restore-tested.
- **D-01 becomes a stop if real users are invited onto this staging stack**, which `FOUNDER_CRITICAL_PATH.md:38` plans ("Staging/pilot backend").

## P1

### D-01: Real users would get no OTP on this stack. CONFIRMED
- **Where:**
  - `deploy/staging/docker-compose.yml:116-120` forces `SMS_PROVIDER=production`, `DEPLOY_ENV=staging` and `SMS_GATEWAY_URL=http://sms-stub:8025/send`.
  - `SMS_ADAPTER` comes only from staging.env, and it defaults to `gateway` (`backend/src/config/env.ts`; selected at `backend/src/services/sms.service.ts:155`).
  - `deploy/staging/staging.env.example` never mentions `SMS_ADAPTER` or the MSG91 settings.
  - `docs/SMS_SETUP.md:36` says the compose file sets `SMS_ADAPTER=gateway`. It does not.
- **Failure:**
  - The pilot goes live on this stack, and every OTP goes to the in-box stub, so real users cannot sign in except through Truecaller.
  - The production guard allows this because `DEPLOY_ENV=staging` permits the stub (`backend/src/utils/production-guard.ts`, SMS section).
- **Fix:**
  - Add an SMS block to `staging.env.example` (`SMS_ADAPTER=gateway|msg91` plus `MSG91_REQUIRED`).
  - For the pilot, either use a pilot compose without `DEPLOY_ENV=staging` and without the stub, or have bootstrap refuse `pilot` mode unless `SMS_ADAPTER=msg91`.
  - Fix `SMS_SETUP.md:36`.
- **Same root cause:** `staging.env.example:29` says "Never live keys on staging". A pilot on this stack can only take cash, or Razorpay test-mode payments, which are not real money. Decide this explicitly.

### D-02: Off-box backups never expire and can be deleted from the box. CONFIRMED
- **Where:**
  - `deploy/staging/backup.sh:45-47` prunes only local dumps. Nothing in the repo deletes `s3://…/postgres/*` (no `s3 rm`, no lifecycle rule).
  - The server's bucket key (`backup.env.example`, "access key created for this bucket only") can read, write and delete. No versioning is configured.
- **Failure (privacy):** the bucket keeps every dump forever: erased users' phones, addresses and chat, plus full Aadhaar numbers in any dump taken before `20261219100000_mask_aadhaar_numbers` (the migration's own comment says so).
- **Failure (data loss):** anyone who takes over the box can delete every backup.
- **Fix:**
  - Prune bucket copies older than N days in `backup.sh`, keeping monthly copies as the runbook intends.
  - Turn on bucket object versioning, or use a write-only key, so that the box cannot delete history.
  - Document "erasure is complete once older backups expire".
  - Also covers SR-26 (raised to P1 in `SECURITY_REVIEW_P2.md`).

## P2

| ID | Finding | Where | Failure | Fix | Status |
|---|---|---|---|---|---|
| D-03 | Dumps are not encrypted on the client side. They rely on the provider's at-rest encryption. | `deploy/staging/backup.sh:28-43` | A leaked bucket key exposes plaintext phones, addresses and chat. Bank numbers stay encrypted. | Encrypt with `age` or `gpg` to an offline public key before upload. Keep the private key off the box. | CONFIRMED |
| D-04 | `migrate.sh` accepts a fresh local dump even if its upload failed. `backup.sh` renames to `.dump` (`:34`) before `s3 cp` (`:40-43`). | `deploy/staging/migrate.sh:96-101` | The upload fails, the migration runs anyway, then the box dies and the only pre-migration copy dies with it. | Write a `.uploaded` marker after `s3 cp`, and make `migrate.sh` require it. | CONFIRMED |
| D-05 | `migrate.sh` applies every pending migration, with no extra gate for data-destructive ones. | `deploy/staging/migrate.sh:126`; `backend/prisma/migrations/20261219100000_mask_aadhaar_numbers/migration.sql` | The Aadhaar mask is irreversible. On a fresh database it changes nothing, and it is idempotent. The real risk is the pre-mask backups (D-02). | List migrations marked `-- DESTRUCTIVE` and require `--yes-destructive`. After masking a database with real data, delete the older dumps. | CONFIRMED |
| D-06 | The image ships dev dependencies (vitest and tinypool, which have critical advisories, plus tsx), `src/`, and all 49 `scripts/`, of which only 3 have an environment guard. | `backend/Dockerfile:14, 36, 40-41` | Larger attack surface. Example: `scripts/setup_test_admin.ts` upserts an ADMIN with no role rows, which `utils/rbac.helper.ts:379-381` treats as SUPER_ADMIN, if anyone runs it through `docker exec`. | `npm ci --omit=dev` in the runner, but move `prisma` (CLI) into dependencies first, because `entrypoint.sh` and `migrate.sh` call `npx prisma`. Copy only `set-admin-password.ts`, `reset-admin-2fa.ts` and `assign-super-admin.ts`. | CONFIRMED |
| D-07 | The restore test restores onto the same Postgres on the same box. It never proves recovery on a new server, or that bank numbers decrypt. | `deploy/staging/restore-test.sh:30-47` | The box is lost, the restore works, but `DATA_ENCRYPTION_KEY` was never backed up, so payout destinations cannot be read. | Once before the pilot: restore on a fresh instance with the key from the password manager, and decrypt one row (`scripts/encrypt_bank_accounts.ts` path). | CONFIRMED |
| D-08 | `DATA_ENCRYPTION_KEY` exists only in `staging.env` on the box. Keeping an offline copy is manual. | `deploy/staging/staging.env.example:41-44` | The same box loss as D-07. | Bootstrap must make the operator confirm an offline copy before it starts the backend (see the list below). | CONFIRMED |
| D-09 | Disk fill risk: every `--build` leaves old images and build cache, 14 days of local dumps are kept, and there is no disk alert. Log rotation is fine at 20 MB × 5 per container. | `deploy/staging/docker-compose.yml:6-10`; `docs/STAGING_RUNBOOK.md:163-171` | On a 2 GB / 60 GB Lightsail box, Postgres stops when the disk fills. | Add `docker image prune -f` and `docker builder prune -f --filter until=168h` to the update steps, and a cron that warns at 80% `df`. | CONFIRMED |
| D-10 | A setup step on the founder's PC copies the entire server env, with all its secrets, to that PC. | `scripts/release/go_nogo.ps1:36, 93`; `scripts/release/preflight_release.ps1:159-205` | Secrets spread to a laptop. The script never prints values. | Run preflight on the server, or accept a redacted file that holds only the checked keys. | CONFIRMED |
| D-11 | `-AllowWrites` treats any `staging-api.*` host as staging. If the pilot runs on that host, a booking run writes to the live pilot database without `-ConfirmHost`. | `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md:23`; `scripts/release/go_nogo.ps1` | Test customers and bookings land in real pilot data. | Add `-ConfirmHost` for every host once real users exist, or a `PILOT_LIVE=true` marker that the scripts check. | CONFIRMED |
| D-12 | The runbook's "known gaps" section is stale. `/ready` *does* check migrations now (`backend/src/routes/health.ts:31-75`). | `docs/STAGING_RUNBOOK.md:172-173, 210-212` | An operator trusts the doc and not the check (harmless either way). | Update the text. | CONFIRMED |
| D-13 | `backup.env` and `staging.env` permissions are never enforced. | `deploy/staging/backup.sh:7-8`; `deploy/staging/migrate.sh:92` | Another local user can read the bucket keys and secrets. | Bootstrap sets `chmod 600` on both, and the scripts refuse a group- or world-readable file. | CONFIRMED |
| D-14 | Postgres has TLS on but does not require it (default `pg_hba`), and Redis has no password. Both are on the internal Docker network only, with no published port. | `deploy/staging/docker-compose.yml:39-60, 62-74` | Only matters if another container on the network is compromised. | Optional: a `hostssl`-only `pg_hba` and `requirepass` for Redis. | CONFIRMED |
| D-15 | Caddy only starts once the backend is healthy, and Caddy drops the only upstream whenever `/ready` returns 503. | `deploy/staging/docker-compose.yml:137-139`; `deploy/staging/Caddyfile:68-71` | A plain `up -d` on an unmigrated database leaves the web and HTTPS down. A database blip gives fast 503s for up to 30 s. The runbook order (`STAGING_RUNBOOK.md:91-97`) avoids the first case. | Keep this order in bootstrap. Optionally use `depends_on: service_started` for Caddy so the web apps stay up. | CONFIRMED |

## Checked and OK

**Containers and network**
- The backend runs as non-root (`USER fastify`, `backend/Dockerfile:31-32, 48`).
- `.dockerignore` excludes `.env*`, `.git`, `tests`, `backups`, `logs` and `coverage`, and the runner copies only named folders. `backend/` holds no keystore, and `prisma/pilot_config.json` holds no secrets.
- Postgres and Redis are never published. The SMS stub is bound to `127.0.0.1:8025`. Only 80 and 443 are public, and the Lightsail firewall (`STAGING_RUNBOOK.md:27-28`) is the real control, which Docker's iptables rules do not bypass.

**Compose settings**
- The compose file forces `NODE_ENV=production`, `TRUST_PROXY=1`, `DEV_SKIP_OTP=false` and `ADVANCED_MODULES=false` (`docker-compose.yml:107-118`).
- `TRUST_PROXY=1` is right for Caddy alone, which replaces client-sent `X-Forwarded-For`. It must become `2` if a CDN is ever added.
- The database URL uses `sslmode=require`, which the production guard needs.

**Caddy**
- Caddy redirects HTTP to HTTPS automatically. HSTS, nosniff and a CSP are set on the web apps, and `-Server` hides the server header.
- The backend adds frame, referrer and permissions headers on the API.

**Migrations and backups**
- `AUTO_MIGRATE_ON_BOOT` defaults to false (`entrypoint.sh:4`). `migrate.sh` needs a dump less than 60 minutes old and stops when the migration status cannot be read.
- `backup.sh` writes a temp file, verifies it with `pg_restore --list`, and uses `umask 077` and `chmod 600`. AWS keys are passed by name, never on a command line.
- `restore-test.sh` uses a throwaway database and drops it on exit.
- `staging.env`, `backup.env` and `backups/` are git-ignored (`.gitignore:125-128`).

**Checks**
- `/ready` returns 503 on a missing or stuck migration (`health.ts:31-75`), and both healthchecks use it.
- The smoke scripts are read-only, and preflight prints no secret values.

## What Agent 3's `bootstrap_server.sh` must satisfy

Agent 3's branch was not reviewed. These requirements come from the findings above.

1. Create `deploy/staging/backups` as the deploy user (mode 750) before the first `docker compose up`.
2. Write `staging.env` and `backup.env` with `chmod 600`. Never echo values, and never use `set -x` around them (D-13).
3. Generate `JWT_SECRET`, `POSTGRES_PASSWORD` (hex only, because it is embedded in a URL), `SMS_API_KEY` and `DATA_ENCRYPTION_KEY` on the server. Stop until the operator types a confirmation that the `DATA_ENCRYPTION_KEY` offline copy is made (D-08).
4. Ask whether this is staging or the real-user pilot. For the pilot, require `SMS_ADAPTER=msg91` plus every MSG91 setting, and an explicit decision about the payment mode (D-01).
5. Order: `up -d postgres redis sms-stub` → `backup.sh` → `migrate.sh` → `migrate.sh --dry-run` (no pending) → `up -d --build` → wait for `/ready` (D-15). Never set `AUTO_MIGRATE_ON_BOOT=true`.
6. Refuse to continue if `backup.sh` cannot upload (bucket and key must exist first), and run `restore-test.sh` once at the end (D-04, D-07).
7. Do not configure `ufw` as the security boundary. Check, or tell the operator, that the Lightsail firewall is 22 (own IP only), 80 and 443 (`STAGING_RUNBOOK.md:27-28`).
8. Install the daily backup cron (`backup.sh` at 21:30 UTC) and a disk-usage warning cron. Add image and build-cache pruning to the update path (D-09).
9. Never pass `TRUST_PROXY=true`. Keep the compose-forced `1` unless a CDN is added.
10. Print the go/no-go next step without copying `staging.env` off the box (D-10).

## Second pass (trying to disprove each P1)

| ID | Result |
|---|---|
| D-01 | **Held.** Checked:<br>• whether the production guard rejects the stub on staging: it does not (`DEPLOY_ENV=staging` allows `gateway`);<br>• whether the compose file sets `SMS_ADAPTER`: it does not;<br>• whether the env example sets it: it does not.<br>Mitigation: `docs/SMS_SETUP.md:20-29` documents `SMS_ADAPTER=msg91` for production, so it stays P1, not P0. It becomes a stop only if the pilot uses this stack unchanged. |
| D-02 | **Held.** Searched `deploy/`, `scripts/` and the runbooks for `s3 rm`, lifecycle and versioning: none found. The local prune at `backup.sh:46` is the only deletion. Bucket defaults could not be checked, because no cloud access was allowed, so versioning is "not configured by the repo", not "proven off". |
