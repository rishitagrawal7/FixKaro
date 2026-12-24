# FixKaro staging runbook

One small server in Mumbai runs everything: backend, Postgres, Redis, the customer and admin web apps
(HTTPS by Caddy) and a stand-in SMS gateway. You do the account steps; nothing here creates accounts.
Files: `deploy/staging/`. Secrets live only on the server, in `deploy/staging/staging.env` and `backup.env`.

## Why this stack (20-worker pilot)

| | **AWS Lightsail, Mumbai (recommended)** | DigitalOcean, Bangalore |
|---|---|---|
| Server | 2 GB RAM, **2 vCPU**, 60 GB SSD: **$12/mo** | 2 GB RAM, 1 vCPU, 50 GB SSD: $12/mo |
| Backups | Bucket 5 GB: $1/mo (daily `pg_dump`) + automatic daily snapshots (~$0.05/GB-month, est. ≤ $3) | Daily Droplet backups +30% = $3.60/mo; Spaces bucket for dumps ~$5/mo |
| Total | **~$13–16/mo (~₹1,100–1,350)** | ~$20.60/mo (~₹1,750) |
| Region | ap-south-1 (Mumbai) | blr1 (Bangalore) |

Lightsail gives twice the CPU for the same money and a $1 bucket for off-server backups. Prices are AWS's and
DigitalOcean's published list prices (Dec 2026); Mumbai includes a smaller free data-transfer allowance than
other regions, far beyond what a pilot uses. Photo uploads and push stay on Firebase (free tier) when you set
the Firebase variables; until then they stay off.

## Steps

**1. Lightsail instance.** [lightsail.aws.amazon.com](https://lightsail.aws.amazon.com) → *Create instance* →
Region **Mumbai (ap-south-1)** → *Linux/Unix* → *OS Only* → **Ubuntu 24.04 LTS** → plan **$12 (2 GB, 2 vCPU)** →
name `fixkaro-staging` → *Create*.

**2. Static IP and firewall.** Instance → *Networking* → *Attach static IP* (free while attached).
IPv4 firewall: keep **SSH 22**, add **HTTP 80** and **HTTPS 443**. Nothing else. Restrict SSH to your own IP
if you have a fixed one.

**3. Automatic snapshots.** Instance → *Snapshots* → turn on **Automatic snapshots** (daily).

**4. DNS.** At your domain registrar add three **A** records, all pointing to the static IP:
`staging`, `staging-admin`, `staging-api`. Wait until `nslookup staging-api.<your-domain>` shows the IP.

**5. Backup bucket.** Lightsail → *Storage* → *Create bucket* → Mumbai → **$1 plan** → name it, for example
`<yourname>-fixkaro-staging-backups`. Bucket → *Permissions* → *Access keys* → *Create access key*.
Copy the key ID and secret straight into `backup.env` in step 7 (the secret is shown once).

**6. Server software.** Instance → *Connect using SSH* (browser terminal), then paste:
```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl git
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker ubuntu && newgrp docker
git clone https://github.com/rishitagrawal7/FixKaro.git ~/fixkaro
cd ~/fixkaro && git checkout staging-setup   # after it is merged into main, use a release tag instead
cd deploy/staging                         # every server command below runs here
```

**7. Settings.** Still on the server:
```bash
cp staging.env.example staging.env && cp backup.env.example backup.env
echo "POSTGRES_PASSWORD: $(openssl rand -hex 24)"
echo "JWT_SECRET: $(openssl rand -hex 32)"
echo "SMS_API_KEY: $(openssl rand -hex 16)"
echo "DATA_ENCRYPTION_KEY: $(openssl rand -base64 32)"
nano staging.env    # replace every CHANGE_ME and set DATA_ENCRYPTION_KEY printed above
nano backup.env     # bucket name and the access key from step 5
chmod 600 staging.env backup.env
```
If generating `DATA_ENCRYPTION_KEY` from Windows PowerShell instead of `openssl`:
```powershell
[Convert]::ToBase64String([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
```
Store `DATA_ENCRYPTION_KEY` in your password manager **and 2 separate offline backups** (`docs/DATA_ENCRYPTION.md`), and never commit `staging.env` or `backup.env`.
In `staging.env`: `STAGING_DOMAIN` is your domain without `staging.`. Razorpay keys come from the Razorpay
dashboard in **Test mode** → *API Keys* (must start with `rzp_test_`). Leave the Firebase lines empty unless
you want photo uploads and push on staging. **Never add `YOUPI_*` lines**: staging takes no UPI money.

**8. Web apps (on your PC).** From the repo root in PowerShell:
```powershell
.\deploy\staging\build-web.ps1 -Domain <your-domain> -RazorpayKeyId rzp_test_xxxxxxxx
scp -r deploy\staging\web ubuntu@<static-ip>:~/fixkaro/deploy/staging/
```
(For `scp`, download the instance's SSH key from Lightsail → *Account* → *SSH keys*, and add `-i <key.pem>`.)

Release-grade build of the customer web with checks of the output (WebAssembly, renderer from our own host, API address
inside the build; a live Razorpay key needs `-Production`):
```powershell
.\scripts\release\build_web.ps1 -ApiBaseUrl https://staging-api.<your-domain> -RazorpayKeyId rzp_test_xxxxxxxx -OutDir deploy\staging\web\customer
```
Caddy serves the folder from `/srv/customer` (`deploy/staging/Caddyfile`, snippet `flutter_web`): the app shell
(`/`, `index.html`, `flutter_bootstrap.js`, `flutter_service_worker.js`, `version.json`) is `no-cache`; `.wasm`, `.mjs`, `.js`, images,
fonts and `.json` files are cached for an hour; any other path falls back to `index.html` (single-page app); the CSP allows
only this site, `wasm-unsafe-eval` for the WebAssembly app, and Razorpay checkout. *Not verified without Caddy running:* run the
smoke check below after every upload.

**9. First start: backup, migrate, start (server).**
Auto-migrate on container boot is OFF by default (`AUTO_MIGRATE_ON_BOOT=false` in `backend/deployment/entrypoint.sh`) so destructive migrations never run without a fresh backup.
```bash
chmod +x backup.sh restore-test.sh migrate.sh
mkdir -p backups && chmod 750 backups              # as this user, BEFORE the first compose up (a folder Docker creates itself is root-owned)
docker compose --env-file staging.env up -d postgres redis sms-stub
./backup.sh                                       # fresh dump in ./backups (written by this user; a failed dump leaves no .dump file)
./migrate.sh                                      # checks fresh backup, prints prisma migrate status, runs prisma migrate deploy
./migrate.sh --dry-run                            # must report no pending migrations
docker compose --env-file staging.env up -d --build
docker compose --env-file staging.env ps          # all "healthy" / "running" within ~3 minutes
curl -fsS https://staging-api.<your-domain>/ready  # {"status":"ready",...}
```
Caddy fetches HTTPS certificates on the first request; if that fails, DNS from step 4 is not ready yet.

**Read-only smoke check of the deployed site** (no login, no writes), from your PC or the server:
```powershell
.\scripts\staging\smoke.ps1 -Domain <your-domain>        # on the server, from ~/fixkaro: bash scripts/staging/smoke.sh --domain <your-domain>
```
It checks the certificate and the http-to-https redirect, `/health` and `/ready`, security headers, CORS from the web
origin, public endpoints (flags, app config, pincode), that protected routes refuse an unauthenticated caller, and the web
app (shell, SPA fallback, `application/wasm` MIME, cache headers). Exit 0 = passed, 1 = failed (reasons printed),
2 = a check could not run. Rate limits are not probed (no bursts); the script only reports whether rate-limit headers exist.
Without a server, try it against the stand-in: `node scripts/staging/selftest/fake_staging.mjs` then
`bash scripts/staging/smoke.sh --api http://127.0.0.1:18791 --web http://127.0.0.1:18792 --skip-tls` (self-test only, never a sign-off).

**10. Your admin account.**
1. Pick a mobile number that is **not** used in the customer or professional app.
2. Create the super admin on it, then set a password:
```bash
docker compose --env-file staging.env exec backend npx tsx scripts/assign-super-admin.ts +91XXXXXXXXXX
docker compose --env-file staging.env exec -it backend npm run admin:set-password
```
3. Sign in at `https://staging-admin.<your-domain>`.

(To turn a number already used in an app into an admin, add `--convert` to the first command; it then stops working in that app.)

**11. Service area.** Admin → *Zones / Pincodes* → add the Gwalior pincodes you will serve (for example `474001`).

**12. Razorpay webhook.** Razorpay dashboard (Test mode) → *Webhooks* → *Add* → URL
`https://staging-api.<your-domain>/api/v1/payments/razorpay/webhook` → secret = `RAZORPAY_WEBHOOK_SECRET`
from `staging.env` → events `payment.captured`, `payment.failed`, `refund.processed`.

**13. Smoke test (server).** Use a phone number reserved for testing:
```bash
docker run --rm --network host -v "$PWD:/w" node:22-alpine node /w/smoke.mjs \
  --api https://staging-api.<your-domain> --phone +919000000001 --pincode 474001
```
It must end with `SMOKE TEST PASSED` (login by OTP, booking, cancel).

**14. Daily backup and a restore test.**
```bash
chmod +x backup.sh restore-test.sh && mkdir -p backups
./backup.sh            # first backup now
./restore-test.sh      # must end with RESTORE TEST PASSED
crontab -e             # add the line below (21:30 UTC = 03:00 IST daily)
30 21 * * * cd /home/ubuntu/fixkaro/deploy/staging && ./backup.sh >> backups/backup.log 2>&1
```
Run `./restore-test.sh` again once a week.

**15. Android test builds (on your PC).** One time, create the upload keystore **outside** the git repo using `scripts\release\make_keystore.ps1` and follow [`docs/RELEASE_KEYSTORE.md`](RELEASE_KEYSTORE.md) (keep 2 offline backups; losing the keystore means you can't update the app):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\make_keystore.ps1 -WriteKeyProperties
cd android; .\gradlew signingReport; cd ..                    # add the release SHA-1 to docs/KEY_RESTRICTION_CHECKLIST.md restrictions
$env:GOOGLE_MAPS_API_KEY = '<your restricted Maps key>'
.\deploy\staging\build-android.ps1 -Domain <your-domain> -RazorpayKeyId rzp_test_xxxxxxxx
```
Install `build\app\outputs\flutter-apk\app-customer-release.apk` and `app-worker-release.apk` on the test phones.

For Play Store bundles and a checked release (signing key from the environment or a prompt, never printed; prints only the
certificate SHA-1 for Truecaller and Firebase; checks the merged manifests: camera only in the customer app), use
`.\scripts\release\build_apks.ps1 -ApiBaseUrl https://staging-api.<your-domain> -RazorpayKeyId rzp_test_xxxxxxxx`.
Add `-CheckOnly` first: it lists what blocks a build (Maps key, a `google-services.json` client for each app, signing key)
and builds nothing.

## Updating staging

```bash
cd ~/fixkaro/deploy/staging
./backup.sh                                   # always back up before an update
git fetch --tags && git checkout <new-tag>
docker compose --env-file staging.env build backend
./migrate.sh                                  # verifies fresh backup, prints pending migrations, then applies
docker compose --env-file staging.env up -d
```
After any update, before the smoke test, run `./migrate.sh --dry-run` and confirm it reports no pending migrations: `/ready` only
checks that the database answers, not that the schema is current (see *Known gaps* below).
Then rebuild and upload the web apps (step 8) and run the smoke test (step 13).

## Rollback

**Code only** (no new migrations in the bad release):
```bash
git checkout <previous-tag>
docker compose --env-file staging.env up -d --build
```
**Code and database** (the bad release ran migrations): migrations only go forward, so restore the backup
taken before the update.
```bash
docker compose --env-file staging.env stop backend caddy
ls backups/                                   # pick the dump taken just before the update
docker compose --env-file staging.env exec -T postgres psql -U fixkaro -d postgres -c "DROP DATABASE fixkaro WITH (FORCE)"
docker compose --env-file staging.env exec -T postgres psql -U fixkaro -d postgres -c "CREATE DATABASE fixkaro"
docker compose --env-file staging.env exec -T postgres pg_restore -U fixkaro -d fixkaro --no-owner --no-privileges < backups/<dump-file>   # streamed from the host: dumps are 600 and owned by you
git checkout <previous-tag>
docker compose --env-file staging.env up -d --build
```
If the whole server is lost: create a new instance from the latest automatic snapshot (Lightsail →
*Snapshots* → *Create new instance*), attach the static IP, `docker compose ... up -d`.

## Safety built in

- `NODE_ENV=production` is forced in `docker-compose.yml`: the backend refuses to start with
  `DEV_SKIP_OTP=true`, dev SMS, the dev payment gateway, default secrets, a wildcard CORS origin,
  a database URL without TLS, or a partial set of `YOUPI_*` settings.
- Admin feature flags keep their defaults (YouPI off; advanced modules off).
- Postgres, Redis and the SMS stand-in are never published to the internet; the SMS stand-in's port is
  bound to `127.0.0.1` on the server.
- Web apps are served with a strict Content-Security-Policy; the Flutter renderer is self-hosted
  (`--no-web-resources-cdn`), so scripts load only from the site itself.

## Known gaps (follow-up, not done in this change)

- **`/ready` does not check migration state.** It runs `SELECT 1` only (`backend/src/routes/health.ts`), so a backend started
  before `./migrate.sh` reports healthy on an old schema. Until the backend can report pending migrations, always run
  `./migrate.sh --dry-run` after an update and check that none are pending. Backend change, tracked as a follow-up.
