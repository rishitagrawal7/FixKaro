# Privacy data-flow audit

| | |
|---|---|
| Date | 2026-12-23 |
| Base | `origin/main` @ `5395570` |
| Method | Code traced, not documents. **Nothing was run.** Four reviewers, then an adversarial pass on the high-risk items |
| Data | `PRIVACY_DATAFLOW_AUDIT.csv` (mismatches and data inventory) |

**This is not legal advice.** It compares code with draft documents. Every wording change below is a **DRAFT for lawyer/CA review**. "DPDP-style duties" means the rights and promises the draft policy itself makes.

**CONFIRMED** = the code was read. **SUSPECTED** = inferred or depends on a build, SDK or live site.

## Verdict

**Do not submit to Play or invite real users on today's text and code.** Three things to fix first:

1. **Account deletion (PV-01).** It should fail for every person after the first who logged in by OTP, and their files are deleted before it fails. Read in code, not yet reproduced: **reproduce it with two test users before and after the fix.**
2. **Worker consent and policy link (PV-03, PV-04).** A store review is likely to flag both.
3. **The documents still have `[[FILL]]`** (entity, grievance officer, retention, URLs) and promise things the code does not do (18+, deletion on the website, consent withdrawal).

## 1. Mismatches, ranked by risk

| # | ID | Severity | Risk | Mismatch | Code | Told to users | Basis | Second pass | Owner |
|---|---|---|---|---|---|---|---|---|---|
| 1 | PV-01 | High | user-harm / legal | Account deletion should fail for every OTP user after the first, after their files are already deleted | account-erasure.service.ts:136-171; rate_limit_records.key is unique and rows are never deleted | DATA_DELETION.md:9-21 (in-app deletion is immediate) | CONFIRMED by reading; not reproduced | Held | Agent 2 |
| 2 | PV-02 | High | user-harm | Files are deleted before the database transaction; a late blocker or error keeps the account but loses its files | account-erasure.service.ts:285-305 | DATA_DELETION.md:21 (refused while something is open) | CONFIRMED | Held | Agent 2 |
| 3 | PV-03 | High | store rejection / legal | Worker app has no privacy-policy link and records no consent at login, registration or ID upload | worker_login_screen.dart:166; worker_registration_screen.dart:202; worker_kyc_screen.dart:80-85 | PRIVACY_POLICY.md:108 (withdraw consent); Play requires an in-app policy link | CONFIRMED | Narrowed: unlinked 'Partner Terms' text exists | Agent 1 + Agent 2 |
| 4 | PV-04 | High | store rejection | No in-app disclosure before the worker location prompt (tracking continues in a foreground service) or before notification prompts | worker_location_service.dart:206-215,350-353; main.dart:66 | PERMISSIONS_JUSTIFICATION.md 'Location disclosure' ([[FILL]]); PRIVACY_POLICY.md:39 | CONFIRMED | Held | Agent 1 |
| 5 | PV-05 | High | legal | Full phone numbers are written to server logs | auth.controller.ts:295; worker.controller.ts:226 (redact list covers body.phone only) | PRIVACY_POLICY.md:46,102 (log contents not stated) | CONFIRMED | Held | Agent 2 |
| 6 | PV-06 | High | legal / user-harm | Customer deletion keeps the worker's job-proof photos of the customer's home | account-erasure.service.ts:97-127 (job proofs deleted only for the worker) | DATA_DELETION.md:31-44 (not listed as kept) | CONFIRMED | Held | Agent 2 + docs |
| 7 | PV-07 | High | legal | Worker support-ticket photos are never deleted | worker_support_screen.dart:74-91,338; upload.routes.ts; erasure list has no such reference | PRIVACY_POLICY.md:40; DATA_DELETION.md:31-38 | CONFIRMED | Narrowed: URL sits in ticket text, file still stays | Agent 2 |
| 8 | PV-08 | High | legal / store | 18+ is promised; the server never checks age, customers are never asked, and Data Safety says '18+ check' | worker.controller.ts:554,818 (date of birth optional, unchecked); only client check worker_validators.dart:61-70 | PRIVACY_POLICY.md:112; TERMS.md:15; PLAY_STORE_DATA_SAFETY.md:33 | CONFIRMED | Held | Agent 2 + Agent 1 |
| 9 | PV-09 | High | legal | Uploaded Aadhaar images show the full number; only the typed number is masked | kyc-number.ts:19-25 (number); KYC images stored as uploaded | DATA_SAFETY_ANSWERS.md:49; web/privacy-policy.html ('only the last four digits') | CONFIRMED | Narrowed: number masked, image not | Founder + Agent 2 |
| 10 | PV-10 | High | store rejection | The privacy and terms links in customer login point to paths the repo's hosting config does not serve | customer_login_screen.dart:281-285; web/_redirects:1; web/vercel.json | Data Safety 'Deletion URL' and policy URL are [[FILL]] | CONFIRMED for repo configs; live site unchecked | Held | Agent 1 / Agent 3 |
| 11 | PV-11 | Medium | legal | Consent choices are not saved: notification and email toggles do nothing; there is no withdraw function | customer-profile.controller.ts:81-82,207-208; customer_web_profile_view.dart:284 | PRIVACY_POLICY.md:108 | CONFIRMED | - | Agent 2 + Agent 1 |
| 12 | PV-12 | Medium | legal | No way to get a copy of your data in the app; the admin export is partial and no request is ever executed | customers-360.controller.ts:456-520 | PRIVACY_POLICY.md:108 ('ask to see') | CONFIRMED | - | Agent 2 / Founder |
| 13 | PV-13 | Medium | legal | No Grievance Officer anywhere in the apps; the support phone is a placeholder | support_config.dart:9-11; strings_customer.dart:880 | PRIVACY_POLICY.md:108; TERMS.md Complaints | CONFIRMED | - | Founder + Agent 1 |
| 14 | PV-14 | Medium | user-harm | A worker with Rs 0.01 to Rs 499.99 unpaid earnings, or a deactivated account, can never delete | account-erasure.service.ts:108-109; worker.controller.ts:3276-3281; auth.middleware.ts:142 | DATA_DELETION.md:21-29 | CONFIRMED | - | Agent 2 + docs |
| 15 | PV-15 | Medium | legal | A backup restore brings erased people back, and backup retention is not stated | deploy/staging/backup.sh:59-90; no re-apply of ACCOUNT_ERASED | DATA_DELETION.md:50; PRIVACY_POLICY.md:101 | CONFIRMED | - | Agent 3 + docs |
| 16 | PV-16 | Medium | legal | Consent record is missing for customer web and checkout sign-in; OTP consent is written before the number is proven | customer_auth_gate.dart:127; customer_web_auth_modal.dart:81; auth.controller.ts:270-279 | PRIVACY_POLICY.md:108 | CONFIRMED | - | Agent 1 + Agent 2 |
| 17 | PV-17 | Medium | store accuracy | Policy says website deletion works; QR web sessions are always refused, OTP web sessions when step-up is on | step-up.service.ts:186 | DATA_DELETION.md:11 | CONFIRMED | Narrowed to those cases | docs |
| 18 | PV-18 | Medium | legal | Records that hold personal data are never purged (OTP, rate limits with IP and phone, audit, login history) | jobs/scheduler.ts (no purge) | PRIVACY_POLICY.md:102 ([[FILL]]) | CONFIRMED | - | Agent 2 |
| 19 | PV-19 | Medium | store accuracy | Unauthenticated events endpoint accepts any userId and properties; erasure never touches AppEvent | b16-app-control.controller.ts:116-121 | DATA_SAFETY_ANSWERS.md:63 (apps do not call it: true) | CONFIRMED | - | Agent 2 |
| 20 | PV-20 | Low | store accuracy | 'All data encrypted in transit': release builds also allow cleartext to development addresses | res/xml/network_security_config.xml:11-16 | DATA_SAFETY_ANSWERS.md:12 | CONFIRMED | - | Agent 1 |
| 21 | PV-21 | Low | store accuracy | Unused permissions: location and foreground service in admin, foreground service in customer; NFC and basic phone state merged from the payment SDK | android manifests; merged build of an older checkout | PERMISSIONS_JUSTIFICATION.md | CONFIRMED (source); merged rows SUSPECTED | - | Agent 1 |
| 22 | PV-22 | Low | legal | Crashlytics collects by default with no opt-out; raw exception text is sent | firebase_crash_reporting.dart:14-28; no manifest toggle | DATA_SAFETY_ANSWERS.md:38 (says no in-app control: true) | CONFIRMED code; SDK default SUSPECTED | - | Agent 1 |
| 23 | PV-23 | Low | undisclosed recipient | Banner images fall back to images.unsplash.com, which receives the phone's IP | app_config_service.dart:41 | PRIVACY_POLICY.md:66-80 (not listed) | CONFIRMED | Narrowed: only when the config fetch fails | Agent 1 |
| 24 | PV-24 | Low (Android pilot) | iOS release | iOS has no camera or photo usage strings | ios/Runner/Info.plist:69-72 | - | CONFIRMED | - | Agent 1 |

## 2. Rights flows in short

| Right | What really happens |
|---|---|
| See / export | No self-service. Admin export is partial (name, phone, email, addresses, 50 bookings); none for workers |
| Correct | Name, email, addresses; worker profile fields. **Phone number cannot be changed** |
| Erase | In-app delete for customers and workers. Refused with open bookings or jobs, disputes, pending refunds, unsettled cash or unpaid earnings. No admin route for someone who cannot use the app |
| Erasure, customer with an open booking | Refused. Nothing is changed |
| Erasure, worker with unsettled cash or earnings | Refused; below Rs 500 the worker is stuck (PV-14) |
| Kept after erasure | Bookings, payments, ledger, cash and payout records, star ratings, city/state/PIN, and more tables than the policy lists (section 7) |
| Withdraw consent | No function |
| Complain | No grievance officer in the apps |

## 3. Fix prompts

### Agent 2 (backend)

> 1. `backend/src/services/account-erasure.service.ts`: before the phone/email sweep, delete the person's `rate_limit_records` rows (all keys containing their phone). Delete stored files only **after** the database transaction commits. Add a real-database test: two users each request an OTP, then both delete successfully; a blocked deletion keeps its files.
> 2. Same service: also delete job-proof photos of the erased customer's bookings, and worker support-ticket uploads. Save the upload reference on the ticket so it can be found.
> 3. Log `phoneLast4`, not `phone` (`auth.controller.ts:295`, `worker.controller.ts:226`); add `phone` to the logger redact list in `app.ts`.
> 4. Require a date of birth of 18 or more at worker registration (`worker.controller.ts:554, 818`). Store a consent record (version, time) at worker signup, ID upload, and customer sign-in after the OTP is verified.
> 5. Save the notification and email preferences; require a signed-in user on `/api/v1/public/events` or remove it.
> 6. Let a worker with less than the minimum payout, or a deactivated account, still delete (office settles the balance first); add an admin-initiated erasure route.
> 7. Add a daily purge for expired OTP and rate-limit rows. Ask the founder before choosing audit-log retention.

### Agent 1 (Flutter)

> 1. Worker app: add privacy-policy and terms links on login and registration, and a consent checkbox before the first ID upload stating what is collected, why, and how to delete it (English and Hindi).
> 2. Before the first location request (worker: before going on the way) show a short explanation screen: location is shared with the customer while you travel, including with the app in the background, with a notification. Do the same, shorter, before the notification prompt; do not ask a customer for notifications before login.
> 3. Point `/privacy` and `/terms` links to pages that exist. Add Grievance Officer and support contacts from config; remove the placeholder number.
> 4. Release builds: move the cleartext development addresses to the debug config. Remove location and foreground-service permissions from the admin and customer flavors if unused. Set the Unsplash fallback to a bundled image.
> 5. Ask customers to confirm they are 18 or above at sign-up.

## 4. Document corrections (DRAFT, for lawyer/CA review)

| File | Now | Suggested replacement wording |
|---|---|---|
| PRIVACY_POLICY.md, Professionals table | "Identity document type and number ..., document images" | "Identity document type and number (for Aadhaar we store only the last four digits of the typed number; **the photo you upload shows the whole card**, so you may cover the first eight digits before uploading), document images, certificates" |
| PRIVACY_POLICY.md, section 4 table | (no row) | "Image host (images.unsplash.com) | Your phone's IP address, only if our app settings cannot be loaded | Show placeholder images" — or remove the fallback and add nothing |
| PRIVACY_POLICY.md, section 7 | "Your account data is kept until you delete your account." | "Your account data is kept until you delete your account. Some safety, security and sign-in records (which can include your phone number and IP address) are kept for [[FILL: period]]. Backups are kept for up to [[FILL: about 3 months]]." |
| PRIVACY_POLICY.md, section 8 | "Use the app or write to the Grievance Officer." | "To see a copy of your data, to withdraw consent, or to nominate someone, write to the Grievance Officer. You can correct your name, email and addresses in the app. To change your mobile number, contact us." |
| DATA_DELETION.md, "How to delete" | "Customer website: sign in → Profile → Delete account." | "Customer website: you may be asked to delete from the Android app instead. If you cannot, write to [[FILL]]." |
| DATA_DELETION.md, "It is refused" | (workers) | Add: "a professional with earnings below the minimum payout must ask us to settle them first." |
| DATA_DELETION.md, "What is kept" | (no line) | "Photos a professional took to show finished work at your address may be kept for [[FILL]]" **only until PV-06 is fixed**; then delete the line |
| DATA_DELETION.md, "What is kept" | "Copies in backups until they expire" | "Copies in backups until they expire (up to [[FILL]]). If we restore a backup, we delete your data again." (only once that step exists) |
| TERMS.md:15 and both documents | "You must be 18 or above." | Keep the rule, add: "You confirm your age when you sign up." (after the apps ask) |
| DATA_SAFETY_ANSWERS.md:12 | "Release config blocks cleartext except localhost and development addresses" | Fix the build (Agent 1 item 4), then: "Yes" |
| DATA_SAFETY_ANSWERS.md, Worker "government ID" | "(Aadhaar: last 4 digits only)" | "(typed Aadhaar number: last 4 digits; uploaded card images are stored as taken)" |
| PLAY_STORE_DATA_SAFETY.md:33 | "Registration, 18+ check" | "Registration" until the server checks age |

## 5. Founder checklist: Play Console Data Safety answers (from the code)

DRAFT. Check against the signed release build before submitting.

**Overview**
- Collects or shares user data: **Yes**
- Encrypted in transit: **Yes**, after the development addresses are removed from the release config
- Users can request deletion: **Yes** — submit only after PV-01 is fixed and tested
- Deletion URL and privacy policy URL: **must open in a browser** (not published today)

**Collected (not "shared", if the lawyer agrees service providers and the assigned person do not count)**

| Data type | Customer | Worker | Required | Purpose |
|---|---|---|---|---|
| Name, phone | yes | yes | yes | account, functionality, security |
| Email | yes | yes | no | account |
| Address | yes | yes | yes | functionality |
| Approximate and precise location | yes, optional | yes, during jobs, also in background | worker: yes | functionality |
| Date of birth, gender | no | yes | confirm which are required | account |
| Government ID (number and images) | no | yes | yes | fraud prevention, compliance |
| Financial: bank/UPI, earnings | no | yes | for payouts | functionality |
| Purchase history; payment info via Razorpay | yes | no | purchase yes, payment no | functionality |
| Photos | review photos | ID, profile, job, support | worker ID: yes | functionality |
| Files (PDF certificate or ID) | no | yes | no | compliance |
| Messages, reviews, tickets, safety alerts | yes | yes | no | functionality |
| Crash logs, diagnostics | yes | yes | yes | app stability |
| Device or other IDs (push token, device id, Firebase installation id) | yes | yes | yes | functionality, security |

**Not collected:** contacts, SMS, call logs, microphone, videos, calendar, health, web history, installed apps, advertising ID.

**Also before submitting**
- [ ] Decide whether OpenStreetMap, the PIN-code service and Truecaller count as "sharing" (lawyer).
- [ ] Declare the location foreground service for the worker app, with the video.
- [ ] Confirm the merged manifest of the release bundle (NFC, phone state come from the payment SDK).
- [ ] Target audience: 18 and over.


## 6. Data inventory

B = `backend/src`, F = `lib/features`, sch = `backend/prisma/schema.prisma`.


Path keys: F=lib/features, B=backend/src, C=B/controllers, S=B/services, sch=backend/prisma/schema.prisma, ER=S/account-erasure.service.ts.
Status is CONFIRMED (code read) unless a cell says SUSPECTED.

Defaults that apply to every row (not repeated below):
- Encryption: DATA_ENCRYPTION_KEY covers ONLY WorkerPaymentMethod.details for bank accounts and PayoutBatchItem.bankAccountEnc (B/utils/data-encryption.ts; C/worker.controller.ts:2859). Everything else is plaintext at column level ("plain").
- Backups: pg_dump of the whole DB (deploy/staging/backup.sh:41): local 14 days, bucket 30 days plus first dump of each of the last 3 months (backup.sh:59-90, backup.env.example:10-16). The dump is not encrypted by the script. Every DB item is in it. Production backup setup: not seen in repo (SUSPECTED same).
- Analytics: app AnalyticsService is a no-op (lib/core/services/analytics_service.dart:26-28; `grep firebase_analytics pubspec.yaml` = none).
- Crashlytics: Android release only, sends error+stack+reason (lib/core/services/firebase_crash_reporting.dart:15-28; main.dart:65, worker_main.dart:55). `grep setUserIdentifier|setCustomKey lib` = none. PII inside exception text: SUSPECTED.
- Server logs: Fastify logger B/app.ts:88-131; default request log carries IP and URL (library default, SUSPECTED). Docker log options deploy/staging/docker-compose.yml:6.
- No retention job: B/jobs/scheduler.ts has no delete/purge (grep "delete|retention|purge|prune" = none).
- Erasure "sweep" (ER:128-160) regex-replaces the person's own phone and email in all text/varchar/json/jsonb public columns. It does not remove names, addresses, or text[] columns.
- Staff access: RBAC default-deny hook B/routes/admin.routes.ts:281-345; role grants B/utils/rbac.helper.ts:70-175. SUPER_ADMIN reads everything (admin.routes.ts hook).

### Inventory

| item | role | entry (Flutter) | stored (column, schema line) | protection | readable by | deletion / retention | logs/audit/analytics/crash/backup | third party |
|---|---|---|---|---|---|---|---|---|
| Phone | all | F/profile/presentation/customer_login_screen.dart:198; F/worker/presentation/worker_login_screen.dart:118; lib/core/network/auth_repository.dart:70 | User.phone sch:79; OtpVerification.phone sch:119; RateLimitRecord.key sch:3143 | plain; masked in most admin lists (C/admin.controller.ts:704,2026,4357) | self; admin reveal C/customers-360.controller.ts:201, C/workers-360.controller.ts:615, C/governance.controller.ts:412; UNMASKED in admin identity C/admin.controller.ts:3077,3145 (staff phones) and cash-collection.controller.ts:127,189 | User.phone replaced ER:262; sweep ER:128 | LOGGED: C/auth.controller.ts:295, C/worker.controller.ts:226 (redact list covers body.phone only). Audit TERMS_CONSENT C/auth.controller.ts:270-278 (stripped on erasure ER:230). Audit list shows "User (phone)" C/admin.controller.ts:1954 area | SMS gateway/MSG91 (S/sms.service.ts:161-163,199); Razorpay prefill (F/booking/data/payment_repository.dart:413-414); Truecaller |
| Email | customer, worker, staff | F/profile/presentation/profile_screen.dart:534; F/worker/presentation/worker_registration_screen.dart:324 | User.email sch:80 | plain; masked in lists (customers-360:535; workers-360:103) | self; reveal routes as above; DPDP export customers-360:456 | ER:262 null; sweep | backups; DB audit copies possible | Razorpay prefill payment_repository.dart:415 |
| Name (customer) | customer | profile_screen.dart:527 | CustomerProfile.fullName sch:215 | plain; worker gets first name only (C/worker.controller.ts:1821,2049) | admin lists; customers-360:123; CSV full name customers-360:524-535 | ER:247 'Deleted Customer'; SOS name ER:210. Names in InvoiceTaxDocument.customerName sch:1677, ReviewModerationRecord sch:1963, ServiceWaitlistRecord sch:1984, CustomerAmcSubscription sch:1576, DataSubjectPrivacyRequest sch:1826 are NOT in the erasure list | audit newState on admin edits (customers-360 CUSTOMER_PROFILE_UPDATED) | Crashlytics no |
| Name (worker/admin) | worker, admin | worker_registration_screen.dart:305; worker_profile_view.dart:895 | WorkerProfile.fullName sch:241; AdminUser.fullName sch:285 | plain | customer of booking (S/customer-booking-view.service.ts:100-108); admin | ER:254 'Deleted Professional'; payoutBatchItem/workerAdjustment ER:214,218; other copies (workerName sch:2008,1733) not listed | audit actorName | none |
| Address text (customer) | customer | F/booking/presentation/address_form_sheet.dart:642-679,337-342 | Address.houseFlat..pincode sch:433-438; WebBookingHold.payload sch:183 | plain | owner B/routes/address.routes.ts:12-16; assigned worker (job detail, C/worker.controller.ts:1800-1830); admin customers-360:201 | ER:197 blanks houseFlat/streetArea/landmark/lat/lng (city, state, pincode KEPT); holds ER:187; unconfirmed holds purged after 1 day (C/web-booking-hold.controller.ts:95) | idempotency responses (24h TTL); backups | none directly |
| Recipient name/phone on address | customer | select_address_screen.dart:179-180,242-254 | no server column (Address sch:429-445) | n/a | n/a | n/a | SUSPECTED device-only / dropped by server | none found |
| Lat/lng (customer) | customer | F/home/data/location_service_platform.dart:37,64; F/booking/presentation/map_location_picker_screen.dart | Address.latitude/longitude sch:439-440 | plain, full precision | owner; assigned worker; admin | ER:197 null | backups | Nominatim (map_location_picker_screen.dart:134; location_service_web.dart:116); Google Maps SDK (map view) |
| PIN code lookup | customer | home / address form | not stored by lookup | n/a | n/a | n/a | n/a | api.postalpincode.in (F/home/data/pin_code_service.dart:103) |
| Worker live location (trail) | worker | F/worker/services/worker_location_service.dart:188,223 (foreground notification :210) -> worker_api_client.dart:267 | WorkerProfile.currentLat/Lng sch:251-252 (latest only); trail is returned/memory, no history table (C/worker.controller.ts:5940-5965) | plain | customer of active booking GET /bookings/:id/tracking (B/routes/booking.routes.ts:42; C/booking.controller.ts:1086); admin | ER:258 null; no expiry while active | not audited (arrival audit stores distance/mock flag only, C/worker.controller.ts:6085-6105) | Google Maps in customer app |
| Gender, DOB | worker | worker_registration_screen.dart:95,202; worker_api_client.dart:182-183 | WorkerProfile sch:243-244 | plain | self; admin workers-360:130 | ER:258 null | backups; audit copies of admin edits SUSPECTED | none |
| Worker home address/city/PIN | worker | worker_registration_screen.dart:90; worker_api_client.dart:184-186 | WorkerProfile sch:245-247; WorkerServiceAreaRecord sch:783 | plain | self; workers-360 reveal :615 | ER:254,258 null; ServiceAreaRecord not cleared | backups | none |
| Profile photo | worker | worker_profile_view.dart:50; worker_registration_screen.dart:53,131 | WorkerProfile.avatarUrl sch:242; file avatars/<uid>/ | private bucket, 900s signed URL (S/file-storage.service.ts:23-44; B/utils/storage-urls.ts:20-24) | self; booking customer (customer-booking-view:103); admin | file+column ER:104,254 | backups hold URL only | Firebase/GCS Storage |
| Job proof photos (customer premises) | worker | F/worker/presentation/worker_task_details_screen.dart:1944-1958 | WorkerJobProof.fileUrl sch:725 | signed URL; EXIF stripped on mobile (worker_photo_service.dart:31), original sent if compression fails (:53) | worker; booking customer (view service photos); admin proof queue C/b15-admin.controller.ts:180 | ONLY on worker erasure (ER:108,191). Customer erasure does NOT delete them | backups (URL) | Firebase Storage |
| Review photos | customer | F/booking/presentation/rating_review_dialog.dart:99; F/booking/data/review_photo_upload_service.dart:33-51 (no compress/EXIF strip seen) | WorkerRating.photoUrls sch:813 | signed URL | owner; admin moderation; worker SUSPECTED | files+column ER:111,199; uploaded but never submitted files are orphaned | backups | Firebase Storage |
| Support photos | worker | F/worker/presentation/worker_support_screen.dart:74-91 | file support-tickets/<uid>/ only: createSupportTicket sends no photo URL (worker_api_client.dart:845-865) | signed URL (never issued) | nobody via app | NEVER deleted: not referenced by any row, so ER:97-120 cannot find them | none | Firebase Storage |
| KYC images / Aadhaar, PAN etc image | worker | F/worker/presentation/worker_kyc_screen.dart:81,96,159-162 | WorkerKycDocument.documentUrl sch:764; WorkerCertificate.documentUrl sch:1023 | private bucket, signed URL; image NOT masked (full Aadhaar visible in image); PDF allowed | self (B/routes/worker.routes.ts:175); admin KYC (B/routes/admin.routes.ts:475,537; workers:kyc) | files+rows on erasure ER:108,191; NONE while account exists or after rejection | backups (URL) | Firebase Storage |
| ID document number | worker | worker_kyc_screen.dart:395 (preview masked :26) | WorkerKycDocument.documentNumber sch:763 | Aadhaar stored as last 4 (B/utils/kyc-number.ts:19-25); PAN/DL/passport/voter ID stored FULL, plain | self; KYC admin (list shows last 4, C/admin.controller.ts:2806) | row deleted ER:191 | body.documentNumber redacted app.ts | none |
| Payout UPI / bank / IFSC / holder | worker | F/worker/presentation/worker_earnings_payout_screen.dart:192-297; worker_api_client.dart:407-422 | WorkerPaymentMethod sch:2287-2295; PayoutBatchItem sch:2838-2845 | bank no. AES-256-GCM; UPI id, IFSC, holder name plain | owner masked (worker.controller:2769); admin masked (workers-360:18); full account only in bank CSV C/money-hub.controller.ts:767-790 | methods ER:191; batch items ER:214; YouPI statement/bank copies NONE | body fields redacted app.ts; export audited | bank transfer file (manual) |
| Customer saved payment method | customer | not traced | CustomerPaymentMethod sch:1149-1155 (maskedDetails, providerToken) | masked; token plain | owner C/payment.controller.ts:1392 | ER:184 | backups | SUSPECTED Razorpay token |
| Device id / label / user-agent | all | lib/core/network/step_up_coordinator.dart:51-80; api_client.dart:66 | RefreshToken.deviceId/deviceLabel sch:140-141 (label falls back to user-agent, S/session.service.ts:33) | plain | self session list; admin C/admin-user-sessions.controller.ts | rows ER:180; expired tokens: no purge job | OTP daily cap takes device id (C/worker.controller.ts:186) | none |
| WorkerDevice (model, multi-account flag) | worker | no creator found (grep "workerDevice.create|upsert" = none) | WorkerDevice sch:3657-3664 | plain | admin C/b16-app-control.controller.ts:460 | ER:191 | - | none |
| FCM token | customer, worker | F/profile/services/customer_fcm_service.dart:69,89; F/worker/services/worker_fcm_service.dart:91 | DeviceFcmToken.token sch:2244-2248 | plain | server only | ER:181; logout C/auth.controller.ts:720; UNREGISTERED S/push.service.ts:63 | backups | Firebase FCM (push.service.ts:27-36) |
| IP address | all | implicit | AuditLog.ipAddress sch:626 and newState.ipAddress; AdminSession sch:2935; AdminLoginHistory sch:2951; PiiRevealLog sch:3001; RateLimitRecord.key (otp:req:ip etc C/auth.controller.ts:228); WebLoginPairing.creatorIpHash (hashed) sch:161 | plain except QR hash | admin audit (audit:view), governance export C/governance.controller.ts:707 | own audit rows nulled ER:222,230; admin history/rate-limit NONE | server request log | Razorpay/Maps/Nominatim/Truecaller SDK see client IP (SUSPECTED) |
| Audit rows copying PII | all | server | AuditLog.oldState/newState sch:624-625 | plain JSON | GET /admin/audit-logs (admin.routes.ts:516) | own-actor/own-entity rows blanked ER:222; rows by admins about the person with entityType CUSTOMER and entityId = profile id are covered via entityId; other copies only phone/email swept | no retention limit | none |
| Booking chat | customer, worker | F/booking/presentation/chat_screen.dart:146; worker_job_chat_screen.dart:325 (photo send disabled in UI :173) | BookingChatMessage.messageText/attachmentUrl sch:1108-1109 | plain; phone numbers hidden in worker.controller:5831 send; API accepts any http/data URL for photo (:8239) | booking parties + ADMIN C/worker.controller.ts:5745-5775; moderation C/support-safety.controller.ts:803 | ER:200 (worker erasure blanks only own messages) | backups | none (push carries no chat text in calls seen) |
| Support tickets / messages / disputes / warranty | customer, worker | worker_support_screen.dart:189; F/booking/presentation/report_issue_sheet.dart:526; warranty_claim_sheet.dart:340 | WorkerSupportTicket sch:844-849; WorkerSupportMessage sch:870; CustomerSupportTicket sch:884-896; WarrantyClaim sch:1303-1306 | plain | owner; support staff C/support-safety.controller.ts:72 | ER:202-208; open complaint blocks deletion ER:44-66; else NONE | backups | none |
| SOS incidents (incl. location) | customer, worker | F/booking/presentation/safety_sheet.dart:36-45; worker_task_details_screen.dart:168; worker_main_navigation.dart:138 | CustomerSosIncident sch:2026-2038; worker SOS also writes lat/lng into WorkerSupportTicket.description (C/worker.controller.ts:6222-6226) and AuditLog.newState (:6275-6290) | plain | admin C/support-safety.controller.ts:597; admin.routes.ts:3336 | ER:209-210, ticket ER:202, audit ER:222 | audit; backups | provider is a stub that returns true, sends nothing (S/sos-alert.service.ts:14-24) |
| Emergency contact phone | worker | worker_api_client.dart:1091-1105 (UI passes none at call sites seen) | only in AuditLog.newState.notifications[].to (C/worker.controller.ts:6263-6290); falls back to env default | plain | audit viewers | ER:222 (own actor) | audit | stub only |
| Ratings / review text / tags | customer -> worker | rating_review_dialog.dart:319; booking_repository.dart:1140-1155 | WorkerRating sch:805-813 | plain | worker C/worker.controller.ts (GET /worker/ratings, routes:235); admin moderation | customer erasure ER:199 blanks text/tags/photos; score kept | backups | none |
| Booking history, money | customer, worker | booking flow | Booking sch:457-511; Payment sch:536; FinancialLedger; CashCollection; CashRefund sch:3732 | plain ids | parties; admin | KEPT (ER header lines 1-7); cancellationReason/notes blanked ER:198,211 | backups | none |
| OTP records | customer, worker | otp screens; worker_api_client.dart:117-127 | OtpVerification sch:117-124 | otpHash hashed; phone plain | server only | only on erasure ER:182 or failed send; otherwise NONE (rows accumulate) | phone logged (above) | SMS provider |
| Job start/end codes | customer | tracking screen | Booking.startJobOtpEnc/Hash sch:496-502 | encrypted (server key, not DATA_ENCRYPTION_KEY; S/service-otp.service.ts:159-166) | customer | NONE | - | none |
| Truecaller profile | customer, worker | F/auth/truecaller/truecaller_login.dart:113 (scopes openid, phone) | only verified phone -> User.phone; audit phoneLast4 + IP (C/truecaller-auth.controller.ts:42-54,133); TERMS_CONSENT :138 | code/token not stored | audit viewers | as phone/audit | audit | Truecaller: authorizationCode, PKCE verifier, client id (S/truecaller.service.ts:62-84) |
| Consent record | customer | customer_login_screen.dart:115 (timestamp set by app) | AuditLog TERMS_CONSENT (auth.controller.ts:270-278), written at OTP request; Truecaller :138 | plain | audit viewers | phone/IP stripped ER:230 | - | none. Worker login: `grep consentTimestamp` finds no worker path (no record) |
| Consent prefs / privacy requests | customer | no app screen found | CustomerConsentPreference sch:1802; DataSubjectPrivacyRequest sch:1822 | plain | staff customers-360:123; DSR created only by staff :484 | not in ER list | - | none. admin.routes.ts:3922-3933 consent store is in-memory |
| Gateway ids / webhook payloads | customer | Razorpay checkout | Payment.gatewayOrderId/PaymentId sch:540-541; PaymentEvent.payload sch:562; WebhookEventLog.payload sch:2263 | raw Razorpay payload stored unfiltered (C/payment.controller.ts:1045-1062), may include contact/email/VPA (SUSPECTED) | finance admin (admin.controller.ts:2901 sanitizes view) | phone/email swept only; VPA etc NONE | backups | Razorpay |
| Bank statement rows (payer name/UPI in narration, includes third parties) | payers | admin upload | YoupiStatementLine.utr/description sch:3774-3779 (500 chars, S/youpi-reconciliation.service.ts:98-127) | plain | finance admin C/youpi-admin.controller.ts | NONE (sweep removes only the erased user's phone/email) | backups | none |
| App events | any | trackAppEvent defined (lib/core/services/app_config_service.dart:318-335), no caller found | AppEvent sch:3671 (userId, properties) | plain | admin | NONE, not in ER | - | POST /api/v1/public/events is UNAUTHENTICATED and accepts any userId/properties (C/b16-app-control.controller.ts:116-121) |
| Idempotency responses (may hold PII) | all | X-Idempotency-Key | IdempotencyRecord.responseBody sch:3158 | plain | server only | ER:182; 24h TTL but row removed only on reuse (S/request-idempotency.service.ts:18,71) | backups | none |
| Admin credentials / 2FA / IP | admin | admin app | AdminUser.passwordHash sch:287; AdminTotp.secret sch:3012; AdminSession/LoginHistory sch:2930-2954 | hash; TOTP "base32 encrypted" per comment, not verified (SUSPECTED) | super admin, governance export :707 | NONE | audit | none |

### Third parties: what leaves the system

| party | fields | from |
|---|---|---|
| MSG91 | phone digits, OTP, template id, auth key | B/services/sms.service.ts:196-208 |
| Generic SMS gateway | phone, OTP message, sender id, DLT ids | S/sms.service.ts:154-168 |
| Firebase FCM | device token, title, body, data (type, bookingId) | S/push.service.ts:27-36; callers C/qr-login.controller.ts:136 (browser label), C/web-booking-hold.controller.ts:75, C/worker.controller.ts:8361 |
| Firebase/GCS Storage | file bytes (KYC, avatar, proof, review, support), path containing userId/bookingId | S/file-storage.service.ts:44-92; B/routes/upload.routes.ts |
| Firebase Crashlytics (Android release) | crash, stack, reason, SDK install/device data (SDK default, SUSPECTED) | lib/core/services/firebase_crash_reporting.dart:20-28 |
| Firebase Analytics | nothing (no package) | pubspec.yaml |
| Google Maps SDK | viewed coordinates, device/SDK data | F/booking/presentation/active_booking_tracking_screen.dart:1393; booking_tracking_sheet.dart:484; map_location_picker_screen.dart:205 |
| Google Maps web link | lat,lng in URL | lib/core/network/api_config.dart:77 |
| OpenStreetMap Nominatim | exact lat,lng + client IP | F/booking/presentation/map_location_picker_screen.dart:134-137; F/home/data/location_service_web.dart:116 |
| api.postalpincode.in | PIN code + client IP | F/home/data/pin_code_service.dart:103 |
| images.unsplash.com | client IP (default banner images) | lib/core/services/app_config_service.dart:41 |
| WhatsApp (wa.me), dialer, mail | user-initiated | lib/core/config/support_config.dart:38-71 |
| Truecaller | SDK on device (openid, phone); server: client id, code, verifier, token | F/auth/truecaller/truecaller_login.dart:113; S/truecaller.service.ts:62-84 |
| Razorpay | server: amount, bookingId, refund reason; client: phone, email prefill | S/razorpay.service.ts:74-86,147-160; F/booking/data/payment_repository.dart:413-415 |
| YouPI | orderId, amount, "FixKaro booking <reference>" (no phone/name) | S/youpi.service.ts:196-212; C/youpi.controller.ts:221 |
| Backup bucket (S3-compatible, Lightsail) | full DB dump | deploy/staging/backup.sh:41-56 |


## 7. Consent, rights and erasure trace

### 1. Consent capture points
| Point | App code | Notice shown | Server stores | St |
|---|---|---|---|---|
| Customer login screen, OTP | lib/features/profile/presentation/customer_login_screen.dart:115, :261-285 | "By requesting OTP you agree" + links fixkaro.in/terms, /privacy | AuditLog TERMS_CONSENT {phone, client consentTimestamp, IP}, actorId null, written at request-otp, before OTP proves the number (ctl/auth.controller.ts:270-279, errors swallowed; field optional :36). No terms version | C |
| Customer sign-in sheet (checkout, address, bookings) | customer_auth_gate.dart:127 | none | no consent row (no timestamp sent) | C |
| Customer web sign-in modal | customer_web_auth_modal.dart:81, :422 | plain text line, no link in that widget | no consent row | C |
| Truecaller, customer | customer_login_screen.dart:261 (showConsent); truecaller_login_section.dart:139 | text line | TERMS_CONSENT {source, server time, IP}, on every login (ctl/truecaller-auth.controller.ts:136-139); audit TRUECALLER_LOGIN_* with phoneLast4, IP (:33-41, :134) | C |
| Worker login, OTP / Truecaller | worker_login_screen.dart:48, :144, :166 | "you agree to FixKaro Partner Terms": no link, no privacy mention | no consent row | C |
| Worker registration (name, DOB, gender, address, PIN, services) | worker_registration_screen.dart:202 | none | WorkerProfile fields; no consent field/audit | C |
| Avatar | worker_registration_screen.dart:129-137; worker_profile_view.dart:50 | none | WorkerProfile.avatarUrl; WORKER_PROFILE_PHOTO_UPDATED (ctl/worker.controller.ts:6734) | C |
| ID / KYC upload | worker_kyc_screen.dart:80-85 | none (no purpose/retention text or checkbox) | WorkerKycDocument type, number (Aadhaar masked), documentUrl (ctl/worker.controller.ts:2504-2542, :6650) | C |
| Bank / UPI | worker_earnings_payout_screen.dart:144, :256, :293 | no notice seen | WorkerPaymentMethod | S (notice absence) |
| Location, customer | home_screen.dart:1365; location_service_platform.dart:35-37; customer_web_location_modal.dart:106 | user-tapped, then OS prompt | address lat/lng | C |
| Location, worker (incl. foreground service in background) | worker_task_details_screen.dart:85 auto-starts on "on the way"; worker_location_service.dart:353; :1447 arrival | no in-app disclosure before OS prompt; WorkerPermissionDialog only after failure (worker_main_navigation.dart:407) | WorkerProfile.currentLat/Lng (ctl/worker.controller.ts:5884) | C |
| Notifications | main.dart:66, customer_fcm_service.dart:30; worker_fcm_service.dart:52 | OS prompt only; customer asked at app start, before login | DeviceFcmToken (ctl/worker.controller.ts:2428; customer-profile.routes.ts fcm-token) | C |
| Camera (QR web login) | features/auth/qr/qr_scan_screen.dart:51 | scan hint only | WebLoginPairing | C |
| Photos: review / job proof / support | rating_review_dialog.dart:99; worker_task_details_screen.dart:1944; worker_support_screen.dart:74-90 | OS picker only | WorkerRating.photoUrls; WorkerJobProof; support URL pasted into ticket description (:336-338) | C |
| Marketing | grep -rniE "marketing|promo.*opt|opt.?in" lib (non-admin): no capture screen | none | CustomerConsentPreference is never written (grep "customerConsentPreference\." backend/src: 2 reads only). Admin 360 shows defaults channelSms/WhatsApp/Email/Push=true (ctl/customers-360.controller.ts:190, :446) | C |

### Age / 18+ gate
| Who | Client | Server | St |
|---|---|---|---|
| Customer | none (grep -rniE "18 ?\+|18 years|dob|age" lib: only worker hits) | none; policy says 18+ (web/privacy-policy.html section 6) | C |
| Worker | lib/features/worker/domain/worker_validators.dart:61-70 (18-70) | none: dateOfBirth is optional free string, no age check (ctl/worker.controller.ts:88, :100, :554, :819). API accepts null or a minor's DOB | C |

### 2. Rights
| Right | Finding | St |
|---|---|---|
| Access/export | No customer or worker self-export route (grep "/export" routes, controllers: admin only). Admin POST customers-360/:id/dpdp/export (ctl/customers-360.controller.ts:456-483) returns name/phone/email/addresses/50 bookings only; falls back to sample data if customer not found. No worker export | C |
| Data request log | admin .../dpdp/delete-request only records a row (:486-520); nothing executes it. /api/v1/admin/privacy/requests is memory-only (config/memory-only-routes.ts:84) | C |
| Correction, customer | name, email; addresses via address routes. Phone cannot be changed (ctl/customer-profile.controller.ts:31-38) | C |
| Correction, worker | name, email, avatar, DOB, gender, address, city, PIN, services (ctl/worker.controller.ts:96-106). No phone. KYC resubmit unless APPROVED (:2523) | C |
| Withdrawal | No withdraw-consent function. notificationsEnabled/emailUpdatesEnabled are accepted but not persisted; GET hardcodes true (ctl/customer-profile.controller.ts:81-82, :207-208). Web toggle (customer_web_profile_view.dart:284) therefore does nothing lasting | C |
| Worker privacy centre | workerPrivacySettingsStore declared, never used (ctl/worker.controller.ts:7449-7458). No privacy-centre routes for either role | C |
| Erasure entry | customer: DELETE /api/v1/profile and POST /profile/account/delete (customer-profile.routes.ts:35-36); worker: POST /worker/account/deletion-request (worker.routes.ts:262). Only 2 callers of eraseAccount: no admin path for someone who cannot use the app | C |
| Grievance contact | apps: none named (grep -rniE "grievance|nodal" lib web: only web/privacy-policy.html placeholder "[to be completed]"). support@fixkaro.in (lib/core/config/support_config.dart:11); SUPPORT_PHONE empty by default (:9); strings_customer.dart:880 shows placeholder 1800-123-FIXKARO | C |
| Policy access | Worker app has no privacy-policy screen/link (grep showPrivacyPolicy|privacy lib/features/worker: none). In-app text is marked DRAFT (strings_common.dart:194-198). Login links /privacy, /terms, but repo hosting only maps /privacy-policy (web/_redirects:1, web/vercel.json) so these fall to the SPA | C code / S live site |
| Web delete | If step-up flag is on, web sessions are refused (services/step-up.service.ts:186) although policy says website Profile > Delete | C (flag default off) |

### 3. Erasure end to end
Flow: app (profile_screen.dart:1505-1525; customer_web_profile_view.dart:173-192; worker_profile_view.dart:1003-1060 -> worker_repository.dart:1831 purges offline data + logout) -> step-up DELETE -> eraseAccount (svc:270): blockers -> delete storage files (svc:286, outside tx) -> tx: lock user, re-check, anonymise, sweep phone/email, ACCOUNT_ERASED. Worker handler then adds WorkerDeletionRequest COMPLETED.

#### 3.1 HIGH defects
| # | Finding | Evidence | St |
|---|---|---|---|
| E1 | **Erasure should fail for every OTP user after the first.** rate_limit_records keys hold the phone (otp:req:phone:+91..., otp:verify:phone, otp:day:phone, tc:verify:phone), key is UNIQUE, rows are never purged. The sweep rewrites each to e.g. `otp:req:phone:[deleted]`, identical for every person, so the second erasure hits a unique violation and rolls back, AFTER the person's files were already deleted (svc:286). Fix: delete this phone's rate-limit rows before the sweep | svc:138-169 (only _prisma_migrations excluded); ctl/auth.controller.ts:213, :323; rate-limit.service.ts:154; schema RateLimitRecord.key @unique; grep rateLimitRecord.delete: only tc:state (truecaller.service.ts:139). tests/account_erasure_real_db.test.ts creates users directly (no OTP rows) so cannot catch it | C by reading; reproduce: erase two users who each requested an OTP |
| E2 | Worker with available earnings 1 paisa to Rs 499.99 can never delete: blocker demands a payout, payout below Rs 500 is refused; no admin erasure | svc:108-109; ctl/worker.controller.ts:3276-3281; config/businessRules.config.ts:41 | C (unless office zeroes the balance) |
| E3 | Suspended/deactivated user cannot delete (401 ACCOUNT_DISABLED); worker /account/deactivate creates that state itself and claims sessions ended | middleware/auth.middleware.ts:142; ctl/worker.controller.ts:5036-5083 | C |

#### 3.2 Blockers
| Case | Result | Evidence |
|---|---|---|
| Customer: open booking, pending refund, cash refund owed, unconfirmed/short cash | refused | svc:72-91 |
| Customer: open dispute/warranty/SOS, office-logged ticket, complaint on a worker | refused | svc:47-69 |
| Customer: own app-raised CustomerSupportTicket (loggedById null) open | NOT blocked; text blanked | svc:64 |
| Customer: wallet balance, unpaid CustomerFeeDue | not checked (grep wallet in svc: none) | S on impact |
| Worker: open job / pending payout / cash in hand / unpaid earnings | refused | svc:96-109 |
| Worker: own open support ticket (no customer message) | NOT blocked; blanked | svc:56-61, :202 |

#### 3.3 Deleted / blanked / kept
| Action | Data |
|---|---|
| Deleted rows (svc:180-192) | refresh tokens, FCM tokens, idempotency, OTP, web pairing, saved payment methods, booking holds; worker: devices, payment methods, KYC docs, certificates, job proofs |
| Blanked (svc:196-226) | address street/house/landmark/lat/lng; chat; review text/tags/photos; tickets; dispute/SOS/warranty text; notes; payout batch bank fields; audit old/new state + IP for own rows |
| Profile/user (svc:250-264) | name replaced; worker DOB/gender/city/PIN/location/bio/avatar/address cleared; phone -> x<uuid>, email null, inactive |
| Kept (stated reason: accounts/dispute history) | bookings, payments, receipts, refunds, ledger, cash, payouts, star ratings, worker selectedServices; address label/city/state/pincode; customer complaint text about a worker |
| Consent evidence | OTP TERMS_CONSENT keeps time, drops phone/IP (svc:232-234); Truecaller consent row's newState is wiped by the actorId rule (svc:222) |

#### 3.4 Files and third parties
| Item | Finding | St |
|---|---|---|
| Referenced uploads | chat attachments, avatar, KYC, certificates, job proofs, review photos deleted (svc:115-135) | C |
| Orphan / unlisted files | Only DB-referenced URLs are deleted, not the user's folders. Survive: replaced avatars, re-picked KYC images never submitted or unsaved uploads (worker_kyc_screen.dart:80+ uploads on pick), support-ticket photos (URL only inside description, which is then blanked, so the file is orphaned), WorkerMaterialRequest.receiptUrl, any warranty/damage evidenceUrls | C (svc:115-129 list; upload.routes.ts:85) |
| Partial failure | files deleted before tx; late blocker or tx error leaves account intact with files gone | C (svc:286-305) |
| Firebase Storage bucket versioning / soft delete | not determinable from code | S |
| FCM | server token rows deleted; customer delete path calls ProfileRepository.logout, which does not call FCM deleteToken (auth_repository.dart:147 does) | C |
| Crashlytics | no user id set (grep setUserIdentifier lib: none); nothing to erase per user; vendor retention applies | C / S |
| Truecaller, SMS, Razorpay, Maps/Nominatim | no deletion or revoke call (grep in svc: none) | C |
| Device cache | worker purges offline data; customer logout clears tokens/user (storage_service.dart:218) - other cached keys not verified | S |

#### 3.5 Backups and restore
| Item | Finding | St |
|---|---|---|
| Retention | local script 7 days (backend/scripts/run-scheduled-backup.ps1:12-15); Lightsail snapshots 7 days (scripts/cloud/lightsail_create.ps1:108); staging: local 14 days, bucket 30 days + first of last 3 months (deploy/staging/backup.env.example:10-16, backup.sh:59-88); offsite 30 days + 3 monthly (backup_offsite.sh:47); pre-migration dumps in C:\FixKaro_backups never pruned (backend/scripts/apply-migrations.ps1:117-126) | C (what is deployed: S) |
| Restore | brings back erased name/phone/addresses/bank/KYC rows; nothing re-applies erasures (grep ACCOUNT_ERASED: only the writer svc:302), and that marker is itself lost if newer than the dump. Deleted storage files stay deleted | C |
| IP retention | rate_limit_records IP and device keys never purged | C |

#### 3.6 Tables erasure does NOT explicitly touch
Proof: `grep -c "'<model>'\|tx.<model>\b" svc` = 0 for each. The sweep (svc:138) removes only phone/email from text/json columns: names, addresses, free text, amounts, ids remain. Array and enum columns are not swept.
| Table (personal columns) | Written by current code? |
|---|---|
| WorkerJobExpense.description; WorkerMaterialRequest.justification/receiptUrl (file kept); WorkerExtraWorkQuote.title/description | yes (ctl/worker.controller.ts:3657, :8342, :8583) |
| WorkerServiceAreaRecord city/area/pincode | yes (:2603) |
| WorkerConductStrike.reason; CsatResponse.comment | yes (b16-app-control.controller.ts:450; advanced-admin.controller.ts:103) |
| AppEvent.userId | yes (b16-app-control.controller.ts:120) |
| CustomerFavorite, CouponRedemption.userId, CustomerFeeDue, LeakageFlag (matchedSnippet/reason), PaymentReceipt.customerId, PaymentRefund.reason, CashRefund.reason, CashSettlement.note, WorkerPenaltyBonus.reason, DispatchManualOverrideLog, ApprovalRequest.payload, PaymentEvent/WebhookEventLog payload, FinancialLedger.description, BookingTimeline.actorName (only notes blanked) | links/text kept (write paths not each verified) S |
| RateLimitRecord.key (IP, device id) | yes, see E1 |
| DataSubjectPrivacyRequest.customerName/auditNotes | yes, but name stored as 'Customer' |
| CustomerReferralRecord names, InvoiceTaxDocument.customerName (only URL nulled), ServiceWaitlistRecord, ReviewModerationRecord, CustomerAmcSubscription, CustomerFeedbackIntelligence, IntelligentDispatchRecommendation.workerName, DamageClaim (reason, evidence) | no create/upsert found in backend/src: schema risk only |
| AuditLog rows with actorId null or other actor whose entityId is not this person (e.g. TRUECALLER_LOGIN_FAILED phoneLast4+IP) | kept |
| AdminUser/AdminSession/LoginHistory, VendorPartner, B2bAccount, Contract, CmsTestimonial | out of scope of customer/worker erasure (staff/third parties) |

## 8. Permissions and SDKs

### 1. Android permissions / FGS

| Permission / item | Flavor | Declared | Used by (lib) | Unused? | Rationale before system prompt | EN+HI |
|---|---|---|---|---|---|---|
| INTERNET | CWA | android/app/src/main/AndroidManifest.xml:2; debug:6; profile | API calls | no | n/a | n/a |
| ACCESS_NETWORK_STATE | CWA | main:3; connectivity_plus | connectivity | no | n/a | n/a |
| ACCESS_FINE_LOCATION | CWA | main:4 | C: features/home/data/location_service_platform.dart:37,64 (home tap home_screen.dart:1647; map picker auto on open map_location_picker_screen.dart:79; address_form_sheet.dart:263). W: worker_location_service.dart:188,353; worker_task_details_screen.dart:1447 | A: UNUSED (admin_main; no location call found in admin UI) | NONE. requestPermission is called directly (location_service_platform.dart:35-37; worker_location_service.dart:350-353). Only post-denial messages: strings_common.dart:96; WorkerPermissionDialog via worker_main_navigation.dart:407 | post-denial only, EN+HI yes (strings_worker.dart:695/1578) |
| ACCESS_COARSE_LOCATION | CWA | main:5 | same | A: UNUSED | same | same |
| FOREGROUND_SERVICE, FOREGROUND_SERVICE_LOCATION | CWA | main:6-7; service main:50-54 (geolocator plugin also declares it) | only W: worker_location_service.dart:206-215 (ForegroundNotificationConfig) | C and A: UNUSED (only WorkerLocationService sets a foreground config). Play Console FGS declaration would be required for C/A too | no pre-disclosure; only the ongoing notification, title/text hardcoded English (worker_location_service.dart:212-213) | EN only |
| foregroundServiceType=location | CWA | main:54; geolocator_android manifest | as above | C/A unused | - | - |
| WAKE_LOCK | CWA | main:8; firebase_messaging | FCM; enableWakeLock worker_location_service.dart:214 | no | n/a | n/a |
| POST_NOTIFICATIONS | CWA | main:9; firebase_messaging | C: customer_fcm_service.dart:30, called at launch main.dart:66 (before runApp) and profile_repository.dart:42. W: worker_fcm_service.dart:52 via worker_main.dart:56 and worker_repository.dart:187,236 | A: no Dart request found | NONE. WorkerPermissionKind.notificationDenied strings exist (strings_worker.dart:698/1581) but the kind is never constructed | - |
| CAMERA | C only (W removes: worker/AndroidManifest.xml:4; A removes: admin:6) | customer:3; mobile_scanner plugin | QR login features/auth/qr/qr_scan_screen.dart:19,51; review photo rating_review_dialog.dart:144 | no | No pre-prompt. QR screen hint/error shown with or after the prompt (qr.scan_hint, qr.scan_no_camera strings_common.dart:36,38 / 514,516). Review photo: none | QR text EN+HI; no rationale |
| camera (W, no permission) | W | removed | KYC worker_kyc_screen.dart:128, support worker_support_screen.dart:114, job photos worker_task_details_screen.dart:1990 (system camera intent via image_picker) | n/a | none; camera_body string (strings_worker.dart:697) never shown (cameraDenied never constructed) | - |
| Photos / storage (no READ_MEDIA_*) | CWA | none | gallery picks (image_picker / system picker) | n/a | n/a | - |
| com.truecaller.permission.sdk.internal.read_account_state (+ <queries> com.truecaller) | CWA (merged) | truecaller-sdk 3.2.1 AAR | features/auth/truecaller/truecaller_login.dart:69-115 | A: UNUSED (client ID empty, build.gradle.kts admin flavor) | none needed (custom permission) | - |
| NFC (+uses-feature nfc, not required) | CWA (merged) | razorpay standard-core 1.7.23 AAR | no NFC code in lib; razorpay only in features/booking/data/payment_repository.dart:73 (customer) | W/A: UNUSED; C: SDK-only | no prompt | - |
| READ_BASIC_PHONE_STATE | CWA (merged) | razorpay core 1.0.23 AAR | no app code | W/A: UNUSED; C: SDK-only | normal permission, no prompt | - |
| c2dm.RECEIVE; DYNAMIC_RECEIVER_NOT_EXPORTED | CWA (merged) | firebase-messaging; androidx core | FCM / internal | no | n/a | - |

Plugin manifests with no permissions: image_picker_android, share_plus, url_launcher_android, firebase_core, firebase_crashlytics. No file-picker or permission_handler plugin in pubspec.lock. CONFIRMED.

### 2. Location

| Finding | Evidence | Status |
|---|---|---|
| Background location not declared/requested | grep ACCESS_BACKGROUND_LOCATION\|UIBackgroundModes over android/app/src, ios/Runner, lib: 0 hits | CONFIRMED |
| Worker tracking continues with app backgrounded via location foreground service while job is onTheWay; stops on arrival/other status/dispose | worker_location_service.dart:206-215,326-337; worker_task_details_screen.dart:78-87; worker_repository.dart:2162 | CONFIRMED |
| Precise location: LocationAccuracy.high everywhere; 15 m filter / 10 s interval; one-shot at arrival | location_service_platform.dart:66; worker_location_service.dart:206-209; worker_task_details_screen.dart:1449 | CONFIRMED |
| Exact lat/lon sent to third party OpenStreetMap Nominatim for reverse geocoding (mobile map picker and web) | map_location_picker_screen.dart:134-137; location_service_web.dart:116-117 | CONFIRMED. Privacy/Data Safety must name it |
| Google Maps SDK gets map viewport and my-location layer | map_location_picker_screen.dart:205,221; booking_tracking_sheet.dart:484; active_booking_tracking_screen.dart:1393 | CONFIRMED |
| Permission text says location is used to "assign nearby jobs"; client only streams it for onTheWay jobs/arrival | strings_worker.dart:695; worker_location_service.dart:326-337 | SUSPECTED wording mismatch (server dispatch use not traced) |

### 3. SDKs collecting data

| SDK | pubspec | Init | Toggle / PII | Status |
|---|---|---|---|---|
| Firebase Analytics | not present (grep firebase_analytics\|play-services-measurement\|firebase-analytics in pubspec*, android: 0) | - | AnalyticsService is a no-op (core/services/analytics_service.dart:26-28); configure() has no caller, so logSearch(query)/booking ids go nowhere | CONFIRMED |
| Crashlytics | yes (firebase_crashlytics 5.4.1; gradle plugin app/build.gradle.kts plugins) | main.dart:64-65; worker_main.dart:54-55 | Dart errors forwarded only in Android release (firebase_crash_reporting.dart:14-16). No setCustomKey/setUserIdentifier/setCrashlyticsCollectionEnabled (grep 0). No firebase_crashlytics_collection_enabled meta-data: native SDK auto-collects by default in all flavors/builds, no opt-out. Raw exception objects are sent and may carry PII (main.dart:90-101) | toggles/absence CONFIRMED; native default and PII content SUSPECTED |
| Firebase Sessions, Installations, DataTransport | transitive (merged manifest) | FirebaseInitProvider auto | installation ID + device/session data by default | presence CONFIRMED (old build); data set SUSPECTED |
| FCM | yes | main.dart:66; worker_main.dart:56 | no firebase_messaging_auto_init_enabled=false: token auto-generated before any login/consent | CONFIRMED absent; SDK behaviour SUSPECTED |
| Google Maps | yes | meta-data main:19-21 | SDK default telemetry; no toggle | SUSPECTED |
| Truecaller | truecaller_sdk 1.2.0 | on login section / step-up only, truecaller_login.dart:69 | scopes openid, phone (:113) | CONFIRMED |
| Razorpay | razorpay_flutter 1.4.6 | AAR startup initializers RazorpayInitializer/CoreInitializer run in every flavor (merged manifest); Dart use customer only | checkout collects payment + device data | presence CONFIRMED; data SUSPECTED |
| ML Kit (barcode, via mobile_scanner) | mobile_scanner 7.5.1 | MlKitInitProvider in debug merged manifests (incl. worker debug, older build) | usage telemetry via DataTransport | SUSPECTED |

logEvent/Analytics grep: only the no-op service and its callers. No setUserId anywhere.

### 4. Backup / cleartext

| Item | Evidence | Status / note |
|---|---|---|
| allowBackup=false | main:15; merged customerRelease | CONFIRMED |
| No dataExtractionRules/fullBackupContent (grep 0) | android/app/src | CONFIRMED; on Android 12+ allowBackup=false may not block device-to-device transfer (platform behaviour, SUSPECTED) |
| Cleartext off by default, but release builds also permit it for 10.0.2.2, localhost, 127.0.0.1, 172.20.160.30, 192.168.56.1 | main/res/xml/network_security_config.xml (in main, not debug) | CONFIRMED; developer IPs ship in release |

### 5. iOS Info.plist

| Item | Evidence | Status |
|---|---|---|
| NSLocationWhenInUseUsageDescription present, EN only (no InfoPlist.strings), customer-oriented text | ios/Runner/Info.plist:69-70 | CONFIRMED |
| NSLocationAlwaysAndWhenInUseUsageDescription declared, Always never requested by design | Info.plist:71-72 | CONFIRMED declared; unused |
| NSCameraUsageDescription missing though QR scan / image_picker camera exist | Info.plist; qr_scan_screen.dart:51; worker_kyc_screen.dart:128 | CONFIRMED missing (iOS would crash on camera use) |
| NSPhotoLibraryUsageDescription missing though gallery picks exist | Info.plist | CONFIRMED missing (need depends on picker path: SUSPECTED) |
| No UIBackgroundModes, no entitlements file (push/background location), no GMSServices key in AppDelegate.swift | ios/Runner | CONFIRMED; iOS not release-ready |

### 6. Contacts / SMS / call / mic

No READ_CONTACTS, SMS, CALL_PHONE, CALL_LOG, READ_PHONE_STATE, RECORD_AUDIO in source or merged manifests (only READ_BASIC_PHONE_STATE from Razorpay). Calls open the dialer (support_config.dart:35; safety_sheet.dart:46) and WhatsApp via https://wa.me (support_config.dart:50). CONFIRMED. Image capture only, no video/audio (pickImage only).

### Related consent gaps seen while tracing

| Item | Evidence | Status |
|---|---|---|
| Worker app: no privacy/terms link or consent at login, registration, KYC upload; worker Truecaller button omits consent note (showConsent default false) | worker_login_screen.dart:144-145; truecaller_login_section.dart:16; grep -rniE "consent\|agree\|terms\|privacy" lib/features/worker: no policy link/consent | CONFIRMED |
| Customer: Truecaller consent note + privacy link exist | customer_login_screen.dart:261,281-284 | CONFIRMED |
