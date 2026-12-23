# Device test playbook (T01-T38)

For the founder. About **3 hours** with 2-3 Android phones and a laptop. The time per part is an estimate.

| | |
|---|---|
| Written from code at | `origin/main` @ `199bc19`, 2026-12-23. **No test here has been run** |
| Full test plan | `REAL_PHONE_TEST_PLAN.md` |
| Labels | **English / हिंदी** exactly as in the app. `UNVERIFIED` = the text or path could not be confirmed in code |

**Phones**
- **Phone C:** customer app, a real SIM, Truecaller installed and signed in.
- **Phone W:** worker app, a different real SIM. If you have only two phones, use these two.
- **Phone N:** no Truecaller. If you do not have one, uninstall Truecaller from C for T03 and reinstall after.

> **Safety first.** The SOS button **does not alert anyone**. It offers **Call 112**, **Call FixKaro support** and **Share my location** (T38). Do not place a real call to 112 while testing. Tell every worker to **dial 112** in danger.

> **Words used:** **STOP** = do not invite users until it passes. **DEVICE-ONLY** = needs a real SIM, Truecaller, push, GPS or camera; it cannot be checked on a laptop. **BLOCKED** = you could not run it (write why).

**Before you start (15 minutes):** finish section 1, sign in to the admin app, charge the phones, turn battery saver off, and keep a notes app open for booking ids and times.

## 1. Setup

**Pick one server. Never mix.**
- **A. Staging/pilot (real SMS, FCM):** release APKs `build\app\outputs\flutter-apk\app-customer-release.apk` (`in.fixkaro.customer`) on Phones C/N, `app-worker-release.apk` (`in.fixkaro.worker`) on Phone W/N (`scripts/release/build_apks.ps1:208`; `android/app/build.gradle.kts:62-72`). Build: `scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_...` (HTTPS only, `build_apks.ps1:51`). Admin: `https://staging-admin.<domain>`; customer web: `https://staging.<domain>` (`deploy/staging/Caddyfile`).
- **B. Laptop only:** `scripts\dev\start_all.ps1` (add `-SkipOtp` for demo phones). Admin `:8081`, customer web `:8080`. Build debug APKs (`flutter build apk --debug --flavor customer -t lib/main.dart`; worker: `lib/worker_main.dart`), then per phone `adb -s <id> reverse tcp:3000 tcp:3000` (`lib/core/network/api_config.dart:23-29`). Uninstall the other build type first. Do not press **Dev Login**.

**Demo accounts (B only):** admin `+919999000001` (`admin@fixkaro.local`), worker `...002`, customer `...003`/`...004` (`backend/prisma/seed_demo.ts:19-50`). Never create them on a real server: their password is in the code, and `...001-003` can skip OTP. Guards: `backend/src/utils/dev-skip-otp.util.ts:4-31`, `backend/src/config/env.ts:125-131`, `production-guard.ts:46`, seed limited to test databases (`seed_demo.ts:67-72`). Local OTP: `http://localhost:3000/dev/otp?phone=%2B91XXXXXXXXXX` (only `SMS_PROVIDER=dev_test`, not production).

**Flags:** Admin > SYSTEM > **Feature Flags** > **Feature Controls**: **Login with Truecaller**, **Log in on a computer with a QR**, **Re-verify for sensitive actions** (`admin.controller.ts:3357-3359`; `admin_shell.dart:623`). Restart apps afterwards. Confirm you can sign in as admin on the real server days before (tracker LA-02).

**Logs:** Admin > **Audit Logs** (latest 100 only). Server: `cd ~/fixkaro/deploy/staging; docker compose --env-file staging.env logs --tail 200 backend` (`SERVER_RUNBOOK_MIN.md`). Laptop: `scripts\dev\.state\`. Logs contain full phone numbers (PV-05): do not forward them unedited.

**No Truecaller on a phone:** run T03 there, log in by OTP, mark T01/T02 BLOCKED. Truecaller also needs client IDs and the matching signing SHA-1 (`docs/TRUECALLER_SETUP.md`).

## 2. The tests

### Part 1. Must pass before inviting anyone (about 70 minutes)

#### T38 SOS panel  [DEVICE-ONLY: dialer, share, GPS]  STOP test
Phones: C (with an active booking), W | Needs: release APKs built after PR #67; admin signed in. **Never press the dialer's call button for 112.**
Where: worker: the **Emergency / इमरजेंसी** button in the top bar and in task details, and Profile > **Emergency SOS Protocol / इमरजेंसी SOS की जानकारी**. Customer: the shield **Safety / सुरक्षा** button on the active booking.
Steps (both phones): 1. Open the sheet. 2. Tap **Call 112 / 112 पर कॉल करें**: the dialer shows 112; go back. 3. Tap **Call FixKaro support / FixKaro सपोर्ट को कॉल करें**: the dialer shows your number; go back. 4. Tap **Share my location / मेरी लोकेशन भेजें** and pick yourself or a test contact; read the message before sending. 5. Turn location permission off and share again. 6. Airplane mode: open the sheet and repeat 2-4.
Pass: all three buttons work on each entry point. With permission the message has a map link; without it the app says the location was not available. Offline shows **No internet: call 112 now** and the buttons still open. **No "sent", "alert sent" or "queued" message from FixKaro anywhere, online or offline**, and nothing new appears in admin Safety/SOS.
Fail looks like: any "alert sent / Operations notified" text; a button that does nothing; **Support number not set up yet: call 112** on the release build (set the support phone in app config, or build with `SUPPORT_PHONE`). STOP.
Capture: screenshot of the sheet online and offline on both phones. Verifies: SOS-01, SOS-02 (app side).

**STOP rule for Part 1: if any test here FAILS, do not invite users. Write the bug report (section 4) and stop.**

#### T25 New job alert reaches every worker phone  [DEVICE-ONLY: FCM]  STOP test, run first
Phones: C + every W | Needs: server FIREBASE_* set, APKs with google-services.json, worker online and approved
Steps: 1. W app on dashboard, **Online (Ready) / ऑनलाइन (तैयार)**. 2. C books a cash job in W's trade and PIN. 3. Lock W, book a second job. 4. Repeat per worker phone.
Pass: alert within 30 seconds both times; job listed in **Jobs / काम**; C gets a confirmation alert.
Fail looks like: silence. The app does not fetch new jobs on a timer (PJ-01). Put that worker on the phone-call list (W-01).
Also: one phone per worker (PJ-36). Diagnosis: FCM_SETUP_AND_T25.md section 4.
Capture: notification screenshot, time booked and time received. Verifies: PJ-01, PJ-36.

#### T01 Truecaller login, customer  [DEVICE-ONLY]
Phones: C | Needs: real SIM, Truecaller signed in, `login_truecaller_enabled` ON, APK built with Truecaller client ID
Steps: 1. Force-close and reopen the FixKaro customer app (logged out). 2. Open the login screen (Profile / प्रोफाइल tab). 3. Tap **Continue with Truecaller / Truecaller से जारी रखें**. 4. Approve the Truecaller sheet (its wording is Truecaller's: UNVERIFIED).
Pass: note "By continuing with Truecaller you agree to our Terms of Service and Privacy Policy." shows under the button; spinner; you are logged in.
Fail looks like: no button (flag off, or app not restarted); **Truecaller login is not working on this phone. Please log in with OTP. / इस फ़ोन पर Truecaller लॉगिन काम नहीं कर रहा। कृपया OTP से लॉगिन करें।**; **Truecaller could not verify you. Please log in with OTP. / Truecaller आपकी पहचान नहीं कर सका। कृपया OTP से लॉगिन करें।**
Capture: screenshot, time, phone last 4. Verifies: login rollout (PV-16 consent record).

#### T02 Truecaller login, worker  [DEVICE-ONLY]
Phones: W | Needs: as T01, on the worker number
Steps: 1. Open FixKaro worker app (logged out): **Partner Portal / पार्टनर पोर्टल**. 2. Tap **Continue with Truecaller / Truecaller से जारी रखें**. 3. Approve.
Pass: dashboard opens with tabs **Home / होम**, **Jobs / काम**, **Earnings / कमाई**, **Activity / गतिविधि**, **Profile / प्रोफ़ाइल**.
Fail looks like: error text as in T01. Known: no Truecaller consent note or privacy link here (PV-03); a number that never finished registration can skip registration after an app restart (UX1-43).
Capture: screenshot, time. Verifies: PV-03, UX1-43.

#### T03 Phone without Truecaller  [DEVICE-ONLY]
Phones: N | Needs: Truecaller not installed, flag ON
Steps: 1. Open the customer app login. 2. Open the worker app login. 3. Log in with OTP: customer **Send OTP / OTP भेजें** then **Verify & Log In / जांचें और लॉग इन करें**; worker **Get OTP / OTP पाएं** then **Verify & Continue / जांचें और आगे बढ़ें**.
Pass: no Truecaller button; the line **Truecaller app install karein ya OTP se login karein / Truecaller ऐप इंस्टॉल करें या OTP से लॉगिन करें**; OTP login works.
Fail looks like: a Truecaller button that does nothing; OTP never arrives. STOP if OTP login fails.
Known: the English screen shows Hinglish text (UX2-1); worker OTP resend says sent even when it failed (UX1-23).
Capture: screenshot of both screens. Verifies: UX2-1, UX1-23.

#### T04 Customer and worker numbers cannot cross  [DEVICE-ONLY for real SMS]
Phones: C + W | Needs: one customer number, one worker number
Steps: 1. Customer app: enter the WORKER number, **Send OTP / OTP भेजें**, enter the OTP if asked. 2. Worker app: enter the CUSTOMER number, **Get OTP / OTP पाएं**, enter OTP. 3. If Truecaller is on, repeat both with the Truecaller button.
Pass: 1 shows **This number is already a FixKaro professional account. Please use a different number for the customer app. / यह नंबर पहले से FixKaro प्रोफेशनल खाता है। ग्राहक ऐप के लिए कृपया दूसरा नंबर इस्तेमाल करें।** 2 shows **This number is already a FixKaro customer account. Please use a different number for the professional app. / यह नंबर पहले से FixKaro ग्राहक खाता है। प्रोफेशनल ऐप के लिए कृपया दूसरा नंबर इस्तेमाल करें।**
Fail looks like: either app logs in. STOP.
Capture: both screenshots, time. Verifies: role isolation.

#### T11 Full booking, book to complete  [DEVICE-ONLY: GPS, camera]  STOP test
Phones: C + W | Needs: worker KYC approved, online, same trade and PIN; customer address in area
Steps: 1. C: service > **Book Now / अभी बुक करें** > **Continue to Schedule / समय चुनने के लिए आगे बढ़ें** > **Proceed to Summary / सारांश पर आगे बढ़ें** > **Confirm Booking / बुकिंग पक्की करें**. 2. W: **Accept Job / काम स्वीकार करें** > **Start Transit (On the Way) / निकलें (रास्ते में)** > **Arrived at Location (Start Task) / पते पर पहुँच गए** (be at the address). 3. W: in the **Customer Job OTP / ग्राहक का काम का OTP** box (how it opens: UNVERIFIED) type C's **Start Job OTP / काम शुरू करने का OTP**, **Verify & Start / जांचें और शुरू करें**. 4. W: **Complete Task / काम पूरा करें**, add 1-3 photos, C's **Completion PIN / काम पूरा होने का PIN**, **Confirm completion ({count} photos) / काम पूरा करें ({count} फ़ोटो)**.
Pass: C shows **Booking Confirmed! / बुकिंग पक्की हो गई!**; W shows **Task {taskNumber} marked COMPLETED! 🎉**; price on summary equals final price.
Fail looks like: two bookings, OTP/PIN refused when correct, stuck status. Far from address: **Arrival not confirmed / पहुँचना पक्का नहीं हुआ**.
Capture: booking reference, price, screenshot per status. Verifies: core flow (PJ-28 odd paise: note the bill).

#### T12 Cash confirm, double tap, offline  STOP test
Phones: C + W | Needs: completed cash booking from T11
Steps: 1. C: airplane mode ON, **Paid in Cash / नकद में चुकाया** > **Confirm Cash Paid / नकद दिया, पुष्टि करें**. 2. Airplane OFF, tap twice quickly. 3. W: airplane ON, **Confirm Cash Received / नकद मिलने की पुष्टि करें**. 4. W online: tap again, **Cash received / नकद मिला**.
Pass: 1 **We could not record your cash payment. Check your connection and try again.**, not marked settled; 2 **Sent to your professional to confirm. It shows as settled once they confirm.**; 3 **Could not check payment. Please try again. / भुगतान की जांच नहीं हो सकी। फिर कोशिश करें।**; 4 **{amount} cash recorded. / {amount} नकद दर्ज हो गया।** once.
Fail looks like: cash recorded twice, or settled while offline. STOP.
Known: customer's tap after completion is not recorded (PJ-11); customer may still see payment due after W confirms (PJ-12).
Capture: reference, amount, time, both screens. Verifies: PJ-11, PJ-12.

#### T23 No double payment  STOP test
Phones: C | Needs: Razorpay TEST keys on server and APK; an unpaid online booking. No keys = BLOCKED
Steps: 1. Set phone to 2G. 2. Tap **Pay Online / ऑनलाइन भुगतान करें** (or **Retry Payment / दोबारा भुगतान करें**) several times fast. 3. Cancel the Razorpay page, retry once.
Pass: button greys out while working; one Razorpay page; one payment in admin **Payments & Ledger**.
Fail looks like: two payment pages or two records. STOP.
Known: retry from cart checkout may make a second booking (UX1-19).
Capture: reference, admin payment list. Verifies: UX1-2, UX1-19. Never pay with real money.

#### T24 Server safety check (laptop)  STOP test
Phones: none | Needs: staging/pilot URL; a redacted env file containing ONLY NODE_ENV, TRUST_PROXY, DEV_SKIP_OTP, ADVANCED_MODULES (never the full server env)
Steps: 1. `powershell -ExecutionPolicy Bypass -File scripts\release\preflight_release.ps1 -ApiBaseUrl <url> -ServerEnvFile <redacted file>`. 2. `powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 -BaseUrl <url> -Staging` (do NOT add -AllowWrites).
Pass: no FAIL lines; pilot_check ends **READ-ONLY PASS**; new bookings ON, maintenance and emergency switches OFF.
Fail looks like: DEV_SKIP_OTP true, NODE_ENV not production, /ready not 200. STOP.
Capture: screenshot of the summary (no secrets). Verifies: release config (D-11: never add -AllowWrites on the pilot server).

### Part 2. Money and repair: known gaps (about 40 minutes)

#### T31 Repairing a cash mistake (known gap)  DO NOT press Mark Paid on a real booking
Phones: laptop | Needs: completed TEST cash booking where W did not confirm
Steps: 1. In **Cash Collection** and the booking's **Details**, look for "confirm cash for worker" and "void" buttons. 2. On a test booking only: **Details** > **Mark Paid**, give a reason.
Pass (today): no confirm or void exists; you PASS if you write the cash in the manual sheet. "Mark Paid" must not move money or cash totals.
Fail looks like: success message but nothing changed (PJ-09), or a charge/refund appears. STOP on any money movement.
Capture: screenshots, reference. Verifies: PJ-09, PJ-10, W-03, W-04.

#### T32 Money totals match cash (known gap)
Phones: laptop | Needs: 3 completed, cash-confirmed test bookings
Steps: 1. Write the three amounts. 2. Admin **Payments & Ledger** > **Overview** tab (note **Commission Earned**). 3. **Cash Collection** tab.
Pass (today): Money Hub shows ₹0 while Cash Collection shows the cash; you PASS if Cash Collection plus your paper sheet match to the rupee.
Fail looks like: Cash Collection totals differ from the notes. STOP.
Capture: both screens, your sheet. Verifies: PJ-13, PJ-28, W-05.

#### T26 Cancel after arrival (known gap)
Phones: C + W | Needs: booking where W pressed Arrived
Steps: 1. C: **Bookings** > **Cancel / रद्द करें** > **Confirm Cancellation / रद्द करना पक्का करें**.
Pass (today): the cancel may go through; you PASS if support phones the worker and records the ₹100 visit credit (PILOT_POLICIES.md P3). After the fix it must be refused.
Fail looks like: nobody notices, worker is left at the door.
Capture: reference, time, note of credit. Verifies: PJ-02, W-07.

#### T27 Worker told of cancel or new time (known gap)
Phones: C + W | Needs: two bookings assigned to W
Steps: 1. C cancels one. 2. C reschedules the other. 3. Watch W for 1 minute.
Pass (today): no alert arrives; you PASS if support phones the worker within 5 minutes. After the fix: two alerts.
Fail looks like: worker travels to a cancelled or moved job.
Capture: references, W screen. Verifies: PJ-03, PJ-22, W-08.

#### T29 Auto-offer after a decline (known gap)  [DEVICE-ONLY: FCM]
Phones: C + 2 worker phones | Needs: both online
Steps: 1. C books. 2. Worker 1: **Decline Job / काम छोड़ें**. 3. Do not touch worker 2 for 6 minutes. 4. Check both and the Dispatch Board.
Pass (today): worker 2 may show the job as accepted with no Accept button, then lose it after 5 minutes; you PASS if the board shows it unassigned and you can assign it.
Fail looks like: booking stays with no worker and nobody notices.
Capture: W2 screen at 1 and 6 minutes. Verifies: PJ-05, W-09.

#### T33 Worker goes silent (partly fixed)
Phones: W + laptop | Needs: W accepted a job whose slot starts soon
Steps: 1. Turn W off. 2. At slot start + 20 minutes open **Dispatch Board** and read **Late / No-Show Alerts**.
Pass: the booking is listed. If not listed, PASS only if your 30-minute board check finds it.
Fail looks like: no sign anywhere and you would not have noticed.
Capture: board screenshot, slot time, check time. Verifies: PJ-15, W-09.

#### T28 Two jobs on different days (known gap)
Phones: C + W | Needs: W accepted a job for tomorrow 10:00
Steps: 1. Book a job today 16:00 for the same worker; tap **Accept Job / काम स्वीकार करें**. 2. In admin **Dispatch Board** tap **Assign** for it, type a reason.
Pass (today): step 1 is refused as "already busy" (exact screen text UNVERIFIED); step 2 assigns it.
Fail looks like: neither way works.
Capture: error text, board screenshot. Verifies: PJ-04, W-10.

#### T30 Admin assign and reassign (known gap)
Phones: W + second worker + laptop | Needs: worker A just accepted
Steps: 1. Admin **Live Bookings** > **Details** > **Reassign**, choose worker B, **Mandatory Reason ***, **Confirm Reassign**. 2. **Dispatch Board**: **Assign** an unassigned booking. 3. Look for an Unassign button (none found on the current screens).
Pass (today): B gets the job; you phone A. Use the Dispatch Board for assigning.
Fail looks like: both workers believe they have it, or neither.
Capture: admin audit tab, both phones. Verifies: PJ-03, PJ-06, PJ-07, PJ-08, W-11.

### Part 3. Weak network and everyday use (about 35 minutes)

#### T13 Worker app offline, several actions  [DEVICE-ONLY: GPS, camera]
Phones: W | Needs: job in progress
Steps: 1. Airplane mode ON. 2. In the job: **Add Material Bill / सामान का बिल जोड़ें** > **Submit Expense Claim / खर्च का दावा भेजें**; then complete the job (T11 step 4). 3. Airplane OFF, wait 2 minutes. 4. If a sync box remains, tap **Retry Now / अभी फिर कोशिश करें**.
Pass: red bar **No Internet Connection. Reconnecting... / इंटरनेट कनेक्शन नहीं है। पुनः जुड़ रहा है...**; anything not sent is shown as pending (**Pending Sync ({pending}) / सिंक बाकी ({pending})**) or clearly refused; after sync the laptop shows each action once.
Fail looks like: action vanishes, or job shows completed on phone but not in admin (PJ-16). Expense and photo may fail instead of queueing (UX1-26); similar actions may merge (UX1-6).
Capture: screenshots before and after, reference. Verifies: PJ-16, UX1-26, UX1-6. STOP if work is silently lost.

#### T14 Reschedule and cancel
Phones: C + W | Needs: two confirmed future bookings
Steps: 1. C: **Bookings / बुकिंग** > **Reschedule / समय बदलें**, pick slot, confirm. 2. On another: **Cancel / रद्द करें** > **Confirm Cancellation / रद्द करना पक्का करें**. 3. Try cancel when worker is on the way, then after work starts.
Pass: 1 **Appointment rescheduled to ... / अपॉइंटमेंट ... पर बदल दिया गया।** or **Booking rescheduled successfully! / बुकिंग का समय बदल गया!**; 2 **Booking cancelled successfully. / बुकिंग रद्द हो गई।**; on the way: fee is shown; after work starts: cancel is missing or refused (**This booking can no longer be cancelled. Please contact support.**: screen path UNVERIFIED).
Fail looks like: past time accepted, or cancel after work started. Known: worker gets no alert (PJ-03, see T27).
Capture: reference, fee shown. Verifies: PJ-03.

#### T19 Worker app cold start with no network
Phones: W | Needs: logged in
Steps: 1. Settings > Apps > FixKaro Partner > Force stop. 2. Airplane mode ON. 3. Open the app and count seconds. 4. Repeat on 2G (phone network setting).
Pass: first screen within about 5 seconds; red bar **No Internet Connection. Reconnecting... / इंटरनेट कनेक्शन नहीं है। पुनः जुड़ रहा है...**
Fail looks like: stuck on splash or white screen. STOP.
Capture: seconds taken, screenshot. Verifies: UX1-4 (fixed: confirm).

#### T34 Duplicate booking on slow network (known gap)  [DEVICE-ONLY for real 2G]
Phones: C | Needs: 2G or weak signal
Steps: 1. **Confirm Booking / बुकिंग पक्की करें**. 2. Swipe the app away while **Securing your booking... / आपकी बुकिंग पक्की की जा रही है...** shows. 3. Reopen, book the same slot again. 4. Check **Bookings / बुकिंग**.
Pass: one booking. Today two are possible: PASS only if support spots and cancels the extra (W-13).
Fail looks like: two workers dispatched to one job.
Capture: both references. Verifies: PJ-17, UX1-19.

#### T35 Address changed after booking (known gap)
Phones: C + W | Needs: booking assigned to W
Steps: 1. C: in the address list tap **Edit / बदलें** on that booking's address, change house number, **Update Address / पता अपडेट करें**. 2. W reopens the job.
Pass (today): the edit goes through and W sees the new address without any alert; PASS only if support phones the worker (W-14). After the fix it is refused.
Fail looks like: worker goes to the wrong house.
Capture: before and after. Verifies: PJ-18.

#### T16 Switching apps mid-action  [DEVICE-ONLY]
Phones: C + W | Needs: Truecaller flag ON; a job "on the way"
Steps: 1. C: tap **Continue with Truecaller**, press Home on the consent sheet, return. 2. C: open a tracked booking, Home for 30s, return. 3. W: on the way, press Home for 5 minutes, walk a little.
Pass: one copy of the app; login finishes or can be retried; tracking updates; W's notification stays and map position moves.
Fail looks like: spinner forever, blank screen, position frozen. Truecaller return behaviour is UNVERIFIED on real phones.
Known: tracking keeps polling in the background (UX1-32).
Capture: screen recording if possible. Verifies: UX1-32.

#### T17 Permission prompts  [DEVICE-ONLY]
Phones: C + W (Android 13+) | Needs: uninstall and reinstall both
Steps: 1. Open each app: note the notification prompt. 2. Deny location once, then try address GPS (**Use Current GPS / मौजूदा GPS इस्तेमाल करें**) and worker **Start Transit**. 3. C: open QR scanner, deny camera. 4. W: **Profile** > **KYC Documents / KYC दस्तावेज़** > **Add Document Photo / दस्तावेज़ की फ़ोटो जोड़ें** > **Take Photo / फ़ोटो लें** (photograph blank paper).
Pass: a clear message on every deny (**Unable to access location. You can enter a PIN code instead.** / **The camera is not available. Please allow camera access and try again.**); step 4 opens the camera and keeps the photo.
Fail looks like: crash, or KYC camera does not open (STOP: workers cannot onboard).
Known: no explanation before location or notification prompts (PV-04, PJ-43); customer app asks at first launch (UX1-33).
Capture: each prompt. Verifies: PV-04, PJ-43, UX1-33.

#### T21 Worker photos  [DEVICE-ONLY: camera]
Phones: W or N | Needs: a fresh worker number. Never use a real Aadhaar: photograph a blank card
Steps: 1. Register: **Tap to add profile photo / प्रोफ़ाइल फ़ोटो जोड़ने के लिए दबाएं**, finish. 2. Open **Profile** and look for the photo. 3. Upload a large photo in KYC, in **Support / सपोर्ट** > **Raise Support Ticket / सपोर्ट टिकट बनाएं**, and on job completion.
Pass: photo shows in profile; all uploads succeed.
Fail looks like: **Registered, but the photo was not saved. Add it later from your profile.**; **Upload failed. Please retry. / अपलोड नहीं हुआ। फिर कोशिश करें।** (local server without storage setup: mark BLOCKED if so, UNVERIFIED).
Known: uploaded ID images show the full number (PV-09); support photos are never deleted (PV-07).
Capture: screenshots. Verifies: UX1-9, UX1-3, PV-07, PV-09.

#### T22 Small screen fixes
Phones: C + W | Needs: empty cart; a job in progress; force-update set on the server (how: UNVERIFIED, mark that part BLOCKED if unsure)
Steps: 1. C: **Cart / कार्ट** tab > **Explore Services / सेवाएं देखें**. 2. W: open **Complete Task / काम पूरा करें**, tap **Close / बंद करें** (X). 3. W force-update screen: **Update now / अभी अपडेट करें**, then **Check again / फिर से जांचें**.
Pass: 1 goes to Home; 2 sheet closes; 3 both buttons react (no Play listing yet gives **Could not open the app store. Please open Play Store and update FixKaro.**).
Fail looks like: nothing happens; worker trapped on the sheet.
Capture: screenshots. Verifies: UX1-40, UX1-15, UX1-13 (fixed: confirm).

#### T20 No made-up numbers offline
Phones: W | Needs: at least one completed job; open the app online first
Steps: 1. Airplane mode ON. 2. **Profile** > **Tax & GST Document Center / कर और GST दस्तावेज़ केंद्र**. 3. **Jobs** > completed job > **View receipt / रसीद देखें**.
Pass: both show **This could not be loaded right now. Please try again. / यह अभी लोड नहीं हो सका। कृपया फिर कोशिश करें।** with **Try Again** or **Retry / फिर कोशिश करें**.
Fail looks like: rupee amounts or a receipt appear without internet. STOP.
Capture: both screens. Verifies: UX1-7 (fixed: confirm).

### Part 4. Your tools, safety and legal (about 25 minutes)

#### T36 Find a booking at 10 pm
Phones: laptop | Needs: a booking from yesterday; only the customer's phone number
Steps: 1. Admin top bar **Search console**, type the 10-digit number, **Search**. 2. Tap the customer, open **Customers**, search the number, **Inspect Profile**, note the reference. 3. **Live Bookings**, type it in **Search ref / customer...**, **Details**, **Audit** tab.
Pass: status and history found in under 2 minutes.
Fail looks like: Live Bookings does not find by phone (known, PJ-19); **Audit Logs** shows only the latest 100 rows (PJ-20).
Capture: time taken, screenshot. Verifies: PJ-19, PJ-20, W-15.

#### T15 Admin signs someone out
Phones: C + W + laptop | Needs: super-admin login
Steps: 1. Admin **Customers** > the test customer > **Inspect Profile** > devices icon (**Sessions and devices**) > type reason > **Sign out everywhere**. 2. **Workers** > worker > same icon. 3. Staff: **Staff & Roles** > **Force Logout** (test staff only). 4. Use each phone again (pull to refresh; how soon the app notices is UNVERIFIED, allow 15 minutes or more).
Pass: phones ask to log in again; **Audit Logs** shows a session-revoke entry with your reason.
Fail looks like: phone keeps working after the wait. STOP.
Capture: dialog, audit row, time. Verifies: incident response.

#### T05 App remembers the phone
Phones: C + W | Needs: both logged in
Steps: 1. Swipe both apps away from recent apps. 2. Reopen them. 3. Restart one phone and open again.
Pass: both open logged in, no OTP asked.
Fail looks like: login screen again, or **Please sign in again. / कृपया फिर से साइन इन करें।**
Note: the "session used from another device" refusal (REVERIFY_REQUIRED) cannot be triggered by hand: UNVERIFIED on phones.
Capture: screenshot, time. Verifies: session handling.

#### T06 Re-verify before bank or payout change  [DEVICE-ONLY]
Phones: W | Needs: `login_step_up_enabled` ON; for step 4 a test worker with withdrawable balance
Steps: 1. **Earnings / कमाई** tab > **Payouts & Destinations / भुगतान और खाते** > **Add New / नया जोड़ें**. 2. **UPI ID (Instant VPA) / UPI ID (तुरंत भुगतान पता)**, type a test ID, **Save Destination / खाता सेव करें**. 3. On **Confirm it is you / पुष्टि करें कि यह आप हैं** tap **Send OTP to my number / मेरे नंबर पर OTP भेजें** (or **Confirm with Truecaller / Truecaller से पुष्टि करें**), enter it, **Confirm / पुष्टि करें**. 4. **Statement & Balance / विवरण और बैलेंस** > **Request Withdrawal / पैसे निकालने की मांग करें** > **Confirm Payout Request / भुगतान की मांग पक्की करें**.
Pass: the confirm box appears first; then **UPI destination registered successfully. / UPI खाता जुड़ गया।**
Fail looks like: saved with no confirm box while the flag is ON. STOP.
Known: flag is OFF by default and there is no cooling period or alert on a changed payout account (SR-11).
Capture: screenshot of box and result. Verifies: SR-11.

#### T07 Delete account  [use throwaway accounts only]
Phones: C + W | Needs: TWO throwaway customers and one throwaway worker; step-up ON
Steps: 1. Customer: **Profile / प्रोफाइल** > **Delete Account / खाता हटाएं** > on **Delete Account? / खाता हटाएं?** tap **Delete Account / खाता हटाएं**. 2. Repeat with the second customer. 3. Worker: **Profile** > **Delete Account / खाता हटाएं** > **Delete my account / मेरा खाता हटाएं**. 4. Try once with an active booking.
Pass: confirm box, then deleted and logged out (worker: **Your account has been deleted. / आपका खाता हटा दिया गया है।**); step 4 is refused.
Fail looks like (expected today): the SECOND deletion of an OTP-login account fails after its files are already removed (PV-01, PV-02). Worker with Rs 0.01-499.99 unpaid earnings can never delete (PV-14). Job photos of the customer's home stay (PV-06).
Capture: screenshots, time, last 4 of each number. Verifies: PV-01, PV-02, PV-06, PV-14. STOP if it deletes despite an active job. Run on the real-OTP server: demo skip-OTP logins may not show PV-01.

#### T37 Legal text and consent (expected to FAIL today)
Phones: C + W | Needs: fresh installs, internet
Steps: 1. C login: tap **Terms of Service / सेवा की शर्तें** and **Privacy Policy / निजता नीति** in the line under **Send OTP**. 2. C **Profile** > **Terms & Conditions / नियम और शर्तें** and **Privacy Policy**. 3. W: read the login, registration and KYC screens for links or a consent tick.
Pass: final text, no `[[FILL]]` or draft note; worker agrees before uploading ID.
Fail looks like: web links not served (PV-10); in-app text is a draft (PJ-24); worker sees only **By continuing, you agree to FixKaro Partner Terms. / आगे बढ़ने पर आप FixKaro पार्टनर शर्तें मानते हैं।** with no link (PV-03, PJ-23); no Grievance Officer (PV-13). STOP for inviting users.
Capture: every legal screen. Verifies: PV-03, PV-10, PV-13, PJ-23, PJ-24.

### Part 5. Only if QR web login is on (about 10 minutes)

#### T08 QR login on the computer  [DEVICE-ONLY: camera]
Phones: C + laptop | Needs: `login_qr_web_enabled` ON; customer logged in on phone
Steps: 1. Laptop: customer website login > **Log in with QR code / QR कोड से लॉगिन करें**. Note the number shown. 2. Phone: **Profile** > **Log in on a computer / कंप्यूटर पर लॉगिन करें**, allow camera, point at QR. 3. On **Sign in on this computer? / इस कंप्यूटर पर साइन इन करें?** type the number, tap **Approve / मंज़ूर करें**.
Pass: phone shows **Approved. The computer is signing in. / मंज़ूर हो गया। कंप्यूटर साइन इन हो रहा है।** and the website logs in. A wrong number shows **That number does not match the one on the computer. / यह नंबर कंप्यूटर पर दिखे नंबर से मेल नहीं खाता।**; 3 wrong tries lock it.
Fail looks like: website logs in without Approve, or as another person. STOP (keep flag OFF).
Capture: both screens, time. Verifies: PV-17 (web sessions cannot delete).

#### T09 QR deny and expiry  [DEVICE-ONLY: camera]
Phones: C + laptop | Needs: as T08
Steps: 1. New QR, scan, tap **Not me / यह मैं नहीं हूँ**. 2. New QR, wait more than 2 minutes. 3. Scan the old QR (photograph it first).
Pass: 1 computer stays logged out. 2 laptop shows **This code has expired. / यह कोड समाप्त हो गया है।** with **Show a new code / नया कोड दिखाएँ**. 3 phone shows **This code is no longer valid. Please start again on the computer. / यह कोड अब मान्य नहीं है। कृपया कंप्यूटर पर फिर से शुरू करें।**
Fail looks like: computer signs in after Not me or with an old code. STOP (flag OFF).
Capture: screenshots. Verifies: QR safety.

#### T10 Web booking held until approved in app
Phones: C + laptop | Needs: QR flag ON; website logged in by T08
Steps: 1. Laptop: make a booking (website button names UNVERIFIED). 2. Phone: **Profile** > **Bookings to confirm / पक्की करने वाली बुकिंग**. 3. Tap **Confirm booking / बुकिंग पक्की करें**. 4. Second web booking: **Not me / यह मैं नहीं हूँ**. 5. Third: wait 16 minutes, then open the list.
Pass: website says **Almost done: open the FixKaro app on your phone and confirm this booking within 15 minutes.**; 3 shows **Booking confirmed. / बुकिंग पक्की हो गई।** and one booking; 4 **Request removed. / अनुरोध हटा दिया गया।**; 5 expired item is gone or says **This request has expired or was already handled. / यह अनुरोध समाप्त हो चुका है या पहले ही निपटा दिया गया।**
Fail looks like: booking exists before approval, or twice. STOP (flag OFF).
Capture: booking reference, screenshots. Verifies: web hold.

### Part 6. Hindi (about 5 minutes)

#### T18 Hindi
Phones: C + W | Needs: logged in
Steps: 1. C: **Profile** > **Language / भाषा** > **Hindi (हिंदी)**. 2. W: **Profile** > **Preferred Language / पसंदीदा भाषा** > Hindi (हिंदी). 3. Close and reopen both. 4. Submit an empty worker form. 5. Airplane mode, refresh a screen; open a date picker.
Pass: Hindi stays after restart; labels, form errors and offline message are Hindi.
Fail looks like: language resets; app crashes. STOP on either.
Known English leftovers: notification texts (UX1-16), address/date screens (UX2-20), some worker errors from the server (UX1-12, PJ-25).
Capture: screenshot of each English leftover. Verifies: UX1-12, UX1-16, UX2-20, PJ-25.

## 3. Result sheet

Date: ______  Server: ______  App commit: ______  Phones (model, Android): ______

| # | Test | PASS | FAIL | BLOCKED | Time | Booking id / note |
|---|---|---|---|---|---|---|
| 0 | T38 SOS panel | [ ] | [ ] | [ ] | | |
| 1 | T25 New job alert reaches every worker phone | [ ] | [ ] | [ ] | | |
| 2 | T01 Truecaller login, customer | [ ] | [ ] | [ ] | | |
| 3 | T02 Truecaller login, worker | [ ] | [ ] | [ ] | | |
| 4 | T03 Phone without Truecaller | [ ] | [ ] | [ ] | | |
| 5 | T04 Customer and worker numbers cannot cross | [ ] | [ ] | [ ] | | |
| 6 | T11 Full booking, book to complete | [ ] | [ ] | [ ] | | |
| 7 | T12 Cash confirm, double tap, offline | [ ] | [ ] | [ ] | | |
| 8 | T23 No double payment | [ ] | [ ] | [ ] | | |
| 9 | T24 Server safety check (laptop) | [ ] | [ ] | [ ] | | |
| 10 | T31 Repairing a cash mistake (known gap)  DO NOT press Mark Paid on a real booking | [ ] | [ ] | [ ] | | |
| 11 | T32 Money totals match cash (known gap) | [ ] | [ ] | [ ] | | |
| 12 | T26 Cancel after arrival (known gap) | [ ] | [ ] | [ ] | | |
| 13 | T27 Worker told of cancel or new time (known gap) | [ ] | [ ] | [ ] | | |
| 14 | T29 Auto-offer after a decline (known gap) | [ ] | [ ] | [ ] | | |
| 15 | T33 Worker goes silent (partly fixed) | [ ] | [ ] | [ ] | | |
| 16 | T28 Two jobs on different days (known gap) | [ ] | [ ] | [ ] | | |
| 17 | T30 Admin assign and reassign (known gap) | [ ] | [ ] | [ ] | | |
| 18 | T13 Worker app offline, several actions | [ ] | [ ] | [ ] | | |
| 19 | T14 Reschedule and cancel | [ ] | [ ] | [ ] | | |
| 20 | T19 Worker app cold start with no network | [ ] | [ ] | [ ] | | |
| 21 | T34 Duplicate booking on slow network (known gap) | [ ] | [ ] | [ ] | | |
| 22 | T35 Address changed after booking (known gap) | [ ] | [ ] | [ ] | | |
| 23 | T16 Switching apps mid-action | [ ] | [ ] | [ ] | | |
| 24 | T17 Permission prompts | [ ] | [ ] | [ ] | | |
| 25 | T21 Worker photos | [ ] | [ ] | [ ] | | |
| 26 | T22 Small screen fixes | [ ] | [ ] | [ ] | | |
| 27 | T20 No made-up numbers offline | [ ] | [ ] | [ ] | | |
| 28 | T36 Find a booking at 10 pm | [ ] | [ ] | [ ] | | |
| 29 | T15 Admin signs someone out | [ ] | [ ] | [ ] | | |
| 30 | T05 App remembers the phone | [ ] | [ ] | [ ] | | |
| 31 | T06 Re-verify before bank or payout change | [ ] | [ ] | [ ] | | |
| 32 | T07 Delete account | [ ] | [ ] | [ ] | | |
| 33 | T37 Legal text and consent (expected to FAIL today) | [ ] | [ ] | [ ] | | |
| 34 | T08 QR login on the computer | [ ] | [ ] | [ ] | | |
| 35 | T09 QR deny and expiry | [ ] | [ ] | [ ] | | |
| 36 | T10 Web booking held until approved in app | [ ] | [ ] | [ ] | | |
| 37 | T18 Hindi | [ ] | [ ] | [ ] | | |

## 4. Bug report: copy, fill, paste

**Who to send it to**

| What broke | Send to |
|---|---|
| A screen, button, text, app crash, anything on the phone | Agent 1 (Flutter) |
| Wrong price or cash, wrong status, "not allowed", server error, admin action | Agent 2 (backend) |
| Server down, build will not install, scripts, backups | Agent 3 (scripts and deploy) |
| Wording, legal text, store listing | Anti (docs and business) |
| Message to workers or customers | Copilot (comms) |

```text
BUG for <Agent>
Test: T__      Finding id (from the test): ______
When (date, time): ______      Phone and Android version: ______
App: customer / worker / admin      Build commit: ______      Server: staging / laptop
Booking id or reference: ______
I did (numbered taps):
I expected (copy the "Pass" line):
I saw (exact words on screen, both languages if shown):
Happens again? yes / no / only once
Attached: screenshot(s)
```

**Never paste** a password, OTP, full phone number, ID document photo, or anything from `staging.env`. Use the last 4 digits of a phone number.

## 5. After the run

1. Count Part 1: every test must be PASS (BLOCKED counts as not passed).
2. Send one bug report per failure.
3. Delete the throwaway accounts used in T07.
4. Turn any flag you switched on for testing back to what you want for the pilot.
