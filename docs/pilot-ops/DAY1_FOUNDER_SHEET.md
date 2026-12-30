# Day-1 founder sheet (print one per day)

| | |
|---|---|
| Date | ________ |
| Founder | ________ |
| Ops lead | ________ |
| Tech on-call | ________ |
| Night contact | ________ |
| Ops / helpline number | ________ |
| Company UPI ID | ________ |
| Nearest police station | ________ |
| Emergency | **112** |

**Sources:**
- Rules: [`PILOT_POLICIES.md`](PILOT_POLICIES.md). Every number there is DEFAULT-PENDING-FOUNDER-APPROVAL: tick the boxes first.
- Gaps: [`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`](PILOT_KNOWN_ISSUES_WORKAROUNDS.md).
- Hour by hour: [`LAUNCH_DAY_RUNBOOK.md`](LAUNCH_DAY_RUNBOOK.md).

## 1. Before start (07:00-08:30)

- [ ] `scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://<api> -Login` exits **0**. (Read-only. Exit 1 means act now; exit 2 means part of it was skipped.)
- [ ] `scripts\ops\kill_switch.ps1 -ApiBaseUrl https://<api> -Action status` shows:
  - bookings open
  - `maintenance_mode` OFF
  - online payments as decided (cash-only pilot: OFF)
- [ ] Last night's backup is in `backups/` and in the bucket (`tail backups/backup.log` on the server).
- [ ] Every worker phone has passed **T25** (job alert, [`FCM_SETUP_AND_T25.md`](FCM_SETUP_AND_T25.md)). Phone-call list (W-01) today: ________________
- [ ] Each worker: opened the app, went online, saw the test job. Battery saver is off.
- [ ] Support has read W-01 to W-11 and the Hindi lines in each.
- [ ] `docs/legal/*` has no `[[FILL]]` left (W-17). The policies are signed.

## 1a. Din bhar (during the day)

| Kab | Kya karein | W |
|---|---|---|
| Har 15 min | Dispatch board → Refresh → **Unassigned**. 15 min purani booking: worker ko phone, assign | W-19 |
| Har assign / reassign | Naya worker, purana worker, customer: teeno ko phone | W-20 |
| Har cancel / reschedule | Worker ko phone | W-08 |
| Har 30 min | Late jobs: slot start + 15 min par worker ko phone | W-09 |
| Din mein 2 baar | Disputes aur Support Inbox dono; customer ko phone karke baat poochhein | W-21 |
| Kabhi nahi | Unassign, Bookings Center Reassign/Reschedule, Mark Paid, Verify with Gateway, Approvals | W-20, W-22 |

## 2. Stop triggers (from `PILOT_WEEK1_OPS.md` §4)

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](STOP_THRESHOLDS.md).

**STOP new bookings now if:**
1. Any safety incident or active SOS. Call **112** first. (App ka SOS kisi ko alert nahi karta; khabar phone / WhatsApp se aayegi.)
2. Money is wrong: a double charge, a lost refund, a worker paid wrong, or a **cash mismatch over ₹500** (table §5).
3. The app or server is down **over 30 min**, or login/OTP fails **over 15 min**. Switch to the WhatsApp fallback (`docs/PILOT_DAY1.md` §4).
4. Customer data shown to another user, or a key or secret leaked.

**PAUSE the trade or pincode if any of these happen:**
- 3+ worker no-shows in a day
- completion under 70% for 2 days
- cancellations over 25%
- an average rating under 3.5 for 2 days
- complaints over 10% of the day's bookings

**Founder's call (not a §4 trigger):** pause new bookings if phone dispatch (W-01) cannot keep up. §1 of `PILOT_WEEK1_OPS.md`: an unassigned booking older than 15 min means call a worker and reassign.

## 3. Kill switch commands (run from the repo folder on your PC)

| Need | Command |
|---|---|
| See the flags | `powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://<api> -Action status` |
| Stop new bookings | `… -Action stop -Login`. Add `-Maintenance` to show the maintenance screen to everyone. |
| Resume (cash-only pilot) | `… -Action resume -Login` (online payments stay off) |
| Stop online payments only | `… -Action stop-payments -Login` |

The script asks you to type the host name, and the admin token is entered hidden. Apps pick up the change within about a minute. **UNVERIFIED against the live server: try `status` once before day 1.**

## 4. Who to call

| Problem | Call first | Then |
|---|---|---|
| Safety or SOS | 112, then the person | Founder → police station |
| Server down, OTP failing, the kill switch needed | Tech on-call | Founder |
| Money dispute (P7), cash mismatch | Ops lead | Founder decides within 24 h |
| Worker not answering at slot start + 15 min (W-09) | That worker | Next worker on the Dispatch board, then the customer |
| Data repair needed ("stop and ask engineering") | Tech on-call, with the facts the W-item lists | No SQL, no DB edits |

## 5. Cash reconciliation (fill by hand at 20:30; Money Hub shows ₹0 for cash: W-05)

| # | Booking ref | Worker | App amount ₹ | Worker says collected ₹ | Customer says paid ₹ | "Cash received" tapped? (Y/N) | Difference ₹ | Credit to worker (₹50 / ₹100 / ₹150, P2-P4) | Note / W-item |
|---|---|---|---|---|---|---|---|---|---|
| 1 | | | | | | | | | |
| 2 | | | | | | | | | |
| 3 | | | | | | | | | |
| 4 | | | | | | | | | |
| 5 | | | | | | | | | |
| 6 | | | | | | | | | |
| 7 | | | | | | | | | |
| 8 | | | | | | | | | |
| **Total** | | | | | | | | | |

**Checks:**
- Physical cash handed in + company UPI credits = settlements recorded in Admin → Cash Collection.
- A difference under ₹1 is rounding (P10). Over **₹500** total is STOP trigger 2.
- No payout to a worker whose cash does not match (`SUPPORT_SOP.md` §5).

## 6. Workaround log (one line each time a W-item is used)

| Time | Booking ref | W-item | What was done | By |
|---|---|---|---|---|
| | | | | |
| | | | | |
| | | | | |
| | | | | |
| | | | | |

## 7. End of day (21:00)

- [ ] **Bookings:** ___ total, ___ completed, ___ cancelled, ___ no-shows (customer ___ / worker ___).
- [ ] **Unassigned more than 15 min:** ___. Phone dispatches (W-01): ___.
- [ ] **Any stop or pause trigger today?** Y/N. What was done: ________
- [ ] **Cash:** table §5 balances? Y/N. Open disputes (P7), with their deadlines: ________
- [ ] **Credits to pay** in the weekly payout (₹50 / ₹100 / ₹150): ________
- [ ] **Complaints:** opened ___ / closed ___. Any open for more than 24 h → founder.
- [ ] **Anything that needed "stop and ask engineering":** ________
- [ ] **Tomorrow:** widen the invite list? Only if no trigger fired and completion is 70% or more.
- [ ] **Night contact** named, and their phone is on.
