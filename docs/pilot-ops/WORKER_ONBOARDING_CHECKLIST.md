# FixKaro Worker Onboarding & KYC Checklist

> **Recruitment pitch & training script:** [`docs/ops/WORKER_RECRUITMENT_AND_ONBOARDING.md`](../ops/WORKER_RECRUITMENT_AND_ONBOARDING.md)  
> **Admin KYC review steps:** [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md) §3 & §7 (KYC twice daily at ~11:00 and ~17:00)  
> **Privacy & Aadhaar rules:** [`backend/src/utils/kyc-number.ts`](../../backend/src/utils/kyc-number.ts), [`backend/prisma/migrations/20261219100000_mask_aadhaar_numbers/migration.sql`](../../backend/prisma/migrations/20261219100000_mask_aadhaar_numbers/migration.sql), [`docs/legal/OPEN_QUESTIONS.md`](../legal/OPEN_QUESTIONS.md)

---

## 1. Per-Worker Pre-App Screening (In Person)
- [ ] **Identity & Photo Match:** Check original Aadhaar / PAN in person; confirm face, name, and DOB (18+ years, `worker_validators.dart:67`) match (`ADMIN_RUNBOOK.md:66,68`, `WORKER_RECRUITMENT_AND_ONBOARDING.md:16`).
- [ ] **Trade & Tools Check:** Ask 3 practical questions or check photos of past work; call 1–2 local references (`WORKER_RECRUITMENT_AND_ONBOARDING.md:18`). Confirm own tools and two-wheeler (`:10`).
- [ ] **Bank Account Ownership:** Confirm bank account / UPI is in the **worker's own name** (`ADMIN_RUNBOOK.md:117`, `WORKER_RECRUITMENT_AND_ONBOARDING.md:17`).
- [ ] **Police Verification:** `[[FILL: Required / Optional per CA & legal review — see OPEN_QUESTIONS.md / WORKER_RECRUITMENT_AND_ONBOARDING.md:19]]`.

---

## 2. In-App KYC Steps (On Worker's Phone)
- [ ] Install release-signed **FixKaro Partner** APK (`PILOT_DAY1.md:29`).
- [ ] Sign in via OTP (or Truecaller if `login_truecaller_enabled` is ON) (`ADMIN_RUNBOOK.md:113`).
- [ ] Complete profile: full name, photo, trade(s) (`ac` / `plumbing` / `electrical` / `appliance`), and Gwalior service pincodes (`474001`, `474002`, `474003`, `474004`, `474005`, `474006`, `474009`, `474011` — `pilot_config.json:9-18`).
- [ ] Upload clear KYC documents inside the app (`worker_kyc_screen.dart:78-110`):
  - Identity document (Aadhaar / PAN / Voter ID / Licence).
  - Bank / payout details in **Worker → Earnings & Payouts** (`worker_earnings_payout_screen.dart`).

---

## 3. What NOT to Store or Collect (Strict Aadhaar & PII Rule)
- **NEVER ask for or store full 12-digit Aadhaar numbers or Aadhaar photos in WhatsApp, Google Forms, paper registers, or local folders.**
- **How the codebase enforces Aadhaar masking:**
  - `backend/src/utils/kyc-number.ts:1-29` (`storableDocumentNumber`, `publicKycDocument`): Any `AADHAAR` entry or any 12-digit number (even under another document type) is stripped to **`XXXXXXXX` + last 4 digits** (`XXXXXXXX1234`) before storage/display. Full Aadhaar numbers are never stored, returned, or logged.
  - Migration `20261219100000_mask_aadhaar_numbers/migration.sql:1-12` irreversibly masks any existing 12-digit document numbers in `worker_kyc_documents`.
  - **Reviewer note (`OPEN_QUESTIONS.md:10`):** Uploaded KYC *images* still show the card photo to admin reviewers inside the Admin KYC queue; review inside Admin only, never download or forward KYC images to WhatsApp/personal devices.

---

## 4. Admin Approval & First-Job Checks
- [ ] **Admin KYC Queue (`ADMIN_RUNBOOK.md:19-23,65-68`):**
  - Open pending KYC in Admin → compare document image, masked reference, and worker profile against the person you met/called.
  - Approve only if legible and consistent; otherwise reject with a specific Hindi/English reason (e.g. `"PAN photo blurred, upload again"`).
  - Reopen the worker record to confirm `VERIFIED` status and audit log entry persisted.
- [ ] **Go Online Check:** Worker taps **Go Online** (`ADMIN_RUNBOOK.md:68,122`) and appears in Admin **Live Dispatch** eligible picker for their trade & pincodes.
- [ ] **First Test Job (`WORKER_RECRUITMENT_AND_ONBOARDING.md:30`, `GWALIOR_LAUNCH_PLAN.md:46`):**
  - Run 1 supervised test booking (founder/ops as customer): **Accept → On the way → Arrived (within 300 m) → Start OTP → Complete (`AFTER_PHOTO` + PIN) → Cash Confirm**.
  - Verify the worker's 80% share plus today's flat **₹49.60** travel allowance (₹8/km × a fixed 6.2 km; policy [`PILOT_POLICIES.md`](PILOT_POLICIES.md) P11) and ₹0 variance in Admin **Cash Collection**. Not Money Hub, whose cash totals read ₹0 (PJ-13).
- [ ] **Job-alert check (T25, [`FCM_SETUP_AND_T25.md`](FCM_SETUP_AND_T25.md)):** with the worker's app open and then locked, a new test job must alert the phone within 30 s. If it does not, the worker is on the **phone-call dispatch list** (workaround W-01 in [`PILOT_KNOWN_ISSUES_WORKAROUNDS.md`](PILOT_KNOWN_ISSUES_WORKAROUNDS.md)) until it does.
- [ ] **Explain the pilot rules in Hindi** from [`WORKER_TRAINING_HI.md`](WORKER_TRAINING_HI.md) §5:
  - the ₹50, ₹100 and ₹150 credits
  - no money penalty for a no-show
  - the 7-day pause on a second no-show
  - the 30-min grace

  All of these come from `PILOT_POLICIES.md` P2-P5 and P12, and are DEFAULT-PENDING-FOUNDER-APPROVAL.
- [ ] **First 3 Real Jobs:** Ops calls the worker after each of their first 3 real customer jobs (`WORKER_RECRUITMENT_AND_ONBOARDING.md:31`).

## सुरक्षा ब्रीफ़िंग (SOS)

- [ ] वर्कर को बताया: ऐप का SOS अपने-आप किसी को अलर्ट **नहीं** करता। खतरे में सीधे **112** पर कॉल करें। SOS दबाने पर तीन बटन आते हैं: **112 पर कॉल करें**, **FixKaro सपोर्ट को कॉल करें**, **मेरी लोकेशन भेजें (WhatsApp / SMS)**। कॉल और संदेश आपको खुद करना / भेजना होता है।
- [ ] वर्कर ने अपने फ़ोन पर SOS स्क्रीन खोलकर तीनों बटन देखे (असली कॉल न करें)।
- [ ] **Hinglish:** App ka SOS khud kisi ko alert **nahi** karta. Khatre mein seedha **112** par call karo. SOS dabane par 3 button aate hain: **Call 112**, **Call FixKaro support**, **Share my location (WhatsApp / SMS)**. Call aur message khud karna / bhejna padta hai.
