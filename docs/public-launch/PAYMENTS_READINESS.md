# Online Payments Readiness

> Sources seen **2026-12-24**. `[[VERIFY: what, where]]` = not confirmed. Tax and legal points are questions for a CA or lawyer.
> Related: `docs/PILOT_REMAINING.md`, `docs/PILOT_CONFIRM_SHEET.md`, `docs/pilot-ops/PILOT_POLICIES.md`, `LAUNCH_DAY_RUNBOOK.md`.

## 1. Repo state (`backend/src/controllers/admin.controller.ts`)
- `online_payments_enabled`: **ON by default in code**. Turn it OFF for a cash-only pilot.
- `payment_youpi_enabled`: OFF by default (kill switch for the YouPI UPI pilot).
- Open payment/refund code items: see `docs/PILOT_REMAINING.md` and `LAUNCH_BLOCKERS_TRACKER.md` (re-check before turning online payments on).

## 2. Providers

| Provider | In code | KYC | Split payouts |
|---|---|---|---|
| Razorpay | Yes | Sole proprietorship: owner PAN, owner address proof (Aadhaar, Voter ID or Passport), bank account + IFSC, and **any 2** of Udyam, GST certificate, Shop and Establishment, IEC, postpaid mobile bill ([source](https://razorpay.com/docs/payments/business-types-kyc-documents.md)). [[VERIFY: company and LLP documents, same page]] | Route needs domestic turnover over ₹40 lakh or export over ₹5 lakh (FY25 or FY26), plus a payer-payee transparency condition ([source](https://razorpay.com/docs/payments/route/faqs.md)). [[VERIFY: Route fees, Razorpay sales]] |
| Cashfree Easy Split | No | [[VERIFY: platform and vendor KYC, cashfree.com Easy Split docs]] | 0.2%-0.25% of order value plus collection charges ([source](https://www.cashfree.com/easy-split/split-payment-gateway/)) |
| PayU split settlements | No | [[VERIFY: documents, docs.payu.in split settlements]] | [[VERIFY: availability and fee, PayU sales]] |
| YouPI (UPI pilot) | Yes | [[VERIFY: onboarding, KYC and legal status, YouPI and a lawyer]] | [[VERIFY: limits, YouPI]] |

## 3. Questions for the CA (before online payments or split payouts)
1. **GST 9(5):** the platform pays GST on housekeeping services such as plumbing and carpentering, except where the worker must register ([source](https://gstcouncil.gov.in/sites/default/files/2024-02/17-eco_notification-cgst.pdf); copy as amended to 1 Jan 2019). Which FixKaro trades does this cover? [[VERIFY: current text and trades, CA]]
2. **GST 52 TCS** where 9(5) does not apply: 0.5% (0.25% CGST half in [notification 15/2024](https://gstcouncil.gov.in/sites/default/files/2024-09/central-tax-15-2024-11072024.pdf)). [[VERIFY: return and due date, CA]]
3. **Income-tax TDS** (formerly section 194-O): [[VERIFY: current section, rate and exemption under the Income-tax Act 2025, CA]]
4. **While under the Route turnover limit:** is collecting into FixKaro's account and paying workers their 80% share weekly allowed? [[VERIFY: CA and lawyer]]

## 4. Cash first, online later
- **Soft launch: cash only** (`online_payments_enabled` OFF, `payment_youpi_enabled` OFF).
- **Turn online payments ON only when:**
  - [ ] Entity, current account and Razorpay live KYC approved (`<razorpay-live-key>` set on the server only; webhook verified).
  - [ ] CA sign-off on GST and TDS above and `PILOT_POLICIES.md` P9.
  - [ ] Payment items in `docs/PILOT_REMAINING.md` and the tracker closed.
  - [ ] Real-phone Razorpay interruption test passed.
- Keep YouPI OFF until its legal status is verified.
