# FixKaro Support & Escalation SOP

> **Related SOPs (do not duplicate):** [`docs/ops/COMPLAINT_SOP.md`](../ops/COMPLAINT_SOP.md), [`docs/ops/CASH_SOP.md`](../ops/CASH_SOP.md), [`docs/ops/WHATSAPP_TEMPLATES_HI.md`](../ops/WHATSAPP_TEMPLATES_HI.md), [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md) §4–§5 & §7.
>
> **Pilot money and time rules** (fees, no-shows, refunds, disputes, grace periods) come from [`PILOT_POLICIES.md`](PILOT_POLICIES.md) only: quote the policy ID (P1-P12), not a number from memory. For known app gaps and their day-1 manual steps, see [`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`](PILOT_KNOWN_ISSUES_WORKAROUNDS.md).

---

## 1. Complaint Intake (Phone & WhatsApp)
- **App tickets** automatically enter Admin **Support Inbox** and hold the worker's payout while open (`COMPLAINT_SOP.md:5`).
- **Phone / WhatsApp / in-person complaints** (`PILOT_DAY1.md:14` `[[FILL: ops number]]`, `[[FILL: helpline hours]]`):
  1. Immediately log in Admin **Support Inbox → Log phone/WhatsApp complaint** (phone icon) with reporter, booking reference, and notes (`COMPLAINT_SOP.md:6`).
  2. **Important:** Phone/WhatsApp-logged tickets do **not** automatically hold payouts (`COMPLAINT_SOP.md:6`). If money/damage is involved, manually place a **payout hold** on the worker in Admin **Workers** (`COMPLAINT_SOP.md:6,18`).
  3. Never use the Admin **Incidents** screen — it does not save and is switched off (`ADMIN_RUNBOOK.md:91`, `COMPLAINT_SOP.md:18`).

---

## 2. Severity Levels & Response Times (from `COMPLAINT_SOP.md:8-13`)
| Level | Examples | First Reply | Target Resolution | Owner |
|---|---|---|---|---|
| **P0 Safety** | Assault, theft, injury, harassment, SOS | **2 min** call (`ADMIN_RUNBOOK.md:96`) | Same day; trigger `PILOT_DAY1.md` §3 STOP | Founder + Ops |
| **P1 Money** | Double charge, extra cash taken, missing refund, property damage | **30 min** | **24 hours** | Ops Lead |
| **P2 Quality** | Failed work, worker late >20m, rude behaviour, incomplete job | **2 hours** (9 am–8 pm) | **48 hours** | Ops |
| **P3 Other** | App bug, general question | Same day | **3 days** | Ops |

---

## 3. Refund & Cash Dispute Steps
- **Pilot payment mode:** The pilot is **cash on service only**; online payments / YouPI (`payment_youpi_enabled = false`, `backend/src/controllers/admin.controller.ts:3361`) and online Razorpay refunds are **not enabled in the pilot (pilot mein uplabdh nahi)**.
- **Cash disputes / cash refunds:**
  - Review booking timeline, chat, photos, and cash collection record in Admin (`COMPLAINT_SOP.md:17`).
  - Never pay a refund in cash from your pocket (`COMPLAINT_SOP.md:23`).
  - Go to Admin **Money Hub → Refunds → Cash refunds** → record amount owed → transfer from **company UPI** (`[[FILL: company UPI ID]]`, `PILOT_DAY1.md:16`) → **Mark paid** with date and UPI reference (`COMPLAINT_SOP.md:19`).
  - Refunds above **₹2,000** require a senior admin's approval (`pilot_config.json:52`, `COMPLAINT_SOP.md:19`).
  - Cancellation and no-show money: follow [`PILOT_POLICIES.md`](PILOT_POLICIES.md) **P2-P5**. Today a cash customer pays **₹0** on cancel (the ₹99 `cancellationFeePaise` is added to a cash customer's next booking only if `late_fee_cash_enabled` is ON, which is OFF by default). Worker trip and visit credits under P2/P3 are paid manually (W-07 and W-08 in the workarounds page).
  - Cash disputes: decide within the **P7** window. There is no admin "void cash" button yet: use workaround **W-03**, and never write a fake settlement.
  - Refund payout time: **P6**.
- **30-day rework warranty:** If the same issue recurs within 30 days, offer a free labor redo before refunding (`PRICE_CARD_AND_FAQ.md:34`, `COMPLAINT_SOP.md:19`).

---

## 4. Escalation Rules
- **Immediate (2 min):** Any P0 safety/SOS → call person, call **112** and nearest police station (`PILOT_DAY1.md:18` `[[FILL: station]]`) if danger exists, notify Founder immediately (`ADMIN_RUNBOOK.md:96-98`).
- **SOS se alert nahi aata:** app ka SOS button kisi ko alert nahi karta; wo sirf **Call 112**, **Call FixKaro support**, **Share my location (WhatsApp / SMS)** deta hai. Emergency phone / WhatsApp se hi pata chalegi, isliye support number chalu rakho. Purana app build ab bhi Admin Safety/SOS screen par alert bana sakta hai.
- **हिंदी:** ऐप का SOS किसी को अलर्ट नहीं करता। ग्राहक या वर्कर का फ़ोन आए तो पहले पूछें: क्या आप सुरक्षित हैं? खतरा हो तो **112** पर कॉल करने को कहें।
- **24-hour SLA breach:** Any ticket/dispute open >24 hours escalates to the Founder (`ADMIN_RUNBOOK.md:93`).
- **Stop-pilot triggers (`PILOT_DAY1.md:60-68`):** Any safety incident, >₹500 unexplained cash mismatch, double-charge, or leaked data/key → switch off bookings / enable maintenance mode immediately and escalate to Founder.

---

## 5. Daily CSV Reconciliation (20:30 IST)
1. Export/review daily bookings, payments, refunds, and payouts from Admin (`ADMIN_RUNBOOK.md:38`, `PILOT_DAY1.md:52`). **Do not use Money Hub's "cash collected / commission / margin" figures**, which read ₹0 for cash bookings (PJ-13). Use the Admin **Cash Collection** screen and the hand-filled table in [`DAY1_FOUNDER_SHEET.md`](DAY1_FOUNDER_SHEET.md) (workaround W-05).
2. Verify **Cash SOP (`CASH_SOP.md:10-19`)**:
   - Completed cash jobs today = recorded cash collections.
   - Recorded cash settlements = physical cash in box + company UPI credits verified in bank statement.
   - Wrong settlement entry? **Void** with reason and re-enter; never balance with a fake entry (`CASH_SOP.md:15`).
   - Do **not** run a payout for any worker whose cash does not reconcile (`CASH_SOP.md:19`).
3. Fill the day's row in [`docs/PILOT_DAY1.md`](../PILOT_DAY1.md) §5.

---

## 6. Stolen / Locked Account Handling (Admin Session Revoke)
If a customer, worker, or staff member reports a lost/stolen phone or suspected unauthorized access:
1. **Verify identity** via registered phone/alternate details before taking action.
2. **Revoke active sessions:**
   - **Staff account:** Super Admin calls `POST /api/v1/admin/staff/:id/force-logout` (`backend/src/routes/admin.routes.ts:546`, `staff-access.controller.ts:721-765`), setting `adminSession.isActive = false` and auditing `STAFF_FORCE_LOGOUT`. *(Governance endpoint `DELETE /admin/governance/sessions/:id` at `governance.controller.ts:235-254` is memory-backed.)*
   - **Customer / Worker account:** Guide user (once SIM is recovered) to **revoke other sessions** in-app (`POST /api/v1/customer/sessions/revoke-others` at `customer-profile.routes.ts:41` or worker equivalent at `worker.routes.ts:260`), or temporarily **suspend** the worker in Admin Workers if the SIM is not yet blocked.
3. **Check open jobs & payouts:** Place a **payout hold** if the worker's phone was stolen with cash/payouts pending.
4. **Log an audit note** on the ticket/profile.

---

## 7. What to Say to Users (Scripts)
- Use the pre-written Hindi WhatsApp templates in [`docs/ops/WHATSAPP_TEMPLATES_HI.md`](../ops/WHATSAPP_TEMPLATES_HI.md) (Templates `7` for complaint receipt and `7b` for resolution).
- **First call rule (`COMPLAINT_SOP.md:16`):** Listen, record booking number/photos, apologize for the inconvenience, and state the exact callback time (`[[FILL: e.g. 30 min / 2 hours]]`). **Do not argue or promise a specific refund amount on the first call.**
- **Privacy rule (`COMPLAINT_SOP.md:23`, `WHATSAPP_TEMPLATES_HI.md:3`):** Never share customer/worker phone numbers or full addresses across parties, and never write OTPs or bank/card details in WhatsApp.
