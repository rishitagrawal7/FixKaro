# YouPI-PG — pilot-readiness assessment for FixKaro (read-only)

> **Decision (2026-12-10, Rishit):** approved. YouPI-PG is **out of the pilot**. Pilot payments are **cash on service + Razorpay**. No checklist work is planned.
>
> **Update (2026-12-14, Rishit):** a capped, opt-in controlled pilot is now being built; see `YOUPI_PILOT_RUNBOOK.md`. The risks and the checklist below still apply.
>
> **RBI paragraph numbers in this document are UNVERIFIED.** The RBI site could not be read automatically; confirm every paragraph reference against the official Master Direction PDF before relying on it.

Date: 2026-12-10. Code read at commit `405327c` (shallow clone, outside `C:\FixKaro`). Nothing in FixKaro was changed. No YouPI code was installed or run, and no transaction was made.

How to read this report:
- File references are paths inside the YouPI repo, written as `file:line`.
- **[V]** = verified in code or an official source. **[A]** = assumption. **[U]** = unknown or not verified. **[E]** = estimate.

---

## 0. What YouPI actually is (verified)

- **How payment is detected [V].** The customer pays the merchant's own UPI VPA or QR. "Observers" then read the merchant's bank notifications:
  - an Android app reading SMS (`apps/android-observer-app`, `apps/sms-observer`)
  - a Gmail poller using the Gmail API with OAuth (`apps/gmail-observer/src/gmail-poller.js:383-392`)
  - a browser automator (`apps/gmail-observer/src/browser-automator.js`).

  No bank API, PSP or NPCI integration was found.
- **States [V].** `packages/common/src/state-transitions.js:40-95`:
  - `ACTIVE/PROCESSING → OBSERVED_SUCCESS | MANUAL_REVIEW | FAILED | EXPIRED`
  - `OBSERVED_SUCCESS → RECONCILED | MANUAL_REVIEW`
  - `MANUAL_REVIEW → RECONCILED`
  - `FAILED/EXPIRED` are immutable.
- **Settlement [V].** `RECONCILED` is written only by an admin uploading a bank-statement CSV (`apps/payment-api/src/routes/statement.routes.js:10-57`, `packages/core/src/statement-reconciliation.js:39-116`). It needs the same account, the same paise amount and the same 12-digit UTR inside a posting window of the observation day plus 2 days. The code itself says "OBSERVED_SUCCESS is not bank settlement" (`state-transitions.js:63`).
- **Manual UPI flow [V].**
  - The customer types a UTR (`checkout.routes.js:1040-1075`, regex `^[A-Za-z0-9-]{6,35}$`). The session goes to `MANUAL_REVIEW`, and an admin must verify it against the bank.
  - Automatic observations are ignored for these sessions (`attribution-engine.js:381-397`).
- **Stack [V].**
  - Node ≥24 with plain-JS HTTP routes, and SQLite through `better-sqlite3` (`package.json` `allowScripts`).
  - The Level-2 grace timers live in memory (`attribution-engine.js:39`), and so does the Gmail processed-ID set (`gmail-poller.js:~281`).
- **Licence and health [V].**
  - `package.json` says `"license": "Commercial"` and there is no LICENSE file, so no open-source licence is granted.
  - The README says "Research Project — Experimental Use Only … not certified, bank-approved, NPCI-approved, audited, or production-ready" (`README.md:21-23, 224`).
  - Git history runs 2026-09-19 to 2026-11-01, about 6 weeks. Two authors made about 66% of the commits (rishabh 114, ArunGupta1526 96).
  - Open issues and PRs: **[U]**, because the GitHub API was rate-limited.
- **Tests [U].** Its tests were not run: they need `npm install`, network access and a native `better-sqlite3` build. The README shows its own "31/31 PASS" claim (`README.md:311`), which is unverified.

---

## 1. Concurrency: FIFO queue and matching key

- **One payment at a time per account [V].** Each receiving account allows **one** `ACTIVE/PROCESSING` session at a time (`packages/db/src/repositories/payment-session.repository.js:84-128`, `acquireSlotAtomic`). A session gets a 5-minute window (`durationMs = 300000`), and every other customer is `QUEUED` with a `queue_position` (`:177-194`). That is the "FIFO queue".
  - Effect: one account handles at most about 12 concurrent checkouts an hour if each customer uses their window. At an evening peak, customer 3 waits up to about 10 minutes before the QR is even live **[E]**.
- **Matching key [V].** `attribution-engine.js:399-453` matches on all of:
  - the receiving account
  - an exact `amount_paise`
  - a session status of `ACTIVE/PROCESSING`
  - an observation time no earlier than slot start minus 5 minutes (a clock-skew allowance).

  The UTR is used only to reject reuse (`:455-486`). **Payer VPA or name is not part of the match.** No unique-paise generator was found (searches for "unique amount", "paise suffix" and "jitter" returned nothing), so the merchant must make amounts unique itself.
- **Same amount within seconds [V].** Only one session is live per account, so the second customer is still queued. If two live sessions share an amount (for example through a `targetSessionId` path), the payment is held as `MULTIPLE_LIVE_AMOUNT_MATCHES` for manual review (`:404-428`). A recently expired session with the same amount is held as `LIVE_AND_RECENT_SAME_AMOUNT` (`:439-500`).
- **Amount off by a few paise [V].** There is no match: the code requires an exact paise amount (`:436`, `verification-pipeline.js:743`). The money arrives but the session expires, and someone must handle it manually.
- **Late payment [V].** The observation becomes `LATE_UNMATCHED`, a support ticket "[LATE PAYMENT DETECTED]" is created, and the event `PAYMENT.LATE_DETECTED` fires (`:219-269`). The session stays `EXPIRED/FAILED`, so the money needs a manual reconciliation or refund.
- **Early payment [V].** It is accepted only within 5 minutes before the slot start (`:449-453`).
- **Partial payment [V].** The amount doesn't match, so no success is recorded. Refunding it is manual.
- **Paying twice [V].**
  - The second credit has a different UTR and the session is already closed, so it is `LATE`/unmatched or a `DUPLICATE_PAYMENT_UTR_CONFLICT` audit (`:893-914`).
  - There is no automatic refund **[V: no refund API, since the money sits in the merchant's bank account]**.
- **Unrelated credit [V].** This is the biggest risk. Any unrelated credit of the same amount to that account during the window (a friend's transfer, another business's payment) is attributed to the session, because nothing ties the payer to the session.

## 2. Tying a session to one FixKaro booking

- **Creating a session [V].** `POST /api/v1/payments` takes `orderId` and `amount` from the **merchant server** and requires `X-Merchant-Key` (`apps/payment-api/src/routes/payments.routes.js:43-97`). Reusing an `orderId` with a different amount is refused (`:183-187`). So the booking ID and amount can't be changed from the customer's browser, provided FixKaro's backend creates the session from its own server-side `totalPaise`.
- **Webhooks [V].** They are signed with HMAC-SHA256 and carry a timestamped V2 signature (`packages/core/src/webhook-engine.js:221-222`). The merchant must verify V2 and reject old timestamps.
- **Reading a session [V].** `isPaymentOwner` (`auth-guard.js:~95-110`) requires the admin token, the observer token or the merchant key before showing private fields.

## 3. Spoofing, duplicates and delays

| Check | Present? | Evidence |
|---|---|---|
| SMS sender allowlist | **No.** Any sender containing letters (for example "HDFCBK", "XY-ANYBNK") passes; purely numeric senders are rejected | `verification-pipeline.js:324-376` |
| Email sender | Only the **text** of the From domain is checked against a list. **No DKIM/SPF/DMARC check** anywhere (a search for dkim, spf, dmarc and authentication-results returned 0 hits) | `verification-pipeline.js:377-444` |
| Fail-open default | If an email has no `from`, the sender defaults to `'alerts@retail.bank.in'`, a trusted domain | `apps/gmail-observer/src/gmail-poller.js:285` |
| Test sender in all environments | `'gmail-browser-automator'`, `'TEST'` and `*.youpi.local` are accepted with no environment check | `verification-pipeline.js:417`, `gmail-observer/src/parser.js:46` |
| Non-bank domain trusted | `paytm.com` is in the bank list | `verification-pipeline.js:400` |
| Android SMS ingest | HMAC plus a timestamp drift window (good) | `pollers.routes.js:440-460` |
| Generic ingest `/api/v1/pollers/events` | Accepts either the shared observer bearer token **or** just an `X-Device-Id` header (UUID) with **no signature** | `auth-guard.js:30, 57-60`; `pollers.routes.js:129-146` |
| UTR reuse | Rejected across live sessions, with a DB unique index | `attribution-engine.js:455-510, 299` |
| Duplicate notification | Fingerprint dedupe per channel family | `attribution-engine.js:150-185` |
| Spam folder | Gmail API `messages.list` excludes spam and trash by default **[V: Google API default; YouPI does not set `includeSpamTrash`]** | `gmail-poller.js:392` |

- **Fake success, verdict [V+A].**
  - A forged email from a bank domain is blocked mainly by **Gmail's own DMARC enforcement** (banks usually publish `p=reject` **[A]**), not by YouPI.
  - A forged alphanumeric SMS sent to the observer phone (for example through an international SMS route) would pass stage 2 **[V]**, and its text only needs "credited", the amount and a reference.
  - Anyone holding the observer token, or a device UUID, can post a success directly **[V]**.
- **Delayed notifications [V].** They become late or unmatched (manual work). A **missed** notification lets the session expire while the customer has paid: manual work and an angry customer.

## 4. Is OBSERVED_SUCCESS safe for confirming a booking and dispatching a worker?

**No [V].** The code itself treats it as "not bank settlement" (`state-transitions.js:63, 76-79`). It means "a notification that looks right arrived". For it to be safe to dispatch on, all of the following would have to be true, and today none is guaranteed:
1. The notification source is cryptographically authentic (DKIM-verified email, or a bank-signed API callback).
2. Payer binding: the amount is unique per session **and** the payer VPA or UTR matches the customer.
3. Ingest is authenticated per device with signatures on every route.
4. Settlement is confirmed against an authoritative source (bank API or statement) before money-relevant actions.

The only safe dispatch trigger is `RECONCILED`, or a human checking the bank app for the exact UTR.

## 5. How RECONCILED works

- **Today [V].** An admin uploads a statement CSV, and the code matches account + paise + UTR inside the window (`statement-reconciliation.js:39-116`). It is manual and arrives a day or more late.
- **Making it reliable needs an authoritative feed [U: none present]:**
  - a bank's current-account API or webhook (many banks offer virtual-account or UPI-collect APIs to business accounts)
  - an Account Aggregator (RBI NBFC-AA) data fetch, though that is consent-based and not real-time **[A]**
  - a daily e-statement through SFTP.

  Inside YouPI, a CSV uploaded by a person can also be edited before upload (an insider risk).

## 6. Failure modes

| Event | State left behind | Who notices |
|---|---|---|
| Observer phone offline or SMS permission revoked | New payments are refused ("UPI observers are offline…") (`payments.routes.js:275`); health reasons appear (`checkout.routes.js:335-390`). This fails closed, which is good **[V]** | Heartbeat-based health shown in the UI **[V]**. No external alerting (pager, email) was found **[U]** |
| Gmail token expired | The Gmail observer is offline, and only SMS is used | Same as above |
| Payment made while the observer is down | The session expires and the money arrives unmatched (manual) | Only through statement import or the customer complaining |
| Backend restart mid-payment | In-memory grace timers and the Gmail processed-ID set are lost (`attribution-engine.js:39`). Recovery behaviour **[U]** | No one, unless a test covers it |
| Clock drift | ±5-minute allowance (`attribution-engine.js:449-451`). The device HMAC timestamp window rejects drift | Rejections are logged |
| SQLite single node | No high availability. A disk loss loses state | **[V: better-sqlite3]** |

## 7. Retry, paying twice and refunds

- A retry creates a new session (queued). The second payment is unmatched or late, and duplicate UTRs are flagged **[V]**.
- **Refunds, overpayments and underpayments are all manual bank transfers [V: there is no refund API; the money sits in the merchant's account].**
  - FixKaro's current automatic "refund to source" (Razorpay) would not exist.
  - Every refund becomes an NEFT/IMPS/UPI payout by a person, which needs the customer's account or VPA details and creates an audit and data-protection burden.

## 8. Security and privacy

- **Gmail refresh token exposed [V].** `GET /api/v1/admin/gmail/credentials` returns the token in plain text (`admin.routes.js:1685-1710`), and the shared **observer** token can call it (`auth-guard.js:7, 23`). A token stolen from an observer device therefore gives read access to the whole merchant mailbox. The token is stored in `merchant.branding.gmailConfig` JSON in SQLite, with no encryption found.
- **Device signing key stored raw [V].** It sits in plain form in a column named `signing_key_hash` (`pollers.routes.js:375-383`).
- **Shared static credentials [V].** `ADMIN_API_TOKEN` and `OBSERVER_API_TOKEN` are single shared bearer tokens (`auth-guard.js:36-60`). There are no per-user admin accounts or RBAC.
- **Data held [V/U].** Raw SMS and email text and sender details are stored as observations. Retention or purge rules: **[U]**.
- **Dependencies [V].** `npm audit --package-lock-only --omit=dev` shows 1 high advisory (`ws`, GHSA-37g9-w4hg-h9qr, a DoS).
- **Maintenance [V].** About 6 weeks of history and a bus factor of about 2. Open security issues **[U]**.

## 9. Fitting it into FixKaro (Fastify + Prisma + Postgres)

Current FixKaro flow: create-order and verify in `backend/src/controllers/payment.controller.ts`, plus the Razorpay webhook. That flow reuses an active order, refuses `ALREADY_PAID`, retires stale orders and refunds to source.

What would change:
1. **New gateway provider "youpi"** behind `getPaymentGateway()`:
   - `createOrder` calls YouPI `POST /api/v1/payments` with the server's `duePaise` and `orderId = booking id`.
   - `gatewayOrderId` holds the YouPI session ID.
2. **States:** OBSERVED maps to `AUTHORIZED` (the booking stays `PENDING_PAYMENT`, with no dispatch), and RECONCILED maps to `CAPTURED`, which runs the existing confirm-and-dispatch logic.
   - A separate "observed, not settled" display may need a new field, and that would be a **schema change that needs your approval**.
3. **Webhook route:** a new `/api/v1/payments/youpi/webhook` that verifies `X-Gateway-Signature-V2`, rejects old timestamps, and reuses the idempotency records.
4. **Refunds:** the current automatic refund path cannot work. It needs a new "manual refund pending" workflow, an admin payout with proof (UTR), and an audit log.
5. **Admin monitoring:** observer health, the queue length, unmatched or late credits, and a daily statement import screen.
6. **Customer app:** a QR or intent screen with a 5-minute timer, a "you are #3 in line" state, and handling for "paid but not confirmed yet".

New failure modes: a queue wait at checkout, money arriving with no booking (late, partial or wrong amount), manual refunds, a dependency on an observer phone, and inbox exposure through the Gmail token.

## 10. Banking and regulation (official sources only; not legal advice)

- **NPCI UPI Consolidated Circular NPCI/UPI/CC/01** ([PDF](https://www.npci.org.in/uploads/UPI_Consolidated_Circular_f9c023a0ef.pdf)):
  - Merchant flows are P2M, P2PM and B2B.
  - The payee PSP onboards merchants under its policy (**cl. 7.1**).
  - P2PM is for small merchants with expected inward UPI receipts **up to ₹1 lakh**, under MCC 7407 (**cl. 7.2**).
  - The payee PSP carries responsibility and liability for its merchants (**cl. 7.4**).
  - P2P collect is not allowed (**cl. 2.16**).

  So business collections should go to a **merchant (P2M) VPA or QR on a current account**, not a personal savings VPA. At 100 bookings × ₹1,000 = ₹1 lakh a month, FixKaro is already at the P2PM ceiling. NPCI MDR FAQ: [link](https://www.npci.org.in/uploads/FA_Qs_Merchant_Discount_Rate_MDR_on_Select_UPI_P2_M_Transactions_58dba1d39e.pdf).
- **RBI (Regulation of Payment Aggregators) Directions, 2025** ([Master Direction](https://www.rbi.org.in/Scripts/BS_ViewMasDirections.aspx?id=12896), [press release 15 Sep 2025](https://rbidocs.rbi.org.in/rdocs/PressRelease/PDFs/PR1102D0FE3DE1880B4E26BE4CC5184F8F8D7C.PDF)). Per RBI search excerpts:
  - "A PA shall aggregate funds only for the merchant with whom it has a contractual relationship."
  - "A PA business shall not carry out marketplace business."
  - Escrow is to be used only for PA business.

  **Paragraph numbers: UNVERIFIED.** The RBI site blocked automated reading; confirm them against the PDF.

  Relevance: if FixKaro collects the **full** bill into its own account and later pays workers their share, a lawyer must decide whether that is FixKaro's own revenue (FixKaro as the service provider) or "aggregating funds on behalf of" workers (PA-like activity). Also, YouPI's "self-hosted white-label gateway" model would, if offered to others, itself need PA authorisation.
- **PSS Act 2007 s.4:** no one may operate a payment system without RBI authorisation ([RBI FAQ](https://www.rbi.org.in/commonman/english/scripts/FAQs.aspx?Id=3900), [Act PDF](https://rbidocs.rbi.org.in/rdocs/Publications/PDFs/PSS29042022228C43D5250B4A69A12899CD5054894C.PDF)).
- **Tax:**
  - The CGST Act **s.9(5)** makes e-commerce operators liable for GST on notified services ([CBIC s.9](https://taxinformation.cbic.gov.in/content/html/tax_repository/gst/acts/2017_CGST_act/active/chapter3/section9_v1.00.html)). Otherwise **s.52 TCS** applies to operators ([CBIC circular 167/2021](https://cbic-gst.gov.in/pdf/Circular-167-17-12-2021-GST.pdf)). Whether home services are notified: **[U]**, ask the CA.
  - Income-tax **s.194-O** requires TDS by e-commerce operators, now **0.1%** after the 2024 amendment ([Income Tax India](https://wm.incometaxindia.gov.in/w/section-194-o)).
  - The payment rail doesn't change these duties.
- **Account freeze risk [A].** Many UPI credits from unknown payers into one account can trigger the bank's AML monitoring. Cyber-crime complaints (NCRP) against any single payer can lead to a lien or freeze on the receiving account. Mitigation: a P2M current account, KYC'd as a business, with written bank awareness.

### Questions to send (ready to paste)

**To the bank (relationship manager or merchant-acquiring desk):**
1. "We are a home-services platform in Gwalior. Can we get a **merchant (P2M) UPI VPA/QR on a current account** for collecting customer payments? What MCC, limits and MDR apply?"
2. "Do you provide an **API or webhook for incoming UPI credits** (with UTR, payer VPA and amount) or a virtual-account/UPI-collect product for business current accounts? Fees?"
3. "We are evaluating confirming customer payments by **reading SMS/e-mail credit alerts** on our own device. Do you permit this? Will you confirm **in writing** that it does not breach our account terms?"
4. "Can you deliver a **daily machine-readable statement** (CSV/MT940/SFTP) with UTR for each credit? From what time?"
5. "What volume or pattern of UPI credits from many individual payers would trigger **AML review or a freeze**? What documents should we give upfront to avoid it?"
6. "If a payer later files a cyber-fraud complaint, what is the **lien/freeze procedure**, and how do we get funds released?"
7. "For refunds to customers, which payout method do you recommend (IMPS/UPI payout API), and its limits and cost?"

**To the CA:**
1. "We collect the full bill from customers and pay technicians their share. How should this be booked for **GST**: are we the supplier, or an e-commerce operator under **s.9(5)/s.52 TCS**?"
2. "Does **s.194-O TDS (0.1%)** apply to payments to our technicians, and how is it reported?"
3. "Is a separate **escrow/nodal-type account** advisable for technician payouts?"
4. "What records must we keep per UPI credit and refund for audit?"

**To the lawyer:**
1. "Does collecting customer money into our account and later paying technicians make us a **payment aggregator** under the **RBI (Regulation of Payment Aggregators) Directions, 2025**? If yes, which paragraphs (our references are unverified), and what structure avoids it (for example, service contract with FixKaro as principal, or using an authorised PA)?"
2. "Can we use **YouPI-PG**, given its `package.json` says `license: Commercial` and the repository has no LICENSE file? What written licence do we need?"
3. "What consent and privacy notice is needed under the **DPDP Act 2023** for storing bank SMS/e-mail text and customer VPAs, and for retention?"

---

## A. Threat table

Rupee impact is per incident, at an average bill of ₹1,000 plus worker time **[E]**.

| # | Threat | How it happens | Likelihood | Impact (₹/incident) [E] | Mitigation in YouPI | Residual risk |
|---|---|---|---|---|---|---|
| 1 | Unrelated credit attributed | Any same-amount credit lands during the 5-minute window | Medium (low with paise-unique amounts) | 1,000–2,000 (worker dispatched unpaid) | Exact amount plus one live session (`attribution-engine.js:399-453`); no payer binding | **High** |
| 2 | Forged SMS | Alphanumeric spoofed SMS to the observer phone with "credited ₹X" | Low–medium | 1,000–2,000 | Numeric senders rejected only (`verification-pipeline.js:324-376`) | **High** |
| 3 | Forged email | From-header spoof of a bank domain | Low (Gmail DMARC) | 1,000–2,000 | Domain text check only; no DKIM (`:377-444`); missing From defaults to trusted (`gmail-poller.js:285`) | Medium |
| 4 | Ingest API abuse | Leaked observer token or device UUID used to post a fake observation | Low–medium | Unlimited (many bookings) | Bearer or device ID; no HMAC on `/pollers/events` (`auth-guard.js:57-60`) | **High** |
| 5 | Mailbox takeover | Observer token used to fetch the Gmail refresh token | Low | Data breach, DPDP penalty exposure | None; the token is returned in plain text (`admin.routes.js:1685-1710`) | **High** |
| 6 | Missed notification | Phone off, permission revoked, delayed SMS | Medium | 0 money lost, but support time and refund/rebook work | Fails closed for **new** sessions (`payments.routes.js:275`) | Medium |
| 7 | Late, partial, double or wrong-amount payment | Customer error | Medium | Manual refund about ₹50–150 of staff time **[E]** | Late ticket and event (`attribution-engine.js:219-269`) | Medium (manual) |
| 8 | Restart during payment | Deploy or crash | Low–medium | Stuck sessions | Timers in memory (`:39`) | Medium **[U]** |
| 9 | Queue abandonment | Only 1 live session per account | High at peaks | Lost bookings | FIFO queue (`payment-session.repository.js:84-194`) | **High** for conversion |
| 10 | Account freeze | Bank AML or cyber complaint | Low–medium | All funds frozen for weeks | None (outside the code) | **High** |
| 11 | Insider statement edit | CSV edited before import | Low | Per-booking loss | UTR + amount match only (`statement-reconciliation.js`) | Medium |
| 12 | Licence and IP | "Commercial" licence, no LICENSE file | Certain | Legal | None | **High** until written licence |

## B. Verdict: **SUITABLE FOR SANDBOX ONLY**

The 5 strongest reasons:
1. **Success is detected from notifications, not settlement.** `OBSERVED_SUCCESS` has no payer binding, no SMS sender allowlist, no DKIM, and a fail-open missing-sender default. The project itself says it is not settlement.
2. **Real proof (`RECONCILED`) is a manual CSV import, a day or more late.** Safe dispatch would wait a day, or someone must check the bank app for every booking.
3. **Security gaps.** The Gmail refresh token is readable with the shared observer token. `/pollers/events` accepts a bare device UUID. There are no per-user admin accounts. The signing key is stored raw. There is one high CVE, and it runs on single-node SQLite.
4. **Throughput and operations.** One live payment per receiving account (a 5-minute FIFO queue). Refunds, overpayments, late payments and partial payments are all manual bank transfers.
5. **Legal and maintenance.** "Commercial" licence with no LICENSE file, about 6 weeks old, a bus factor of about 2, and an explicit "not production-ready" disclaimer. It also needs written bank approval, and the RBI PA and NPCI P2PM questions are open.

## C. Cost comparison (per month) [E]

Assumptions:
- **Razorpay:** 2% + 18% GST = **2.36%**. The new-merchant offer waives the platform fee for 90 days, up to ₹5 lakh GMV ([Razorpay](https://razorpay.com/blog/razorpay-0-percent-platform-fee-offer-90-days-new-merchants-2026/)), plus a ₹199 KYC fee.
- **YouPI** (safe mode: no dispatch until a human checks the bank):
  - zero MDR on UPI
  - fixed ₹1,000 a month for the observer phone, SIM, hosting and monitoring **[E]**
  - manual checking at about 3 minutes per booking at ₹150 an hour, so **₹7.5 per booking [E]**
  - expected loss from a wrong confirmation of **0.5% of GMV [E]**.
- One-time YouPI integration and hardening of about 100–150 developer hours is **not** included.
- **Cash on service:** ₹0 fees, about ₹3 per booking for cash reconciliation, plus leakage and handling risk **[E]**.

| Bookings/mo | Avg bill | GMV (₹) | Razorpay 2.36% | Razorpay first 90 days | YouPI (fixed + manual + expected loss) | Cash (₹3/booking) |
|---|---|---|---|---|---|---|
| 100 | 500 | 50,000 | 1,180 | ~0 | 1,000+750+250 = **2,000** | 300 |
| 100 | 1,000 | 1,00,000 | 2,360 | ~0 | 1,000+750+500 = **2,250** | 300 |
| 100 | 2,000 | 2,00,000 | 4,720 | ~0 | 1,000+750+1,000 = **2,750** | 300 |
| 500 | 500 | 2,50,000 | 5,900 | ~0 | 1,000+3,750+1,250 = **6,000** | 1,500 |
| 500 | 1,000 | 5,00,000 | 11,800 | ~0 (cap ₹5 lakh) | 1,000+3,750+2,500 = **7,250** | 1,500 |
| 500 | 2,000 | 10,00,000 | 23,600 | partly waived | 1,000+3,750+5,000 = **9,750** | 1,500 |
| 1,000 | 500 | 5,00,000 | 11,800 | ~0 (cap) | 1,000+7,500+2,500 = **11,000** | 3,000 |
| 1,000 | 1,000 | 10,00,000 | 23,600 | partly waived | 1,000+7,500+5,000 = **13,500** | 3,000 |
| 1,000 | 2,000 | 20,00,000 | 47,200 | partly waived | 1,000+7,500+10,000 = **18,500** | 3,000 |

Reading the table:
- At pilot scale (100–500 bookings), YouPI saves little or nothing over Razorpay, and Razorpay is about free for the first 90 days.
- YouPI only wins clearly at 1,000+ bookings with high bills, **and** only if the wrong-confirmation rate really stays at or below 0.5%. One wrong ₹2,000 dispatch wipes out the saving on about 85 Razorpay ₹1,000 transactions.
- The table leaves out lost bookings from the queue wait.

## D. Checklist before even one real customer payment

The verdict does not allow a pilot. All of the following must be done before a **controlled pilot** could be reconsidered:
1. **Written approvals:** the bank's written consent to notification-based verification, a P2M merchant VPA on a current account, and the CA's and lawyer's answers (section 10).
2. **Written licence** from the YouPI authors (the licence today is "Commercial").
3. **Security fixes in YouPI:**
   - remove plain-text Gmail token reads by the observer token
   - require HMAC on every ingest route
   - an SMS sender allowlist (DLT headers of the actual bank)
   - DKIM/SPF verification on email
   - delete the test senders and the fail-open default
   - patch `ws`
   - per-user admin auth with an audit trail.
4. **Booking stays `PENDING_PAYMENT` until `RECONCILED`,** or until an admin manually confirms the UTR in the bank app, with the confirmation audit-logged. No worker dispatch on `OBSERVED_SUCCESS`.
5. **Unique paise amount per session,** and UTR plus payer VPA captured and shown to the admin.
6. **Hard limits:** ₹2,000 per booking and ₹20,000 per day (example values), and only bookings scheduled 24 hours or more ahead.
7. **Observer silence alert:** a pager or WhatsApp alert after 10 minutes with no heartbeat during business hours.
8. **Kill switch:** one admin toggle that hides YouPI and falls back to Razorpay or cash.
9. **Refund runbook:** who pays, within how many hours, how proof is stored, and the customer message.
10. **Daily statement reconciliation** with the bank's file, plus a weekly review of every unmatched credit.
11. **Durability:** Postgres or backed-up SQLite, and a tested restart in the middle of a payment.
12. **Stop the pilot if any of these happen:**
    - a single wrong confirmation
    - a bank query or freeze
    - an unmatched credit older than 48 hours
    - more than 2% of payments needing manual handling
    - the observer silent for more than 30 minutes during business hours twice in a week.

## E. Decision for Rishit (Hinglish)

Rishit, abhi YouPI-PG ko real customers ke paise ke liye mat lagao. Ye bank ka SMS ya email padh ke "payment aa gaya" maanta hai. Isme na bank API hai, na email ki authenticity check hoti hai. Kisi aur ka same amount aa gaya to wo bhi booking ke naam ho sakta hai. Asli confirmation (RECONCILED) tabhi hota hai jab koi manually bank statement upload kare, matlab worker bhejne se pehle din bhar ka wait ya har booking pe manual check. Upar se ek account pe ek time pe sirf ek payment chalta hai (5 minute ki line), refund sab manual hain, aur license "Commercial" hai bina LICENSE file ke. Pilot ke liye **cash-on-service default + Razorpay online** rakho. Razorpay pehle 90 din (₹5 lakh tak) almost free hai, aur 100–500 bookings pe YouPI ka faayda na ke barabar hai. YouPI ko sandbox mein dekhte raho. Agar 1,000+ bookings/month pe Razorpay fee chubhne lage, tab bank se written approval, license aur upar wale security fixes ke baad hi dobara socho.

---

## Sandbox integration (added 2026-12-10)

YouPI-PG can be tried as an optional **sandbox** UPI method. It is not part of the pilot.

- **Off by default.** Admin flag `payment_youpi_enabled` (default off). Turning it off is the kill switch: no new UPI sessions, and observer webhooks no longer confirm bookings; an admin can still confirm by UTR.
- **Never in production.** The backend refuses to start in production if any `YOUPI_*` setting is present, and the provider only works on a local test database (`fixkaro_test*` / `fixkaro_ci` on localhost).
- **Settings** (environment only, never committed): `YOUPI_BASE_URL`, `YOUPI_MERCHANT_ID`, `YOUPI_MERCHANT_KEY`, `YOUPI_WEBHOOK_SECRET`, `YOUPI_MAX_PAISE` (per-booking cap, default ₹1,000).
- **Flow.** The booking stays `PENDING_PAYMENT`. The customer pays an amount unique to the payment (due + 1–99 paise). It is confirmed by YouPI's signed webhook (HMAC of `timestamp.body`, 5-minute window) or by an admin entering the UTR and payer UPI ID (`POST /api/v1/admin/payments/youpi/:paymentId/confirm`, `payments:refund` permission).
- **Refunds are manual.** The money lands in the bank account, so a cancellation is logged as `BOOKING_CANCELLATION_REFUND_REQUIRED` with method `MANUAL_BANK_TRANSFER`; it is never sent to Razorpay.
- **Known limits.** The 1–99 extra paise are not returned. The payer UPI ID is recorded only on admin confirmation (YouPI's webhook does not carry it).
