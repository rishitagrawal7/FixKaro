# FixKaro `[[FILL]]` & Placeholder Inventory

Scanned `docs/legal/*`, `docs/playstore/*`, and `docs/pilot-ops/*` on **2026-12-23**.  
**Rule:** Every example below is **FAKE** (placeholder format only). Never commit real personal/secret data here.

---

## 1. Master Inventory (`docs/legal/*`, `docs/playstore/*`, `docs/pilot-ops/*`)

| File:Line | Exact Information Needed | Owner | Format Example (**FAKE**) | Launch Step Blocked |
|---|---|---|---|---|
| `docs/legal/DATA_DELETION.md:5` | Developer name exactly as shown on Google Play | Founder | `Example Home Services Pvt Ltd` *(FAKE)* | Play Store listing & DPDP deletion page (`PJ-24`) |
| `docs/legal/DATA_DELETION.md:17,55,61` | Privacy email, support phone, request response timeline | Founder + Lawyer | `privacy@example.in`, `+91-9000000000`, `7 working days` *(FAKE)* | Public deletion URL & Play Data Safety |
| `docs/legal/DATA_DELETION.md:45,67` | Statutory retention period for invoices/ledgers | CA + Lawyer | `8 years (Income Tax / GST)` *(FAKE)* | DPDP privacy/deletion sign-off (`PJ-24`) |
| `docs/legal/DATA_DELETION.md:50` | Backup retention period before expiry | Founder | `14 days local / 30 days bucket` *(FAKE)* | DPDP deletion page (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:5` | Policy effective date | Founder + Lawyer | `2027-01-15` *(FAKE)* | Publishing `PRIVACY_POLICY.md` (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:9,124` | Legal entity name & registered address (EN + HI) | Founder + CA | `Example Services Prop., 12 City Centre, Gwalior` *(FAKE)* | All legal docs & Truecaller consent (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:11-12,124` | Privacy contact, Grievance Officer name, email, phone, response SLA | Founder + Lawyer | `A. Sharma, grievance@example.in, +91-9000000001, 48h ack / 30d resolve` *(FAKE)* | Consumer Protection Rules & DPDP (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:61` | Legal basis per processing purpose (consent vs legitimate use) | Lawyer | `Consent (Sec 6) / Legal obligation` *(FAKE)* | DPDP legal sign-off (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:71,79` | Production SMS provider name & hosting/DB provider name | Founder | `MSG91`, `AWS Lightsail Mumbai (ap-south-1)` *(FAKE)* | Third-party processor disclosure |
| `docs/legal/PRIVACY_POLICY.md:82` | Countries where data may be processed outside India | Founder + Lawyer | `India (primary); US/EU for Firebase/Maps` *(FAKE)* | DPDP cross-border disclosure |
| `docs/legal/PRIVACY_POLICY.md:91` | Confirmation of DB & backup encryption at rest | Founder | `AES-256-GCM on bank numbers; disk encryption ON` *(FAKE)* | DPDP security safeguards (`OPEN_QUESTIONS.md:31`) |
| `docs/legal/PRIVACY_POLICY.md:100-102,140` | Retention periods: tax/accounting records, backups, security logs | CA + Lawyer | `8 yrs tax; 30d backups; 90d logs` *(FAKE)* | DPDP retention schedule (`PJ-24`) |
| `docs/legal/PRIVACY_POLICY.md:122` | Prevailing language if EN and HI differ | Lawyer | `English text prevails` *(FAKE)* | Bilingual policy publish |
| `docs/legal/TERMS.md:5,7` | Effective date, legal entity name, registered address | Founder + Lawyer | `2027-01-15`, `Example Services` *(FAKE)* | Publishing `TERMS.md` (`PJ-24`) |
| `docs/legal/TERMS.md:11,40` | Marketplace/intermediary relationship & independent worker wording | Lawyer | `Intermediary marketplace; independent contractor` *(FAKE)* | Liability & contractor terms (`PJ-24`) |
| `docs/legal/TERMS.md:25` | GSTIN (if registered) & invoicing terms | CA | `23AAAAA0000A1Z5 (or Unregistered)` *(FAKE)* | Invoicing & `PILOT_POLICIES.md` P9 |
| `docs/legal/TERMS.md:32` | Refund method and timeline | Founder + Lawyer | `Company UPI within 3 working days` *(FAKE)* | Cash/online refund policy (`PILOT_POLICIES.md` P6) |
| `docs/legal/TERMS.md:36` | 30-day rework warranty exclusions & spare-parts rule | Founder + Lawyer | `Excludes customer-supplied parts & physical damage` *(FAKE)* | Service warranty terms |
| `docs/legal/TERMS.md:44` | Commission %, payout cycle, penalties/incentives summary | Founder + Lawyer | `20% commission, weekly Friday payout, ₹500 min` *(FAKE)* | Worker onboarding & T&C |
| `docs/legal/TERMS.md:48` | Off-platform bypass / anti-circumvention rule | Lawyer | `Account suspension for off-platform solicitation` *(FAKE)* | Worker code of conduct |
| `docs/legal/TERMS.md:60` | Warranty disclaimers, liability cap, indemnity, damage claims | Lawyer | `Liability capped at booking fee paid` *(FAKE)* | Home-service liability protection |
| `docs/legal/TERMS.md:64` | Grievance Officer details & ack/resolution timelines | Founder + Lawyer | `48h ack / 30d resolution` *(FAKE)* | E-Commerce Rules compliance |
| `docs/legal/TERMS.md:68` | Governing courts / arbitration city | Lawyer | `Gwalior, Madhya Pradesh` *(FAKE)* | Jurisdiction clause |
| `docs/legal/TRUECALLER_CONSENT_TEXT.md:23,27` | Legal entity name (EN + HI) for Truecaller consent notice | Founder | `Example Services` *(FAKE)* | Enabling `login_truecaller_enabled` |
| `docs/playstore/CONTENT_RATING_NOTES.md:21` | Who moderates chat/reviews, SLA, in-app report/block status | Founder | `Ops moderates within 24h; report button in chat` *(FAKE)* | Play Console Content Rating |
| `docs/playstore/DATA_SAFETY_ANSWERS.md:15-16` | Live public URLs for `DATA_DELETION.md` and `PRIVACY_POLICY.md` | Founder | `https://example.in/delete`, `https://example.in/privacy` *(FAKE)* | Play Console Data Safety form |
| `docs/playstore/DATA_SAFETY_ANSWERS.md:48` | Which worker profile fields (DOB, gender, languages, exp) are mandatory | Founder | `DOB mandatory (18+); others optional` *(FAKE)* | Play Console Data Safety form |
| `docs/playstore/LISTING_TEXT.md:39,73` | Public Play Store support email & phone (EN + HI) | Founder | `support@example.in / +91-9000000000` *(FAKE)* | Play Store Listing |
| `docs/playstore/PERMISSIONS_JUSTIFICATION.md:17-18` | Which Android SDK merges `READ_BASIC_PHONE_STATE` & `NFC` | Founder (build check) | `Truecaller SDK / Razorpay SDK` *(FAKE)* | Play Console Permissions review |
| `docs/playstore/PERMISSIONS_JUSTIFICATION.md:35` | Public/unlisted YouTube URL for `<= 60s` location foreground demo video | Founder | `https://youtu.be/example123` *(FAKE)* | Play Worker App `FOREGROUND_SERVICE_LOCATION` |
| `docs/playstore/PERMISSIONS_JUSTIFICATION.md:39` | Confirmation that in-app location rationale appears on release build | Founder (phone check) | `Verified on v1.0.0 worker APK` *(FAKE)* | Play Worker App review |
| `docs/pilot-ops/CUSTOMER_FAQ_HI.md:14,48` | Ops helpline phone/WhatsApp & helpline hours | Founder | `+91-9000000000 (09:00–20:00 IST)` *(FAKE)* | Sharing Customer FAQ |
| `docs/pilot-ops/SUPPORT_SOP.md:11,33,43,73` | Ops number, hours, company UPI ID, nearest police station, callback SLA | Founder | `example@upi`, `University Rd PS, Gwalior`, `30 min` *(FAKE)* | Ops team launch readiness |
| `docs/pilot-ops/WORKER_ONBOARDING_CHECKLIST.md:13` | Whether police verification is Required or Optional | Founder + Lawyer | `Required within 30 days of onboarding` *(FAKE)* | Worker KYC approval policy |
| `docs/pilot-ops/WORKER_TRAINING_HI.md:49,66,67` | Helpline number, hours, payout cycle day | Founder | `Every Friday`, `+91-9000000000` *(FAKE)* | Worker group training |
| `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md` (§7) | Numeric 72h stop/continue thresholds (`[[FILL]]` cells) | Founder | `Completion < 60%`, `Cancel > 30%` *(FAKE)* | 72-hour Go/No-Go gate |

*(Note: `docs/PILOT_DAY1.md` also holds 13 `[[FILL]]` ops fields, tracked in `docs/pilot-ops/FOUNDER_CRITICAL_PATH.md:42`.)*

---

## 2. One-Page Founder Info Form (Copy-Paste Once, Zero Real Data Here)

Fill this block offline/privately once, then propagate to `docs/legal/*`, `docs/playstore/*`, and `docs/pilot-ops/*`:

```text
=== ENTITY & TAX (Founder + CA) ===
Legal Entity Name (EN / HI)   : 
Registered Office Address     : 
Google Play Developer Name    : 
GSTIN (or "Unregistered")     : 
SMS Provider / Hosting Region : MSG91 / AWS Lightsail Mumbai (ap-south-1) [confirm]
Encryption-at-Rest Confirmed? : 

=== CONTACTS & GRIEVANCE OFFICER (Founder + Lawyer) ===
Support Email & Helpline Phone: 
Helpline Hours (IST)          : 
Privacy Email                 : 
Grievance Officer Name        : 
Grievance Officer Email/Phone : 
Grievance Ack / Resolve SLA   : 48 hours ack / 30 days resolve [confirm with lawyer]
Nearest Police Station (Ops)  : 
Company UPI ID (Cash Refunds) : 

=== LEGAL & RETENTION (Lawyer + CA) ===
Policy Effective Date         : 
Public Privacy Policy URL     : 
Public Data Deletion URL      : 
Invoice / Tax Retention       : 
Backup / Security Log Retent. : 
Jurisdiction City             : Gwalior, Madhya Pradesh [confirm]
Worker Police Verification    : Required / Optional [confirm]
Payout Cycle Day              : 
30-Day Rework Exclusions      : 
Prevailing Policy Language    : 

=== PLAY STORE & OPS (Founder) ===
Location Demo Video URL       : 
SDKs Adding NFC / Phone State : 
Chat/Review Moderation SLA    : 
72h Stop Thresholds           : 
```
