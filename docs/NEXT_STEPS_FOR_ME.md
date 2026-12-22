# What only you can do

In order. **[go_nogo]** = `scripts\release\go_nogo.ps1` stays **NO-GO** until this is done.
Commands marked (PC) are PowerShell from `C:\FixKaro\fixkaro_app`; (server) are on the Lightsail box.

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
- [ ] **6. Staging deploy** — **[go_nogo]** (needed for `-ApiBaseUrl`). (server):
```bash
git clone https://github.com/rishitagrawal7/FixKaro.git ~/fixkaro && cd ~/fixkaro && git checkout <release-tag>
cd deploy/staging && cp staging.env.example staging.env && cp backup.env.example backup.env
nano staging.env    # every CHANGE_ME, including DATA_ENCRYPTION_KEY from step 1
nano backup.env && chmod 600 staging.env backup.env
docker compose --env-file staging.env up -d --build
curl -fsS https://staging-api.<your-domain>/ready
```
  Then the web apps (PC), the super admin and the pincodes: runbook steps 8, 10, 11 and the webhook in 12.
- [ ] **7. Restore test** — **[go_nogo]** (`-ServerRestoreTested`, at most 7 days old). (server):
```bash
cd ~/fixkaro/deploy/staging && ./backup.sh && ./restore-test.sh    # must end with RESTORE TEST PASSED
```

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
- [ ] **18. Run it** — **[go_nogo]**. On your PC. On staging, with the booking run, the SMS stand-in must be reachable through SSH
  (`ssh -L 8025:127.0.0.1:8025 ubuntu@<static-ip>` in a second window):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<your-domain> -WebUrl https://staging.<your-domain> -ServerEnvFile D:\staging.env -Phone +91XXXXXXXXXX -AllowWrites -ServerRestoreTested 2026-12-20
```
  `D:\staging.env` is a copy of the server's env file (keep it out of the repository and delete it after).
  The date is the day step 7 passed. `-AllowWrites` creates a test customer and a cancelled booking; it works only on a local or staging host
  (on any other host it refuses unless you type the exact host name). Every line must say PASS; only the local database backup may say SKIP.
- On the **live** server run it without `-AllowWrites` and `-Phone` (read-only, the default): it ends `GO (READ-ONLY)` and lists what it did not
  verify. A `localhost` address always ends NO-GO, because the preflight needs a real https address.

## Blocking go_nogo today
Keystore and `key.properties` (8), Maps key (9), a staging server with https API and web addresses (4, 6) and
its restore test (7).
