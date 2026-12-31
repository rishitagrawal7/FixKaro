# FixKaro Launch Day Runbook (Gwalior soft launch)

Hour by hour for launch day (D0) and the first 72 hours, using the scripts in this repo. It does not repeat the
detail in other documents; it says **when** to run what, and who decides.

- Daily routine and fill-in sheet: [`docs/PILOT_DAY1.md`](../PILOT_DAY1.md). Settings: [`docs/PILOT_CONFIRM_SHEET.md`](../PILOT_CONFIRM_SHEET.md).
- Kill switches and stop triggers: [`PILOT_WEEK1_OPS.md`](PILOT_WEEK1_OPS.md) §4 (one command: `scripts\ops\kill_switch.ps1`). Support: [`SUPPORT_SOP.md`](SUPPORT_SOP.md).
- Pilot money and time rules: [`PILOT_POLICIES.md`](PILOT_POLICIES.md) (single source). Known app gaps and day-1 manual steps: [`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`](PILOT_KNOWN_ISSUES_WORKAROUNDS.md). One printable page for the day: [`DAY1_FOUNDER_SHEET.md`](DAY1_FOUNDER_SHEET.md).
- Server, backup, rollback: [`docs/STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md).
- Fill the names and phone numbers in `PILOT_DAY1.md` §0 first. Times below are IST and a suggestion; shift them with D0.

**Marks:** *(script)* a script in this repo does it. **VERIFIED** = run against a stand-in in this repo's checks.
**UNVERIFIED** = written from the code or documentation only; try it once before D0.

## T-3 to T-1: before launch day

| When | Do | How |
|---|---|---|
| T-3 | Release builds, signed with the upload key | `scripts\release\build_apks.ps1 -ApiBaseUrl https://<api> -RazorpayKeyId rzp_live_… -Production -CheckOnly` first (lists blockers: Maps key, `google-services.json` for **both** apps, `android\key.properties`), then without `-CheckOnly`. Register the printed **SHA-1** with Truecaller and Firebase. *(script. VERIFIED: a real customer APK build signed with a throwaway key, signature and merged-manifest checks. UNVERIFIED: the worker app, AAB output, and your real key.)* |
| T-3 | Customer web build | `scripts\release\build_web.ps1 -ApiBaseUrl https://<api> -RazorpayKeyId rzp_live_… -Production`, upload the folder (`STAGING_RUNBOOK.md` step 8). *(script; VERIFIED on a real build)* |
| T-2 | Back up, then migrate with a check | `./backup.sh`, `./migrate.sh --dry-run`, `./migrate.sh` (if it names a data-changing migration, read its SQL, then `--yes-destructive`), `./migrate.sh --dry-run` again: it must report no pending migrations. (`/ready` now also returns 503 while a migration is missing or stuck, `backend/src/routes/health.ts:31-75`, but run the dry-run anyway.) *(script)* |
| T-2 | Restore test | `./restore-test.sh` must end `RESTORE TEST PASSED`. Note the date for `go_nogo.ps1 -ServerRestoreTested`. *(script)* |
| T-1 | Go / no-go (**read-only**, safe on the live server) | `scripts\release\go_nogo.ps1 -ApiBaseUrl https://<api> -WebUrl https://<web> -AdminUrl https://<admin> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -ServerRestoreTested <date>`. `-ServerEnvChecked` runs `server_env_check.sh` on the server **live over SSH** with a one-time code (connect once by hand first: `ssh ubuntu@<api>`); it must be in `pilot` mode. A full `staging.env` is no longer accepted on the laptop. It writes nothing: preflight, then `smoke.ps1` (TLS and redirect, `/health`, `/ready`, headers, CORS, public config and flags, protected routes refuse an unauthenticated caller, web files), then the restore date. Every NO-GO reason is a stop. A `GO (READ-ONLY)` lists what it did **not** verify (login and OTP, booking, payments, push, real phones, schema currency): do those by hand from `PILOT_DAY1.md` §1 and the real-phone plan. It also lists every check it skipped and why. *(script. VERIFIED against a fake local server in all break modes; TLS and redirect checks UNVERIFIED against a real certificate.)* |
| T-1 | Booking run (**writes**, staging only) | Only on staging: add `-AllowWrites -Phone +91…` and open `ssh -L 8025:127.0.0.1:8025 ubuntu@<server>` first (the run logs in through the SMS stand-in, creates a test customer and one cancelled booking). A host counts as staging only with a `staging`, `stage`, `dev`, `test`, `qa` or `sandbox` label in front of the registered domain (`staging-api.example.in` yes; `api.example.dev` no). On any other host `-AllowWrites` refuses unless you type the exact host name (`-ConfirmHost <host>`); it also never runs after an earlier check has failed; do not do this on the live pilot database. `scripts\dev\pilot_check.ps1` on its own is read-only too unless you pass `-AllowWrites`. *(script)* |
| T-1 | Read-only site check | `scripts\staging\smoke.ps1 -Api https://<api> -Web https://<web> -Admin https://<admin>`. Must say `SMOKE PASSED` (exit 0). *(script; TLS and redirect checks UNVERIFIED against a real certificate)* |
| T-1 | Phones | Install the release APKs on every worker phone and two customer phones. Walk the real-phone plan: [`REAL_PHONE_TEST_PLAN.md`](REAL_PHONE_TEST_PLAN.md), pilot-critical tests first (§3b). **T25 (job alert) on every worker phone** ([`FCM_SETUP_AND_T25.md`](FCM_SETUP_AND_T25.md)). A phone that fails T25 goes on the phone-call dispatch list (W-01). |
| T-1 | Policies signed | Founder ticks or changes every box in [`PILOT_POLICIES.md`](PILOT_POLICIES.md), and briefs support and workers from it. |
| T-1 | Monitoring on | Set up the uptime checks below. Confirm one alert reaches the founder's phone. |
| T-1 | Flags | Confirm in Admin → App Control: `maintenance_mode` OFF, `new_bookings_enabled` ON, `payment_youpi_enabled` OFF, `login_truecaller_enabled` / `login_qr_web_enabled` / `login_step_up_enabled` exactly as the confirm sheet says. |
| T-1 | Fallback ready | Manual WhatsApp fallback printed (`PILOT_DAY1.md` §4). Second admin and tech on-call named. |

## Launch day (D0)

| Time | Do | Owner |
|---|---|---|
| 07:00 | `scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://<api> -Login` (health, ready, smoke, flags, pilot-health triggers; read-only), or at least `smoke.ps1` again from your PC. Check `/ready`. Admin dashboard loads. Last night's backup file exists in `deploy/staging/backups` and in the bucket. | Tech on-call |
| 08:00 | Workers: each one opens the app, goes online, sees the test job. Fix any phone that cannot (permissions, Play Protect, battery saver). | Ops lead |
| 09:00 | **Open to the first customers** (invite list only). Keep `new_bookings_enabled` ON. Post in the ops WhatsApp group: "live". | Founder |
| 09:00-12:00 | Watch every booking from request to assignment in Admin. Call each customer after the first job starts. Tech watches the backend log for 5xx (`cd ~/fixkaro/deploy/staging && docker compose --env-file staging.env logs --tail 100 backend`; compose fails without `--env-file`). | Ops + Tech |
| 12:00 | Checkpoint 1: bookings, assigned, no-shows, any payment or OTP failure. Decide: continue / pause pincode / stop (triggers in `PILOT_WEEK1_OPS.md` §4). | Founder |
| 14:00 | Run `smoke.ps1` (midday proof the site is still healthy). Check that cash and online amounts match on the first completed jobs. | Tech + Ops |
| 18:00 | Checkpoint 2: completion rate, ratings, complaints. Phone-call every ≤2-star rating the same day. | Ops lead |
| 20:30 | Daily reconciliation (CSV, `SUPPORT_SOP.md` §5). | Ops lead |
| 21:00 | The nightly backup runs from cron (`STAGING_RUNBOOK.md` step 14). Confirm yesterday's ran: `tail backups/backup.log`, and the newest file in `backups/` is from last night. Write the day's numbers in the sheet. | Tech on-call |
| 22:00 | Hand over to the night contact. Phone stays on. | Tech on-call |

## First 72 hours

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](STOP_THRESHOLDS.md).

**Every morning (D1, D2, D3):**
- [ ] `smoke.ps1` passes. `/ready` is `ready`. Backup from last night exists and is not empty (`ls -l backups/`).
- [ ] Admin: new bookings, stuck bookings (no worker assigned yet), open complaints, open SOS (must be zero). **Zero SOS ka matlab safe nahi:** app ka SOS kisi ko alert nahi karta (sirf Call 112, Call FixKaro support, Share my location); support phone ke missed calls / WhatsApp bhi dekho.
- [ ] हिंदी: ऐप का SOS किसी को अलर्ट नहीं करता। सभी वर्कर और ग्राहक को बताएँ: खतरे में **112**।
- [ ] Server: `docker compose --env-file staging.env ps` all healthy (from `~/fixkaro/deploy/staging`); `df -h` disk under 80%; `docker compose --env-file staging.env logs --since 24h backend | grep -ci error` noted, not zero-or-bust.
- [ ] Payments: refunds issued vs requested; cash collected vs recorded (difference over ₹500 is a stop trigger).
- [ ] Workers: KYC approvals waiting; anyone who cannot receive jobs.

**D1 evening:** decide whether to widen the invite list. Widen only if no stop trigger fired and completion is above 70%.
**D2:** run `restore-test.sh` once more. Review the first 10 completed jobs end to end with the customer on the phone.
**D3:** review week-1 numbers vs the triggers. Write what broke and what you changed. Update `PILOT_WEEK1_OPS.md`.

**Do not deploy a code change in the first 72 hours** unless it fixes a stop trigger. If you must, follow `STAGING_RUNBOOK.md` → *Updating staging* exactly (backup, checkout the tag, build, `./migrate.sh`, `up -d`, `./migrate.sh --dry-run` with no pending migrations, rebuild and upload the web app if it changed), then `smoke.ps1` and watch for 30 minutes.

## Kill switches (from the admin runbook)

In **Admin Web → App Control / Feature Flags** (full steps: [`PILOT_WEEK1_OPS.md`](PILOT_WEEK1_OPS.md) §4), or with one command from your PC:
`scripts\ops\kill_switch.ps1 -ApiBaseUrl https://<api> -Action status`, then `-Action stop -Login` and later `-Action resume -Login` (it does not turn online payments on; check with `-Action status`). It asks you to type the host name, and the token is entered hidden. *(script; UNVERIFIED against the live server)*

| Problem | Switch | Then |
|---|---|---|
| Anything seriously wrong (money, safety, data exposed) | `maintenance_mode` = **ON**, or `new_bookings_enabled` = **OFF**; hard stop for new bookings: `emergency_disable_bookings` = **ON** | Finish started jobs; call customers with open bookings; switch to the WhatsApp fallback. |
| Truecaller sign-in misbehaves | `login_truecaller_enabled` = **OFF** | Falls back to OTP. |
| QR web login misbehaves | `login_qr_web_enabled` = **OFF** | Disables browser sign-in by QR. |
| Step-up checks block critical actions during an SMS outage | `login_step_up_enabled` = **OFF** | Only if OTP cannot be fixed first. Turn back ON afterwards. |
| Online payment problem | `online_payments_enabled` = **OFF** (hard stop: `emergency_disable_payments` = **ON**); keep `payment_youpi_enabled` OFF; cash only | Check Razorpay dashboard before any retry. |
| A stolen or locked phone | Admin → customer/worker → Sessions → revoke (with a reason) | `SUPPORT_SOP.md` §6. |

A bad release: restore the previous tag; if the bad release ran migrations, restore the backup taken before it
(`STAGING_RUNBOOK.md` → Rollback). Always take a fresh backup first.

## Uptime checks with free tools

A check from outside the server catches what the server cannot see (the server down, DNS, certificate). Use two checks
and send the alert to the founder's phone and the ops WhatsApp number.

| Check | URL | Alert when |
|---|---|---|
| API alive | `https://<api>/health` | not 200 for 2 checks in a row |
| API ready (database) | `https://<api>/ready` | not 200 for 2 checks in a row |
| Web app | `https://<web>/` | not 200, or certificate expires in under 14 days |

Free options (**UNVERIFIED**: prices, limits and features change; confirm on each site before relying on them):
- UptimeRobot free plan: HTTP checks about every 5 minutes, email alerts; SMS and phone calls are paid. (UNVERIFIED)
- Better Stack (Better Uptime) free plan: a few monitors, email and push alerts, a status page. (UNVERIFIED)
- Freshping free plan: HTTP checks every minute for a limited number of URLs. (UNVERIFIED)
- Google Cloud / AWS free tiers can also run a check, but they are more setup than this pilot needs. (UNVERIFIED)
- A cron-based check from a second place (a home PC) running `smoke.sh` every hour and mailing a failure is a free fallback; it is not set up here.

Whatever you pick: test the alert once (pause the API for a minute on staging, never on launch day) and make sure the
alert reaches a phone that rings, not only an inbox.

## What these scripts do not cover

- Real-phone behaviour (Truecaller, OTP on Jio/Airtel/Vi, push, GPS, camera): the real-phone test plan.
- Load and abuse: the smoke check sends no bursts; rate limits are not tested. `scripts/load` starts its own local test backend with a test database; it never runs against staging or production.
- The Gradle release build with your own key and the Play Store upload: build on your PC, then follow `PLAY_STORE_CHECKLIST.md`.
- Anything that needs Docker or a real server certificate until it is run once on the staging server.
