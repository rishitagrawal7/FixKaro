# Legal and Compliance Checklist (for a CA and a lawyer)

> Not legal advice. Sources seen **2026-12-24**. `[[VERIFY: what, where]]` = not confirmed.
> Related: [`OPEN_QUESTIONS.md`](../legal/OPEN_QUESTIONS.md), [`PRIVACY_POLICY.md`](../legal/PRIVACY_POLICY.md), [`TERMS.md`](../legal/TERMS.md), [`PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md).

| # | Area | Owner | What is known | To verify |
|---|---|---|---|---|
| 1 | Business entity, bank account, PAN/TAN, Udyam | Founder + CA | Payment KYC needs business proof (row 2) | [[VERIFY: which entity type, cost and time, CA]] |
| 2 | MP Shop and Establishment registration | Founder + CA | Razorpay accepts it as one of the two proprietorship proofs ([source](https://razorpay.com/docs/payments/business-types-kyc-documents.md)) | [[VERIFY: MP fee and time, MP labour department portal]]; [[VERIFY: accepted for DLT, DLT portal]] |
| 3 | GST: section 9(5) | CA | Platform pays GST for housekeeping services such as plumbing and carpentering, except where the worker must register ([source](https://gstcouncil.gov.in/sites/default/files/2024-02/17-eco_notification-cgst.pdf); copy as amended to 1 Jan 2019) | [[VERIFY: current text and whether electrical, AC, appliance count, CA]] |
| 3a | GST: section 52 TCS where 9(5) does not apply | CA | 0.5% (0.25% CGST half shown in [notification 15/2024](https://gstcouncil.gov.in/sites/default/files/2024-09/central-tax-15-2024-11072024.pdf)) | [[VERIFY: applicability and return due date, CA]] |
| 4 | Income-tax TDS on payments to workers | CA | Old section 194-O appears renumbered under the Income-tax Act 2025 | [[VERIFY: current section, rate and exemption, CA and incometaxindia.gov.in]] |
| 5 | DPDP Act and Rules | Lawyer + Founder | Rules notified 14 Nov 2025 with an 18-month phased period; breaches go to the Board and affected people; penalty up to ₹200 crore for not notifying ([source](https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf)) | [[VERIFY: which duties apply on which date, gazette and lawyer]]; [[VERIFY: consent notice, erasure, contact duties, lawyer]]. Close code gaps in `OPEN_QUESTIONS.md` |
| 6 | Worker (independent contractor) agreement | Lawyer | Needed in Hindi and English | [[VERIFY: wording and any social security levy, lawyer]] |
| 7 | Worker KYC and police verification | Founder + Lawyer | Aadhaar stored as last 4 digits (`OPEN_QUESTIONS.md`) | [[VERIFY: police verification need and process, lawyer and MP Police]] |
| 8 | Liability and insurance | Founder + Lawyer | Liability wording is open in `TERMS.md` | [[VERIFY: cover needed and cost, insurer and lawyer]] |
| 9 | Grievance officer (E-Commerce Rules 2020) | Founder + Lawyer | Name and contact must be filled in the legal drafts | [[VERIFY: acknowledgement and resolution time limits, Consumer Protection (E-Commerce) Rules 2020 rule 4 on consumeraffairs.nic.in]] |
| 10 | Public Terms, Privacy and Deletion pages | Lawyer + Founder | `web/privacy-policy.html` is outdated; drafts still have `[[FILL]]` | Publish after review |
