# Today: founder-only steps (staging + test builds)

Everything else is scripted. Do these in order; each step has the expected result and a command that proves it.
Commands marked `PS>` run in PowerShell in the repo folder on your laptop; `$` runs on the server over SSH.
Replace `<domain>` (e.g. `fixkaro.in`) and `<ip>` (the Lightsail static IP). Prices and review times are not in
the repo: treat them as **UNVERIFIED** and check the console.

Never paste a password, key secret or `staging.env` line into chat, a ticket or a doc. SHA-1 fingerprints,
package names and Truecaller client IDs are public and safe to paste.

## Part A: setup

### 1. Laptop secrets (5 min)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1
```
Type the keystore password, the Maps key and (if you have them) the Truecaller client IDs at the hidden prompts.
- Expected: `SET`/`KEPT` lines, then `READY`. It refuses a keystore whose SHA-1 is not
  `AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF`.
- Verify: `PS> powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1 -CheckOnly` → exit 0, `READY`.

### 2. AWS account, budget alert and Lightsail server (20 min)
**2a. Once:** follow [AWS_SETUP_MINIMAL.md](AWS_SETUP_MINIMAL.md) sections 1-4 (root MFA, AWS CLI, IAM user, `aws configure --profile fixkaro`).
- Verify: `PS> aws sts get-caller-identity --profile fixkaro` → `Arn` ends `user/fixkaro-ops`.

**2b. Budget alert:**
```powershell
powershell -ExecutionPolicy Bypass -File scripts\cloud\budget_alert.ps1 -Email <your-email> -Apply
```
Type the last 4 digits of the account when asked.
- Expected: `created.` (or `already exists`). AWS may send a confirmation mail.

**2c. Dry run, read it, then create the server:**
```powershell
$ip = (Invoke-RestMethod https://checkip.amazonaws.com).Trim()
powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_create.ps1 -SshCidr "$ip/32" -Domain <domain>
powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_create.ps1 -SshCidr "$ip/32" -Domain <domain> -Apply
```
The first command changes nothing: it prints every `aws` command and the plan (region, size, firewall, cost). The
second asks you to type the account's last 4 digits, `ap-south-1` and `fixkaro-staging`, then a passphrase for the new
SSH key (saved only in `%USERPROFILE%\fixkaro-keys\`; put the passphrase in your password manager and back the key up).
- Expected: `verified: 22:22:tcp:<your-ip>/32  443:...  80:...`, then `Public IP:`, three DNS records and the `ssh` command.
- Verify: `PS> ssh -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging ubuntu@<ip> "lsb_release -ds"` → `Ubuntu 24.04... LTS`.
- Stops with `STOPPED: ...`: fix what it says and run the same command again (safe to repeat). If it also prints
  `WARNING: ... SSH (22) may be OPEN TO EVERYONE`, do that now, or restrict port 22 in the console (instance → Networking).
- Your home IP changed later (ssh times out): run the `-Apply` command again with the new `$ip`; only the firewall changes.
- **Rollback (throwaway or broken server):** `powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_destroy.ps1 -InstanceName fixkaro-staging`
  (dry run), then add `-Apply` and type the name twice. It takes a final snapshot first, prints the restore command, and
  never deletes without a finished snapshot. **After real data exists, do not use it as a "reset".**
- **Restore from a snapshot:** run exactly the `aws lightsail create-instances-from-snapshot ...` line it printed (it keeps
  the tag and IPv4 only; do not create it from the console), then **at once** `lightsail_create.ps1 ... -Apply`: until then
  the restored server accepts SSH from anywhere. Its `staging.env` is inside the snapshot.

### 3. DNS A records (5 min, then up to an hour to propagate)
At your domain registrar add the three **A** records the script printed, all to `<ip>`: `staging`, `staging-admin`, `staging-api`.
- Expected: three A records, TTL 300–3600.
- Verify: `PS> Resolve-DnsName staging-api.<domain> -Type A` (and `staging.`, `staging-admin.`) → `<ip>`.

### 4. Backup bucket (10 min)
Lightsail → Storage → Create bucket → Mumbai → name e.g. `fixkaro-staging-backups-<random>` → Create. Bucket →
Permissions → **Create access key**. Keep the key ID and secret in your password manager (shown once).
- Expected: bucket exists, one access key.
- Verify: the bootstrap script (step 5) uploads a first backup and prints `first backup uploaded` and `restore test passed`.

### 5. Server bootstrap (20–30 min, mostly waiting)
```powershell
scp -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging deploy\staging\bootstrap_server.sh ubuntu@<ip>:~
ssh -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging ubuntu@<ip>
```
```bash
bash bootstrap_server.sh --domain <domain> --email <your-email> --mode staging
```
`--mode staging` = testers only (OTP codes go to the in-box stub, no real SMS). `--mode pilot` = real users: it then asks
for the MSG91 values (docs/SMS_SETUP.md) and your payment decision (`cash` or Razorpay `test`; live keys never go on this
stack). It asks you to type `FIREWALL-OK` (step 2), `SAVED` once the `DATA_ENCRYPTION_KEY` is stored offline (step 6),
the bucket name/keys from step 4 (backups must upload before the database is touched) and, hidden, the Razorpay **test**
keys (Enter skips). It also installs monitoring and asks for a Telegram bot token / email for alerts (Enter skips; see
SERVER_RUNBOOK_MIN.md). If the repo is private it prints a public deploy key: add it on GitHub → repo → Settings →
Deploy keys (read-only), then run the same command again.
- Expected: `==== Summary ====`, `backend healthy: /health ok, /ready database connected`, `Smoke: 0` (or a note
  that DNS is not ready yet / web not uploaded: finish steps 3 and 10, then re-run the smoke command below).
- Verify: `PS> curl.exe -s https://staging-api.<domain>/ready` → `"database":"connected"`.
- Re-running is safe: secrets already set are kept, and a database with data is never migrated without typing `MIGRATE <domain>`.
  After the first run, re-run the repo copy so updates apply: `bash ~/fixkaro/deploy/staging/bootstrap_server.sh --domain <domain> --email <your-email> --update`.

### 6. Back up the data encryption key (5 min, do not skip; bootstrap waits for it)
```bash
grep ^DATA_ENCRYPTION_KEY= ~/fixkaro/deploy/staging/staging.env
```
Copy the value into your password manager and two offline places (docs/DATA_ENCRYPTION.md). Clear the terminal after.
- Expected: one line, 44 characters after `=`.
- Verify: the copy in your password manager matches (compare the last 6 characters only).

### 7. Truecaller console (20 min; review time **UNVERIFIED**)
sdk-console-noneu.truecaller.com → sign up with a team email → project → **Add credential → Android**, one per row
(docs/TRUECALLER_SETUP.md):

| App | Package | SHA-1 |
|---|---|---|
| Customer | `in.fixkaro.customer` | upload: `AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF` |
| Worker | `in.fixkaro.worker` | upload: `AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF` |
| Customer + Worker | both | debug: output of the command below |
| Customer + Worker | both | Play App Signing: after step 12 |

Debug SHA-1 (public; `android` is the standard debug-keystore password):
```powershell
keytool -list -v -keystore $HOME\.android\debug.keystore -alias androiddebugkey -storepass android | Select-String SHA1
```
Then put the two client IDs on the laptop (re-run step 1; it asks only for what is missing) and on the server:
```bash
cd ~/fixkaro/deploy/staging && nano staging.env   # add TRUECALLER_CLIENT_ID_CUSTOMER=... and TRUECALLER_CLIENT_ID_WORKER=...
docker compose --env-file staging.env up -d backend
```
- Expected: 4 credentials now (2 more after step 12), two client IDs.
- Verify: `PS> powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1 -CheckOnly` shows both
  `TRUECALLER_CLIENT_ID_*` as `KEPT`.

### 8. Google Maps key restriction + billing alert (15 min)
Google Cloud console → APIs & Services → Credentials → your Maps key:
- Application restrictions → **Android apps** → add `in.fixkaro.customer` and `in.fixkaro.worker`, each with the upload SHA-1
  above (and the debug SHA-1 for test builds).
- API restrictions → **Restrict key** → only **Maps SDK for Android**.
- Billing → Budgets & alerts → create a monthly budget with email alerts at 50/90/100 %.
- Expected: key shows "Android apps" + 1 API; budget listed. (docs/KEY_RESTRICTION_CHECKLIST.md section 4)
- Verify: after step 10, the map screen in the customer app shows tiles (grey map = restriction wrong).

### 9. Firebase SHA-1 + google-services.json (10 min)
Firebase console → Project settings → Your apps → `in.fixkaro.customer` → **Add fingerprint** → upload SHA-1; same for
`in.fixkaro.worker` (add the worker Android app first if it is missing). Download `google-services.json` to
`android\app\google-services.json`.
- Expected: both apps list the SHA-1; the file has a client for both packages.
- Verify: `PS> git check-ignore android/app/google-services.json` prints the path (ignored);
  `PS> (Get-Content android\app\google-services.json -Raw | ConvertFrom-Json).client.client_info.android_client_info.package_name`
  lists both packages.

### 10. Build everything and upload the web apps (30–40 min, mostly waiting)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -ExpectMode staging
scp -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -r deploy\staging\web ubuntu@<ip>:~/fixkaro/deploy/staging/
ssh -i $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging ubuntu@<ip> "bash ~/fixkaro/scripts/staging/smoke.sh --domain <domain>"
```
- Expected: `BUILD_ALL OK`, both APKs with package `in.fixkaro.customer` / `in.fixkaro.worker` and SHA-1 `AA:D9:...:11:AF`;
  smoke ends with exit 0.
- Verify: `PS> powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -SummaryOnly` → `APKs OK`.
- Note: the old `C:\FixKaro\customer-release.apk` / `worker-release.apk` are **not** usable: they are
  `com.example.fixkaro.*` packages signed with another key (`9D:83:...:6F:55`).

### 11. Install on the two test phones (10 min)
```powershell
adb install -r build\app\outputs\flutter-apk\app-customer-release.apk
adb install -r build\app\outputs\flutter-apk\app-worker-release.apk
```
- Expected: `Success` twice per phone. Verify: `adb shell pm list packages fixkaro` → both packages.

### 12. Play Console (account fee and closed-test rules **UNVERIFIED**; allow days for account verification)
1. play.google.com/console → create the developer account (organisation, D-U-N-S if asked) → verify identity.
2. Create app **FixKaro** (`in.fixkaro.customer`) and **FixKaro Partner** (`in.fixkaro.worker`).
3. Build bundles: `PS> powershell -ExecutionPolicy Bypass -File scripts\release\build_apks.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -Formats aab`
4. Testing → Internal testing → Create release → upload `build\app\outputs\bundle\customerRelease\app-customer-release.aab`
   (worker: `workerRelease`) → accept **Play App Signing** → add testers' emails → Save → Review → Roll out.
5. Each app → Test and release → App integrity → **App signing key certificate SHA-1**: add it to Truecaller (step 7, rows 3
   and 6), Firebase (step 9) and the Maps key (step 8).
6. Fill App content (privacy policy, Data safety from docs/playstore/DATA_SAFETY_ANSWERS.md, foreground-service declaration
   from docs/PLAY_STORE_CHECKLIST.md section 2).
- Expected: an internal-testing link per app; testers can install.
- Verify: install from the Play link on Phone A, log in with OTP, open the map.

### Before step 5: Docker smoke test in GitHub (optional, ~10 min, uses Actions minutes only when you start it)
Proves the backend image builds, migrations apply, `/health` and `/ready` pass and the image is safe, before the real
server exists. It never runs by itself (manual workflow only) and uses no repository secrets.
1. GitHub → the repo → **Actions** tab → left list: **Docker smoke (manual)** → **Run workflow** → branch `main` → **Run workflow**.
2. Wait for the run (about 8–12 min; it stops after 20 min at most).
3. Read the result:
   - Green tick = PASS. Red cross = FAIL. Open the run: the **Summary** page shows the report (also downloadable as the
     `docker-smoke-report` artifact, kept 14 days).
   - Each line is `PASS` / `FAIL` / `NOTE`. These two are **expected** on its empty throwaway database and do not fail the
     run: `FAIL  pincode 474001` (+ the `NOTE` under it: needs seeded pilot data) and lines starting `FAIL  customer web`
     (no Flutter web build and no Caddy in this test).
   - A run fails on anything else: a migration error, `/health` or `/ready`, an API smoke check (CORS, headers, public
     flags), or an image check (`runs as root`, `found in the image: ...` = a secret/.git/test file got into the image,
     `not readable by the image user` = files the app needs are unreadable, `publishes a port` = Postgres/Redis exposed).
     Limit: GitHub's checkout always gives readable files, so a green run does not prove the server-side umask case
     (LA-01); `bootstrap_server.sh` and `deploy_update.sh` handle that with umask 022 checkouts.
   - On FAIL: send the run link to the developer; do not bootstrap a server from that commit.
- Same check on any PC with Docker: `bash deploy/staging/local_check.sh --image-checks`.

---

## Part B: real-phone test sheet (print this)

Phone A = Truecaller installed; Phone B = no Truecaller; Laptop = Chrome. Full steps and expected results for each ID:
[REAL_PHONE_TEST_PLAN.md](REAL_PHONE_TEST_PLAN.md) section 3. Ordered **pilot-critical first**: a FAIL in section 1 stops the pilot.

Build: customer ________ worker ________   Server commit ________   Date ________   Tester ________

### 1. Pilot-critical (no flags needed)
| ✓ | ID | Test | Phones | Pass | Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | T24 | Preflight: NODE_ENV, TRUST_PROXY, encryption key, kill-switches OFF | Laptop | ☐ | ☐ | |
| ☐ | T11 | Booking happy path: quote → book → accept → arrive → start OTP → complete | A + B | ☐ | ☐ | |
| ☐ | T12 | Cash confirm: offline, double-tap, worker side | A + B | ☐ | ☐ | |
| ☐ | T23 | Payment buttons disabled while in flight (no double order) | A | ☐ | ☐ | |
| ☐ | T14 | Reschedule and cancel (fee when en route, blocked once arrived) | A | ☐ | ☐ | |
| ☐ | T13 | Worker offline queue (airplane mode, several actions, sync) | B | ☐ | ☐ | |
| ☐ | T19 | Worker cold launch offline / slow network | B | ☐ | ☐ | |
| ☐ | T05 | Remembered device / REVERIFY_REQUIRED | A (+B) | ☐ | ☐ | |
| ☐ | T04 | Role rejection customer ↔ worker (OTP part) | A | ☐ | ☐ | |
| ☐ | T17 | Permission prompts: notifications, location, camera (worker KYC camera!) | A + B | ☐ | ☐ | |

### 2. Important
| ✓ | ID | Test | Phones | Pass | Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | T18 | Hindi switch, validators, error messages | A + B | ☐ | ☐ | |
| ☐ | T15 | Admin session list and revoke | Laptop + A | ☐ | ☐ | |
| ☐ | T20 | Worker honest "unavailable" (tax docs, receipt) offline | B | ☐ | ☐ | |
| ☐ | T21 | Worker photo note + compression (KYC, support, proof) | B | ☐ | ☐ | |
| ☐ | T22 | Force-update screen, cart Explore, completion sheet close | A + B | ☐ | ☐ | |
| ☐ | T16 | Home/background mid-flow (`singleTask`), incl. Razorpay resume | A + B | ☐ | ☐ | |

### 3. Only when the flag is turned ON (all OFF by default)
| ✓ | ID | Test | Flag | Pass | Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | T03 | No-Truecaller message, OTP still works | `login_truecaller_enabled` | ☐ | ☐ | |
| ☐ | T01 | Truecaller 1-tap, customer | `login_truecaller_enabled` | ☐ | ☐ | |
| ☐ | T02 | Truecaller 1-tap, worker | `login_truecaller_enabled` | ☐ | ☐ | |
| ☐ | T06 | Step-up on bank method and payout | `login_step_up_enabled` | ☐ | ☐ | |
| ☐ | T07 | Step-up on account delete (disposable accounts) | `login_step_up_enabled` | ☐ | ☐ | |
| ☐ | T08 | QR web login: scan, number match, approve | `login_qr_web_enabled` | ☐ | ☐ | |
| ☐ | T09 | QR web login: deny and 120 s expiry | `login_qr_web_enabled` | ☐ | ☐ | |
| ☐ | T10 | Held web booking: confirm / not me / 15 min expiry | `login_qr_web_enabled` | ☐ | ☐ | |

Result: ☐ GO (all of section 1 PASS)   ☐ NO-GO   Signed ________
