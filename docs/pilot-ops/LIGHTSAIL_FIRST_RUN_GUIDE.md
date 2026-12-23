# Lightsail first run: exact commands, expected output, what to do when it fails

Companion to [TODAY_FOUNDER_CHECKLIST.md](TODAY_FOUNDER_CHECKLIST.md) Part A (same order). `PS>` = PowerShell on the
laptop in the repo folder; `$` = on the server. `<domain>`, `<ip>`, `<key.pem>`, `<email>` are yours.

**UNVERIFIED:** nothing in this guide has been run on a real Lightsail box. Outputs show the *shape* printed by the
scripts (taken from their source); ids, times and sizes will differ. Cloud console labels may have changed.
Never paste `staging.env`, `backup.env`, keys or OTP codes into chat or tickets.

## Before you start
- Domain registrar access, a Razorpay **test** key pair, a password manager.
- `bootstrap_server.sh` must have Linux line endings. Copy it from a normal `git clone` (`.gitattributes` keeps `.sh` as LF).

## 0. Check the stack builds (any machine with Docker; optional)
```bash
bash deploy/staging/local_check.sh --image-checks
```
Expect `PASS  /health`, `PASS  /ready (database connected)`, `IMAGE CHECKS OK`, `LOCAL CHECK DONE: ...`.
`FAIL  pincode 474001` and `FAIL  customer web ...` lines are expected (empty database, no web build).
It refuses to run where `deploy/staging/staging.env` already exists. The GitHub "Docker smoke (manual)" workflow does
the same but needs Actions billing.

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
Expect all three showing `<ip>`. Do not continue to HTTPS until they do (Let's Encrypt limits failed attempts).

## 3. Backup bucket (console)
Lightsail → Storage → Create bucket (Mumbai) → Permissions → create access key. Store both halves in the password manager.
The bootstrap asks for them hidden, and refuses a bucket name with capitals or spaces.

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
It builds the backend on the box (5–15 min on 2 GB). Re-running is safe: finished steps are skipped and secrets kept.
`Smoke:` may be non-zero until the web apps are uploaded (step 6).

## 5. Save the data encryption key (the bootstrap waits for this)
```bash
grep ^DATA_ENCRYPTION_KEY= ~/fixkaro/deploy/staging/staging.env    # private terminal; then: clear
```
Password manager plus two offline copies. Never next to the backups.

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
**Admin sign-in on a fresh database is a known open issue** (LAUNCH_AUTOMATION_REVIEW LA-02, backend scripts).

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

## 8. Updates
```bash
bash ~/fixkaro/deploy/staging/deploy_update.sh            # or --ref <tag>
```
Expect `==== 1/8 Preconditions ====` through `==== 8/8 Result ====`, ending `DEPLOYED <new> (was <old>). Backup: ...`, or
`ROLLED BACK to <old>: ...` (read the log it names). Exit 3 means `SMOKE IS NOT PASSING`: fix it before use. Exit 2 means act now: [ROLLBACK_AND_RESTORE.md](ROLLBACK_AND_RESTORE.md).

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
