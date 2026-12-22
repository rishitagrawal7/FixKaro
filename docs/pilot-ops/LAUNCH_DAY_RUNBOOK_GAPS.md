# Launch Day Runbook: review of gaps

Review of [`LAUNCH_DAY_RUNBOOK.md`](LAUNCH_DAY_RUNBOOK.md) (added by PR #35) against `PILOT_DAY1.md`, `PILOT_WEEK1_OPS.md`,
`SUPPORT_SOP.md`, `STAGING_RUNBOOK.md`, the scripts in `scripts/`, and the flag list in
`backend/src/controllers/admin.controller.ts`. Line numbers are those of `LAUNCH_DAY_RUNBOOK.md` on main `e2b1a70`
(the factual fixes in this change do not move any line).

**Already fixed in `LAUNCH_DAY_RUNBOOK.md` (clear errors):** the payment kill switch named no real flag (line 69);
`docker compose` commands without `--env-file staging.env` fail because the compose file requires it (lines 36, 49);
the YouPI flag is `payment_youpi_enabled` (line 26); `scripts/load` was said to be "for staging" but starts its own local
test backend (line 99); the go/no-go line said nothing about the SMS stand-in the pilot check needs (line 22).

**Not fixed here (needs a decision or content from you):** the items below. "Suggest" is the edit to make.

## A. Ordering and missing steps

1. **Launch-day sequence differs from `PILOT_DAY1.md` §2** (lines 29-42). PILOT_DAY1 has a soft open at 09:00 with friends and
   family only (5-10 bookings), a go/no-go at 12:00, and public opening at 12:30. The runbook opens "to the first customers
   (invite list only)" at 09:00 (line 35) and never opens to the public (line 53 only widens the invite list on D1 evening).
   Suggest: take PILOT_DAY1's three steps as the D0 rows and say which document wins if they differ.
2. **21:00 collides** (line 41). PILOT_DAY1 §2 has the 15-minute debrief at 21:00 with the notes written under its §5; the
   runbook puts the backup check there and has no debrief. Suggest: 21:00 debrief (notes in PILOT_DAY1 §5), backup check
   moved to 21:30 or to the 07:00 row (it already checks "last night's backup", line 33).
3. **Missing T-1 checks that PILOT_DAY1 §1 requires** (lines 14-27): the confirm sheet fully ticked and the seed applied;
   a ₹1 live Razorpay payment made and refunded; OTP delivered to a Jio, an Airtel and a Vi number; at least 2 KYC-approved
   workers per trade, each covering every pilot pincode and having done one test job; the coupon `GWALIOR50` works.
   Suggest: add one row "PILOT_DAY1 §1 all ticked" with those five in brackets, so the runbook cannot be signed off without them.
4. **No hourly and recurring ops tasks on D0** (lines 31-42). PILOT_DAY1 §2 says hourly: unassigned jobs, late jobs, failed
   payments, SOS, error alerts; PILOT_WEEK1_OPS §1 says every 30 minutes check Live Dispatch (unassigned over 15 minutes: call and
   reassign; worker late over 20 minutes: call the worker and tell the customer), KYC queue at 11:00 and 17:00, and the
   08:30 morning checklist (`ADMIN_RUNBOOK.md` §7). Suggest: add a "recurring" row group with those intervals.
5. **Manual fallback is only pointed to** (lines 27, 65). The steps are in PILOT_DAY1 §4 (maintenance message, take bookings by
   phone/WhatsApp, company UPI ID only, enter manual bookings afterwards). Suggest: put the 5-line fallback next to the
   kill-switch table, because that is where someone will be when the server is down.
6. **No "how do I know the switch worked" step** (lines 63-70). Suggest: after each switch, open the customer app once and see
   the maintenance or disabled state, and note the time in the debrief. Rehearse each switch once on staging before D0
   (the runbook only says to test the uptime alert, line 93).

## B. Numeric triggers

7. **Stop triggers are mostly missing** (lines 37, 50, 53 mention only ₹500 and 70%). From PILOT_DAY1 §3 and PILOT_WEEK1_OPS §4:
   safety incident: stop at once; money wrong or cash mismatch over ₹500: stop new bookings; app or server down over 30 minutes
   or login/OTP failing over 15 minutes: stop and use the fallback; data exposed or a leaked key: stop and rotate;
   3 or more worker no-shows in a day, or completion under 70% for 2 days: pause that trade or pincode; cancellations over 25%
   or average rating under 3.5 for 2 days: pause and review; complaints over 10% of bookings in a day: pause and review.
   Suggest: copy this as one table into the runbook (checkpoint rows at lines 37 and 39 then say "check the table").
8. **Response-time targets are missing** (line 48 lists "open SOS (must be zero)" only): P0 SOS within 2 minutes, P1 money
   tickets within 30 minutes, P2 quality within 2 hours (PILOT_WEEK1_OPS §1). Suggest: add them to the morning checklist.
9. **Cash alert threshold** (line 50): PILOT_WEEK1_OPS §1 also watches cash over ₹5,000 on the dashboard at 08:00-08:30.
   Suggest: add it beside the ₹500 mismatch trigger so the two are not confused.
10. **Uptime alert rule is weaker than the stop trigger** (lines 82-84): the alert fires after 2 failed checks, while the stop
    trigger is 30 minutes of downtime. Suggest: say what happens at each point (alert at 2 checks: tech looks; 15 minutes of failed
    OTP or 30 minutes of downtime: founder decides STOP).

## C. People and contacts

11. **No roster in the runbook** (lines 9, 42). It says to fill `PILOT_DAY1.md` §0 and names a "night contact" (line 42) that
    exists nowhere in that table (Ops lead, Backup admin, Tech on-call, Founder). Suggest: define the night contact or remove
    it, and state that the first escalation is Tech on-call, then Founder.
12. **No provider contacts or support routes**: Razorpay support, the SMS/OTP provider, Lightsail support, Truecaller, the
    domain registrar, and the nearest police station (PILOT_DAY1 §0 has the police line, the others are in no document I could
    find). Suggest: add a "who to call when X is down" table with the account email or phone for each; do not put passwords in it.
13. **Who may flip a kill switch is not said** (lines 59-70). Suggest: name the admins allowed to (at least two, one not the
    founder), and that every change is recorded with a reason in the admin audit history.

## D. Scripts

14. **Resolved by PR #37** (read-only by default; booking run needs `-AllowWrites`). Original finding: **`go_nogo.ps1` cannot say GO on a server with live SMS** (line 22). Its staging pilot check logs in through the stand-in on
    `127.0.0.1:8025` (`scripts/dev/pilot_check.ps1` header) and creates a test customer and a cancelled booking. On the pilot
    server (live SMS provider, real database) that check fails or writes test rows. `go_nogo.ps1` has no option to skip it
    (only `-IncludeLocalBackup` is optional). Suggest, as a follow-up change to `scripts/release/go_nogo.ps1`: a
    `-SkipPilotCheck "reason"` switch that records SKIP in the summary and still exits 2 (incomplete), plus a manual line in
    the runbook for what replaces it (one real booking from a staff phone, cancelled).
15. **`go_nogo.ps1 -ServerEnvFile` needs a copy of the server's env file on the PC** (line 22), which moves secrets over the
    network. Suggest: run it from a copy that is deleted afterwards, or state which values the script reads (only presence and
    format, never printed) and use `scp` with a path you delete the same day.
16. **`smoke.ps1` is read-only but the staging smoke test in `STAGING_RUNBOOK.md` step 13 is not** (it logs in, books, cancels).
    The runbook uses only `smoke.ps1` on D0 (lines 23, 33, 38), which is right; add one sentence that step 13 must not be run
    against the live pilot database after launch, so nobody mixes them up.
17. **Order of builds vs migration** (lines 18-20): the web and APK builds at T-3 are made before the T-2 migration. Say that the
    apps are built against the API address only and need no schema, so the order is safe; otherwise a reader may wait.
18. **Cron time** (line 41): the backup runs at 21:30 UTC, which is 03:00 IST. The row is correctly worded, but the cron line in
    `STAGING_RUNBOOK.md` step 14 should also be copied into the 07:00 row so people look for last night's file in the right place.

## E. Wording and claims

19. **"VERIFIED" marks** (lines 11, 18, 19): the web build and the customer APK were verified with throwaway keys and a fake
    API address, not the real ones. Suggest: write "VERIFIED with test values" so nobody reads it as proof for the live key.
20. **Free uptime tools** (lines 86-91) are marked UNVERIFIED correctly; add the date they were last checked once someone has
    confirmed the limits, and one named person who owns the monitor accounts.
21. **D3 instruction** (line 55): "Update PILOT_WEEK1_OPS.md" and PILOT_DAY1 §5 both collect numbers. Suggest: numbers go in
    PILOT_DAY1 §5 daily, learnings in PILOT_WEEK1_OPS.md at D3.

## What was checked and found correct

Script parameter names and exit-code meanings (`smoke.ps1`, `build_apks.ps1`, `build_web.ps1`, `go_nogo.ps1`); the flags
`maintenance_mode`, `new_bookings_enabled`, `login_truecaller_enabled`, `login_qr_web_enabled`, `login_step_up_enabled` exist;
the ₹500 and 70% figures match PILOT_DAY1 §3; `SUPPORT_SOP.md` §5 (reconciliation at 20:30) and §6 (session revoke) match;
`STAGING_RUNBOOK.md` step 14 is the backup/cron step; backup runs at 21:30 UTC.
