# Lightsail first run: exact commands, expected output, what to do when it fails

Companion to [TODAY_FOUNDER_CHECKLIST.md](TODAY_FOUNDER_CHECKLIST.md) Part A (same order). `PS>` = PowerShell on the
laptop in the repo folder; `$` = on the server. `<domain>`, `<ip>`, `<key.pem>`, `<email>` are yours.

**UNVERIFIED:** nothing in this guide has been run on a real Lightsail box. Outputs show the *shape* printed by the
scripts (taken from their source); ids, times and sizes will differ. Cloud console labels may have changed.
Never paste `staging.env`, `backup.env`, keys or OTP codes into chat or tickets.

**Never run a server before? Read this first.**
- Do the steps in order, one command at a time. Go on only when you see what "Expect" says.
- Something else printed? Stop. Read that step's **If different** line, then the table at the end.
- `PS>` or a `powershell` block is your laptop. A `bash` block is the server (after `ssh`). `exit` leaves the server.
- While typing a password or key on the server nothing appears on screen. That is normal.
- `Ctrl+C` stops a command. Re-running `bootstrap_server.sh` is safe.

Order: 1 server, 2 DNS, 3 bucket, 4 bootstrap, 5 save the key, 6 web apps, 7 backups, 8 admin, 9 optional keys,
10 Docker smoke, 11 go/no-go. Later: 12 updates, 13 roll back.

**The separate database roles are not in `main` yet** (PR #129, blocked). Lines marked **[after #129]** apply once the
server's code has the file `deploy/staging/db_roles.sh`. **Before any update, run the check at the top of step 12.**

## Before you start
- Domain registrar access, a Razorpay **test** key pair, a password manager.
- `bootstrap_server.sh` must have Linux line endings. Copy it from a normal `git clone` (`.gitattributes` keeps `.sh` as LF).

## 1. Create the instance (console)
**Preferred:** `scripts\cloud\lightsail_create.ps1` does sections 1 and the static IP and firewall for you
(TODAY_FOUNDER_CHECKLIST.md step 2); then `<key.pem>` below is `$HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging`.
By hand instead:
Lightsail → Create instance → **Mumbai (ap-south-1)** → Linux → OS only → **Ubuntu 24.04 LTS** → plan with **at least
2 GB RAM** → name `fixkaro-staging`. Then Networking → create and attach a **static IP**. Instance → Networking → IPv4
firewall: **SSH 22 from your own IP only**, HTTP 80, HTTPS 443, nothing else.
```powershell
ssh -i <key.pem> ubuntu@<ip> "lsb_release -ds; free -h | head -2; df -h / | tail -1"
```
Expect `Ubuntu 24.04... LTS`, about `1.9Gi` total memory, a mostly empty disk.
With 2 GB, add swap before building (no script does this):
```bash
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

## 2. DNS
Three **A** records to `<ip>`: `staging`, `staging-admin`, `staging-api`.
```powershell
"staging","staging-admin","staging-api" | ForEach-Object { Resolve-DnsName "$_.<domain>" -Type A | Select-Object Name,IPAddress }
```
Expect all three showing `<ip>`. **If different:** fix the record at your registrar and wait (up to an hour). Do not continue to HTTPS until they do (Let's Encrypt limits failed attempts).

## 3. Backup bucket (console)
Lightsail → Storage → Create bucket (Mumbai) → Permissions → create access key. Store both halves in the password manager.
The bootstrap asks for them hidden, and refuses a bucket name with capitals or spaces.
Expect a bucket and one access key. **If different** (secret not copied): delete that key and make a new one.

## 4. Bootstrap
```powershell
scp -i <key.pem> deploy\staging\bootstrap_server.sh ubuntu@<ip>:~
ssh -i <key.pem> ubuntu@<ip>
```
```bash
bash bootstrap_server.sh --domain <domain> --email <email> --mode staging
```
Expected, in order:
```
==== 1/7 System packages, Docker, firewall, security updates ====
Type FIREWALL-OK once the Lightsail firewall matches:
==== 2/7 Repository ====            OK    cloned main into /home/ubuntu/fixkaro   (or prints a deploy key and stops)
==== 3/7 staging.env (secrets generated here, never printed) ====
OK    POSTGRES_PASSWORD set ... JWT_SECRET set ... DATA_ENCRYPTION_KEY set
(hidden prompts: Razorpay test keys)   then: Type SAVED once the key is stored offline
(hidden prompts: bucket name and keys)
==== 4/7 Database and migrations ... ====  OK    N migration(s) pending / backup uploaded: backups/... / migrations applied
==== 5/7 Backend + Caddy (HTTPS) ====      OK    backend healthy: /health ok, /ready database connected
==== 6/7 Backup cron, restore test, monitoring ====  OK    restore test passed (backups/restore-test.log)
==== 7/7 Smoke test ====              OK    DNS staging-api.<domain> -> <ip> ... then the smoke PASS/FAIL list
==== Go/no-go checks on this server ... ====   OK lines; any "NO-GO:" line is a stop
==== Summary ====  Mode, Backups ... restore test: passed, Smoke: 0 (0 = all passed)
```
**What you do not type:** passwords and `SMS_STUB_API_KEY` (the stand-in SMS key) are generated into `staging.env` for
you. **[after #129]** `DB_OWNER_PASSWORD` and `DB_APP_PASSWORD` are added too, and step 4/7 prints
`OK: database roles: the app has data access only, migrations run as the owner role`.
**If different:** the line starting `FAIL` says what to fix; fix it and run the same command again.
It builds the backend on the box (5–15 min on 2 GB). Re-running is safe: finished steps are skipped and secrets kept.
`Smoke:` may be non-zero until the web apps are uploaded (step 6).

## 5. Save the data encryption key (the bootstrap waits for this)
```bash
grep ^DATA_ENCRYPTION_KEY= ~/fixkaro/deploy/staging/staging.env    # private terminal; then: clear
```
Expect one line, 44 characters after `=`. Save it in your password manager plus two offline copies, never next to the
backups. **If different** (nothing printed): run `bootstrap_server.sh` again; never invent a key for a used database.

## 6. Web apps and smoke
On the laptop (needs the release secrets, checklist step 1):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -ExpectMode staging
scp -i <key.pem> -r deploy\staging\web ubuntu@<ip>:~/fixkaro/deploy/staging/
ssh -i <key.pem> ubuntu@<ip> "bash ~/fixkaro/scripts/staging/smoke.sh --domain <domain>"
```
Expect `BUILD_ALL OK`, then a list of `PASS` lines. Until the pilot area is set up, one line
`FAIL  pincode 474001 ...` remains and smoke exits **1**: that is expected. Add the area in the Admin panel (needs an
admin account), then smoke exits 0. Any other `FAIL` line is a real problem.
**If different:** `BUILD_ALL` stops with a named reason (fix it on the laptop, run again); for smoke see the table.

## 7. Backups and monitoring
```bash
cd ~/fixkaro/deploy/staging
bash backup.sh && bash restore-test.sh
sudo FIXKARO_STAGING="$HOME/fixkaro/deploy/staging" bash /usr/local/lib/fixkaro-monitor/monitor.sh --status
sudo FIXKARO_STAGING="$HOME/fixkaro/deploy/staging" bash /usr/local/lib/fixkaro-monitor/monitor.sh --self-test
bash server_env_check.sh
```
Expect `backup ok: s3://...`, `RESTORE TEST PASSED`, seven `ok` lines, `self-test sent` (needs a Telegram or email value
in `/etc/fixkaro/alert.env`), `SERVER ENV OK`. Off-site encrypted copy: [BACKUPS_AND_KEYS.md](BACKUPS_AND_KEYS.md).

## 8. First admin and two-step login
Use a mobile number that is **not** used in the customer or partner app. Have an authenticator app (Google
Authenticator or similar) open on your phone.
```bash
cd ~/fixkaro/deploy/staging
docker compose --env-file staging.env exec -it backend npm run admin:first
```
Expect questions: mobile number, full name, email (optional), password twice (12+ characters, not shown). Then
`Add this to an authenticator app (shown only now):` with a key; add it, type the 6-digit code. The screen clears and says
`Admin created with two-step login. Sign in on the admin panel now.`

| If different | Do |
|---|---|
| `An admin who can sign in already exists` | sign in with that account; a second founder: add `-- --add-another` |
| `The two passwords differ. Nothing was saved.` or the code is refused | run it again (turn on automatic time on the phone) |
| `Run this in an interactive terminal` | keep `-it` and type it in your ssh window |
| Lost the phone later | `docker compose --env-file staging.env exec -it backend npm run admin:reset-2fa -- <phone>` **[after #129]** `... exec -it backend node ops/scripts/reset-admin-2fa.js <phone>` |

Then sign in at `https://staging-admin.<domain>` and add the pincode under **Service Areas** (`474001`). Run the smoke
command from step 6 again: it must now exit 0.
Later, when **every** admin and staff member has two-step set up (**Governance > 2-step**), turn on the feature flag
"Require 2-step code for admin and staff login". It refuses to turn on until all have enrolled.

## 9. Optional keys: push/photos (Firebase) and encrypted bucket copies
**Firebase** (without it: no push notifications, no photo uploads). Firebase console → Project settings → Service
accounts → **Generate new private key** (a JSON file: keep it private, delete it after).
```bash
cd ~/fixkaro/deploy/staging && nano staging.env     # Ctrl+O, Enter saves; Ctrl+X leaves
docker compose --env-file staging.env up -d backend
```
Fill `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_STORAGE_BUCKET` and
`FIREBASE_PRIVATE_KEY="..."` (one line, in double quotes, keeping the `\n` marks exactly as in the JSON).
Expect `Started` or `Running`, and `healthy` in `docker compose --env-file staging.env ps` within about a minute. Then upload
a photo from the app. **If different** (upload refused: `Firebase Storage is not configured`): a value is missing or cut.

**`BACKUP_AGE_RECIPIENT`** encrypts the bucket copy. Required for real users. It goes in **`backup.env`**, not
`staging.env`. On your laptop (install: `winget install FiloSottile.age`):
```powershell
age-keygen -o fixkaro-backup.key
```
Expect `Public key: age1...`. Keep the file `fixkaro-backup.key` offline, never on the server: without it the bucket
copies cannot be opened. On the server, `nano backup.env`, add the line `BACKUP_AGE_RECIPIENT=age1...` (no `#`, nothing
after the key), then `bash backup.sh`. Expect `backup ok: s3://...` with a name ending `.age`.
**If different:** `must be an age public key` = wrong or cut value; `age is missing` = `sudo apt-get install -y age`.

## 10. Docker smoke test (on the server)
Proves this commit builds, migrates an empty database and starts, with no unsafe image. It uses a separate throwaway
database and deletes it; your data is not touched. Do it in a quiet hour. The SMS stand-in is stopped meanwhile
(testers cannot get codes), because both stacks use port 8025. Takes about 5–15 minutes on 2 GB (needs the swap of step 1).
```bash
cd ~/fixkaro/deploy/staging && docker compose --env-file staging.env stop sms-stub
rm -rf ~/fixkaro-smoke && git clone ~/fixkaro ~/fixkaro-smoke
bash ~/fixkaro-smoke/deploy/staging/local_check.sh --image-checks
docker compose --env-file staging.env start sms-stub
rm -rf ~/fixkaro-smoke
```
Run the last two lines **even if the check failed**.
Expect `PASS  migrations: ...`, `PASS  /health`, `PASS  /ready (database connected)`, `IMAGE CHECKS OK` and
`LOCAL CHECK DONE: ...`. A `FAIL  pincode 474001` line with a `NOTE` under it, and `FAIL  customer web` lines, are expected.

| If different | Meaning / do |
|---|---|
| `staging.env exists here` | you ran the copy inside `~/fixkaro`: use the `~/fixkaro-smoke` path |
| `port is already allocated` | the SMS stand-in was not stopped, or an old run is left: `docker ps` |
| `Killed`, exit 137 | out of memory: check `free -h` shows swap |
| any other `FAIL` line | do not go live on this commit; send the output (it has no passwords) to the developer |

## 11. Go / no-go, in this order
1. Server: `bash ~/fixkaro/deploy/staging/server_env_check.sh` → `SERVER ENV OK`. **If different:** each `FAIL` line names
   the setting; fix it, `docker compose --env-file staging.env up -d backend`, run again.
2. Server: `cd ~/fixkaro/deploy/staging && bash backup.sh && bash restore-test.sh` → `RESTORE TEST PASSED`. Note today's date.
3. Steps 6 and 8 are done: web apps uploaded, admin signs in, pincode added, smoke exits 0.
4. Laptop, once, so SSH remembers the server under its API name (type `yes` when asked):
```powershell
ssh -i <key.pem> ubuntu@staging-api.<domain> "bash fixkaro/deploy/staging/server_env_check.sh"
```
5. Laptop, second window, left open (testers' OTP codes): `ssh -i <key.pem> -L 8025:127.0.0.1:8025 ubuntu@<ip>`
6. Laptop:
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<domain> -WebUrl https://staging.<domain> -AdminUrl https://staging-admin.<domain> -ServerEnvChecked -ServerSshKey <key.pem> -ExpectMode staging -Phone +91XXXXXXXXXX -AllowWrites -ServerRestoreTested <yyyy-mm-dd> -ConfirmHost staging-api.<domain>
```
Expect every line `PASS` (the local database backup may say `SKIP`) and `GO for STAGING tests only, NOT for real users`
(exit code 2 is normal here). `-AllowWrites` creates a test customer and a cancelled booking.
**If different:** `NO-GO reasons:` lists each one; fix them and run the same command again.
For real users (bootstrap `--mode pilot`) see [LAUNCH_DAY_RUNBOOK.md](LAUNCH_DAY_RUNBOOK.md).

## 12. Updates
**First, every time until you have done the one-time upgrade below:** does the new code bring the database roles?
```bash
ls ~/fixkaro/deploy/staging/db_roles.sh; git -C ~/fixkaro fetch -q && git -C ~/fixkaro cat-file -e origin/main:deploy/staging/db_roles.sh && echo ROLES-IN-MAIN
```
- `ROLES-IN-MAIN` printed **and** `ls` says `No such file`: do the **one-time upgrade**, not `deploy_update.sh` (it
  would fail and roll back).
- Anything else: update normally.

**Normal update:**
```bash
bash ~/fixkaro/deploy/staging/deploy_update.sh            # or --ref <tag>
```
Expect `==== 1/8 Preconditions ====` through `==== 8/8 Result ====`, ending `DEPLOYED <new> (was <old>). Backup: ...`, or
`ROLLED BACK to <old>: ...` (read the log it names). Exit 3 means `SMOKE IS NOT PASSING`: fix it before use. Exit 2 means
act now: step 13.

**One-time upgrade [after #129]** (only for the case above):
```bash
cd ~/fixkaro/deploy/staging && bash backup.sh
git -C ~/fixkaro rev-parse --short HEAD      # WRITE THIS DOWN: it is your way back
git -C ~/fixkaro checkout main && git -C ~/fixkaro pull --ff-only
bash db_roles.sh
docker compose --env-file staging.env build backend
bash migrate.sh
docker compose --env-file staging.env up -d
```
Expect `OK: database roles: ...`, `OK: Migrations applied.` (or nothing pending) and all services `healthy`.
**If different:** stop at the first `FAIL`; the old backend keeps running until the last command. To go back:
`bash rollback.sh --to <the value you wrote down>`.

## 13. Roll back
| Problem | Command (on the server) | Expect | If different |
|---|---|---|---|
| New version misbehaves | `bash ~/fixkaro/deploy/staging/rollback.sh`, type `ROLLBACK` | `ROLLED BACK to ...: backend healthy` | `rollback.sh --list`, then `--to <commit>` |
| Data is wrong or destroyed (**loses everything written since the dump**) | stop bookings, then `bash ~/fixkaro/deploy/staging/rollback.sh --restore-db backups/<file>.dump`, type `RESTORE <domain>` | `RESTORED from ...` | it says whether to run `bash migrate.sh`; the old data is kept as `fixkaro_before_restore_<time>` |

Details: [ROLLBACK_AND_RESTORE.md](ROLLBACK_AND_RESTORE.md).

## Troubleshooting: the 20 likeliest first-run failures
`C="docker compose --env-file staging.env"` (run in `~/fixkaro/deploy/staging`).

| # | You see | Cause | Fix | Handled by |
|---|---|---|---|---|
| 1 | `Permission denied (publickey)` on ssh/scp | wrong key or user; key file readable by others | use `-i <key.pem>` and user `ubuntu`; on Windows `icacls <key.pem> /inheritance:r /grant:r "$($env:USERNAME):(R)"` | manual |
| 2 | ssh just times out | firewall allows 22 only from another IP (yours changed) | Lightsail → Networking → update SSH source IP; the console's browser SSH also works if you allow it | manual (bootstrap only asks you to confirm) |
| 3 | `set: pipefail\r: invalid option` | script copied with Windows line endings | `sed -i 's/\r$//' bootstrap_server.sh` | `.gitattributes` for clones |
| 4 | `FAIL  run as the normal login user (ubuntu) with sudo rights, not as root` | started with `sudo` | run without `sudo` | bootstrap |
| 5 | `permission denied ... docker.sock`, or `FAIL  docker is not reachable for ubuntu` | new docker group membership not active in this shell | log out and in once | bootstrap uses `sg docker` on the first run; `deploy_update.sh` says this |
| 6 | prints an `ssh-ed25519` key, `FAIL  then run this script again` | the repository is private | add the key: GitHub → repo → Settings → Deploy keys (read-only); re-run | bootstrap |
| 7 | build stops with `Killed` or exit 137, or the box freezes | out of memory while building | add swap (step 1) or use a bigger plan; re-run | manual |
| 8 | `no space left on device` | disk full (images, build cache) | `docker image prune -f; docker builder prune -f`; see SERVER_RUNBOOK_MIN.md | monitor warns at 80 %; `deploy_update.sh` prunes |
| 9 | `bind: address already in use` for 80 or 443 | another web server on the box | `sudo ss -ltnp \| grep -E ':(80\|443) '` then `sudo systemctl disable --now apache2 nginx` | manual |
| 10 | `WARN  DNS ... -> 'nothing'`, `DNS does not point here yet` | A records missing or not propagated, or static IP not attached | fix records, wait, run the smoke command it prints | bootstrap, step 7 |
| 11 | browser/curl TLS error; `$C logs caddy` shows ACME errors | DNS wrong, or 80 blocked (needed for the certificate) | fix DNS and firewall, then `$C restart caddy` | Caddy retries; monitor checks the certificate |
| 12 | Caddy log mentions `rateLimited` / too many failed authorizations | repeated failed certificate attempts | fix the cause first, then wait (limits are per hour / per week); do not restart in a loop | manual |
| 13 | `FAIL  Postgres did not become healthy` | first start slow, or an old volume with another password | `$C logs postgres`; wait and re-run. Never `down -v` on a box with data | bootstrap |
| 14 | `FAIL  POSTGRES_PASSWORD is empty but a database volume already exists` (same for `DATA_ENCRYPTION_KEY`) | `staging.env` lost or replaced | restore the old values from your password manager; do not generate new ones | bootstrap refuses |
| 15 | `FAIL  backup.sh failed (read .../backups/backup.log)` | wrong bucket name, region or key | fix `backup.env` (`chmod 600`), then `bash backup.sh`; re-run bootstrap | bootstrap, `backup.sh` |
| 16 | `FAIL: ... is mode 644 (readable by others): chmod 600 ...` | env file copied or edited with loose permissions | `chmod 600 staging.env backup.env` | every script refuses |
| 17 | migration step fails; `could not read the migration status`, `P1001`, or a failed migration | database down, or a migration stopped half-way | `$C logs postgres`; once Postgres is healthy, `bash backup.sh` then `bash migrate.sh --dry-run` (it refuses without a backup under 60 min old); with data, see ROLLBACK_AND_RESTORE.md. Never `migrate dev` | `migrate.sh`, `deploy_update.sh` |
| 18 | `FAIL  backend did not become healthy` or `/ready does not report the database connected` (`/ready` 503) | database unreachable, a migration missing, or the server refused to start | `$C logs --tail 100 backend`. `Refusing to start:` lists each bad setting (`JWT_SECRET`, `CORS_ORIGINS`, `DATA_ENCRYPTION_KEY`, `TRUST_PROXY=true`, ...); fix `staging.env`, `$C up -d backend` | bootstrap; backend production guard |
| 19 | no OTP SMS arrives | `SMS_ADAPTER=gateway` (the stand-in: nothing reaches a phone) | testers: read it on the server with `curl "http://127.0.0.1:8025/last?to=%2B91XXXXXXXXXX"`. Real users: re-run with `--mode pilot` (MSG91, docs/SMS_SETUP.md) | bootstrap `--mode`; `server_env_check.sh` |
| 20 | every user shares one rate limit, or logs show the proxy's address | wrong `TRUST_PROXY` (must be the number of proxies: 1 with Caddy only) | keep the compose value `1`; never `true` (the server refuses to start); use 2 only if you add a CDN | compose forces 1; bootstrap refuses `true` |

Still stuck: stop bookings if users are affected (`scripts\ops\kill_switch.ps1 -Action stop`), save the output of
`$C ps` and `$C logs --tail 200 backend` (check it for phone numbers before sharing), and send it to the developer.
