# Gwalior pilot: launch day and daily tracking

The daily routine is in `docs/ADMIN_RUNBOOK.md` §7. Settings are in `docs/PILOT_CONFIRM_SHEET.md`.
The 4-week plan is in `docs/GWALIOR_LAUNCH_PLAN.md`.

**Replace every `[[FILL: …]]` before launch day.** Find what is left with `Select-String 'FILL:' docs\PILOT_DAY1.md`.

## 0. Fill these first

| Field | Value |
|---|---|
| Launch date (D0) | [[FILL: date]] |
| Staging / pilot API URL | [[FILL: https://…]] |
| Ops phone / WhatsApp number (customers) | [[FILL: number]] |
| Helpline hours | [[FILL: e.g. 8 am to 9 pm]] |
| Company UPI ID (manual fallback) | [[FILL: company UPI ID]] |
| WhatsApp group for workers and admins | [[FILL: group name]] |
| Nearest police station (launch areas) | [[FILL: name and phone]] |
| Where database backups are copied (second place) | [[FILL: drive or cloud folder]] |

## 1. The day before (T-1)

- [ ] `PILOT_CONFIRM_SHEET.md` fully ticked. Seed dry run reviewed, then seed applied to the pilot database.
- [ ] Database backup taken **and a restore tested** (`docs/STAGING_RUNBOOK.md`).
- [ ] `scripts\release\preflight_release.ps1` says READY.
- [ ] On staging, `scripts\dev\pilot_check.ps1 -BaseUrl <staging API> -Staging -Phone <test phone> -AllowWrites` says PASS (SMS stand-in over SSH; creates a test customer and a cancelled booking).
- [ ] On the live server, `scripts\release\go_nogo.ps1` says `GO (READ-ONLY)` (it writes nothing; `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`), and the things it lists as not verified are done by hand below.
- [ ] `/health` and `/ready` return 200 on the pilot server. The smoke test passes.
- [ ] Razorpay **live** keys are in the server env (not in git). A ₹1 live payment was made and refunded.
- [ ] SMS/OTP provider is live. OTP reached a Jio, an Airtel and a Vi number.
- [ ] Release APKs are signed with the upload key (`docs/RELEASE_KEYSTORE.md`) and installed on every worker's phone.
- [ ] At least **2 KYC-approved workers per trade**, each covering every pilot pincode, and each has done one test job.
- [ ] Admin logins work for everyone on duty. On-call names and phone numbers are written below.
- [ ] Manual fallback (section 4) printed. WhatsApp group "FixKaro Ops" has every worker and admin.
- [ ] Coupon `GWALIOR50` works on a test booking.

| Role | Name | Phone |
|---|---|---|
| Ops lead (admin) | [[FILL: name]] | [[FILL: phone]] |
| Backup admin | [[FILL: name]] | [[FILL: phone]] |
| Tech on-call | [[FILL: name]] | [[FILL: phone]] |
| Founder | [[FILL: name]] | [[FILL: phone]] |

## 2. Launch day (D0)

| Time | Check |
|---|---|
| 08:00 | `/ready` is 200. Dashboard opens. Every rostered worker is online. |
| 08:30 | Morning checklist from runbook §7. |
| 09:00 | **Soft open**: friends and family bookings only (5–10). Follow each job live from booking to payment. |
| 12:00 | Review: every soft-open job completed and paid correctly? Worker earnings and cash amounts correct? **Go/no-go** for public bookings. |
| 12:30 | Open to the public (share the link and coupon). |
| Hourly | Unassigned jobs, late jobs, failed payments, SOS, error alerts. |
| 20:30 | Close the day (runbook §7) and fill in the metrics row. Check every rupee of cash and every refund. |
| 21:00 | 15-minute debrief: what broke, what to change tomorrow. Write it under section 5. |

## 3. Stop-pilot triggers

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](pilot-ops/STOP_THRESHOLDS.md).

**STOP** means: switch **bookings off** (admin **App Control Panel** → bookings / maintenance mode), call every
customer with an open booking, finish jobs already started, and fix the problem before reopening.

| Trigger | Action |
|---|---|
| Any safety incident (assault, injury, theft, harassment) | **STOP at once.** Call 112, police, founder. (The app's SOS alerts nobody: it offers Call 112, Call FixKaro support, Share my location.) |
| Money wrong: customer charged twice, refund lost, worker paid wrong, cash not matching by more than ₹500 | **STOP** new bookings until explained. |
| App or server down more than 30 min, or login/OTP failing for more than 15 min | **STOP**, switch to the manual fallback. |
| A customer's data seen by someone else, or a leaked key | **STOP**, rotate the keys, tell the founder. |
| 3 or more no-shows by workers in a day, or completion below 70% for 2 days | Pause new bookings in the affected trade or pincode. |
| Cancellation rate above 25%, or average rating below 3.5 for 2 days | Pause and review before taking more bookings. |
| More complaints than 10% of bookings in a day | Pause and review. |

## 4. Manual fallback (app or server down)

1. Switch on **maintenance mode** with a message if admin still opens. Otherwise post the ops number (section 0) on WhatsApp and Instagram.
2. Take bookings by **phone / WhatsApp** on the ops number. Write each one on the sheet below. Never take card or UPI details by message.
3. Assign workers by WhatsApp/phone call: send the customer's name, address, time and job. Workers **collect cash only** and send a photo of the finished work.
4. Payment: cash, or UPI to the **company UPI ID** (section 0) only (never a worker's personal UPI). Receipt by WhatsApp.
5. When the app is back, enter every manual booking in admin with a note "manual fallback" so cash and payouts match.

| # | Time | Customer name / phone | Pincode | Service | Worker | Amount | Cash / UPI | Done | Entered in app |
|---|---|---|---|---|---|---|---|---|---|
| 1 | | | | | | | | ☐ | ☐ |
| 2 | | | | | | | | ☐ | ☐ |
| 3 | | | | | | | | ☐ | ☐ |

## 5. Daily metrics sheet

Fill in at 20:30 from admin **Dashboard / Money / Live Bookings**. Completion % = completed ÷ (bookings − cancelled before dispatch).

| Date | Bookings | Completed | Completion % | Cancelled (customer / worker / ops) | No-shows | Avg rating | Ratings ≤ 2 | Cash ₹ | Online ₹ | Refunds (count / ₹) | Complaints | SOS | Notes |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| D0 | | | | / / | | | | | | / | | | |
| D1 | | | | / / | | | | | | / | | | |
| D2 | | | | / / | | | | | | / | | | |
| D3 | | | | / / | | | | | | / | | | |
| D4 | | | | / / | | | | | | / | | | |
| D5 | | | | / / | | | | | | / | | | |
| D6 | | | | / / | | | | | | / | | | |

**Weekly review:** jobs per worker per day, repeat customers, worker drop-outs, top 3 complaints, and the
change for next week.

## Debrief notes

- D0:
