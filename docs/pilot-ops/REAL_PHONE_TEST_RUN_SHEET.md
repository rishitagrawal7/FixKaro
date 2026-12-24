# Real-phone test run sheet (2 phones + admin web)

Merges `REAL_PHONE_TEST_PLAN.md` (T01-T38) and `DEVICE_TEST_PLAYBOOK.md`, plus N01-N09 for later fixes and findings. Written from code at main @ `aafcf7c`. **No test here has been run.** For exact button names and screen text see the playbook (same T numbers).

- **C** = customer phone (real SIM, Truecaller). **W** = partner phone (second SIM). **A** = admin web on a laptop.
- **STOP** = इसके बिना लॉन्च नहीं / no users until it passes. **P/F/B** = Pass / Fail / Blocked (चल नहीं पाया; Pass नहीं गिना जाता).
- **Owner:** A1 = Flutter, A2 = backend, A3 = server/build, F = founder.
- Use only test numbers and test payment keys. Real 112 पर कॉल न करें. Never press **Mark Paid** on a real booking.

**Before start / शुरू करने से पहले:** write server, app commit, phone models. Admin login works. Phones charged, battery saver off. Keep a note of booking ids.

Date ______ Server ______ Commit ______ C ______ W ______ Tester ______

**Not on main yet.** These fail or cannot run until the branch is merged and the APK rebuilt: N01 (`flutter-tests-1`), N06 (`flutter-contracts-2a`), N08 (copy fixes, not applied). N03 is not built at all.

## A. 90-minute "must pass to launch" set (in this order)

| # | Test | Min | करें / Do | होना चाहिए / Expected | P/F/B | Stop | Owner |
|---|---|---|---|---|---|---|---|
| 1 | T24 Server check | 5 | A: run `preflight_release.ps1` and `pilot_check.ps1` (no `-AllowWrites`) | कोई FAIL नहीं; OTP skip बंद, new bookings ON | | STOP | A3 |
| 2 | T38 SOS | 10 | C और W: SOS / Emergency खोलें; 112, Support, Share location; फिर airplane mode में | तीनों चलें. कहीं "alert भेज दिया" न लिखा हो. Support नंबर असली हो | | STOP | A1, F (number) |
| 3 | T25 Job alert | 10 | W online. C से cash booking. फिर W lock करके दूसरी booking | दोनों बार 30 सेकंड में W पर alert, job list में | | STOP | A2, A3 |
| 4 | T03 OTP login | 5 | C और W: OTP से login (Truecaller बंद या हटा कर) | OTP आए, दोनों में login हो | | STOP | A2 |
| 5 | T04 Numbers don't cross | 5 | Partner नंबर customer app में डालें, और उल्टा | दोनों मना करें | | STOP | A2 |
| 6 | T11 Full booking | 15 | C book करे → W Accept → रास्ते में → पहुँच गए → Start OTP → फ़ोटो + PIN से पूरा | हर step दोनों phones पर दिखे; कीमत वही रहे; एक ही booking | | STOP | A1, A2 |
| 7 | T12 Cash | 8 | C और W: cash confirm; airplane mode में भी; दो बार जल्दी दबाएँ | Cash एक ही बार; offline में "paid" न दिखे | | STOP | A1, A2 |
| 8 | N02 Offline booking | 5 | C: summary तक जाएँ, airplane mode, **Confirm Booking** | साफ़ error. कोई "बुकिंग पक्की" नहीं. Net लौटने पर My Bookings में कुछ नया नहीं | | STOP | A1 |
| 9 | T23 No double payment (only if online payment is on) | 5 | C: धीमे net पर **Pay Online** कई बार | एक Razorpay screen, एक payment | | STOP | A1, A2 |
| 10 | T14 Reschedule + cancel | 7 | C: एक booking का समय बदलें, दूसरी रद्द करें; W के रास्ते में होने पर भी रद्द देखें | नया समय सही; fee app के हिसाब से दिखे; काम शुरू होने पर रद्द न हो. W को अलग से फ़ोन करें (alert अभी अधूरा) | | STOP | A2, A1 |
| 11 | N05 Refund limit | 5 | A: non-founder admin से ₹2,000 से ज़्यादा refund (test booking) | पैसा न जाए; founder approval में जाए | | STOP | A2 |
| 12 | T37 Legal text | 5 | C और W: Terms, Privacy, partner consent पढ़ें | `[[FILL]]` या DRAFT नहीं; ID upload से पहले consent. **आज fail होगा** | | STOP | F |

**Total about 85 minutes (80 without T23).** Any STOP fail → लॉन्च रोकें, bug report भेजें (playbook section 4). N08 (below) also must pass before public launch.

## B. Full set (run after A)

### B1. Money and admin

| Test | करें / Do | होना चाहिए / Expected (आज की हालत) | P/F/B | Stop | Owner |
|---|---|---|---|---|---|
| T31 Cash repair | A: test cash booking पर confirm/void देखें, **Mark Paid** सिर्फ़ test booking पर | पैसा या total न बदले. Confirm/void अभी नहीं है: कागज़ पर लिखें (W-03, W-04) | | STOP if money moves | A2 |
| T32 Money totals | 3 cash jobs; A: Cash Collection और Money Hub मिलाएँ | Cash Collection + कागज़ रुपये तक मिलें. Money Hub ₹0 दिखा सकता है (PJ-13) | | STOP | A2 |
| N01 Approval guard | A: ऐसा approval request खोलें जिसमें amount न हो या 0 हो (बना न सकें तो B) | **Approve** button नहीं; amount साफ़ दिखे | | STOP | A1 |
| N05b Refund above balance | A: भुगतान से ज़्यादा refund डालें | मना हो, साफ़ संदेश | | STOP | A2 |
| T26 Cancel after arrival | W पहुँच गए; C रद्द करे | आज रद्द हो सकता है (PJ-02). Support W को फ़ोन करे, ₹100 लिखे (W-07) | | | A2 |
| N09 Cash cancel text | C: cash booking, W रास्ते में, रद्द करें | Dialog मुफ़्त बताए और कोई पैसा न कटे. Terms कहती हैं fee लगेगी: founder तय करे | | | F |

### B2. Dispatch

| Test | करें / Do | होना चाहिए / Expected | P/F/B | Stop | Owner |
|---|---|---|---|---|---|
| T27 Partner told | C रद्द करे / समय बदले | 5 मिनट में W को पता चले; नहीं तो support फ़ोन करे (PJ-03 अधूरा) | | | A2 |
| T29 Offer after decline | W1 decline करे (2 partner accounts चाहिए) | W2 को Accept button; 5 मिनट में चुपचाप न हटे; नहीं तो board से assign | | | A2, A1 |
| T28 Two days, two jobs | W के पास कल का job; आज का accept | आज "busy" कह सकता है (PJ-04); A से Assign करें | | | A2 |
| T30 Reassign | A: Live Bookings → Details → Reassign दूसरे partner को | सिर्फ़ नए partner के पास job; पुराने को फ़ोन करें | | STOP if both have it | A2 |
| N04 Unassign | A: Live Bookings → **Unassign** | Booking वापस queue में; W की list से हटे; C पर partner का नाम न रहे | | STOP if W still has it | A2 |
| T33 Silent partner | W accept करके बंद करें; slot + 20 मिनट | Dispatch Board के late list में; नहीं तो हर 30 मिनट देखें | | | A2 |
| N03 Unclaimed booking | कोई partner online न हो; C book करे; 15 मिनट रुकें | Admin को alert. **अभी बना नहीं (C-T07/08): fail होगा**; हर 30 मिनट board देखें (W-19) | | | A2 |

### B3. Phone behaviour

| Test | करें / Do | होना चाहिए / Expected | P/F/B | Stop | Owner |
|---|---|---|---|---|---|
| T13 Partner offline | चालू job में airplane mode, bill + complete, फिर net | Pending दिखे या साफ़ मना; कुछ गायब न हो; एक ही बार पहुँचे | | STOP if lost | A1 |
| T19 Cold start offline | W app force stop, airplane mode, खोलें | 5 सेकंड में screen + "इंटरनेट नहीं" | | STOP | A1 |
| T34 Slow net booking | 2G पर Confirm, app बंद, दोबारा वही slot | एक booking; दो बनें तो support एक रद्द करे (PJ-17 अधूरा) | | | A2 |
| T35 Address edit | Assigned booking का address बदलें | आज बदल जाता है (PJ-18); support W को फ़ोन करे | | | A2 |
| N06 Appointment time | W: job list और details | C ने जो समय चुना वही, भारतीय समय में. खाली समय = fail | | STOP | A1 |
| N07 Update check | A: Content Manager → app config: minimum version ऊँचा + force update ON; app खोलें; फिर वापस OFF | "Update" screen, दोनों apps में; OFF करने पर app खुले | | | A1, A2 |
| T16 App switching | Truecaller sheet, tracking और रास्ते में Home दबाएँ | एक ही app; spinner अटके नहीं; location चलती रहे | | | A1 |
| T17 Permissions | Reinstall; location, notification, camera मना करें | साफ़ संदेश, crash नहीं; KYC camera खुले | | STOP if KYC camera fails | A1 |
| T21 Photos | Profile, KYC (कोरा कागज़), support, job फ़ोटो | सब upload हों | | | A1 |
| T22 Small fixes | खाली cart → सेवाएं; complete sheet बंद करें; update screen buttons | हर button काम करे | | | A1 |
| T20 No fake numbers | Airplane mode: Tax center, receipt | "लोड नहीं हुआ" + retry; कोई रुपये नहीं | | STOP | A1 |

### B4. Accounts, founder tools, language

| Test | करें / Do | होना चाहिए / Expected | P/F/B | Stop | Owner |
|---|---|---|---|---|---|
| T01 / T02 Truecaller | C और W पर Truecaller से login (flag ON) | Login हो; fail हो तो flag OFF रखें, OTP चले | | | A1 |
| T05 Remember phone | App बंद करके खोलें, phone restart | OTP दोबारा न माँगे | | | A2 |
| T06 Re-verify payout | flag ON; W: UPI जोड़ें | पहले पुष्टि माँगे | | STOP if flag on and skipped | A2 |
| T07 Delete account | सिर्फ़ test accounts, दो customer एक के बाद एक; एक active booking के साथ | दोनों हटें; active booking पर मना | | STOP | A2 |
| T15 Admin sign-out | A: Sign out everywhere (customer, partner, staff) | Phones दोबारा login माँगें | | STOP | A2 |
| T36 10 pm lookup | A: सिर्फ़ phone number से कल की booking | 2 मिनट में status और history | | | A2 |
| T18 Hindi | दोनों apps Hindi; बंद करके खोलें; खाली form | Hindi रहे; crash नहीं; English बची हो तो screenshot | | STOP if crash/reset | A1 |
| N08 Copy P0s | Help/support, profile FAQ, home, receipt share देखें | `1800-123-FIXKARO` नहीं; police check का दावा नहीं; "60 मिनट" का वादा नहीं; receipt "Tax Invoice" नहीं; 2 घंटे वाला reschedule नियम नहीं | | STOP (public) | A1, F |

### B5. Only if QR web login is on

| Test | करें / Do | होना चाहिए / Expected | P/F/B | Stop | Owner |
|---|---|---|---|---|---|
| T08 QR login | Laptop पर QR, C से scan, नंबर मिलाएँ, Approve | Approve के बाद ही login; 3 गलत पर lock | | STOP | A2 |
| T09 Deny / expiry | **Not me**; 2 मिनट बाद पुराना QR | Login न हो | | STOP | A2 |
| T10 Web booking hold | Web से booking; phone पर Confirm / Not me / 16 मिनट छोड़ें | Confirm से पहले कोई booking नहीं; एक ही बने | | STOP | A2 |

With QR off, mark B5 blocked; it does not block a mobile-only pilot.

## Result

Must-pass set: ____ / 12 pass. STOP fails: ______________________ Decision: GO / NO-GO. Signed (F): __________
