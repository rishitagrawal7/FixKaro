# What only you can do

In order. **[go_nogo]** = `scripts\release\go_nogo.ps1` stays **NO-GO** until this is done.
Commands marked (PC) are PowerShell from `C:\FixKaro\fixkaro_app`; (server) are on the Lightsail box.
Never run a server before? Follow `pilot-ops/LIGHTSAIL_FIRST_RUN_GUIDE.md`: every command, what you should see and what
to do otherwise.

## 0. Right now, on your PC
- [ ] Apply this release's database migration to your local database (it only adds columns and tables):
```powershell
cd C:\FixKaro\fixkaro_app\backend; npx prisma migrate deploy
```

## 1. Secrets and accounts
- [ ] **1. Encryption key.** (PC) Generate it, then save it in your password manager **and** on paper,
  away from the server. Without it the saved bank account numbers cannot be read (`DATA_ENCRYPTION.md`).
```powershell
$b = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); [Convert]::ToBase64String($b)
```
- [ ] **2. Domain.** Buy one at any registrar. You need its DNS page in step 4.
- [ ] **3. Docker Desktop** (optional, only to try the server stack on your PC). Install from
  <https://www.docker.com/products/docker-desktop/>, restart, open it once. Check with:
```powershell
docker run --rm hello-world
```

## 2. Staging server (`STAGING_RUNBOOK.md` steps 1–12)
- [ ] **4. AWS Lightsail** — **[go_nogo]**
  - lightsail.aws.amazon.com → *Create instance* → **Mumbai** → Linux → OS only → **Ubuntu 24.04** → **$12** plan.
  - Instance → *Networking* → attach a static IP; firewall: 22, 80, 443 only.
  - Instance → *Snapshots* → turn on automatic snapshots.
  - DNS: three A records to the static IP: `staging`, `staging-admin`, `staging-api`.
  - *Storage* → *Create bucket* (Mumbai, $1) → *Permissions* → *Create access key*.
- [ ] **5. Razorpay test keys.** dashboard.razorpay.com → switch to **Test mode** → *Account & Settings* → *API keys*.
- [ ] **6. Staging deploy** — **[go_nogo]** (needed for `-ApiBaseUrl`). Use the bootstrap script (it writes `staging.env` and
  `backup.env`, generates the secrets on the server and records the deploy mode that step 18 checks). From your PC:
```powershell
scp -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging deploy\staging\bootstrap_server.sh ubuntu@<static-ip>:~
ssh -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging ubuntu@<static-ip>
```
```bash
bash bootstrap_server.sh --domain <your-domain> --email <your-email> --mode staging    # --mode pilot for real users
```
  Its prompts and what to expect: `pilot-ops/TODAY_FOUNDER_CHECKLIST.md` step 5. Then the web apps (PC), the super admin
  and the pincodes: runbook steps 8, 10, 11 and the webhook in 12.
- [ ] **7. Restore test** — **[go_nogo]** (`-ServerRestoreTested`, at most 7 days old). (server):
```bash
cd ~/fixkaro/deploy/staging && ./backup.sh && ./restore-test.sh    # must end with RESTORE TEST PASSED
```

- [ ] **7a. First admin with two-step login** (server): `cd ~/fixkaro/deploy/staging && docker compose --env-file staging.env exec -it backend npm run admin:first`,
  then add pincode `474001` in the admin panel (guide step 8).
- [ ] **7b. Docker smoke** (server, quiet hour): guide step 10. It must end `LOCAL CHECK DONE`.
- [ ] **7c. Optional keys** (guide step 9): `FIREBASE_*` in `staging.env`; for real users `BACKUP_AGE_RECIPIENT` in `backup.env`
  (keep the private key file offline).
- [ ] **7d. Database roles:** waits for PR #129 (blocked until Agent 2 removes `ensureConfigLifecycleTable`). After it
  merges, a server already set up needs the one-time upgrade in guide step 12.

## 3. Android
- [ ] **8. Release keystore** — **[go_nogo]**. (PC), then back up the file and passwords twice (`RELEASE_KEYSTORE.md`):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\make_keystore.ps1 -WriteKeyProperties
```
- [ ] **9. Maps key** — **[go_nogo]**. console.cloud.google.com → *APIs & Services* → *Credentials* →
  *Create credentials* → *API key*. Enable **Maps SDK for Android**. Then add this line to
  `android\local.properties` (git ignores it): `GOOGLE_MAPS_API_KEY=your-key`
- [ ] **10. Restrict the Google keys** as in `KEY_RESTRICTION_CHECKLIST.md`: package names with the release
  SHA-1 printed in step 8, only the APIs listed, and a billing budget alert.

## 4. Paperwork and providers (start early: DLT takes days)
- [ ] **11. SMS DLT and MSG91** (needed for real customers, not for staging): register on a DLT portal,
  then the sender ID and OTP template, then MSG91. Fill on the server only (`SMS_SETUP.md`):
  `SMS_PROVIDER=production`, `SMS_ADAPTER=msg91`, `SMS_API_KEY`, `SMS_TEMPLATE_ID`, `SMS_SENDER_ID`,
  `SMS_DLT_ENTITY_ID`, `SMS_DLT_TEMPLATE_ID`.
- [ ] **12. Razorpay live.** Finish KYC on the Razorpay dashboard. Live keys go on production only.
- [ ] **13. CA / lawyer.** Send `CA_QUESTIONS.md`. When GST is decided, change `gstPercent` in
  `backend/prisma/pilot_config.json` and redeploy. It applies to every service; the per-service tax box
  in the catalog is no longer used.

## 5. Business decisions
- [ ] **14. `PILOT_CONFIRM_SHEET.md`**: confirm prices, pincodes, fees and the coupon, edit
  `backend/prisma/pilot_config.json`, then seed the server.
- [ ] **15. Fill every `[[FILL: …]]`** in `PILOT_DAY1.md` (support phone, hours, UPI ID, group, people).
- [ ] **16. Late fee on cash bookings** stays **off**. To charge it: admin → feature flags →
  `late_fee_cash_enabled`. The customer sees it before booking; it is added to their next booking.
- [ ] **17. Onboard professionals** with `ops/WORKER_RECRUITMENT_AND_ONBOARDING.md`: ID check, bank
  details in the app, KYC approval in admin, one practice booking each.

## 6. Go or no-go
- [ ] **18. Run it** (order: server env check, restore test, admin and pincode, smoke, then this; guide step 11) — **[go_nogo]**. On your PC. The server's settings are checked **live over SSH** by the script itself:
  it runs `deploy/staging/server_env_check.sh` on the server with a one-time code. No `staging.env` is copied to the PC.
  Once: connect by hand using the server's API name, so SSH records its host key (answer `yes` after checking it). If your
  key has a passphrase, ssh asks for it here and again during step 18 (type it within 3 minutes):
```powershell
ssh -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging ubuntu@staging-api.<your-domain> "bash fixkaro/deploy/staging/server_env_check.sh"
```
  It must end `SERVER ENV OK`. Then, for **staging** (testers, with the booking run; the SMS stand-in needs
  `ssh -L 8025:127.0.0.1:8025 ubuntu@<static-ip>` in a second window):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<your-domain> -WebUrl https://staging.<your-domain> -AdminUrl https://staging-admin.<your-domain> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -ExpectMode staging -Phone +91XXXXXXXXXX -AllowWrites -ServerRestoreTested <date of step 7>
```
  A staging-mode result says `GO for STAGING tests only, NOT for real users`. `-AllowWrites` creates a test customer and a
  cancelled booking. Every line must say PASS; only the local database backup may say SKIP.
- On the **live** server (real users: bootstrap `--mode pilot`) run it without `-AllowWrites`, `-Phone` and `-ExpectMode`
  (the default is `pilot`): it ends `GO (READ-ONLY)` and lists what it did not verify. A `localhost` address never gives GO.

## Blocking go_nogo today
Keystore and `key.properties` (8), Maps key (9), a staging server with https API and web addresses (4, 6) and
its restore test (7).
