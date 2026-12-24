# Play Store pack: Customer and Partner apps

2026-12-24, `origin/main` d8e5885. Read-only code reading; nothing run or built. Not legal advice.
Apps: `in.fixkaro.customer`, `in.fixkaro.worker`. Admin stays off Play.
**VERIFIED** = read in code, or on the linked Google page on 2026-12-24. **[[VERIFY]]** = not proven.

## 0. Blockers before production

| # | Blocker | Owner |
|---|---|---|
| B1 | Account deletion can fail for the second OTP user after their files are deleted (`PRIVACY_DATAFLOW_AUDIT.md` PV-01; no rate-limit delete in `backend/src/services/account-erasure.service.ts` on `main`) | Agent 2 |
| B2 | No web page where someone can request deletion without the app | Agent 1 + founder |
| B3 | Chat has no in-app report or block | Agent 1 + Agent 2 |
| B4 | No reviewer sign-in (section 3) | Agent 2 + founder |
| B5 | Live privacy and deletion URLs; no `[[FILL]]` left in legal text | Founder |

Related: `REVIEW_BATCH_5.md` and `REVIEW_BATCH_6.md` list code fixes still open.

## 1. Data safety form

Row by row: [PLAY_DATA_SAFETY.csv](PLAY_DATA_SAFETY.csv). `audit:` in that file means `PRIVACY_DATAFLOW_AUDIT.md` (code at 5395570).

| Question | Answer |
|---|---|
| Collects or shares user data | Yes |
| All data encrypted in transit | Yes. Release builds refuse cleartext (`android/app/src/main/res/xml/network_security_config.xml`). [[VERIFY]] the production API is HTTPS only and each SDK |
| Users can request deletion | Yes, only after B1 and B2 |
| Deletion URL / privacy policy URL | [[FILL]] (`web/privacy-policy.html` exists; live site not checked) |

Google's rules ([source](https://support.google.com/googleplay/android-developer/answer/10787469), VERIFIED): data sent off the phone by the app or an SDK is "collected". Service providers acting for us, and transfers the user expects from their own action, are not "sharing".

- Not shared under those rules: SMS provider, Firebase, hosting, Razorpay, the assigned partner or customer.
- [[VERIFY with a lawyer]]: OpenStreetMap Nominatim (exact location), api.postalpincode.in (PIN), Truecaller, YouPI. The CSV marks Nominatim "Yes" to be safe.
- Not collected: contacts, SMS, call log, microphone, videos, calendar, health, web history, installed apps, advertising ID. No analytics or ad package in `pubspec.yaml`.
- Crashlytics is on by default in Android release builds with no off switch in the app (`lib/core/services/firebase_crash_reporting.dart`).

## 2. Permissions

Source manifests on `main`, plus a merged `customerRelease` build of 2026-12-16 (older than `main`) for SDK additions.

| Permission | App | Screen that uses it | Justification |
|---|---|---|---|
| INTERNET | both | all | talk to FixKaro |
| ACCESS_NETWORK_STATE | both | offline banner, partner sync queue | show offline state, retry |
| ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION | customer | home location button, map picker, address form | fill the service address |
| same | partner | job screen "on the way" and arrival | show the customer where the partner is |
| POST_NOTIFICATIONS | both | booking and job updates | alerts |
| CAMERA | customer | QR "log in on a computer" (`lib/features/auth/qr/qr_scan_screen.dart:51`) | scan the code; no picture is saved |
| FOREGROUND_SERVICE, FOREGROUND_SERVICE_LOCATION | partner | active job (`worker_location_service.dart`) | keep location going with the screen off, with a notification |
| WAKE_LOCK, c2dm RECEIVE | both | push messages (Firebase) | deliver alerts |
| NFC | customer (partner [[VERIFY]]) | none of ours; added by Razorpay `standard-core` | card payments SDK |
| READ_BASIC_PHONE_STATE | customer (partner [[VERIFY]]) | none of ours; added by Razorpay `core` | payments SDK |
| truecaller read_account_state | both | Truecaller button | check Truecaller sign-in is possible |

Background location is **not** requested. Partner photos use the system camera, so no CAMERA permission.

**Remove list for Agent 1** (test payments after each):
1. NFC and READ_BASIC_PHONE_STATE (`tools:node="remove"`): no FixKaro screen uses them; the partner app may not need the payment SDK at all.
2. CAMERA in the customer app **only if** QR web login is not in the launch.
3. Check the signed bundle: customer must show no FOREGROUND_SERVICE* (the 2026-12-16 build still did; current source does not add them).

Partner app: fill the foreground service declaration (type location) with what it does, the effect if interrupted, and a video ([source](https://support.google.com/googleplay/android-developer/answer/13392821), VERIFIED). Video: accept job, "on the way", notification visible, customer sees movement, arrive, notification gone.

## 3. Review access

**What the code does today (VERIFIED):** both apps sign in with phone + SMS OTP (`worker_login_screen.dart:49`, `backend/src/controllers/auth.controller.ts:352`). Truecaller is an extra button behind a flag. If the pilot build is Truecaller-only, a reviewer cannot sign in at all.

Google requires details that are "accessible at all times, reusable, and valid regardless of user location", and for OTP, reusable details that bypass it ([source](https://support.google.com/googleplay/android-developer/answer/15748846), VERIFIED).

**Proposed path (needs founder approval):**

| Change | Owner |
|---|---|
| Server settings, all off by default: review flag, review phone numbers, hash of a fixed code. Values live only in server secrets; rotate after each review | Agent 2; founder sets values |
| For those numbers only, the OTP step accepts the fixed code and sends no SMS. Rate limits and audit stay. Missing setting = refused | Agent 2 |
| Review accounts are walled off: no dispatch to real partners, no real money, left out of reports; bookings only in a review PIN code that is serviceable from anywhere | Agent 2 (a new database field needs schema approval) |
| Ready sample data: one customer with an address; one approved partner with one assigned job | Agent 2 |
| The build must show the phone + code screen even if Truecaller is the main button. No demo number or code in the app | Agent 1 |

- Do **not** reuse `DEV_SKIP_OTP` or the demo phones (`backend/src/utils/dev-skip-otp.util.ts`); they are blocked in production and must stay so.
- **Conflict to decide:** a production build talks to the production server, so a review account has to exist there. If "never in production data" is absolute, only an internal or closed test build pointing at a separate review server is possible, and that does not cover production review.

**"App access" text** (English; paste after values are set):

> All functions need sign-in. Use this review account; it needs no SMS and no Truecaller app.
> 1. Open the app and choose sign in with mobile number.
> 2. Enter mobile number [[FILL in Play Console only]].
> 3. Enter verification code [[FILL in Play Console only]].
> Customer app: use PIN code [[FILL]] and the saved address to make a test booking; choose pay after service. No real partner will come and nothing is charged.
> Partner app: the account is already approved and has one sample job. Open it to see the job, travel and completion steps.
> The code does not expire during review. Contact: [[FILL email]].

## 4. Policy declarations

### Account deletion ([source](https://support.google.com/googleplay/android-developer/answer/13327111), VERIFIED)

| Google asks | Today |
|---|---|
| In-app deletion | Exists: customer Profile and partner Profile → Delete account. Fails in some cases (B1) |
| Web link that works without reinstalling, names the app or developer, shows the steps clearly | **Missing.** `web/privacy-policy.html` section 5 only says to delete inside the app or website |
| Extra steps explained and a support route | Needed: deletion is refused with open jobs, disputes or unpaid money. A partner with under ₹500 earnings cannot delete at all (PV-14) |

Page to publish (Agent 1, text founder): app names, in-app steps, a form or email for people who cannot sign in, what is deleted, what is kept and for how long, expected time [[FILL]].

### Target audience and content rating

- Target age: **18 and over only**. Customer sign-up has an 18+ tick (`lib/core/widgets/legal_consent.dart`); the server does not check partner age (PV-08). Do not write "age verified".
- Content rating questionnaire: violence, sex, profanity, drugs, gambling: No. Users interact: **Yes** (chat, reviews with photos). Shares location with other users: **Yes**. Digital purchases: No. Ads: No. Do not state a rating until it is issued.

### Financial features

Every published app must answer the declaration ([source](https://support.google.com/googleplay/android-developer/answer/13849271), VERIFIED). The page does not mention paying for physical services. Suggested: "no financial features" for the customer app; [[VERIFY]] in the console list whether partner earnings and payouts fit any category.

### User-generated content ([source](https://support.google.com/googleplay/android-developer/answer/9876937), VERIFIED)

Requires accepted terms that ban objectionable content, ongoing moderation, and in-app report and block (blocking for one-to-one chat). Today: chat screens have no report or block. Server moderation fields exist; [[FILL: who moderates, how fast]].

### Safety and SOS wording

The app alerts nobody (`lib/features/booking/presentation/safety_sheet.dart:15`). It offers: call 112, call support, share location.
- Allowed: "Emergency button: call 112 or our support, or share your location."
- Never: "SOS alert", "we will send help", "live safety monitoring".
- From `LEGAL_VS_PRODUCT.md` (branch `launch-sheets`): also never "police verified", "background checked", "5-7 day refund", a GST rate, or "Tax invoice".

## 5. Store listing drafts

Replace service names with those really live [[VERIFY]]. The partner app is named "FixKaro Worker" on the phone but "FixKaro Partner" below: pick one.

### Customer
**Title (EN):** FixKaro: Home Services
**Short (EN):** Book AC, plumbing, electrical and cleaning work at home in Gwalior.
**Full (EN):**
> FixKaro lets you book work at your home in Gwalior.
> • Choose a service, date and time.
> • See the price before you book.
> • Follow your partner on the way.
> • Extra work only after you approve the price.
> • Hindi and English.
> Services depend on your area and on partners being free.

**Title (HI):** FixKaro: घर की सेवाएँ
**Short (HI):** ग्वालियर में घर पर AC, प्लंबिंग, बिजली और सफ़ाई का काम बुक करें।
**Full (HI):**
> FixKaro से ग्वालियर में घर का काम बुक करें।
> • सेवा, तारीख और समय चुनें।
> • बुक करने से पहले कीमत देखें।
> • पार्टनर को रास्ते में देखें।
> • अतिरिक्त काम आपकी हाँ के बाद ही।
> • हिंदी और अंग्रेज़ी।
> सेवाएँ आपके इलाके और पार्टनर के खाली होने पर निर्भर हैं।

**Release notes (EN):** First release: book home services and follow your booking.
**Release notes (HI):** पहला संस्करण: घर की सेवाएँ बुक करें और अपनी बुकिंग देखें।

### Partner
**Title (EN):** FixKaro Partner
**Short (EN):** Receive home-service jobs in Gwalior and see your earnings.
**Full (EN):**
> For service professionals who want work through FixKaro. You must be 18 or above.
> • Register and send your documents. Our team checks them before you get jobs.
> • See job details and the address.
> • Share your location with the customer while you travel.
> • Start and finish a job with the customer's code.
> • See earnings, cash collected and payouts.
> Jobs and earnings are not promised.

**Title (HI):** FixKaro पार्टनर
**Short (HI):** ग्वालियर में घर की सेवा के काम पाएँ और अपनी कमाई देखें।
**Full (HI):**
> FixKaro से काम चाहने वाले प्रोफ़ेशनल के लिए। उम्र 18 साल या ज़्यादा।
> • रजिस्टर करें और दस्तावेज़ भेजें। काम मिलने से पहले हमारी टीम उन्हें देखती है।
> • काम की जानकारी और पता देखें।
> • रास्ते में ग्राहक को अपनी लोकेशन दिखाएँ।
> • ग्राहक के कोड से काम शुरू और पूरा करें।
> • कमाई, कैश और पेआउट देखें।
> काम या कमाई का कोई वादा नहीं है।

**Release notes (EN):** First release for FixKaro partners.
**Release notes (HI):** FixKaro पार्टनर के लिए पहला संस्करण।

"Our team checks them" is a promise: keep it only if every approval is really checked (UNPROVEN in code).

Limits (VERIFIED, [source](https://support.google.com/googleplay/android-developer/answer/9859152)): title 30, short 80, full 4000.

### Screenshot shot-list
2 to 8 per app, PNG/JPEG, 9:16 or 16:9, sides 320-3840 px; feature graphic 1024x500; icon 512x512 ([source](https://support.google.com/googleplay/android-developer/answer/9866151), VERIFIED). Use test names and addresses only; no real phone, ID or face without consent.

| # | Customer | Partner |
|---|---|---|
| 1 | Home with services | Today's jobs |
| 2 | Service and price | Job details |
| 3 | Date and time | On the way, with map |
| 4 | Review order, full price | Start code screen |
| 5 | Tracking | Extra work quote |
| 6 | Extra work approval | Earnings |
| 7 | My bookings | Support |

## 6. Testing path

| Step | Rule | Status |
|---|---|---|
| 1. Internal testing | up to 100 testers by email list; exempt from the Data safety form ([source](https://support.google.com/googleplay/android-developer/answer/9845334)) | VERIFIED |
| 2. Closed testing (personal account made after 13 Nov 2023) | at least 12 testers opted in **continuously** for at least 14 days, then apply for production; an opt-out breaks the run; review usually 7 days or less; sign-in details must work ([source](https://support.google.com/googleplay/android-developer/answer/14151465)) | VERIFIED |
| Organisation account | the page does not mention it | UNVERIFIED that it is exempt |
| 3. Production | declarations above, live URLs, no staged rollout on a first release | rollout point UNVERIFIED here (see `PLAY_PRODUCTION_PLAN.md`) |
| Target API | 36 for new apps and updates since 31 Aug 2026 ([source](https://support.google.com/googleplay/android-developer/answer/11926878)); the build targets 36 | VERIFIED |

Plan: invite at least 15-20 testers per app (each app needs its own 12), upload the signed bundle to internal, add the Play signing SHA-1 to Maps, Firebase and Truecaller, then move to closed.
