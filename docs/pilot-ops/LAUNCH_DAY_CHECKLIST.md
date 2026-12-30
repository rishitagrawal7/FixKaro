# Launch day checklist (Gwalior, cash-only pilot)

One ordered list. Do a line, see the expected result, tick it. Anything else: follow **Stop / roll back** and do not go on.
Written 2026-12-29 from the scripts and docs; **nothing here has been run on a real server or phone**.

`PS>` = PowerShell on the laptop, repo folder. `$` = on the server. **F** = founder, **A** = agent.
Server steps in detail: [LIGHTSAIL_FIRST_RUN_GUIDE.md](LIGHTSAIL_FIRST_RUN_GUIDE.md) (GUIDE below).

## DO NOT DEPLOY IF

Any box is unticked. `go_nogo.ps1` checks the merged PRs on `origin/main` itself (NO-GO while any is NOT MERGED or the
fetch fails) and prints the hand-kept [KNOWN_BLOCKERS.txt](KNOWN_BLOCKERS.txt). State on 2026-12-30:

- [x] #113, #131, #135 merged
- [x] #139 merged: the worker app no longer accepts a start OTP / finish PIN offline (replaced #133)
- [x] #141, #142 merged: review 11 admin and customer findings, except the ones below
- [ ] #137 merged: Config Lifecycle without table creation at runtime
- [ ] #129 merged: database roles and backend image (after #137)
- [ ] #122 merged: extra work must not ignore a pending cash claim (#128-3)
- [ ] `/api/v1/payments/retry` refuses when online payment is off ([BACKEND_PROMPT_PAYMENTS_RETRY.md](BACKEND_PROMPT_PAYMENTS_RETRY.md);
      `go_nogo.ps1` expects the branch name `backend-payments-retry-gate`)
- [ ] #124-3 and #124-4 fixed (no PR yet; `FIX_PROMPTS_11.md` 5). `go_nogo.ps1` expects the branch name
      `flutter-review11-admin`.

## A. Close the blockers

| # | Owner | Do | Expect | Stop / roll back |
|---|---|---|---|---|
| A1 | A | Fix and merge the items above. | Each PR shows **Merged**. | Any open: stop here. |
| A2 | F | `PS> powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1` (no other options: only the two blocker sections matter here) | every line under "Required fixes" says `MERGED` | `NOT MERGED` or `state unknown`: stop. |
| A3 | F | Delete closed lines from `docs/pilot-ops/KNOWN_BLOCKERS.txt`, commit through a PR. | the hand-kept list is empty | Never delete a line for an unmerged fix. |
| A4 | F | `PS> git checkout main; git pull --ff-only; git rev-parse --short HEAD` and write it down. This one commit is deployed **and** built. | a commit id | Do not merge anything more until launch is done. |

## B. Accounts and keys (days before)

| # | Owner | Do | Expect | Stop / roll back |
|---|---|---|---|---|
| B1 | F | MSG91 account and DLT registration ([SMS_SETUP.md](../SMS_SETUP.md)). | sender ID and template approved | No approval: real users cannot sign in. Do not launch. |
| B2 | F | Release keystore: use the **existing** one (`PS> powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1`). Only if none was ever made: `scripts\release\make_keystore.ps1 -WriteKeyProperties`. 2 offline copies. | `READY`; SHA-1 starts `AA:D9` | Another SHA-1: wrong keystore. Lost keystore = no app updates. |
| B3 | F | `PS> powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1 -CheckOnly` (keystore, Maps key). It does **not** check Firebase: `PS> (Get-Content android\app\google-services.json -Raw \| ConvertFrom-Json).client.client_info.android_client_info.package_name` | `READY`; both `in.fixkaro.customer` and `in.fixkaro.worker` | Fix what is missing. |
| B4 | F | Legal fields: `PS> git grep -n "\[\[FILL" docs/legal`; publish the pages; create support and privacy mailboxes. | no output; pages open without sign-in | Any `[[FILL` left: no public users. |
| B5 | F | Backup encryption key: `PS> age-keygen -o fixkaro-backup.key` (keep offline). | `Public key: age1...` | Lost file = bucket copies unreadable. |

## C. Server

| # | Owner | Do | Expect | Stop / roll back |
|---|---|---|---|---|
| C1 | F | GUIDE steps 1-3: server, DNS (3 A records), bucket. | DNS shows the server IP | GUIDE "If different". |
| C2 | F | GUIDE step 4 with `--mode pilot --payment cash` | `==== Summary ====`, `restore test: passed` | Any `NO-GO:` or `FAIL` line of steps 1-6 stops. The smoke test failing **only** on web pages and pincode 474001 (`GO/NO-GO: NO`, exit 1) is expected until D6. Re-run is safe. |
| C3 | F | GUIDE step 5: save `DATA_ENCRYPTION_KEY` (manager + 2 offline copies). | saved | Never generate a new key for a used database. |
| C4 | F | `$ cd ~/fixkaro/deploy/staging && nano backup.env` add `BACKUP_AGE_RECIPIENT=age1...`, then `bash backup.sh && bash restore-test.sh` | name ends `.age`; `RESTORE TEST PASSED`; write the date | No pass: no launch. |
| C5 | F | GUIDE step 8: `$ docker compose --env-file staging.env exec -it backend npm run admin:first` | `Admin created with two-step login` | See the GUIDE table. |
| C7 | F | GUIDE step 9: `FIREBASE_*` in `staging.env`, `$ docker compose --env-file staging.env up -d backend` | backend `healthy` | Unhealthy: empty the values, `up -d backend`. |
| C8 | F | GUIDE step 10: Docker smoke on the server. | `LOCAL CHECK DONE` | Any other `FAIL`: do not launch this commit. |
| C9 | F | **[after #129]** `$ ls ~/fixkaro/deploy/staging/db_roles.sh` and `$ bash ~/fixkaro/deploy/staging/db_roles.sh` | `OK: database roles: ...` | Server set up before #129: GUIDE step 12 one-time upgrade. |

## D. Web apps, data, go / no-go (T-1)

Do these in this order. Cash only means `online_payments_enabled` **OFF** (D3a). `emergency_disable_payments` stays OFF
and is for incidents: while it is ON, the build guard (`go_nogo`, `build_all`, `make_pilot_release`) refuses every APK build.

| # | Owner | Do | Expect | Stop / roll back |
|---|---|---|---|---|
| D1 | F | Once, so SSH records the server: `PS> ssh -i <key.pem> ubuntu@staging-api.<domain> "bash fixkaro/deploy/staging/server_env_check.sh"` (answer `yes`) | `SERVER ENV OK` | Fix each `FAIL`, `up -d backend`, run again. A host key **warning** later: stop, ask. |
| D2 | F | `PS> powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -ServerEnvChecked -ServerSshKey <key.pem> -ExpectMode pilot` | `BUILD_ALL OK` | Cash only, so a test key id: this server refuses live keys. |
| D2a | F | APKs for testers: use `scripts\release\make_pilot_release.ps1` and [APK_SHARE_GUIDE.md](APK_SHARE_GUIDE.md) (it runs `build_all` itself, from a clean `main`). | `PILOT RELEASE ... OK`; `RELEASES.md` committed through a PR (the one allowed exception to A4). Build while `emergency_disable_payments` is OFF. | `REFUSED`: do not share any APK. |
| D3 | F | Upload the web apps: `PS> scp -i <key.pem> -r deploy\staging\web ubuntu@<ip>:~/fixkaro/deploy/staging/` | admin sign-in page opens at `https://staging-admin.<domain>` | Blank page: upload again (GUIDE step 6). |
| D3a | F | **Before inviting any user (workers included):** Admin web > Feature Flags: set `online_payments_enabled` OFF. Then `PS> powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.<domain> -Action status` | the screen reads OFF for `online_payments_enabled`, `emergency_disable_payments` and `payment_youpi_enabled`; status says `Online payments: STOPPED` | Any of the three reads ON: invite nobody. |
| D4 | F | Admin web > Service Areas: add the pilot pincodes; services and prices as in `PILOT_CONFIRM_SHEET.md`. | pincode `474001` listed | Do **not** run `seed_gwalior_pilot.ts` on the server. |
| D5 | F | Onboard the pilot workers ([WORKER_RECRUITMENT_AND_ONBOARDING.md](../ops/WORKER_RECRUITMENT_AND_ONBOARDING.md)): install the worker app, sign up, approve KYC in admin. | each worker shows approved and can go online | No approved worker: E and launch cannot run. |
| D6 | F | `$ bash ~/fixkaro/scripts/staging/smoke.sh --domain <domain>` | exit 0 | Any `FAIL` line: fix first. |
| D7 | F | `$ bash ~/fixkaro/deploy/staging/server_env_check.sh` | `SERVER ENV OK` | Fix each `FAIL`, `up -d backend`, run again. |
| D8 | F | `PS> powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<domain> -WebUrl https://staging.<domain> -AdminUrl https://staging-admin.<domain> -ServerEnvChecked -ServerSshKey <key.pem> -ServerRestoreTested <date of C4>` | both blocker sections are clear; ends `GO (READ-ONLY)` | `NO-GO`: every reason is a stop. A GO does not cover the phones. |
| D9 | F | Kill-switch drill: `PS> powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.<domain> -Action stop-payments -Login` (type the host name), then `-Action status` | `DONE`; `emergency_disable_payments` ON | `NOT DONE`: fix before launch. APK builds are refused until D9a is done. |
| D9a | F | Undo the drill: the same command with `-Action resume-payments -Login`, then `-Action status`. Confirm in Admin web > Feature Flags. | `DONE`; `emergency_disable_payments` OFF, `online_payments_enabled` OFF, `payment_youpi_enabled` OFF | Not all OFF: invite nobody. Payment button shown in an app: stop. |

## E. Real phones (T-1; two phones + admin on the laptop)

Install: `PS> adb install -r build\app\outputs\flutter-apk\app-customer-release.apk` and the worker APK (two phones plugged in: `adb devices`, then `adb -s <serial> install -r ...`): `Success`.
C = customer phone, W = worker phone. **Any fail = no launch.** Details: `REAL_PHONE_TEST_PLAN.md`.

| # | Owner | Do | Expect |
|---|---|---|---|
| E1 (T24) | F | D7 again | no `FAIL` |
| E2 (T38) | F | C and W: open SOS; try in airplane mode too | 112, Support, Share location work; nowhere says "alert sent" |
| E3 (T25) | F | W online; C books (cash); again with W locked | job alert within 30 s, both times, on **every** worker phone |
| E4 (T03) | F | OTP login on C and W | SMS arrives on the real SIM |
| E5 (T04) | F | worker number in customer app, and the reverse | both refused |
| E6 (T11) | F | book, accept, on the way, arrive, start OTP, photo + PIN | every step on both phones; one booking; same price |
| E7 (T12) | F | cash confirm, also in airplane mode, tap twice | cash once; never "paid" offline |
| E8  | F | W in airplane mode: enter a **wrong** start OTP, then a wrong PIN | not accepted; no "verified"; no earnings |
| E9 (N02) | F | C: airplane mode, **Confirm Booking** | clear error; nothing new in My Bookings later |
| E10 (T14) | F | reschedule one booking, cancel another | right time and fee; no cancel after work starts; phone W too |
| E11 (N05) | F | non-founder admin refunds more than ₹2,000 (test booking) | goes to founder approval, no money moves |
| E12 (T37) | F | read Terms, Privacy, worker consent on the phones | no `[[FILL]]` or DRAFT; consent before ID upload |
| E13 | F | admin: mark a **test** payout paid | asks for the bank UTR |

## F. Launch day

| Time | Owner | Do | Expect | Stop / roll back |
|---|---|---|---|---|
| 07:00 | F | `PS> powershell -ExecutionPolicy Bypass -File scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://staging-api.<domain> -Login` | `ALL GOOD` | Not good: do not open. |
| 07:15 | F | `$ ls -lt ~/fixkaro/deploy/staging/backups/*.dump \| head -3` | a file from last night | Missing: `bash backup.sh` before opening. |
| 08:00 | F | Each worker opens the app, goes online. | all see a test job | A phone that fails: dispatch it by phone call. |
| 09:00 | F | Invite the first customers. | bookings in admin | |
| 09:00-21:00 | F | Watch every booking. **Do not use** Workers 360 bonus/penalty or "Verify with Gateway" until #124-3 and #124-4 are fixed. | assigned and completed | Triggers: `STOP_THRESHOLDS.md`, whichever fires first. |
| 21:00 | F | Count cash against Cash Collection. | matches | Difference over ₹500: stop new bookings. |

## Stop and roll back

| Problem | Do | Then |
|---|---|---|
| Money, safety or data problem | `PS> powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.<domain> -Action stop -Maintenance -Login` | finish started jobs; call customers; WhatsApp fallback (`PILOT_DAY1.md` §4) |
| Bad release | `$ bash ~/fixkaro/deploy/staging/rollback.sh --list`, then `rollback.sh --to <commit>` and type `ROLLBACK` (plain `rollback.sh` works only after a `deploy_update.sh`) | run smoke; GUIDE step 13 |
| Data destroyed (**loses everything after the dump**) | stop bookings, `$ bash ~/fixkaro/deploy/staging/rollback.sh --restore-db backups/<file>.dump` | [ROLLBACK_AND_RESTORE.md](ROLLBACK_AND_RESTORE.md) |
| Ready again | `kill_switch.ps1 ... -Action resume -Login`, then `-Action status`: online payments stay off | watch 30 minutes |
