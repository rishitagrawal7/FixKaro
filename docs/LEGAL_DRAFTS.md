# FixKaro Legal Drafts (Pilot Release)

> **IMPORTANT:** Every document below is a **DRAFT for review by a lawyer/CA** before publishing to customers, workers, or app stores.

---

## Facts You Must Fill In Before Publishing

Replace every `[PLACEHOLDER]` across all four documents:

- `[COMPANY_LEGAL_NAME]`: Registered legal entity name (e.g., FixKaro Technologies Pvt. Ltd. / Proprietorship / LLP)
- `[COMPANY_CIN_OR_REGISTRATION_NO]`: CIN / LLPIN / Udyam Registration Number
- `[REGISTERED_OFFICE_ADDRESS]`: Full registered office address (city, state, PIN)
- `[GSTIN]`: GST Registration Number (or mark N/A if below threshold until applicable)
- `[GRIEVANCE_OFFICER_NAME]`: Full name of appointed Grievance Officer (DPDP Act 2023 & Consumer Protection E-Commerce Rules)
- `[GRIEVANCE_OFFICER_EMAIL]`: Dedicated grievance email (e.g., `grievance@fixkaro.in`)
- `[GRIEVANCE_OFFICER_PHONE]`: Dedicated grievance phone number
- `[SUPPORT_EMAIL]`: Customer & worker support email (e.g., `support@fixkaro.in`)
- `[SUPPORT_PHONE]`: Customer & worker support helpline
- `[JURISDICTION_CITY]`: Governing courts city (e.g., Gwalior, Madhya Pradesh)

---

## 1. Terms of Service — **DRAFT for review by a lawyer/CA**

**Effective Date:** `[LAUNCH_DATE]`  
**Operator:** `[COMPANY_LEGAL_NAME]`, `[REGISTERED_OFFICE_ADDRESS]`, Registration No. `[COMPANY_CIN_OR_REGISTRATION_NO]`, GSTIN `[GSTIN]`.

### 1.1 Platform Role
FixKaro operates a technology marketplace connecting customers seeking home repair and maintenance services ("Customers") with independent verified service professionals ("Partners" / "Workers"). Unless explicitly stated, FixKaro facilitates booking, dispatch, pricing transparency, digital payments, and support; Partners perform on-site services as independent contractors.

### 1.2 Eligibility & Account Security
- Users must be 18+ years old and provide a valid Indian mobile number verified via OTP.
- Accounts are personal; sharing OTPs or misusing access tokens is prohibited.

### 1.3 Bookings, Pricing & Extra Work
- Prices shown at booking reflect the base service catalog plus applicable platform fee (`₹49` default), optional express priority fee (`₹100` default when Express is enabled and selected), coupon discounts, and taxes.
- Any additional parts or extra work discovered on-site require an in-app Extra Work Quote approved by the Customer before execution.
- Cash-on-Delivery (COD) and online payments (UPI/Razorpay) are supported subject to platform controls.

### 1.4 Arrival Verification & Safety
- Partners check in at the customer location with GPS geofence verification (default radius `300m`) and OTP/start verification.
- Both Customers and Partners must maintain respectful conduct; FixKaro may suspend accounts for safety violations, off-platform solicitation, or fraud.

### 1.5 Limitation of Liability & Warranty
- Service warranty claims (if applicable to the booked service) must be raised through the in-app Support / Warranty flow within the stated warranty window.
- To the maximum extent permitted by Indian law, `[COMPANY_LEGAL_NAME]`'s aggregate liability for any booking dispute is limited to the booking amount paid for that service.

### 1.6 Governing Law & Dispute Resolution
Governed by the laws of India. Courts at `[JURISDICTION_CITY]` shall have exclusive jurisdiction.

---

## 2. Privacy Policy (DPDP Act 2023 Aware) — **DRAFT for review by a lawyer/CA**

**Data Fiduciary:** `[COMPANY_LEGAL_NAME]`, `[REGISTERED_OFFICE_ADDRESS]`  
**Grievance Officer:** `[GRIEVANCE_OFFICER_NAME]`, Email: `[GRIEVANCE_OFFICER_EMAIL]`, Phone: `[GRIEVANCE_OFFICER_PHONE]`

### 2.1 Personal Data Collected & Purpose
1. **Authentication & Identity (OTP / Profile):** Mobile number, name, email (optional) — used to authenticate via OTP (`OTP_EXPIRY_SECONDS=300`, stored hashed in `otp_verifications`), issue JWT sessions, and manage bookings.
2. **Customer Service Address & Location:** Address, city, pincode, and optional GPS coordinates — used to verify serviceability (`ServiceArea` pincodes), calculate distance, and dispatch Partners.
3. **Worker KYC & Payout Data:** Government ID details (Aadhaar/PAN references), profile selfie/check-in photo, bank account/UPI details — encrypted at rest using AES-256-GCM (`FIELD_ENCRYPTION_KEY`) and used strictly for identity verification, safety compliance, TDS/tax reporting, and payout settlement.
4. **Live Location & Check-In Telemetry (Workers):** GPS coordinates during active job dispatch/arrival to enforce arrival geofence (`300m` default) and detect mock-location spoofing.
5. **Payment Data:** Order/payment/refund identifiers via Razorpay; FixKaro does not store raw card numbers or UPI PINs.

### 2.2 Consent & Notice (DPDP Act 2023)
By registering or booking on FixKaro, you provide free, specific, informed, and unambiguous consent for processing your data for the purposes above. You may withdraw consent at any time via the in-app Privacy / Account Deletion controls or by writing to `[GRIEVANCE_OFFICER_EMAIL]` (note: withdrawing consent prevents active booking/partner fulfillment).

### 2.3 Data Retention
- Active account & booking records: retained while the account is active and as required for tax/GST/accounting compliance under Indian law (typically 7–8 years for financial ledger and TDS records).
- OTP verification records expire in 5 minutes (`300s`).
- Upon account deletion request, non-statutory PII is anonymized/deleted after cooling/settlement checks (clearing any pending refunds, payouts, or cash-in-hand dues).

### 2.4 Data Principal Rights & Grievance Redressal
Under the Digital Personal Data Protection Act, 2023, you have the right to:
- Access a summary of personal data processed;
- Request correction or erasure of personal data;
- Nominate an individual in case of death or incapacity;
- Lodge a grievance with `[GRIEVANCE_OFFICER_NAME]` at `[GRIEVANCE_OFFICER_EMAIL]` / `[GRIEVANCE_OFFICER_PHONE]` (target acknowledgment within 24–48 hours, resolution within 15 days).

---

## 3. Refund and Cancellation Policy — **DRAFT for review by a lawyer/CA**

*(Aligned with actual rules implemented in `backend/src/controllers/booking.controller.ts` and `backend/src/services/platform-control.service.ts`.)*

### 3.1 When Customers Can Cancel
- Customers may cancel a booking in `CREATED`, `PENDING_PAYMENT`, `CONFIRMED`, `ASSIGNING_WORKER`, or `WORKER_ASSIGNED` status, or while `WORKER_EN_ROUTE`.
- **Blocked once arrived/in progress:** Per `booking.controller.ts` (`CANCELLATION_NOT_ALLOWED`), customers **cannot** self-cancel once the professional has arrived on-site (`WORKER_ARRIVED`) or service is actively underway (`WORK_IN_PROGRESS`), nor after `COMPLETED` or `CANCELLED`. In emergencies after arrival, contact FixKaro Support (`[SUPPORT_PHONE]`).

### 3.2 Cancellation Fee Rules (Exact Code Behavior)
- **Before worker is en route** (`CONFIRMED`, `ASSIGNING_WORKER`, `WORKER_ASSIGNED`, etc.): **₹0 cancellation fee** (`feePaise = 0n`). Full captured online payment is refunded.
- **When worker is already en route** (`WORKER_EN_ROUTE`): A cancellation fee equal to `booking.cancellationFeePaise` (default **`₹99` / `9900` paise** in `DEFAULT_PLATFORM_CONTROLS`) is deducted from the captured online payment (`refundPaise = availablePaise - feePaise`).
- **Coupons:** Any applied coupon on the cancelled booking is automatically reversed (`reverseCouponForBooking`).
- **Unpaid checkouts:** Bookings left unpaid expire automatically after `UNPAID_EXPIRY_MINUTES=15` (`PAYMENT_FAILED`) with no charge.

### 3.3 Refund Processing & Timelines
- Online payments (`CAPTURED`) create a `PaymentRefund` record (`PENDING` → processed via Razorpay gateway refund API).
- Refunds are credited back to the original payment source per Razorpay/bank settlement timelines (typically 5–7 business days). Duplicate concurrent refunds on the same payment are blocked (`REFUND_IN_PROGRESS`).

---

## 4. Worker Partner Agreement — **DRAFT for review by a lawyer/CA**

**Between:** `[COMPANY_LEGAL_NAME]` ("FixKaro") and the registered Service Professional ("Partner").

### 4.1 Independent Contractor Relationship
Partner is an independent service professional and not an employee, agent, or franchisee of FixKaro.

### 4.2 Onboarding & KYC
Partner must submit accurate Aadhaar/PAN/address and bank/UPI details and maintain valid verification (`VERIFIED`) to receive job offers.

### 4.3 Commission, Cash-in-Hand & Payouts
- **Platform Commission:** Default **`20%`** (`commissionPercent: 20.0` in `DEFAULT_PLATFORM_CONTROLS` / `workerCommissionPercent: 20` in `DEFAULT_BUSINESS_CONFIG`).
- **Minimum Payout:** Default **`₹500`** (`50000` paise), up to `3` payout requests per day (`maxDailyPayoutsPerWorker: 3`). Bank/UPI changes undergo admin approval and cooling checks.
- **Cash-in-Hand Risk Limit:** For COD jobs, Partners must settle platform commission dues before reaching the cash-in-hand limit (default **`₹5,000`** / `500000` paise). Exceeding this limit may restrict new job assignments until settled.
- **TDS:** Applicable statutory TDS is tracked in Worker Tax Documents.

### 4.4 Dispatch, Attendance & Conduct
- Job offers expire in **`90` seconds** (default sequential dispatch) and Partner max concurrent active jobs is **`2`** (configurable). Unjustified rejections incur reliability/penalty points (`1` point default).
- Partners must not solicit FixKaro customers for off-platform cash work, must check in within the arrival geofence (`300m` default), and must not use mock-location apps.
- SOS emergency button in-app contacts configured emergency numbers (`112` default) and logs an incident for immediate Ops follow-up.
