# Pilot known issues: day-1 manual workarounds

For every P0 and P1 still open in [`PILOT_JOURNEY_AUDIT.md`](PILOT_JOURNEY_AUDIT.md), and the launch P0 LA-02 from
[`LAUNCH_AUTOMATION_REVIEW.md`](LAUNCH_AUTOMATION_REVIEW.md), this page gives a safe manual step for the founder and
support. Ordered by risk, highest first.

**State on `main` @ `2cd384a` (2026-12-23):**
- No backend or app fix for PJ-01 to PJ-24 has landed yet. PRs #46 and #48 changed only Truecaller, worker registration and deploy scripts.
- Already fixed in scripts:
  - **LA-01**: the bootstrap clones with umask 022.
  - **D-01**: `bootstrap_server.sh --mode pilot` requires MSG91.
  - **D-02**: bucket retention in `backup.sh`.

**Rules for every workaround:**
- Never edit the database by hand and never run SQL on the live server. If the only fix is a data repair: **stop and ask engineering**, using the facts listed in that workaround.
- Money rules come from [`PILOT_POLICIES.md`](PILOT_POLICIES.md). Its numbers are DEFAULT-PENDING-FOUNDER-APPROVAL.
- Every workaround used gets a line in the daily sheet ([`DAY1_FOUNDER_SHEET.md`](DAY1_FOUNDER_SHEET.md) §5): time, booking reference, W-number, what was done, who did it.
- "Removed by" points at the fix prompt in `PILOT_JOURNEY_AUDIT.md` §10. None of these fix PRs exist yet: write the PR number here when it merges.

## Quick list

| W | Risk | Issue (audit ID) | One-line workaround | Removed by |
|---|---|---|---|---|
| W-01 | **P0** | Worker does not see new jobs (PJ-01) | Every new booking: call a worker, assign through the **Dispatch board** | FCM working on every phone (T25) + A1 #1 poll + A2 #1 |
| W-02 | **P0 (launch)** | Nobody can create the first admin (LA-02) | Stop and ask engineering. Do not invite users without a working admin login | A2 LA-02 prompt (`LAUNCH_AUTOMATION_REVIEW.md`) |
| W-03 | P1 money | Cash confirm missing or wrong, customer "I paid" not recorded (PJ-10, PJ-11) | Daily cash sheet. Worker confirms when back online. Never write a fake settlement | A2 #7 + A1 #5 |
| W-04 | P1 money | "Mark paid" does nothing on cash bookings (PJ-09) | Never press "Mark paid" on a cash booking | A2 #7 + A1 #5 |
| W-05 | P1 money | Money Hub shows ₹0 for cash (PJ-13) | Use the Cash Collection screen + hand sheet | A2 #8 |
| W-06 | P1 | Customer still sees "Payment due" after paying cash (PJ-12) | Tell the customer to ignore it and not press "Pay online" | A1 #3 |
| W-07 | P1 | Customer cancels after the worker has arrived (PJ-02) | Worker calls the office. Record the ₹100 visit credit (P3) | A2 #2 |
| W-08 | P1 | Worker never told of cancel or reschedule (PJ-03) | Support calls the worker on every cancel or reschedule | A2 #3 |
| W-09 | P1 | Auto-offer shows "accepted" then vanishes; silent worker not flagged; no-show grace (PJ-05, PJ-15, PJ-33) | Watch the Dispatch board every 30 min. Call at slot start + 15 min | A2 #5, #9 + A1 #2 |
| W-10 | P1 | A future job blocks the worker's other accepts (PJ-04) | Give the second job through the Dispatch board (it checks time overlap) | A2 #4 |
| W-11 | P1 | Admin assign overwrite, Unassign fails, override Reassign unchecked (PJ-06, PJ-07, PJ-08, PJ-21) | Use only the Dispatch board. Call the current worker first. Never use Unassign, override Reassign or Force-status | A2 #6, #11 |
| W-12 | P1 | Offline "completed" but the server refused (PJ-16) | Check every worker "done" call against Admin | A1 #4 |
| W-13 | P1 | Duplicate booking on a slow network (PJ-17) | Check each new booking for a duplicate. Cancel the extra with no fee | A2 #10 + A1 #6 |
| W-14 | P1 | Address edited on an active booking (PJ-18) | Customer calls support. Support phones the new address to the worker | A2 #10 |
| W-15 | P1 | Cannot search bookings by phone; audit screen shows only 100 rows (PJ-19, PJ-20) | Global search by phone → customer → booking. Open the booking detail for its trail | A2 #11 + A1 #5 |
| W-16 | P1 | Worker notification screen shows codes (PJ-22) | Workers ignore that screen and use the Jobs tab + office calls | A2 #12 + A1 #8 |
| W-17 | P1 | No worker consent or legal links; legal drafts (PJ-23, PJ-24) | Founder: finish the legal drafts before inviting users. Ask the lawyer about a stopgap consent | A1 #7 + founder |
| W-18 | P1 (policy) | Low-price jobs lose money (PJ-14) | Founder decides P9/P11. Nothing for support | founder → A2 |

## W-01. Worker does not see new jobs (PJ-01, P0)

- **Why:** the worker app learns of jobs only from push (FCM). It never checks on its own. Without working FCM, a job offer goes unseen and moves on after 5 minutes.
- **Before day 1:** follow [`FCM_SETUP_AND_T25.md`](FCM_SETUP_AND_T25.md) and run T25 on every worker phone. A phone that passes is "push OK". A phone that fails goes on the **phone-call list**.
- **Every new booking (both lists, until A1's poll ships):**
  1. Admin → **Dispatch board**: the booking shows as unassigned.
  2. Call a matching worker (trade + pincode). If they say yes, assign them **on the Dispatch board** (the safe, locked assign).
  3. Ask the worker to pull down the **Jobs** tab to refresh. The job must appear.
  4. No answer in 10 minutes: call the next worker.
- **Tell the worker (Hindi):** "Aapke liye naya kaam hai — [service], [area], [time]. Kya aap le sakte hain? Haan ho to Jobs tab neeche kheench kar refresh kijiye."
- **Record:** booking reference, which worker was called, the time, "W-01".
- **Escalate:** `PILOT_WEEK1_OPS.md` §1 already says an unassigned booking older than **15 min** means call a worker and reassign. If phone dispatch cannot cover the bookings, tell the founder: pausing new bookings (kill switch) is the founder's call.

## W-02. Nobody can create the first admin (LA-02, launch P0)

- **Why:** on a production database, `assign-super-admin.ts` never makes the user an ADMIN, and `set-admin-password` and admin login only accept ADMIN or STAFF users.
- **Do:** stop and ask engineering. **Do not** edit the database or run SQL.
- **Facts to give engineering:**
  - the phone and email the first admin should use;
  - which server (staging or pilot);
  - the output of `npm run admin:set-password`, with no password typed in.
- **Removed by:** the LA-02 fix prompt (Agent 2). Until then, no users are invited.

## W-03. Cash confirm missing or wrong (PJ-10, PJ-11)

| Case | What to do | What to record |
|---|---|---|
| Worker collected the cash but did not tap "Cash received" (phone dead or offline) | Ask the worker to open the app online and tap **Confirm Cash Received** for that job. The amount is filled in by the app. Until then, their unsettled cash counts toward the ₹5,000 limit, and new jobs may be blocked. | booking, amount, "worker to confirm" |
| Customer says "I paid", worker has not confirmed | Call the customer, then the worker, the same day. If the worker agrees, they confirm in the app. If not: P7 dispute (decide within 24 h). The app does **not** record the customer's claim (PJ-11), so your sheet is the only record. | both answers, call times |
| Worker tapped "Cash received" but the customer did not pay, or paid less | There is **no undo button**. Do **not** enter a fake settlement or adjustment. Record it, put a **payout hold** on the worker (Admin → Workers), and **stop and ask engineering** within the P7 48-h window. | booking, app amount, real amount, who says what, times |

- **Facts for engineering:** booking reference, worker, amount shown in the app, amount really paid, time of confirmation, and both people's statements.
- **Tell the customer (Hindi):** "Aapki shikayat darj ho gayi hai. Hum 24 ghante mein worker se baat karke aapko batayenge."
- **Tell the worker (Hindi):** "Cash milte hi app mein 'Cash Received' zaroor dabaiye. Phone band ho to office ko turant batayiye."

## W-04. "Mark paid" on a cash booking (PJ-09)

- **Do:** never press **Mark paid** on a cash booking. It reports success but changes nothing. If an old online attempt exists, it marks money as received that never arrived.
- Cash is confirmed only by the worker's "Cash Received" (W-03).
- If someone already pressed it: record the booking reference and the time, and stop and ask engineering.

## W-05. Money Hub shows ₹0 cash (PJ-13)

- **Do:** ignore Money Hub's cash collected, commission and margin figures during the pilot.
- Each evening (20:30), fill the cash table in [`DAY1_FOUNDER_SHEET.md`](DAY1_FOUNDER_SHEET.md) §5 from the Admin **Cash Collection** screen and the workers' calls.
- A difference over ₹500 is a stop trigger (`PILOT_WEEK1_OPS.md` §4). A difference under ₹1 is rounding (P10), not a mismatch.

## W-06. Customer still sees "Payment due" after paying cash (PJ-12)

- **Tell the customer (Hindi):** "Aapne cash de diya hai to sab theek hai — app mein 'Payment due' galti se dikh raha hai. 'Pay online' mat dabaiye. Hum ise jaldi theek kar rahe hain."
- **Check:** the booking shows the cash as confirmed in Admin → Cash Collection. If it does not, go to W-03.

## W-07. Customer cancels after the worker has arrived (PJ-02)

- **Why:** the app still lets the customer cancel after arrival.
- **Do:**
  1. Train workers to call the office the moment a customer at the door wants to cancel.
  2. Support talks to the customer: price question, reschedule, or cancel.
  3. If the customer cancelled, or cancels: record the **₹100 visit credit** for the worker (P3), to be paid in the weekly payout by company UPI.
- **Tell the customer (Hindi):** "Professional aapke ghar pahunch chuke hain. Batayiye kya pareshani hai — hum daam samjha sakte hain ya samay badal sakte hain."
- **Tell the worker (Hindi):** "Bahas mat kijiye. Office ko phone kijiye. Aapko ₹100 visit ka milega."
- **Record:** booking reference, worker, ₹100 credit, reason.

## W-08. Worker not told of a cancel or reschedule (PJ-03)

- **Do:** watch Admin bookings for cancellations and reschedules every 30 minutes, and whenever a customer calls. **Phone the assigned worker every time.**
- On a cancel while the worker was on the way: record the **₹50 trip credit** (P2).
- **Tell the worker (Hindi):** "Booking [number] customer ne cancel / reschedule kar di hai. Naya samay: [time]. Kripya wahan mat jaiye / naye samay par jaiye."

## W-09. Auto-offer vanishes, silent worker, no-show grace (PJ-05, PJ-15, PJ-33)

- **Dispatch board check every 30 min:**
  - Any job **ASSIGNED** that the worker has not confirmed by phone: call them.
  - A job offered after a decline may show as "accepted" in the worker app and disappear after 5 min. Assign it on the Dispatch board **after** the worker says yes on the phone.
- **At slot start + 15 min with no "arrived":** call the worker. If they don't answer or are far away, reassign on the Dispatch board and call the customer.
- **Customer reporting a no-show early:** apply the **30-min grace** (P12) by phone: "Professional raaste mein hain, [x] minute mein pahunchenge." The app does not enforce it.
- **Record:** the time of each call and any reassignment.

## W-10. A future job blocks the worker's other accepts (PJ-04)

- **Why:** a worker with any accepted job, even tomorrow's, gets "already busy" on every other accept.
- **Do:** when the worker says yes to a second job on the phone, assign it on the **Dispatch board**. That path checks for real time overlap.
- **Tell the worker (Hindi):** "App 'busy' dikhaye to ghabraiye nahi, office se kaam assign ho jayega."

## W-11. Assign, Unassign, Reassign, Force-status (PJ-06, PJ-07, PJ-08, PJ-21)

- **Use only the Dispatch board** to assign or change a worker. Before changing a worker, **call the current one** and tell them.
- **Never use** these:
  - the **Unassign** button (it always fails);
  - the override **Reassign worker** (an unchecked write);
  - **Force status** (skips money rows and notifications).
- If a booking is stuck in a state the Dispatch board cannot change: stop and ask engineering, with the booking reference, its status, the worker, and what should happen.

## W-12. Offline "completed" but not on the server (PJ-16)

- **Do:** when a worker says "kaam ho gaya", check that Admin shows the booking as **COMPLETED**.
- If it does not, ask the worker to go online and open the job. If the app shows a problem, they complete it again with the customer's PIN.
- **Tell the worker (Hindi):** "Network aane par app kholkar dekhiye kaam 'Completed' dikh raha hai. Na dikhe to office ko phone kijiye."

## W-13. Duplicate booking (PJ-17)

- **Do:** for each new booking, look for the same customer, address and time in Admin.
- If there is a duplicate: call the customer, then cancel the extra one in Admin (no fee), and call any worker who was assigned to it.
- **Record:** both booking references.

## W-14. Address edited on an active booking (PJ-18)

- **Tell customers (FAQ):** do not edit the address of a booked job; call support instead.
- If it happened: phone the new address to the worker. If it is outside the service area, cancel (no fee) and rebook.

## W-15. Finding a booking by phone; full history (PJ-19, PJ-20)

- **Do:** use Admin **global search** with the phone number to find the customer, then open their bookings. Global search matches name, phone and booking reference.
- Faster still: ask for the booking reference shown in the app.
- For a booking's history, open the **booking detail** (it shows its last 50 audit events), not the general audit-log screen (latest 100 rows only).
- Opening the customer's bookings from a search result in one tap is UNVERIFIED: try it once before day 1.

## W-16. Worker notification screen shows codes (PJ-22)

- **Tell workers (Hindi):** "Notifications wali screen abhi theek nahi hai. Kaam ke liye sirf Jobs tab dekhiye aur office ka phone uthaiye."

## W-17. Worker consent and legal pages (PJ-23, PJ-24)

- **Founder:** fill the `[[FILL]]` items in `docs/legal/*` before inviting users.
- Whether a signed paper consent at onboarding is enough until the in-app consent ships is a **legal question**. UNVERIFIED: ask the lawyer.
- Never collect Aadhaar copies on paper or WhatsApp (`WORKER_ONBOARDING_CHECKLIST.md` §3).

## W-18. Low-price jobs lose money (PJ-14)

- Founder decision only: `PILOT_POLICIES.md` P9 (GST, ask the CA), P10 and P11. Support does nothing different.

---

## v4 additions (main @ `ae398c6`, from the scenario trace)

Ye steps tab tak follow karein jab tak fix merge na ho. Follow these until the fix is merged.

**Earlier items changed:**
- **W-06, W-12:** fixed on main (#63). No action.
- **W-08:** also call the OLD and NEW worker after every admin reassign.
- **W-10:** the Dispatch board hides a worker who has any other job (C-T06). If the name is missing, do not force it: call another worker.
- **W-11:** Bookings Center **Confirm Reassign** and **Reschedule** bhi mat dabaiye.

### W-19. Unclaimed booking (C-T07, C-T08, C-T05)
1. Har **15 minute** (working hours): Admin → **Dispatch board** → **Refresh** button → **Unassigned** column.
2. Koi booking 15 min se zyada Unassigned hai? Matching worker ko phone karein. Haan bole to board par **Assign**.
3. Worker ko bolein: "Jobs tab neeche kheench kar refresh kijiye." Confirm karein ki job dikh raha hai.
4. 30 min tak koi na mile: customer ko phone: "Abhi professional available nahi hai. Kya hum [naya time] rakhein?"
5. Sheet mein likhein: booking ref, time, kisko call kiya.

### W-20. Change or remove a worker; reschedule (C-T01 to C-T04, B-T05)
1. Sirf **Dispatch board** se worker badlein. Pehle purane worker ko phone.
2. **Unassign**, Bookings Center **Reassign** aur **Reschedule** button use na karein.
3. Assign ke baad teeno ko phone: naya worker, purana worker ("wahan mat jaiye"), customer.
4. Time badalna ho: customer apne app se reschedule kare. Phir worker ko phone.

### W-21. Complaints and replies (B-T01, B-T02, B-T03, D-22, D-19, B-02)
1. Complaint dikhe to customer/worker ko **phone** karke poori baat poochhein (screen par text nahi dikhta).
2. App mein "Note added" par bharosa na karein. Note apni sheet mein likhein.
3. Reply phone ya WhatsApp se dein. Resolve karne ke baad status check karein.
4. Din mein 2 baar **Disputes and Incidents** aur **Support Inbox** dono kholein.
5. Worker ko bolein: app report mein customer ke baare mein private baat na likhein, phone karein.

### W-22. Money screens (cash-only pilot)
- **Mat dabaiye:** Verify with Gateway, Mark Paid, price adjust, bonus/penalty, wallet adjust, Approvals approve, refund buttons, commission and limit settings.
- Paisa dena/lena ho: sheet mein likhein, founder approve kare, company UPI se dein, UTR likhein.
- If anyone pressed one of these: note booking ref and time; stop and ask engineering.

### W-23. KYC (D-12)
- Approve se pehle worker ka ID **saamne** dekhein (in person). Aadhaar ki copy save na karein.

### W-24. Safety, SOS, fraud tabs (SOS-01, D-14, D-15, D-16, D-17, D-23)
- Emergency: **112** pehle, phir phone. App ka SOS kisi ko alert nahi karta.
- SOS / fraud / review tab ka koi record bina phone confirm kiye sach na maanein (sample ho sakta hai).

### W-25. Admin settings (D-01, D-02, D-18, D-24, D-30, D-32, A-07)
- Pilot mein catalog, price, feature flags, app-control, auto-dispatch settings na badlein.
- Bookings band karna ho to `scripts\ops\kill_switch.ps1` use karein.

### W-26. Job photo upload (A-T02)
- Day 1 se pehle har worker phone par ek test job poora karein (photo ke saath).
- Live mein upload fail ho: achhe network par dobara. Phir bhi fail: booking ref note karein, stop and ask engineering.

### W-27. Account deletion (PV-01, PV-02, PV-06, PV-07, SR-26)
- Deletion request aaye to app button ke bajaye likh lein aur engineering se karwayein. User ko bolein: "7 din mein ho jayega" (founder confirm kare).

### W-28. Onboarding and founder actions
- Ops ke saamne onboarding: age 18+, location tracking batayein, paper par consent sign, PAN/certificate/address check.
- Day 0: admin 2-step (TOTP) on; payout account badalne ki request phone se verify; legal drafts poore karein.

### W-29. Stale screen or unclear OTP (A-T01, A-10)
- Customer: "App band karke dobara kholiye."
- OTP/PIN na chale: ops customer aur worker dono se phone par code confirm karein.

### W-30. Blank or offline worker screens
- Blank/zero dikhe to net check karke pull-to-refresh. Earnings ya job par shak ho to office ko phone; screen par bharosa na karein.

### W-31. Cancel shows an error (N-06)
- Dobara cancel karne se pehle Admin mein booking status dekhein. CANCELLED hai to kaam ho gaya.

### W-32. After the go/no-go script (R5)
- `go_nogo` pass hone ke baad bhi admin web par ek baar haath se login karke dekhein.
