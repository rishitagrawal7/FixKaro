# Gwalior launch: 4-week plan

Goal by the end of week 4: **50 paying customers**, about **20 approved workers**, completion 85%+, average
rating 4.2+. Daily routine: `ADMIN_RUNBOOK.md` §7. Launch day and metrics sheet: `PILOT_DAY1.md`.
Prices and limits: `PILOT_CONFIRM_SHEET.md`. Server: `STAGING_RUNBOOK.md`.

## What the code does vs what you do

| Already done by the app (no work from you) | Only you can do |
|---|---|
| Login by OTP, booking, price with fees, express surcharge in express pincodes | Tick the confirm sheet; decide prices |
| Offers jobs only to approved, online workers of that trade and pincode | Recruit, meet and approve workers (KYC) |
| "Arrived" only within 300 m; no jobs for a worker holding ₹5,000 cash | Collect and record cash settlements |
| Cancellation fee, coupon limits, worker earning at 80%, ledger entries | Make payouts at the bank; mark **Bank refused** if a transfer bounces |
| Keeps audit log, disputes hold payouts, refund approval limit | Answer tickets, disputes and SOS; decide refunds |
| `preflight_release.ps1`, `pilot_check.ps1`, `backup_now.ps1` check the setup | Run them; fix what says FAIL |
| Nothing: there is no marketing automation | Share the link, visit societies, call customers |

Not in the pilot: tips, priced add-ons, YouPI UPI (`POST_PILOT.md`). Payments are cash (default) and Razorpay.

## Accounts only you can set up (before week 1 ends)

Server and domain (`STAGING_SETUP.md`), Razorpay live KYC, SMS provider with DLT template approval (can take
a week, so start on day 1), restricted Google Maps key, Firebase, upload keystore (`RELEASE_KEYSTORE.md`),
Play Console (`PLAY_STORE_CHECKLIST.md`).

## Week 1: set up and recruit

**You do**
- [ ] Tick `PILOT_CONFIRM_SHEET.md`; apply the seed; run `scripts\dev\pilot_check.ps1` (on a server it is read-only unless you add `-AllowWrites`, staging only; a read-only run ends `INCOMPLETE (read-only)`, exit 2, because the booking run was skipped: that is expected there, and is not a PASS).
- [ ] Start the accounts above. Take the first backup with `backend\scripts\backup_now.ps1`.
- [ ] Meet 30 candidate workers (hardware shops, ITI Gwalior, local technician groups). Target split:
      6 AC, 6 plumbing, 5 electrical, 5 appliance.
- [ ] For each: check ID in person, explain the Hindi one-page guide (`ADMIN_RUNBOOK.md` §8), install the app,
      upload KYC.
- [ ] Make a list of 20 housing societies / colonies in 474001–474004 and 474011 with one contact each.

**Code does:** KYC upload and review queue, worker sign-up, job matching.

**Exit check:** 12+ workers approved, 2+ per trade; SMS OTP and a ₹1 live payment work.

## Week 2: test, then soft launch

**You do**
- [ ] Run `preflight_release.ps1`; build and install release apps on every worker's phone.
- [ ] One real test job per worker (you or a friend as customer), cash and online. Check earnings and cash match.
- [ ] Practise the SOS screen (it alerts nobody: Call 112, Call FixKaro support, Share my location), cancellation, no-show and a refund once each.
- [ ] Soft launch to **10–15 friends and family** (`PILOT_DAY1.md` §2).
- [ ] Restore test once: `backup_now.ps1` must end in PASS.

**Exit check:** 10+ completed jobs, no money mismatch, no open SOS. If not, do not start week 3.

## Week 3: first 50 customers (WhatsApp and societies)

**You do**
- [ ] WhatsApp: send the message below to your contacts and ask 10 friends to forward it to their society groups.
- [ ] Societies: 2 visits a day from your list. Ask the secretary to post in the group; put one A4 poster with a QR
      code at the gate or lift.
- [ ] Offer a society "service day" (e.g. AC foam-jet for several flats on one morning).
- [ ] After every job: call the customer the same day, ask for a rating, ask for one referral.
- [ ] Keep a sheet: customer source (WhatsApp / society / referral), so week 4 spends time on what works.

**Sample WhatsApp message** (edit the [ ] parts, and check the price and coupon are still right):

> नमस्ते! ग्वालियर में अब AC, प्लंबर, इलेक्ट्रीशियन और अप्लायंस सर्विस घर बैठे बुक करें: FixKaro।
> जाँचे हुए कारीगर, पहले से तय रेट (AC फोम-जेट ₹599, नल रिपेयर ₹199)।
> पहली बुकिंग पर ₹50 की छूट, कोड **GWALIOR50** (₹299 से ऊपर)।
> बुक करें: [link]  |  कॉल/WhatsApp: [ops number]

**Targets:** 25 customers by day 4, 50 by day 7 (cumulative, including week 2).

## Week 4: fix and repeat

**You do**
- [ ] Call every customer who rated 3 or below; call 5 who did not book again.
- [ ] Pay workers on the fixed payout day; listen to their complaints.
- [ ] Recruit more in any trade or pincode where jobs waited over 2 hours.
- [ ] Review: keep, change or drop (pincodes, prices, express, coupon). Change `pilot_config.json` only with the
      confirm sheet, or edit prices in admin.

**Go / no-go for wider launch:** completion 85%+, rating 4.2+, cancellations under 15%, zero unexplained rupees,
10+ repeat or referred bookings.

## Daily metrics (20:30, sheet in `PILOT_DAY1.md` §5)

Bookings, completed, completion %, cancellations, no-shows, average rating, ratings ≤ 2, cash ₹, online ₹,
refunds, complaints, SOS. Add in weeks 3–4: new customers today, total customers, source of each.

## Stop triggers (full list: `PILOT_DAY1.md` §3)

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](pilot-ops/STOP_THRESHOLDS.md).

Stop bookings at once for: any safety incident, money wrong, app or login down, leaked data or key.
Pause and review for: 3+ no-shows in a day, completion under 70% for 2 days, cancellations over 25%, rating
under 3.5 for 2 days, complaints over 10% of bookings.
