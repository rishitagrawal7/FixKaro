# FixKaro pilot policies (Gwalior): the single source of truth

This is the only page that sets pilot money and time rules. Other documents link here and must not repeat the numbers as
their own rules:
- SUPPORT_SOP
- CUSTOMER_FAQ_HI
- WORKER_TRAINING_HI
- WORKER_ONBOARDING_CHECKLIST
- LAUNCH_DAY_RUNBOOK
- PILOT_KNOWN_ISSUES_WORKAROUNDS
- DAY1_FOUNDER_SHEET

Source: `PILOT_JOURNEY_AUDIT.md` §11 (12 policy calls) and `backend/prisma/pilot_config.json`.

**Every number below is DEFAULT-PENDING-FOUNDER-APPROVAL** until the founder ticks its box. Until then, support quotes
the "Code today" column, because that is what the app actually does.

Each policy row has:
- **Code today:** what the app does now, traced in the code.
- **Enforced by:** *app* (the code does it) or *manual* (support does it by hand, see `PILOT_KNOWN_ISSUES_WORKAROUNDS.md`).

**Tax rules are not settled here.** Anything about GST or TDS is **UNVERIFIED**: those are questions for the CA, not rules.

## Summary

| # | Policy | Recommended pilot default (DEFAULT-PENDING-FOUNDER-APPROVAL) | Enforced by |
|---|---|---|---|
| P1 | Customer cancels before the worker leaves | Free | app |
| P2 | Customer cancels after the worker is on the way | Customer pays **₹0**. Worker gets **₹50** trip credit, paid by FixKaro | customer side: app (cash late fee is OFF); worker credit: manual |
| P3 | Customer wants to cancel after the worker has arrived | Not allowed by self-service: the customer calls support. Support decides. Default: worker gets **₹100** visit credit | manual (the app still allows it: PJ-02) |
| P4 | Customer no-show (worker arrived, waited **10 min**, called **2** times) | Worker gets **₹150** from FixKaro. Customer charged ₹0. Warn the customer on a 2nd no-show | app (worker ₹150, cancellation path); customer ₹0: app (cash late fee is OFF) |
| P5 | Worker no-show | No money penalty. 1st time: warning. 2nd time: **7 days** off the pool. Customer is reassigned and gets a **₹50** coupon | manual |
| P6 | Cash refund | Never refunded in cash by the worker. An approved refund goes by company UPI within **3 working days**, logged as "cash refund owed". Above **₹2,000** needs a senior admin | manual (Money Hub → Cash refunds) |
| P7 | Cash dispute ("I paid" vs "not paid") | Admin decides within **24 h**, using the call log and audit trail. A wrong cash confirmation may be voided within **48 h** with a reason | manual (no admin void button yet: PJ-10) |
| P8 | Extra work | Owed only if the customer approved the quote in the app before the work started. Anything unapproved is not owed | app (quote approval) + manual (disputes) |
| P9 | GST | **UNVERIFIED, ask the CA.** If FixKaro is not GST-registered, recommended `gstPercent` = **0**. If registered, charge GST on the price after the coupon | app setting (`gstPercent`, today 18) |
| P10 | Rounding | Round the customer total to the nearest **₹1** | manual for now (the server keeps paise: PJ-28). Worker collects the rounded amount and confirms the app's figure |
| P11 | Minimum order and travel credit | Minimum order **₹249**. Travel credit only on jobs above **₹299**. Do not keep a flat ₹49.60 on every job | manual (price card) + an app setting change later |
| P12 | Auto-offer window and no-show grace | An offer stays open **30 min** if the slot is more than 2 h away, **5 min** if sooner. The customer may report a worker no-show only after slot start + **30 min** | manual for now (code: 5 min for every offer, no grace: PJ-05, PJ-33) |

Policy numbers above that are not in the code today (₹50, ₹100, 7 days, ₹50 coupon, 3 working days, 24 h, 48 h,
₹249, 30 min) are **support rules only**. They change no app behaviour until engineering implements them.

## P1. Cancel before the worker leaves

| Item | Detail |
|---|---|
| Default | Free. |
| Rationale | Nobody has travelled, so a fee only angers the customer. |
| Code today | No fee before `WORKER_EN_ROUTE` (`booking.controller.ts:1862`). |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P2. Cancel after the worker is on the way

| Item | Detail |
|---|---|
| Default | The customer pays **₹0**. The worker gets **₹50** for the trip, paid by FixKaro in the weekly payout. |
| Rationale | Collecting a cash fee we cannot enforce costs trust. The worker's fuel must still be covered. |
| Code today | The fee (`cancellationFeePaise` = ₹99) is applied only to online payments. For cash it would be added to the next booking only if `late_fee_cash_enabled` is ON, and it is **OFF** by default (`admin.controller.ts:3366`). So the customer pays ₹0 today. The worker gets nothing from the app. |
| How to run it | Keep `late_fee_cash_enabled` OFF. Record the ₹50 in the daily sheet. Add it to the worker's payout through company UPI with a note. Never pay cash from your pocket. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P3. Cancel after the worker has arrived

| Item | Detail |
|---|---|
| Default | Not allowed by self-service: the customer calls support. Support decides. Default: the worker gets **₹100** for the visit (FixKaro pays). The customer is not charged. |
| Rationale | At the door is where price disputes happen. A human should decide, and the worker who came should not lose out. |
| Code today | **The app still lets the customer cancel** (PJ-02: arrival does not change the status). Until that is fixed, see `PILOT_KNOWN_ISSUES_WORKAROUNDS.md` W-07. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P4. Customer no-show

| Item | Detail |
|---|---|
| Default | The worker waits **10 min** after arriving and calls **2** times, then reports a no-show in the app. The worker gets **₹150** (FixKaro pays). The customer pays ₹0. On a 2nd no-show, support calls the customer to warn them. |
| Rationale | The worker's time is protected, and a pilot customer is not chased for money. |
| Code today | Worker report path: arrival + 10 min + 2 call attempts → CANCELLED, with ₹150 credited to the worker (`booking-cancellation.service.ts:146, 196-238`). The customer fee follows the same cash late-fee flag as P2 (OFF). |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P5. Worker no-show

| Item | Detail |
|---|---|
| Default | No money penalty during the pilot. 1st time: a recorded warning. 2nd time: **7 days** off the pool (admin sets the account status). The customer is reassigned at once and given a **₹50** coupon for the next booking. |
| Rationale | Fines on a new workforce cause them to quit. Removal from the pool is the real lever. |
| Code today | The customer can report it after slot start (`booking.controller.ts:1692-1727`); the booking is reassigned or put back in the pool. No penalty exists. The worker app text that mentions a "₹99 penalty" is not real (PJ-32): tell workers there is no money penalty. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P6. Cash refund

| Item | Detail |
|---|---|
| Default | Refunds are never paid in cash by the worker or from anyone's pocket. An approved refund is sent from the company UPI within **3 working days** and recorded in Admin → Money Hub → Refunds → Cash refunds, with the UPI reference. Above **₹2,000**: a senior admin approves. |
| Rationale | One traceable path for money going out. |
| Code today | The cash refund "owed / paid" record exists. The ₹2,000 limit is `refundApprovalLimitPaise` (`pilot_config.json`). |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P7. Cash dispute

| Item | Detail |
|---|---|
| Default | Admin decides within **24 h** from the call log, the booking audit trail and photos. A wrong "cash collected" confirmation may be voided within **48 h** with a written reason, before the worker's settlement. |
| Rationale | Disputes must close fast. A void window stops old records being rewritten. |
| Code today | There is **no admin void or confirm for a single booking's cash** (PJ-10). The workaround is in `PILOT_KNOWN_ISSUES_WORKAROUNDS.md` W-03: record it on paper, stop and ask engineering for any data repair, and never write a fake settlement. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P8. Extra work

| Item | Detail |
|---|---|
| Default | The customer owes extra money only for a quote they approved in the app **before** the extra work started. Unapproved work is not owed. A dispute goes to support (P7 timings). |
| Rationale | It protects customers from surprise bills, and gives workers a clear rule. |
| Code today | Only the customer can approve a quote. An approved quote raises the total. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P9. GST (UNVERIFIED: ask the CA)

| Item | Detail |
|---|---|
| Default | Ask the CA two questions: (1) must FixKaro register for and charge GST in this pilot, and (2) on what value. Until the CA answers: if FixKaro is **not** registered, the recommended setting is `gstPercent` = **0**. If it is, charge GST on the price after the coupon. |
| Rationale | Charging 18% without a GSTIN or a CA's answer is a legal risk this page cannot settle. |
| Code today | `gstPercent` is **18** in `pilot_config.json`, added on top of the price **before** the coupon (PJ-27). |
| TDS on worker payouts | Also a CA question. **UNVERIFIED.** No default is given here. |

Founder decision: [ ] Registered (CA confirmed) → rate ___ % on ______ [ ] Not registered → set 0 Signed/date: ______

## P10. Rounding

| Item | Detail |
|---|---|
| Default | Round the customer total to the nearest **₹1**. |
| Rationale | Cash has no paise. |
| Code today | Totals keep paise (for example ₹706.82). The worker confirms the app's exact figure, because the app sends it, and physically collects the rounded rupee (₹707). A difference under ₹1 is not a mismatch on the daily sheet. |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P11. Minimum order and travel credit

| Item | Detail |
|---|---|
| Default | Minimum order **₹249**. Travel credit only on jobs above **₹299**. |
| Rationale | With 18% GST, a flat ₹49.60 travel credit and coupons, ₹199-₹299 jobs lose money (PJ-14). |
| Code today | No minimum order. Two services are priced at ₹199 (tap repair, MCB repair). Travel credit is ₹8/km × a fixed 6.2 km = **₹49.60** on every job (`worker-earnings.service.ts:15-21`). |
| How to run it | Either raise the two ₹199 services to ₹249 in the admin price list, or accept the loss as a pilot cost. Tell workers the real credit (₹49.60 per job today), not "₹8/km". |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## P12. Auto-offer window and no-show grace

| Item | Detail |
|---|---|
| Default | An offer to a worker stays open **30 min** when the slot is more than 2 h away, and **5 min** when the slot is sooner. A customer may report a worker no-show only after slot start + **30 min**. |
| Rationale | Workers miss 5-minute windows for jobs days away. Slots are 2 hours long, so a worker is not "late" at the first minute. |
| Code today | Every unaccepted offer is taken back after **5 min** (PJ-05). The customer can report a no-show from slot start (PJ-33). Until this is fixed, support applies the 30-min grace by phone (W-09). |

Founder decision: [ ] Approve [ ] Change to: ______ Signed/date: ______

## Change log

| Date | Change | By |
|---|---|---|
| 2026-12-23 | First version from `PILOT_JOURNEY_AUDIT.md` §11. All numbers are DEFAULT-PENDING-FOUNDER-APPROVAL. | docs |
