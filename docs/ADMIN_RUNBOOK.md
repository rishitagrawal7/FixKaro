# Founder/Ops Daily Runbook

Use the admin panel built from `main` and verify each high-impact change in its detail view and audit history. Do not enable modules listed as OFF in `ITEM7_ADMIN_MODULE_FLAGS.md`. Production use still requires the live provider and device checks listed in `READINESS_AUDIT.md`.

## 1. Morning check

1. Open the Operations Dashboard and review booking, worker, KYC and alert totals. In Money Hub, select the appropriate `today`, `7d`, or `30d` range and review database-backed booking value, captured payments, refunds, commissions, cash-in-hand, payout due, and payment/refund alerts.
2. Open Bookings and filter for today's work; identify unassigned and late jobs. Check worker availability before assigning.
3. Review failed-refund/payment alerts, cash-collection balances, open support/dispute queues and SOS incidents. The dashboard does not yet consolidate every W1 signal or SLA age, so check the separate queues.
4. Open Workers/KYC and review documents awaiting a decision.

## 2. Dispatch or reassign a booking

1. Open the booking and confirm its customer, address, service, schedule and current status.
2. Use the worker picker to select an eligible worker. Confirm availability and service eligibility; current tooling does not prove a ranked distance/rating/load recommendation.
3. Assign or reassign with a clear operational reason. Reopen the booking and verify the assigned worker and audit entry persisted.
4. Contact the customer/worker through approved channels. If there is a no-show, delay or unreachable customer, record the exception in the supported notes/ticket workflow; do not claim a status change that was not saved.

## 3. Review worker KYC

1. Open the pending KYC item and compare submitted documents with the worker profile.
2. Approve only when identity and required documents are legible and consistent. Otherwise reject with a specific reason and request a corrected submission.
3. Reopen the KYC item and verify the durable decision and audit entry. Activation, training and performance decisions may require separate worker-management screens.

## 4. Handle a support case or dispute

1. Open the support ticket/dispute and verify its booking, customer, worker, timeline and payment context.
2. Record investigation notes and the resolution reason. For a refund, use the payment/refund action and confirm the resulting refund row/status before resolving the case.
3. Resolve the dispute with accurate notes and compensation in paise. Verify the persisted dispute status, refund/payment state and audit entry.
4. If the case is an SOS, acknowledge it immediately, assign a responder, contact emergency services where appropriate, and record each response update. Do not wait for a routine ticket SLA. The app's SOS button sends no alert, so most emergencies arrive by phone.

## 5. Close the day

1. Review captured online payments, refunds, payout statuses and workers' cash-in-hand balances.
2. Match cash deposits/settlements to the amount due. Enter the settlement method, amount and reason; confirm the settlement and ledger entry persisted. Investigate any variance before settling the remainder.
3. A payout marked `PAID` records an administrative status; it does not itself prove a bank transfer. Confirm payment through the configured payout provider before representing funds as delivered.
4. After downloading a payout batch bank file, do not reject the whole batch: the bank may already be processing its rows. If the bank refuses a transfer, use that specific worker's **Bank refused** action and record the bank's reason. Verify that only that worker's payout is marked failed and their balance is restored; leave the other batch payouts unchanged.
5. Review the audit log for assignment, KYC, refund, payout, cash and pricing actions. Export only the needed dataset and verify the downloaded file.
6. Escalate unresolved late jobs, failed refunds, cash mismatches, open disputes and unhandled SOS incidents to the next on-call owner.

## 6. Change catalog pricing

Open the service, confirm the current price and effective change, enter a reason, then verify the new price and price-history/audit record. Recheck a customer quote before announcing the change. Coupon validation and quote totals must be confirmed from the server; do not calculate a final price manually.

---

## 7. Gwalior pilot: daily checklist

Values (cash limit, fees, radius) are in `docs/PILOT_CONFIRM_SHEET.md`. Menu names are the admin sidebar's.
Every action needs a reason. Reopen the record afterwards and check the change and its audit entry were saved.

### 08:30 Before the first job
- [ ] **Dashboard**: open alerts, failed refunds, cash over limit, payout batches pending. Note each count.
- [ ] **Live Bookings**: today's jobs. Every job in the next 2 hours has a worker. Unassigned ones are first.
- [ ] **Customer Safety & SOS** / **Worker Safety & SOS**: no SOS left open from yesterday.
- [ ] **Workers**: who is online. Call anyone rostered who is offline.

### Assign (all day, check every 30 min)
- [ ] **Booking Dispatch / Live Dispatch Board** → open an unassigned job and pick a worker. The picker shows only workers
      who are KYC-approved, not suspended, serve that pincode and do that trade.
- [ ] Not accepted in 15 min → call the worker, then reassign with a reason.
- [ ] Worker late by over 20 min → call the worker, tell the customer the new time, and note it on the booking.
- [ ] No-show (worker or customer) → use the no-show action with the reason. Do not cancel by hand.

### KYC (twice a day, ~11:00 and ~17:00)
- [ ] **KYC Approvals**: check that the Aadhaar/PAN name and photo match the person you met, and that the bank account name matches.
- [ ] Approve, or reject with a specific reason (the worker sees it, e.g. "PAN photo blurred, upload again").
- [ ] Never approve a worker you have not met or called. A worker cannot go online before approval.

### Cash settlement (evening, and whenever a worker is near the limit)
- [ ] **Cash Collection**: a worker at the cash-in-hand limit (₹5,000) cannot accept new jobs. Settle them first.
- [ ] Count the cash or check the UPI credit **before** recording it. Enter the exact amount, method and reference.
- [ ] Partial deposit → settle only what you received. Any mismatch → write it down and do not round it off.

### Payouts (on payout day)
- [ ] **Worker Payouts**: review requests (minimum ₹500). Hold any worker who has an open dispute.
- [ ] Create the batch → download the bank file → upload it to the bank. **After the file is out, never reject
      the batch:** the bank may already be paying it.
- [ ] Bank statement shows a transfer refused (wrong IFSC, closed account) → open **that worker's** payout →
      **Bank refused** → enter the bank's reason. Only that payout fails and the money returns to the worker's
      balance. Ask the worker to fix their bank details.
- [ ] Mark a payout paid only when the bank statement shows it.

### Refunds
- [ ] **Money → Refunds**: approve or reject pending refunds. Above ₹2,000 needs a senior admin's approval.
- [ ] Failed refund → **Retry Failed Refund** once. If it fails again, it becomes a ticket for a bank transfer.
- [ ] Customer cancelled after the worker set off → the ₹99 fee is kept automatically. Waive it only with a reason.

### Tickets and disputes
- [ ] **Support Inbox**: first reply within 2 hours (9 am–8 pm).
- [ ] **Disputes** (the Incidents screen does not save and is off): check booking, timeline, photos and payment before deciding. Record the resolution and
      any compensation in paise. A dispute holds that worker's payout until it is resolved.
- [ ] **Issues & Escalations**: anything over 24 hours old goes to the founder.

### SOS (immediately, any time)

> **The new app's SOS sends no alert to FixKaro.** It only offers Call 112, Call FixKaro support and Share my location, so an emergency reaches you by phone or WhatsApp. Treat that call as the SOS. The steps below also apply to alerts from older app builds, which can still appear on these screens.

1. Acknowledge in **Customer Safety & SOS** / **Worker Safety & SOS** within **2 minutes** and call the person.
2. Danger to anyone → **112** first, then the police station for the area. Stay on the phone or call back every 5 min.
3. Record each update on the SOS. Close it only when the person confirms they are safe. Tell the founder the same day.

### 20:30 Close the day
- [ ] No unassigned jobs for tomorrow morning.
- [ ] Cash Collection matches the money received. Payouts and refunds were checked against the bank.
- [ ] Fill in the day's row of the metrics sheet in `docs/PILOT_DAY1.md`.
- [ ] Hand anything open to the next on-call person by name.

---

## 8. वर्कर ऑनबोर्डिंग गाइड (एक पेज, प्रिंट करके दें)

**FixKaro पार्टनर बनें: Gwalior पायलट**

**1. ऐप और लॉगिन**
- "FixKaro Partner" ऐप इंस्टॉल करें और अपने मोबाइल नंबर पर आया OTP डालें।
- अपना नाम, फ़ोटो, काम (AC / प्लंबिंग / इलेक्ट्रिकल / अप्लायंस) और अपने पिनकोड चुनें।

**2. KYC (ज़रूरी)**
- आधार, PAN और बैंक खाते की साफ़ फ़ोटो अपलोड करें। बैंक खाता **आपके अपने नाम** का होना चाहिए।
- मंज़ूरी 1 दिन में मिलती है। रिजेक्ट होने पर ऐप में कारण दिखेगा, सही करके दोबारा अपलोड करें।
- KYC मंज़ूर होने से पहले आप **ऑनलाइन नहीं** जा सकते।

**3. काम कैसे करें**
1. "Go Online" दबाएँ। नया जॉब आने पर पूरा पता और समय देखकर Accept करें।
2. निकलते समय "On the way" दबाएँ।
3. ग्राहक के घर से **300 मीटर के अंदर** पहुँचकर "Arrived" दबाएँ (GPS चालू रखें)।
4. काम शुरू करने से पहले ग्राहक को कीमत बताएँ। अतिरिक्त काम हो तो ऐप में quote भेजें और ग्राहक की मंज़ूरी के बाद ही करें।
5. काम पूरा होने पर "Complete" करें।

**4. कैश और पैसे**
- कैश लिया हो तो ऐप में **उतनी ही राशि** दर्ज करें।
- आपके पास **₹5,000 तक** कैश रह सकता है। उससे ज़्यादा होने पर नए जॉब बंद हो जाएँगे, इसलिए ऑफ़िस में जमा करें।
- आपकी कमाई जॉब का **80%** है, साथ में यात्रा भत्ता (₹8/km)।
- ₹500 से ज़्यादा कमाई पर payout माँगें। पैसा आपके बैंक खाते में आता है।

**5. नियम**
- समय पर पहुँचें। देर हो तो ग्राहक और ऑफ़िस को फ़ोन करें।
- ग्राहक से ऐप के बाहर पैसे या जॉब न लें। ऐसा करने पर खाता बंद हो सकता है।
- साफ़ कपड़े पहनें, ID साथ रखें, घर में सम्मान से पेश आएँ।

**6. मुसीबत में**
- ऐप का SOS अपने-आप किसी को अलर्ट **नहीं** करता। खतरे में सीधे **112** पर कॉल करें। SOS दबाने पर तीन बटन आते हैं: **112 पर कॉल करें**, **FixKaro सपोर्ट को कॉल करें**, **मेरी लोकेशन भेजें (WhatsApp / SMS)**। कॉल और संदेश आपको खुद करना / भेजना होता है।
- **Hinglish:** App ka SOS khud kisi ko alert **nahi** karta. Khatre mein seedha **112** par call karo. SOS dabane par 3 button aate hain: **Call 112**, **Call FixKaro support**, **Share my location (WhatsApp / SMS)**. Call aur message khud karna / bhejna padta hai.
- ऑफ़िस हेल्पलाइन: ______________ (सुबह 8 से रात 9 बजे)

## First admin on a new database

On the server, in the backend folder, after the build (needs the server environment):

```
npm run admin:first
```

It asks for the mobile number, name and a password (12+ characters), shows an authenticator key once, and saves only after the 6-digit code is right. It refuses if an admin can already sign in; `npm run admin:first -- --add-another` adds one more founder on purpose. There is no web or API way to do this. Lost phone: `npm run admin:reset-2fa` (inside the server container: `node ops/scripts/reset-admin-2fa.js <phone>`).
