# Founder decisions: one sheet (36)

2026-12-24. Reply like `D1=A, D2=B, D3=A...`. Likh kar badalna ho to: `D12=B: <aapka jawab>`.

**Chup rahe = "Safe default" sirf docs aur prompts mein maana jayega.** Kharcha, deploy, migration, setting change ya publish kabhi apne aap nahi hoga.

A1 = Flutter app, A2 = backend, A3 = server/build/scripts.

## Pehle ye 6 (5 minute): inke bina pilot launch nahi hoga

| id | Sawaal | Safe default | Kya ruka hai | Jawab ke baad kaun badlega |
|---|---|---|---|---|
| D1 | Server ka domain, AWS account aur kharcha approve, aur `DATA_ENCRYPTION_KEY` + keystore ke 2-2 backup aap rakhoge? **A** = haan / **B** = abhi nahi | Kuch create nahi hoga | Sab kuch: server, release APK | A3 |
| D2 | OTP SMS ke liye MSG91 aur DLT registration shuru karein? **A** = haan / **B** = dusra provider (naam likho) | MSG91 maana jayega, registration aap karoge | Asli users ka OTP | Founder, phir A3 (server env) |
| D3 | Grievance officer aap khud? Business naam, address, Play developer naam, GSTIN, support phone/email aur hours doge? **A** = haan, alag se bhejta hoon / **B** = abhi business naam nahi | Officer = founder; baaki `[[FILL]]`; mailbox maujood nahi maane | Legal pages, support, Razorpay, DLT, Play | Founder; docs (`docs/legal`); A1 (support number build mein) |
| D4 | Lawyer/CA se Terms, Privacy, Deletion review karwake publish karoge, users bulane se pehle? Lawyer ke 15 sawaal `LEGAL_VS_PRODUCT.md` (`launch-sheets` branch) mein hain. **A** = haan / **B** = baad mein | Publish nahi; DRAFT notice rahe; public launch nahi | Users ko invite karna, Play | Founder + lawyer; docs; A1 (app ka text) |
| D5 | `PILOT_CONFIRM_SHEET.md` ke prices aur pincodes final? **A** = haan / **B** = badlav likh kar bhejta hoon | Sheet jaisa | Data entry, pehli booking | Founder (Admin panel) |
| D6 | FixKaro GST registered hai? **A** = nahi, `gstPercent` 0 karo / **B** = haan, CA ka rate likho | Registered nahi tabhi 0%; CA se pucho (code mein aaj 18) | Sahi customer price, bill text | Founder (setting); A1 (tax label); A2 |

## Baaki (launch blockers ke baad, importance ke order mein)

**A = safe default maan lo. B = badlo (likh kar).**

| id | Sawaal | Safe default (A) | Kya ruka hai | Kaun badlega |
|---|---|---|---|---|
| D7 | S0 merge karke server se pehla admin (2-step ke saath) banayein? Review: `backend-admin-s0` MERGE-OK | S0 open task rahe | Admin web | A2; aap merge + command |
| D8 | Firebase (FCM) keys doge? | Partner app khula rakhein; phone karke job dein (W-01) | Job alerts | Founder, A3 |
| D9 | Pilot cash only: online payment aur YouPI dono OFF? | Dono OFF (online code mein ON hai, band karna padega) | Cash pilot ka safe start | Founder (setting) |
| D10 | Har partner ka asal mein kya check hota hai: ID, police, skills? | Sirf "ID documents checked" likhein, aur confirm karein ki har partner ki ID check hoti hai | App/web ke jhoothe daave | A1 |
| D11 | Police verification zaroori ya optional? (lawyer se bhi) | Optional; ID check saamne baith kar | KYC policy | Founder; docs |
| D12 | Cancel: partner nikalne se pehle free; nikalne ke baad customer ₹0, partner ko ₹50 aap doge? (P1, P2) | Haan; ₹50 haath se (company UPI) | Terms, cancel text | A1 (text); Founder (payout) |
| D13 | Partner pahunchne ke baad cancel: support se hi, partner ko ₹100? (P3) | Haan; "non-refundable" ki jagah "contact support" | Terms, refund text, support script | A1 (text); A2 (cancel rokna, PJ-02) |
| D14 | Customer na mile (10 min wait, 2 call): partner ko ₹150, customer ₹0? (P4) | Haan; app mein amount/date ka vaada nahi | Partner text, support | A1 |
| D15 | Partner na aaye: 1st warning, 2nd par 7 din off, customer ko ₹50 coupon? (P5) | Haan, haath se; paise ka penalty nahi | Partner terms | Founder; A1 ("₹99 penalty" text hatana) |
| D16 | Refund company UPI se 3 working days mein, ₹2,000 se upar senior admin? Company UPI ID? (P6) | Haan; app mein din ka number nahi: "refund bhejne par batayenge" | Refund text, support | A1; Founder |
| D17 | Cash jhagda: 24 ghante mein faisla, 48 ghante mein galat confirm void? (P7) | Haan, haath se; app mein void button nahi hai | Support script | Founder; A2 (button, baad mein) |
| D18 | Extra kaam ka paisa sirf app mein customer approve kare tabhi? (P8) | Haan | Terms, jhagde | A1 (text) |
| D19 | Cash total nearest ₹1 round? (P10) | Haan, haath se | Cash collection | Founder |
| D20 | Minimum order ₹249, travel credit sirf ₹299 se upar? (P11) | Haan, support rule; ₹199 wali 2 services ₹249 karein ya nuksaan maanein | Nuksaan wale jobs (PJ-14) | Founder (price list); A2 |
| D21 | Offer 30 min (slot 2 ghante se door) ya 5 min; no-show report slot ke 30 min baad? (P12) | Haan, abhi phone se sambhalein (code har offer 5 min) | Job miss hona | A2 |
| D22 | 30-din warranty mein parts aur kaunsi services? | Same problem par labour free; parts customer approve kare tabhi | Terms, app text | A1; docs |
| D23 | "Express" ka asli vaada kya hai? | Extra fee (booking se pehle dikhe) mein jaldi partner search; time/refund ka vaada nahi | App text | A1 |
| D24 | Asli referral reward aur offers kya hain? | Koi amount na dikhayein; sirf live coupons | App/web text | A1 |
| D25 | Partner payout kitne din mein, payout day, commission terms? | Time na likhein: "verified UPI/bank par bheja jayega" | Partner terms, training | A1; docs |
| D26 | CA se: TDS lagega? kaunsa section/rate? | "TDS may be cut; summary dekhein", rate nahi | Partner tax text, payout | Founder + CA; A1 |
| D27 | Stop rule: cancellation app 30%, runbook 25%. Kaunsa rahe? (`STOP_THRESHOLDS.md`) | Jo pehle lage wahi maanein | 72 ghante ka go/no-go | Founder; A2 ya docs |
| D28 | Data kitne din rakhein (ID, bookings, logs, backup), kahan, aur consent wapas kaise? | `[[FILL]]`; ID "sirf partner verify karne ke liye"; wapas support se | Privacy policy, Play Data Safety | Lawyer + Founder; A1; A3 |
| D29 | Play account personal ya organisation? | Personal (closed test chahiye) | Play schedule | Founder |
| D30 | Truecaller login pilot mein chahiye? | OFF; OTP chalta hai | Kuch nahi | Founder; partner app ke liye PR #83 merge (A1) |
| D31 | **Play reviewer sign-in** (`PLAY_STORE_PACK.md` section 3). **A** = production server par ek flagged test user: ek hi allowlisted number (server secret), khud ka random code, asli paisa ya asli partner ka data nahi, review ke baad apne aap band / **B** = alag review server, sirf internal/closed test build ke liye / **C** = abhi koi reviewer login nahi, Play production baad mein | **A** ka design, par banega aapki haan ke baad. Kyun: Play wala build sirf production server se baat karta hai, isliye account wahin chahiye; flag, ek number aur auto-band se risk chhota rehta hai. Demo phones ya fixed `000000` OTP kabhi nahi | Play review (public launch) | A2 (flag, wall-off, auto-band), A1 (phone + code screen), Founder (number, code) |

D31 note: ek number customer aur partner dono nahi ho sakta, isliye partner app ke review ko bhi chahiye to us app ka apna ek number.

## Play pack ke 5 blockers: kab tak

| # | Blocker | Kab tak |
|---|---|---|
| B1 | Account deletion doosre OTP user par fail ho sakta hai | **PILOT** |
| B2 | Bina app ke deletion request ka web page nahi | PUBLIC-LAUNCH |
| B3 | Chat mein report/block nahi | PUBLIC-LAUNCH |
| B4 | Reviewer sign-in nahi (D31) | PUBLIC-LAUNCH |
| B5 | Privacy aur deletion ke live URL, legal text mein `[[FILL]]` | PUBLIC-LAUNCH |

B5 ko PUBLIC-LAUNCH rakhne se D4 nahi badalta: users bulane se pehle legal review wala sawaal waisa hi khula hai.

## Security ke 5 sawaal (`AUTHZ_TEST_SPECS.md`)

Ye faisle likhne se code nahi badalta.

| id | Sawaal | Safe default (A) | Kya ruka hai | Kaun badlega |
|---|---|---|---|---|
| D32 | Poori ho chuki, paise wali booking dobara kholna? | Sirf ADMIN, reason + audit ke saath; refund apne aap nahi | M1 fix aur uska test | A2 |
| D33 | Founder limit se upar ka refund kaun kare? (Admin ka cancel-refund aaj limit check nahi karta: M1) | Aaj jaisa rule: limit ke upar sirf founder approve kare | M1 fix | A2 |
| D34 | Payout "paid" mark karne ke liye bank UTR zaroori? | Haan | M2 fix | A2 |
| D35 | Payout batches pilot mein chalayein? | Nahi; batch mat banayein (screen abhi band nahi hai) | M8 fix | Founder; A2 |
| D36 | Dobara onboarding: (1) blocked worker kare, ya (2) VERIFIED worker naye skills jode (audit O4: aaj bina review jud jaate hain)? | Dono mein sirf admin approval se; approval tak block na hate aur naya skill live na ho | O4 fix | A2 |

## Source notes

- "39-item list" repo mein nahi hai. `COPY_DECISIONS` naam ki koi file bhi kisi branch mein nahi mili; uski jagah `COPY_FIX_BATCHES.md` ke 15 founder sawaal (`copy-batches` branch) liye.
- Numbers `PILOT_POLICIES.md` aur `STOP_THRESHOLDS.md` se hain; sab **approval pending**.
- Baaki sources: `WAITING_ON_FOUNDER.md`, `../pilot-business/FILL_INVENTORY.md`, `PILOT_KNOWN_ISSUES_WORKAROUNDS.md`, `LEGAL_VS_PRODUCT.md`. Baaki `[[FILL]]` field (URLs, video, police station waghera) `FILL_INVENTORY.md` ke form mein bharein.
