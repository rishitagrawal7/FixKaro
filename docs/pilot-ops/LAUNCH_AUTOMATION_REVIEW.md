# Launch automation review

- **Date:** 2026-12-22
- **Base:** `origin/main` @ `065b86f` (PR #41, #42 and #43 merged)
- **Branch:** `launch-automation-review`
- **How:** read-only. No code changed, no tests run, no Docker runs, no `.env` read.
- **Reviewed:**
  - `scripts/release/setup_local_secrets.ps1`
  - `scripts/release/build_all.ps1`
  - `deploy/staging/bootstrap_server.sh`
  - `deploy/staging/local_check.sh`
- **Checked against:** the 10 requirements in `DEPLOY_REVIEW_2.md` and findings D-01/D-02.
- **Also answered:** how an ADMIN signs in on a production server.
- **Findings list:** `LAUNCH_AUTOMATION_REVIEW_FINDINGS.csv`

Severity:
- **P0**: blocks the first real deploy or pilot.
- **P1**: fix in week 1.
- **P2**: later.

Status:
- **CONFIRMED**: traced in the code. Docker and git behaviour was not executed, because Docker runs were not allowed.
- **SUSPECTED**: not fully traced.

## Verdict

**NO-GO for the first real Ubuntu run until LA-01 and LA-02 are fixed.** Both fixes are small. Apart from that, the scripts are careful:
- Secrets are generated on the server and passed through the environment, never on a command line or printed.
- `set +x` and `umask 077` are set.
- The scripts refuse to run as root.
- They are idempotent, with volume and secret guards.
- They check the keystore SHA-1.
- Postgres is never exposed.

## P0

### LA-01: `umask 077` before `git clone` makes the backend image unreadable to its own user. CONFIRMED by trace, not executed.
- **Where:**
  - `deploy/staging/bootstrap_server.sh:35` sets `umask 077`, and `:153` clones (`:158` pulls with `--update`).
  - `backend/Dockerfile:12-13, 17, 35, 38, 40-41` uses `COPY`, which keeps file mode bits from the build context.
  - `:48` sets `USER fastify` (uid 1001).
  - Migrations run as that user (`deploy/staging/migrate.sh:107, 126`, `npx prisma …`).
- **What breaks:**
  - git writes the checkout as `0600` files and `0700` folders, so the image gets root-owned `prisma/`, `package.json`, `scripts/` and `src/` that uid 1001 cannot read.
  - Step 4 (`migrate.sh`) cannot open `prisma/schema.prisma`, so the first real run stops there.
  - Even after that, `node dist/server.js` likely cannot read `package.json`, so the ESM module type is lost (SUSPECTED).
  - The docs' `docker compose exec backend npx tsx scripts/…` admin commands fail the same way.
- **Why `local_check.sh` passed:** a Windows or Docker Desktop build context gives files `0755`/`0644`, so the bug only shows on Linux.
- **Fix (both, small):**
  1. `bootstrap_server.sh`: run `git clone` and `git pull` in a subshell with `umask 022`.
  2. `backend/Dockerfile` runner stage, before `USER fastify`: add `RUN chmod -R a+rX /app/package.json /app/package-lock.json /app/prisma /app/scripts /app/src`. This makes the image correct whatever the host umask.
- **One-minute proof on Ubuntu:**
  ```sh
  umask 077; git clone … ; docker build backend -t t
  docker run --rm --entrypoint sh t -c 'id; ls -ld /app/prisma; cat /app/prisma/schema.prisma | head -1'
  ```

### LA-02: No admin can ever sign in on a production database. CONFIRMED.

This is the answer to "how does an ADMIN log in". The path is traced below.

**How sign-in works:**
- The admin app or web only uses **password + optional TOTP**:
  - `lib/features/admin/data/admin_repository.dart:255-270` calls `POST /api/v1/admin/auth/login`.
  - The phone-OTP toggle only appears for a local backend (`admin_login_view.dart:453`).
- No SMS or Truecaller is involved. There is no admin Truecaller flavor, and phone and Truecaller login refuse ADMIN accounts (`backend/src/controllers/auth.controller.ts` `signInCustomerByPhone` → `ADMIN_LOGIN_REQUIRED`).
- `adminLoginHandler` only finds users with `role IN (ADMIN, STAFF)`, `isActive`, and an `adminUser.passwordHash` (`backend/src/controllers/admin.controller.ts`, user lookup right after the rate limit).
- A production server with no SMS provider does not start at all. The production guard requires `SMS_PROVIDER=production` and MSG91 unless `DEPLOY_ENV=staging`, which allows the stub.

**How the first admin would be created today, and why each way fails:**
1. `prisma/seed_gwalior_pilot.ts:33-37` (the only script that creates a password admin) calls `assertSafeLocalDevEnvironment`. That refuses `NODE_ENV=production` and the database name `fixkaro`.
2. Runbook step 10 (`docs/STAGING_RUNBOOK.md:114-123`) has three parts:
   - Sign in as a customer by OTP, through the stub.
   - Run `scripts/assign-super-admin.ts`. This links the SUPER_ADMIN role but **never changes `user.role`, which stays CUSTOMER**.
   - Run `npm run admin:set-password`, which lists only ADMIN/STAFF users (`scripts/set-admin-password.ts:26`). It prints "No active administrative accounts found" and exits.
3. `staff-access` and the staff handlers that create ADMIN users need an admin who is already signed in.

**Failure:** after deploy, nobody can open the admin console. Nobody can add pincodes (runbook step 11), approve KYC or assign jobs. The only escape is hand-written SQL on the live database.

**Smallest safe fix (Agent 2, scripts only, no schema change):**
- In `backend/scripts/assign-super-admin.ts`, before linking the role:
  - Refuse a WORKER account.
  - Set `user.role = 'ADMIN'` and `isActive = true`.
  - If no user matches a `+91` phone, create one (role ADMIN). Then the first admin needs no OTP or SMS at all: shell access to the server is the trust root.
- Make `scripts/set-admin-password.ts` read the password without echo, and stop accepting it in `argv[3]`. Today it lands in shell history and the process list.
- Add a test: assign → set-password → `POST /admin/auth/login` returns 200.
- Fix the runbook step 10 to drop the customer-OTP sub-step.
- This also needs LA-01 fixed, or the script cannot be read inside the container.

## P1

| ID | Finding | Where | Failure | Fix | Status |
|---|---|---|---|---|---|
| LA-03 | D-01 is not covered. The bootstrap never asks staging or pilot, and never sets or checks `SMS_ADAPTER` or the MSG91 settings (requirement 4). | `deploy/staging/bootstrap_server.sh:186-233` (no `SMS_ADAPTER` anywhere); `deploy/staging/docker-compose.yml:116-120` unchanged | A pilot deployed by this script sends every real user's OTP to the in-box stub. | Add `--mode staging\|pilot`. For pilot, require the MSG91 settings (ask hidden, like Razorpay) and set `SMS_ADAPTER=msg91`. Remove the stub URL for pilot, or refuse to finish. | CONFIRMED |
| LA-04 | D-02 is not covered. `backup.sh` is unchanged, so bucket copies are never pruned. The bootstrap writes a bucket key that can delete, and `BACKUP_KEEP_DAYS` affects only local files. | `deploy/staging/bootstrap_server.sh:315-338`; `deploy/staging/backup.sh:45-47` | Backups keep erased users' PII and pre-mask Aadhaar numbers forever. Anyone who takes over the box can delete every backup. | Prune bucket copies in `backup.sh` (`BACKUP_BUCKET_KEEP_DAYS`), and tell the operator to turn on bucket versioning. | CONFIRMED |

## P2

| ID | Finding | Where | Failure | Fix | Status |
|---|---|---|---|---|---|
| LA-05 | Requirement 3 is only partly met. The script echoes "BACK UP DATA_ENCRYPTION_KEY NOW", but nothing stops it from going on, and it suggests printing the key with `grep` (it stays in terminal scrollback). | `bootstrap_server.sh:231-233` | The box is lost, no copy was made, and stored bank numbers cannot be read. | Ask "Type BACKED-UP" before step 4 (`--yes` needs `--key-backed-up`). Show the key once in a cleared screen, or have the operator copy the file with `scp`. | CONFIRMED |
| LA-06 | Requirement 6 is not met. The pre-migration dump stays on the box. `backup.env` is set up only after migrating (step 6), and a failed upload only warns. | `bootstrap_server.sh:284-296, 315-338` | A database with real data is migrated, then the box dies, and the only pre-migration copy dies with it. | Move the backup setup before step 4. For `ROWS>0`, require `backup.sh` (with upload) to succeed before `migrate.sh`. | CONFIRMED |
| LA-07 | GitHub's host key is trusted on first use. `ssh-keyscan` appends whatever answers, with no fingerprint check. | `bootstrap_server.sh:145` | Someone in the middle of the first connection serves a fake repository, whose code then runs as a user in the `docker` group (root-equivalent). | Pin GitHub's published ed25519 fingerprint, and refuse on a mismatch. | CONFIRMED |
| LA-08 | Requirement 8 is only partly met. There is no disk-usage alert and no image or build-cache prune. | `bootstrap_server.sh:330-338` | The disk fills, Postgres stops, and the outage is silent. | Add a cron that warns at 80% `df`, and add `docker image prune -f` / `docker builder prune -f --filter until=168h` to update runs. | CONFIRMED |
| LA-09 | The bucket name is not validated, yet `backup.env` is later run by bash with `. ./backup.env`. | `bootstrap_server.sh:317, 323`; `deploy/staging/backup.sh:8`; `deploy/staging/restore-test.sh:9` | A typo with a space, `$` or `;` breaks the nightly backup or runs as shell. Operator input only. | Validate with `^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$`, and the key ID with `^[A-Z0-9]{16,128}$`. | CONFIRMED |
| LA-10 | The email is loosely validated and is used in `staging.env` and the Caddyfile (`{$ACME_EMAIL}`). | `bootstrap_server.sh:91` | A `}`, `#` or quote in it breaks Caddy or compose parsing. Operator input only, so no privilege is gained. | Tighten to `^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$`. | CONFIRMED |
| LA-11 | Firewall guidance: ufw is enabled (22 is allowed first, so there is no lockout on the default port), but the script never says to limit SSH to the operator's own IP in Lightsail. Ports published by Docker bypass ufw anyway (today only 80, 443 and 127.0.0.1:8025). | `bootstrap_server.sh:116-120` | SSH stays open to the world, and a custom `sshd` port would lock the operator out. | Print "Lightsail → Networking: 22 = your IP only". Read the sshd port from `sshd -T` before `ufw enable`. | CONFIRMED |
| LA-12 | `local_check.sh` builds and tags `fixkaro-backend:staging`, the same tag the live stack uses. | `deploy/staging/local_check.sh:63`; `docker-compose.yml:95` | Run on the server by mistake, it replaces the live image, and the next restart picks up untested code. | Use `-p` with a project-specific image override (for example `image: fixkaro-backend:localcheck` in `override.yml`), or refuse when `/etc/os-release` is Ubuntu with a live `fixkaro-staging` project. | CONFIRMED |
| LA-13 | With `-Production`, `build_all.ps1` never builds the admin web. Only `staging-api.*` addresses build it. | `scripts/release/build_all.ps1` web step | A production release has no admin console build. | Add an admin web build for production, or fail with a clear message. | CONFIRMED |
| LA-14 | `build_all.ps1 -ServerEnvFile` still means copying the whole server env to the laptop (D-10). | `scripts/release/build_all.ps1` preflight step | Secrets spread to the laptop. | Run preflight on the server, or pass a redacted file. | CONFIRMED |

## Checked and OK

**Secrets**
- Generated secrets go to awk through the environment, not on a command line (`bootstrap_server.sh:172-180, 211-215`).
- `backup.env` is written with the bash `printf` builtin, so nothing shows in the process list.
- Prompts are hidden (`read -s`, `Read-Host -AsSecureString`).
- `set +x`, and the ERR trap prints only the command's first word.
- Temp files: `mktemp` in place with umask 077 in the bootstrap, and `%TEMP%` deleted in a `finally` block in `setup_local_secrets.ps1:76-84`.
- keytool gets passwords through `-storepass:env`.
- No secret is printed or logged in any of the 4 scripts.

**Safety guards**
- The bootstrap refuses root and non-Ubuntu.
- Secrets are never regenerated over an existing Postgres volume or encryption key (`:186-210`).
- The cron entries are de-duplicated.
- Running against a database that already holds data needs a typed `MIGRATE <domain>`.
- Live Razorpay keys and `YOUPI_*` are refused.

**Compose and network**
- Postgres is still unpublished, and `TRUST_PROXY=1` and `NODE_ENV=production` are written.
- `ufw allow 22` comes before `ufw enable`.

**Input handling**
- The domain is strictly validated (`:87-89`), so nothing can be injected through it.
- `setup_local_secrets.ps1` writes only after `git check-ignore` passes, verifies the keystore SHA-1, and refuses the debug keystore.
- `build_all.ps1` refuses a live key without `-Production`, and checks the package name and signer SHA-1 of every APK.

**`local_check.sh`**
- It uses a throwaway database and compose project, and refuses when a real `staging.env` is present.

## The 10 requirements from DEPLOY_REVIEW_2

| # | Requirement | Met? |
|---|---|---|
| 1 | `backups/` folder as the deploy user | Yes (`:236-237`) |
| 2 | Env files chmod 600, never echoed, no `set -x` | Yes. The `chmod 600` check is in the bootstrap, but `backup.sh` does not enforce it |
| 3 | Secrets generated on the server, plus a typed confirmation of the key's offline copy | Partly (LA-05) |
| 4 | Staging vs pilot, and MSG91 for the pilot | **No (LA-03)** |
| 5 | Backup → migrate → up order, never auto-migrate | Yes (`:241-301`) |
| 6 | Uploaded backup before migrating, then a restore test | Partly (LA-06). The restore test runs once and then weekly |
| 7 | Don't treat ufw as the boundary, and set the Lightsail firewall | Partly (LA-11) |
| 8 | Backup cron, disk alert, prune | Partly (LA-08) |
| 9 | Never `TRUST_PROXY=true` | Yes (`:201`) |
| 10 | No env copy off the box | Yes for the bootstrap. `build_all -ServerEnvFile` still allows it (LA-14) |

## Second pass (trying to disprove each P0 and P1)

| ID | Result |
|---|---|
| LA-01 | **Held, with one gap.** Checks made:<br>• Does anything reset modes? No: no `chmod -R`, no `umask 022`, no `COPY --chmod` in the Dockerfile.<br>• Does the documented flow avoid the clone? No: the runbook copies the script to `~` with `scp`, so it takes the clone branch (`:137-155`).<br>• Even a manual checkout is hit by `--update` (`:158`), because changed files are rewritten as `0600`.<br>• Does `migrate.sh` run as root? No: compose `run` uses the image's `USER fastify`.<br>The gap: it was not executed, because Docker runs were not allowed. The proof command above settles it in a minute. |
| LA-02 | **Held.** Checks made:<br>• No migration inserts users.<br>• The only code that sets role ADMIN is two staff handlers that need a signed-in admin (`admin.controller.ts:3223`, `staff-access.controller.ts:515`).<br>• The pilot seed refuses `NODE_ENV=production` and the database `fixkaro`.<br>• The admin login query requires role ADMIN/STAFF.<br>• `assign-super-admin.ts` never updates `user.role`. |
| LA-03 | Held. `grep SMS_ADAPTER` finds nothing in the bootstrap or the compose file, and `staging.env.example` is unchanged. |
| LA-04 | Held. `backup.sh` is unchanged since DEPLOY_REVIEW_2. There is no `s3 rm` and no lifecycle rule in the repo. |

## Fix prompts

**Agent 3 (scripts):**
- In `deploy/staging/bootstrap_server.sh`, wrap `git clone` (`:153`) and `git pull` (`:158`) in `( umask 022; … )`.
- Add `--mode staging|pilot`. For pilot:
  - Ask the MSG91 settings hidden, set `SMS_ADAPTER=msg91`, and refuse to finish without them.
  - Move the backup setup before step 4. If the database has rows, require `backup.sh` to upload before `migrate.sh`.
  - Require a typed confirmation that `DATA_ENCRYPTION_KEY` is backed up.
- Pin GitHub's ed25519 host key.
- Validate the bucket name and the email.

**Agent 2 (backend):**
- In the `backend/Dockerfile` runner stage, before `USER fastify`, add `RUN chmod -R a+rX /app/package.json /app/package-lock.json /app/prisma /app/scripts /app/src`.
- In `backend/scripts/assign-super-admin.ts`:
  - Refuse WORKER users.
  - Set `role=ADMIN` and `isActive=true`.
  - Create the user when a `+91` phone matches nobody.
- In `backend/scripts/set-admin-password.ts`, read the password without echo and drop `argv[3]`.
- Add a test: assign → set-password → admin login 200.
- In `deploy/staging/backup.sh`, prune bucket copies older than `BACKUP_BUCKET_KEEP_DAYS` (default 30).
- Update `docs/STAGING_RUNBOOK.md` step 10.
