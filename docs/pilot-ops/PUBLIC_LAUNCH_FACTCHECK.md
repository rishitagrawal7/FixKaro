# Fact-check: `docs/public-launch/*` (PR #57)

Date seen: 2026-12-24. Source: PR #57 head `09fbf75` (not merged). Full table with URLs: `PUBLIC_LAUNCH_FACTCHECK.csv`.

**47 claims: 18 VERIFIED, 5 WRONG, 24 UNVERIFIED.** Do not merge PR #57 until the WRONG rows are corrected and its own "VERIFIED" tags are replaced with these.

## WRONG

| ID | File:line | Claim | Correction |
|---|---|---|---|
| PL-02 | PAYMENTS_READINESS.md:23 | Razorpay proprietorship: any 1 of GST, Shop Act, Udyam, Trade License | Page: upload 2 of Udyam, GST, Shop and Establishment, IEC, postpaid mobile bill. Trade License not listed. Owner PAN, address proof, bank account and IFSC also needed ([source](https://razorpay.com/docs/payments/business-types-kyc-documents.md)) |
| PL-14 | LOGIN_FALLBACK_OPTIONS.md:10 | Production accepts MSG91 or a custom SMS gateway | The gateway adapter is allowed only on staging; production needs msg91 (repo: backend/src/utils/production-guard.ts:92-107) |
| PL-34 | PLAY_PRODUCTION_PLAN.md:26-28 | Staged rollout 10% -> 50% -> 100% for the first public release (17-31 Mar) | Staged rollouts are for updates only, not first publication. A first release goes to all chosen countries at once; limit by inviting fewer people or using service pincodes ([source](https://support.google.com/googleplay/android-developer/answer/6346149)) |
| PL-35 | PUBLIC_LAUNCH_ROADMAP.md:16 | Phase P5 staged rollout to launch | Same error ([source](https://support.google.com/googleplay/android-developer/answer/6346149)) |
| PL-46 | UNIT_ECONOMICS_TEMPLATE.csv:14 | Fake example net contribution 5.17 | Its own inputs (109.80 - 49.60 - 25 - SMS - 10 - 20) give about 4.5 (repo) |

## Ask before acting

| Topic | Why |
|---|---|
| 194-O TDS | Probably renumbered by the Income-tax Act 2025; official page not readable |
| DLT fee and process | No official page confirmed any of it |
| Grievance timelines | Only a non-official page read; it says one month |
| DPDP dates | 18-month phase-in from 14 Nov 2025; the doc does not say so |

## VERIFIED

| ID | Claim | Source |
|---|---|---|
| PL-01 | online_payments_enabled defaults ON; payment_youpi_enabled defaults OFF | repo: backend/src/controllers/admin.controller.ts:3378-3379 |
| PL-03 | Route needs over Rs 40 lakh domestic or Rs 5 lakh export turnover | https://razorpay.com/docs/payments/route/faqs.md |
| PL-05 | Cashfree Easy Split about 0.2%-0.25% per order plus collection charges | https://www.cashfree.com/easy-split/split-payment-gateway/ |
| PL-08 | GST 9(5): platform pays GST on housekeeping such as plumbing and carpentering | https://gstcouncil.gov.in/sites/default/files/2024-02/17-eco_notification-cgst.pdf |
| PL-09 | Section 52 TCS is 0.5% (0.25 CGST + 0.25 SGST) | https://gstcouncil.gov.in/sites/default/files/2024-09/central-tax-15-2024-11072024.pdf |
| PL-12 | Live key prefix literal | repo |
| PL-18 | MSG91 OTP Rs 0.18-0.25 per SMS before GST | https://msg91.com/in/pricing/otp |
| PL-21 | Gumasta registration is accepted business proof for Razorpay | https://razorpay.com/docs/payments/business-types-kyc-documents.md |
| PL-22 | DPDP: Rules notified 14 Nov 2025 with 18-month phased compliance | https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf |
| PL-23 | Breaches must be notified to the Board and to affected people | https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf |
| PL-27 | New personal accounts: closed test with 12 testers opted in 14 days, per app | https://support.google.com/googleplay/android-developer/answer/14151465 |
| PL-29 | Organisation accounts are exempt | https://support.google.com/googleplay/android-developer/answer/14151465 |
| PL-30 | US$25 one-time fee, no prepaid cards, government ID | https://support.google.com/googleplay/android-developer/answer/6112435 |
| PL-32 | Production access review usually 7 days or less | https://support.google.com/googleplay/android-developer/answer/14151465 |
| PL-39 | Pilot pincodes 474001-006, 009, 011 | repo: backend/prisma/pilot_config.json |
| PL-41 | Cash-in-hand hold at Rs 5,000 | repo: backend/prisma/pilot_config.json |
| PL-43 | Travel credit Rs 49.60 on every job; 20% commission | repo: backend/src/services/worker-earnings.service.ts:12-21 |
| PL-44 | Rs 199 job: 39.80 commission minus 49.60 = -9.80 | repo: backend/prisma/pilot_config.json |

UNVERIFIED rows are in the CSV. Limits: web pages were read through a fetch tool; several government sites refused it. Internal plans and estimates are not facts and are marked UNVERIFIED.
