# Online Payments Readiness (Indian Marketplace)

> **Rule:** Every external claim cites its source and access date (**2026-12-23**); unconfirmed items are marked **`UNVERIFIED`**. Tax/legal points are **questions for a CA/lawyer**, not advice.
> **Linked repo docs:** [`docs/PILOT_REMAINING.md`](../PILOT_REMAINING.md) · [`docs/PILOT_CONFIRM_SHEET.md`](../PILOT_CONFIRM_SHEET.md) · [`docs/pilot-ops/PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) · [`docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`](../pilot-ops/LAUNCH_DAY_RUNBOOK.md)

---

## 1. Current Repo State (`VERIFIED`)
- **Two payment flags in Admin App Control (`backend/src/controllers/admin.controller.ts:3360-3361`):**
  - `online_payments_enabled` (`defaultEnabled: true` in code; keep **OFF** during cash-only pilot unless Razorpay live KYC is complete).
  - `payment_youpi_enabled` (`defaultEnabled: false`, kill switch for capped opt-in YouPI UPI pilot; `backend/src/services/youpi.service.ts:12`).
- **Known code gaps before enabling online payments/refunds (`docs/PILOT_REMAINING.md:21-24`):**
  - `pricing.service.ts:161,210`: GST computed before coupon, express fee untaxed (`P1`).
  - `payment.controller.ts:665,726`: fractional `amountPaise` in refund request gives 500 (`P2`).
  - `payment.controller.ts:1255,1282,1305`: receipt counts FAILED/REJECTED/pending refunds as refunded (`P2`).

---

## 2. What a New Proprietorship / Startup Needs for Marketplace Payouts

| Provider | Role in Repo | Entity & KYC Docs Required | Marketplace Split / Settlement | Sources & Status |
|---|---|---|---|---|
| **Razorpay / Razorpay Route** | Integrated (`online_payments_enabled`) | **Sole Proprietorship:** Proprietor PAN, ID proof (Aadhaar/Passport/Voter ID), Business proof (any 1: GST Certificate, Shop & Establishment License, Udyam Registration, or Trade License), Business bank proof (cancelled cheque/statement). **Pvt Ltd/LLP:** Entity PAN, COI/Deed, MoA/AoA, Board Auth, Director KYC, Bank + GSTIN. **Route split eligibility:** **> ₹40 Lakhs domestic turnover** (GSTR-3B) OR **> ₹5 Lakhs export** (FIRC), plus Linked Account + Stakeholder + bank verification. | Route splits to Linked Accounts; standard PG + Route fees (`UNVERIFIED` exact startup fee waiver). | `VERIFIED` (`https://razorpay.com/`, `docs.razorpay.com`, accessed 2026-12-23). |
| **Cashfree (Easy Split)** | Alternative (not in code) | Platform merchant KYC + vendor KYC (individual or business), real-time PAN, bank/UPI VPA, and GSTIN checks. | Introductory Easy Split fee **~0.2%–0.25%** per order value + standard PG collection fees. | `VERIFIED` (`https://www.cashfree.com/`, accessed 2026-12-23). |
| **PayU India (Split Settlements)** | Alternative (not in code) | Parent/Aggregator POI (PAN), POA, business registration, bank proof, V-CIP/DigiLocker; Child merchant Name, PAN, contact, bank/IFSC, **Schedule C**. | Parent-child split settlement via Create Child Merchant API / Dashboard. | `VERIFIED` (`https://docs.payu.in/docs/split-settlements-introduction`, accessed 2026-12-23). |
| **YouPI (UPI pilot)** | Integrated (`payment_youpi_enabled`) | `UNVERIFIED` (external YouPI onboarding/KYC, RBI/NPCI status, and settlement limits not verified in repo or public docs). | Capped opt-in UPI observer/UTR confirm (`admin.controller.ts:3361`). | `UNVERIFIED` (external terms). |

---

## 3. Tax & Marketplace Compliance Questions for CA

Ask your CA before turning on online payments or split payouts (`PILOT_POLICIES.md` P9: tax rules are **`UNVERIFIED`**):
1. **GST Section 9(5) vs. Section 52 (TCS):** Under CGST Act **Section 9(5)**, notified home services (housekeeping/plumbing/carpentry) via an E-Commerce Operator (ECO) can make the **platform directly liable to pay output GST** instead of 0.5% TCS under Section 52. Confirm whether FixKaro's trades trigger Section 9(5) (`VERIFIED` statutory rule: `cbic.gov.in` / `gstcouncil.gov.in`, accessed 2026-12-23; applicability to FixKaro: `UNVERIFIED`).
2. **GST Section 52 TCS (if not 9(5)):** **0.5%** (0.25% CGST + 0.25% SGST) on net taxable supplies, filed monthly via **GSTR-8** by the 10th (`VERIFIED`, accessed 2026-12-23).
3. **Income Tax Section 194-O (TDS):** **0.1%** TDS on gross sales/services; **individual/HUF sellers up to ₹5 lakh/FY** with PAN/Aadhaar are exempt (`VERIFIED`, accessed 2026-12-23).
4. **Proprietorship Workaround While Under ₹40L:** Since Razorpay Route requires > ₹40L domestic turnover, ask CA whether collecting into FixKaro's current account and paying workers weekly (`80%` share per `GWALIOR_LAUNCH_PLAN.md:14`) is compliant.

---

## 4. Cash-Only at Soft Launch vs. Online Go / No-Go Criteria

- **Keep Cash-Only (`online_payments_enabled = OFF`, `payment_youpi_enabled = OFF`) at Soft Launch:** Avoids PG KYC delay, ₹40L Route turnover blocker, and `payment.controller.ts` P2 refund receipt bugs.
- **Go / No-Go to enable `online_payments_enabled = ON`:**
  - [ ] Legal entity + current bank account + Razorpay live KYC approved (`<razorpay-live-key>`, webhook verified).
  - [ ] CA sign-off on GST Section 9(5) / 52 / 194-O and `PILOT_POLICIES.md` P9 (`gstPercent`).
  - [ ] Fix `docs/PILOT_REMAINING.md` items #1–#6 (payout batch, adjustments, GST order, refund validation/receipt).
  - [ ] Real-phone Razorpay `singleTask` Home-button interruption test passed (`docs/TRUECALLER_SETUP.md:60`).
- **Go / No-Go for `payment_youpi_enabled`:** Keep **OFF** unless YouPI legal/RBI status is verified (`UNVERIFIED`).
