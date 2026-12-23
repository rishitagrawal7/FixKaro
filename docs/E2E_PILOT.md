# Pilot end-to-end run

Local test database, 360px, customer and worker apps in Hindi (the admin console is English only). The database was checked after every write.

## A. Cash

| Step | UI result | DB result | Pass |
|---|---|---|---|
| customer sign_in | ok | session stored=true, server sessions 163->164 | yes |
| customer browse | ok | search finds AC Foam-Jet; English strings=0 | yes |
| customer book_cod | ok | FXK-2026-467503 CONFIRMED payments=0 total ₹706.82 shown=true | yes |
| admin sees booking | listed | {"status":"CONFIRMED","workerId":null,"assignedWorker":null} | yes |
| admin assigns Ramesh Sharma | ASSIGNED Reassign | {"status":"ASSIGNED","workerId":"0bd42d28-ac71-4fc5-95a3-ef379da46b4e","assignedWorker":{"fullName":"Ramesh Sh | yes |
| worker accept | admin-assigned job opens as accepted; next: निकलें (रास्ते में) | ASSIGNED | yes |
| worker travel | निकलें (रास्ते में) | ASSIGNED->WORKER_EN_ROUTE | yes |
| worker arrive 2.2 km away (radius) | आप काम के पते से 2224 मीटर दूर हैं। पास जाकर फिर कोशिश करें। | arrivals 0->0, status WORKER_EN_ROUTE | yes |
| worker arrive | पते पर पहुँच गए | WORKER_EN_ROUTE->WORKER_EN_ROUTE arrival distance=0m flagged=false | yes |
| worker start | जांचें और शुरू करें | WORKER_EN_ROUTE->WORK_IN_PROGRESS | yes |
| worker complete | काम पूरा करें (1 फ़ोटो) | WORK_IN_PROGRESS->COMPLETED proofs=1 | yes |
| worker cash | नकद मिला > नकद मिलने की पुष्टि करें | COMPLETED->COMPLETED cash={"status":"CONFIRMED","amountPaise":70682} | yes |
| customer rates | रेटिंग और रिव्यू भेजें | {"score":5} | yes |
| worker earning = formula | subtotal ₹599, commission 20%, travel 800p/km | expected 52880p, ledger 52880p (1 entry) | yes |
| admin settles cash | Total Cash In Hand ₹5440.92 Total Collected ₹6147.74 Total Settled ₹706.82 At-Risk Workers (> Limit) 1; balanc | in hand 614774->544092, settlements 0->1, last {"amountPaise":70682,"method":"CASH_DEPOSIT"} | yes |
| worker sees earning | कमाई tab: आज की शुद्ध कमाई ₹529, कमाया ₹529 | ledger ₹528.80 (shown rounded) | yes |

## B. UPI sandbox

| Step | UI result | DB result | Pass |
|---|---|---|---|
| customer sign_in | ok | session stored=true, server sessions 168->169 | yes |
| customer browse | ok | search finds AC Foam-Jet; English strings=0 | yes |
| customer book_upi_sandbox | ok | FXK-2026-310675 booking=PENDING_PAYMENT payment={"id":"66554883-b336-41de-a477-8fd926ada73e","status":"CREATED | yes |
| forged webhook refused | 401 {"success":false,"error":{"code":"INVALID_SIGNATURE","message":"Webhook signature is invalid or too old.", | payment CREATED, booking PENDING_PAYMENT, events 1 | yes |
| wrong amount not accepted | 200 {"success":true,"data":{"outcome":"AMOUNT_MISMATCH"}} | payment CREATED, booking PENDING_PAYMENT, events 1 | yes |
| valid webhook -> PAID | 200 {"success":true,"data":{"outcome":"CAPTURED"}} | payment CAPTURED, booking CONFIRMED, events 3 | yes |
| duplicate webhook no effect | 200 {"success":true,"data":{"outcome":"ALREADY_CAPTURED"}} | payment CAPTURED, booking CONFIRMED, events 4 | yes |
| admin sees booking | listed | {"status":"CONFIRMED","workerId":null,"assignedWorker":null} | yes |
| admin assigns Ramesh Sharma | ASSIGNED Reassign | {"status":"ASSIGNED","workerId":"0bd42d28-ac71-4fc5-95a3-ef379da46b4e","assignedWorker":{"fullName":"Ramesh Sh | yes |
| worker accept | admin-assigned job opens as accepted; next action निकलें (रास्ते में) | ASSIGNED | yes |
| worker travel | निकलें (रास्ते में) | ASSIGNED->WORKER_EN_ROUTE | yes |
| worker arrive 2.2 km away (radius) | आप काम के पते से 2224 मीटर दूर हैं। पास जाकर फिर कोशिश करें। | arrivals 0->0, status WORKER_EN_ROUTE | yes |
| worker arrive | पते पर पहुँच गए | WORKER_EN_ROUTE->WORKER_EN_ROUTE arrival distance=0m flagged=false | yes |
| worker start | जांचें और शुरू करें | WORKER_EN_ROUTE->WORK_IN_PROGRESS | yes |
| worker complete | काम पूरा करें (1 फ़ोटो) | WORK_IN_PROGRESS->COMPLETED proofs=1 | yes |
| customer rates | रेटिंग और रिव्यू भेजें | {"score":5} | yes |
| no cash due on paid job | app told PAID_ONLINE, due 0; direct cash confirm -> 400 ALREADY_PAID_ONLINE | cash rows 0 | yes |
| worker earning = formula | 20% commission | expected 52880, ledger 52880; customer paid 70683 | yes |

## C. Failures

| Step | UI result | DB result | Pass |
|---|---|---|---|
| cancel before assignment (cash, free) | fee notice shown before confirming | CANCELLED, refunded 0, payment none | yes |
| cancel before assignment (paid, full refund) | fee notice shown before confirming | CANCELLED, refunded 70682, payment REFUNDED | yes |
| cancel after assignment (paid, full refund) | fee notice shown before confirming | CANCELLED, refunded 70682, payment REFUNDED | yes |
| cancel while worker en route (paid, Rs 99 fee) | fee notice shown before confirming | CANCELLED, refunded 60782, payment CAPTURED | yes |
| worker declines assigned job | छोड़ना पक्का करें | ASSIGNED->ASSIGNING_WORKER, worker released | yes |
| worker no-show reported (assigned) | प्रोफेशनल के न आने की शिकायत करें | ASSIGNED->ASSIGNED, worker replaced | yes |
| worker no-show reported (en route) | प्रोफेशनल के न आने की शिकायत करें | WORKER_EN_ROUTE->ASSIGNING_WORKER, worker released | yes |
| admin requests refund of Rs 200 | Money Hub > Refunds | [["PENDING_APPROVAL",20000]] | yes |
| same admin cannot approve | (message not read) | PENDING_APPROVAL | yes |
| second admin approves, money sent | Maker-Checker: Approve | refund PROCESSED 20000p gateway yes, ledger debit 20000 | yes |
| customer raises support ticket | सपोर्ट टिकट भेजें | {"id":"cmxiljfnh0001pt5cbx2wrghj","status":"OPEN","subject":"E2E रसीद 84948"} | yes |
| admin sees the ticket | in Support Inbox | {"id":"cmxiljfnh0001pt5cbx2wrghj","status":"OPEN","subject":"E2E रसीद 84948"} | yes |
| no worker available | customer sees प्रोफ़ेशनल की तलाश; admin Dispatch Board + Live Bookings list it (board fixed) | ASSIGNING_WORKER, worker null | yes |

## D. Worker onboarding

| Step | UI result | DB result | Pass |
|---|---|---|---|
| worker signs up by phone OTP | OTP verified | {"role":"WORKER","profile":false} | yes |
| worker fills the sign-up form | रजिस्ट्रेशन पूरा करें | {"id":"d2c4b941-8eee-4a93-b1b0-44599cd88377","fullName":"आशा टेस्ट","city":"Gwalior","pincode":"474001","gende | yes |
| cannot go online before approval | KYC की जाँच बाकी है… | worker PENDING, stays offline; the server refuses (KYC_PENDING) | yes |
| KYC document uploaded | जाँच के लिए भेजें | [["VOTER_ID","PENDING",true]] {"verificationStatus":"PENDING","isOnline":false} | yes |
| admin rejects KYC | Reject | document REJECTED "Photo is blurred", worker PENDING | yes |
| worker sees the rejection reason | अस्वीकार का कारण: Photo is blurred | {"verificationStatus":"PENDING","isOnline":false} | yes |
| KYC resubmitted | दस्तावेज़ दोबारा भेजें | [["VOTER_ID","PENDING",true],["VOTER_ID","REJECTED",true]] {"verificationStatus":"PENDING","isOnline":false} | yes |
| admin approves KYC | Approve | document APPROVED, worker PENDING | yes |
| admin verifies the worker | Approve (VERIFIED) | worker VERIFIED | yes |
| approved worker goes online | ऑनलाइन switch | {"isOnline":true,"verificationStatus":"VERIFIED"} | yes |
| sees only own skill and area | plumbing FXK-2026-436948 shown=true; AC FXK-2026-117574 shown=false | 1 jobs offered, trades plumbing, cities Gwalior | yes |
| worker accepts an offered job | काम स्वीकार करें | {"status":"ASSIGNED","workerId":"d2c4b941-8eee-4a93-b1b0-44599cd88377"} | yes |

## E. Payout and safety

> **Old result (before PR #67):** the SOS rows below no longer apply. The app now sends no SOS alert.

| Step | UI result | DB result | Pass |
|---|---|---|---|
| worker adds payout destination | UPI | [{"id":"43e22cb6-91a9-41fe-836a-e08d63f3fd13","type":"UPI","maskedDetails":"te***@upi"}] | yes |
| worker requests payout of Rs 600 | भुगतान की मांग पक्की करें | {"id":"b9d36946-7e2d-4857-ab8f-354905c93401","status":"REQUESTED","amountPaise":60000,"providerReference":null | yes |
| admin creates payout batch | Create Batch | PAY-BATCH-1796972866701 PENDING_APPROVAL 60000p [{"workerName":"Ramesh Sharma","amountPaise":60000}]; request  | yes |
| maker cannot approve own batch | Approve Batch | PENDING_APPROVAL | yes |
| second admin approves batch | Approve Batch | APPROVED | yes |
| bank CSV downloads | bank-transfer-PAY-BATCH-1796972866701.csv | ﻿WorkerID,WorkerName,AccountNumber,IFSC,AmountRs,PaymentMode / 0bd42d28-ac71-4fc5-95a3-ef379da46b4e,Ramesh Sha | yes |
| admin marks batch paid | E2EUTR1796972910011 | batch DISBURSED, worker payout {"status":"PAID","providerReference":"E2EUTR1796972910011"} | yes |
| worker sees payout status | ₹600 स्थिति: PAID 2026-12-11 | PAID | yes |
| worker reports field issue | फ़ील्ड समस्या की रिपोर्ट भेजें | [["Field issue: Customer Unavailable at Address (FXK-2026-991018)","OPEN","HIGH"]] | yes |
| worker sends SOS | इमरजेंसी SOS भेजें | [["EMERGENCY SOS: Worker Alert [Emergency trigger from Worker App]","OPEN","URGENT"]] | yes |
| field issue reaches admin | Issues & Escalations lists FXK-2026-991018 | Field issue: Customer Unavailable at Address (FXK-2026-991018) | yes |
| SOS reaches admin | Dashboard alert: EMERGENCY SOS: Worker Alert [Emergency trigger from Worker App] EMERGENCY SOS TR | OPEN | yes |

## F. After the QA review

| Step | UI result | DB result | Pass |
|---|---|---|---|
| worker sees payouts paused | भुगतान रुका है: "Field issue: Customer Unavailable at Address (FXK-2026-991018)" की जाँच चल रही है। हल होते ही | 1 open field issue(s) | yes |
| paused payout is refused | PAYOUT_ON_HOLD | payouts 1->1 | yes |
| refund retry | Money Hub > Refunds > Retry | refunds [["PROCESSED",20000]], ledger debits 1 | yes |
| refund cannot be retried twice | Retry button gone | direct retry -> 409 NOT_FAILED; refunds 1 | yes |
| admin sees the pause, resolves | PAYOUTS PAUSED badge (screenshot), Resolve | open HIGH tickets 1->0 | yes |
| payouts resume by themselves | banner gone | {"eligible":true} | yes |
| payout batch reject | Reject Batch > Reject | batch REJECTED, payout PROCESSING->REQUESTED, reference null | yes |
| worker sees request waiting again | ₹550 स्थिति: मांग भेजी गई 2026-12-11 | REQUESTED | yes |
| bank-refused payout fails alone | Bank refused > Return money | batch DISBURSED, payout PAID->FAILED "Account closed", balance 63426->118426 | yes |
| worker sees it failed and returned | ₹550 स्थिति: विफल, रकम आपके बैलेंस में वापस: Account closed 2026-12-11 | FAILED | yes |
| unverified worker cannot go online | KYC की जाँच बाकी है। दस्तावेज़ मंज़ूर होते ही आप ऑनलाइन हो सकेंगे। | {"isOnline":false,"verificationStatus":"PENDING"} | yes |
| approved worker goes online | switch | {"isOnline":true,"verificationStatus":"VERIFIED"} | yes |
| no-show before the slot | button not offered | direct call -> 400 TOO_EARLY_FOR_NO_SHOW; ASSIGNED, worker kept | yes |
| no-show after the worker checked in | button not offered (checked in) | arrive 200; direct call -> WORKER_HAS_ARRIVED; WORKER_EN_ROUTE, worker kept, reports 0 | yes |
| real no-show still works | प्रोफेशनल के न आने की शिकायत करें | WORKER_EN_ROUTE->ASSIGNED, worker replaced | yes |
