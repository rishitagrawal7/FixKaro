# FixKaro ग्राहक सवाल-जवाब (FAQ — हिंदी)

> **नोट:** Numbers in this document come from `pilot_config.json` and code on 2026-12-18; founder must confirm against `PILOT_CONFIRM_SHEET.md` before sharing.
>
> **रद्द करने, नो-शो, रिफ़ंड और विवाद के नियम सिर्फ़ [`PILOT_POLICIES.md`](PILOT_POLICIES.md) से हैं** (हर संख्या DEFAULT-PENDING-FOUNDER-APPROVAL)। नियम बदले तो पहले वहाँ बदलें, फिर यहाँ।

> **रेट कार्ड और शर्तें:** कीमतें [`backend/prisma/pilot_config.json`](../../backend/prisma/pilot_config.json) और [`docs/ops/PRICE_CARD_AND_FAQ.md`](../ops/PRICE_CARD_AND_FAQ.md) के अनुसार हैं। नीति दस्तावेज़: [`docs/legal/PRIVACY_POLICY.md`](../legal/PRIVACY_POLICY.md), [`docs/legal/TERMS.md`](../legal/TERMS.md), [`docs/legal/DATA_DELETION.md`](../legal/DATA_DELETION.md)।

---

## 1. बुकिंग कैसे करें?
- **FixKaro** Android ऐप या वेबसाइट खोलें, अपना मोबाइल नंबर डालें और OTP से लॉगिन करें (`PRICE_CARD_AND_FAQ.md:28`)। *(अगर Android पर Truecaller चालू हो तो 1-टैप से भी लॉगिन कर सकते हैं — `truecaller_login_section.dart:31-32`।)*
- अपनी सेवा चुनें, पता और समय स्लॉट चुनें और बुकिंग पक्की करें (`booking_summary_screen.dart:226-392`)।
- ऐप न चले तो हेल्पलाइन पर कॉल/WhatsApp करें: `[[FILL: ops number]]` (`[[FILL: helpline hours]]`, `PILOT_DAY1.md:14-15`)।

## 2. कीमत (Price) और टैक्स क्या है?
- हर सेवा का बेस रेट पहले से तय है (जैसे AC फ़ोम-जेट ₹599, नल रिपेयर ₹199 — पूरा चार्ट [`PRICE_CARD_AND_FAQ.md`](../ops/PRICE_CARD_AND_FAQ.md) में देखें)।
- चेकआउट पर **18% GST** (`taxRateBasisPoints = 1800`, `PILOT_CONFIRM_SHEET.md:16-17`) जुड़ता है *(नोट: GSTIN पक्का होने पर ही लागू — `CA_QUESTIONS.md` / `PRICE_CARD_AND_FAQ.md:22`; GST का फ़ैसला CA से पूछकर होगा, `PILOT_POLICIES.md` P9, UNVERIFIED)*। ग्राहक को कुल राशि पूरे रुपये में बताएँ (जैसे ₹706.82 → ₹707, P10)।
- Express पिनकोड (`474001`, `474002`, `474003`, `474004`, `474011`) में उसी दिन सेवा के लिए **₹100** अतिरिक्त एक्सप्रेस शुल्क लगता है (`pilot_config.json:10-17,49`)।
- **पहली बुकिंग कूपन `GWALIOR50`:** ₹299 से ऊपर के ऑर्डर पर फ्लैट ₹50 की छूट (`pilot_config.json:36-44`)।
- अगर काम के दौरान अतिरिक्त पार्ट या काम की ज़रूरत हो, तो प्रोफ़ेशनल ऐप में **Extra Work Quote** भेजेगा — आपकी मंज़ूरी के बिना कोई अतिरिक्त पैसा नहीं लगेगा (`PRICE_CARD_AND_FAQ.md:18`)।

## 3. नकद भुगतान (Cash Payment) कैसे काम करता है?
- यह पायलट **सिर्फ़ सेवा के बाद नकद भुगतान (Cash on Service)** पर चलता है — **ऑनलाइन भुगतान / UPI (`payment_youpi_enabled = false`, `admin.controller.ts:3361`) / Razorpay पायलट में उपलब्ध नहीं (pilot mein uplabdh nahi)** है।
- काम पूरा होने पर प्रोफ़ेशनल को केवल ऐप में दिखने वाली कुल राशि **नकद** दें। **किसी भी प्रोफ़ेशनल के निजी UPI पर पैसे न भेजें** (`CASH_SOP.md:6`, `PRICE_CARD_AND_FAQ.md:30`)।
- नकद देने के बाद ऐप में **"Paid in Cash"** से पुष्टि करें (`active_booking_tracking_screen.dart:869-914`) — यह तभी पक्का होता है जब इंटरनेट चालू हो और सर्वर से पुष्टि हो जाए।

## 4. बुकिंग का समय कैसे बदलें (Reschedule)?
- प्रोफ़ेशनल के निकलने (`WORKER_EN_ROUTE`) या काम शुरू होने से पहले आप ऐप में बुकिंग पर जाकर **Reschedule** चुन सकते हैं (`reschedule_booking_modal.dart:89-92`, `booking.controller.ts:1443-1477`)।
- बीती तारीख़ चुनने की अनुमति नहीं है (`PAST_DATE_NOT_ALLOWED`, `booking.controller.ts:1467-1477`)।

## 5. बुकिंग रद्द (Cancel) करने पर शुल्क क्या है?
*(नियम: [`PILOT_POLICIES.md`](PILOT_POLICIES.md) P1-P4)*
- प्रोफ़ेशनल के निकलने से पहले रद्द करना **मुफ़्त** है।
- प्रोफ़ेशनल के निकलने के बाद रद्द करने पर भी पायलट में आपसे **कोई शुल्क नहीं** लिया जाता (नकद बुकिंग)।
- प्रोफ़ेशनल आपके घर पहुँच जाए तो कृपया ऐप से रद्द न करें — **हेल्पलाइन पर कॉल करें**, हम बात करके तय करेंगे।
- काम शुरू होने के बाद ऐप से रद्द नहीं होता — हेल्पलाइन पर कॉल करें।
- अगर प्रोफ़ेशनल पहुँचकर 10 मिनट इंतज़ार करे और 2 बार कॉल करे, फिर भी आप न मिलें, तो बुकिंग "ग्राहक नहीं मिले" मानकर बंद हो सकती है। पायलट में इसका भी आपसे कोई शुल्क नहीं।

## 6. रिफ़ंड (Refund) कब और कैसे मिलता है?
- **ऑनलाइन भुगतान / ऑनलाइन रिफ़ंड पायलट में उपलब्ध नहीं (pilot mein uplabdh nahi)** हैं (`payment_youpi_enabled = false`, `admin.controller.ts:3361`)।
- नकद बुकिंग में किसी विवाद या अधिक वसूली पर रिफ़ंड कंपनी के आधिकारिक UPI से किया जाता है — प्रोफ़ेशनल की जेब से नहीं (`COMPLAINT_SOP.md:19,23`)।
- मंज़ूर हुआ रिफ़ंड कंपनी के UPI से **3 कार्यदिवस** के अंदर आता है (₹2,000 से ज़्यादा के रिफ़ंड के लिए सीनियर एडमिन की मंज़ूरी लगती है)। *(नियम: `PILOT_POLICIES.md` P6)*
- अगर आपने नकद दिया पर ऐप में अब भी "भुगतान बाकी" दिख रहा है, तो घबराएँ नहीं — यह ऐप की एक जानी-पहचानी गड़बड़ी है। हेल्पलाइन पर बुकिंग नंबर बताएँ, हम 24 घंटे में जाँच कर देंगे। *(नियम: P7)*

## 7. शिकायत (Complaint) या वारंटी दावा कैसे करें?
- काम पूरा होने के **30 दिनों** के अंदर वही समस्या वापस आए, तो बिना अतिरिक्त मज़दूरी के दोबारा सेवा मिलती है (`PRICE_CARD_AND_FAQ.md:34`)।
- ऐप में बुकिंग के अंदर **Support / Report Issue** से टिकट बनाएँ, या हेल्पलाइन `[[FILL: ops number]]` पर कॉल/WhatsApp करें (`COMPLAINT_SOP.md:5-6`)।
- **आपात स्थिति:** ऐप का SOS अपने-आप किसी को अलर्ट **नहीं** करता। खतरे में सीधे **112** पर कॉल करें। SOS दबाने पर तीन बटन आते हैं: **112 पर कॉल करें**, **FixKaro सपोर्ट को कॉल करें**, **मेरी लोकेशन भेजें (WhatsApp / SMS)**। कॉल और संदेश आपको खुद करना / भेजना होता है। ग्राहक ऐप में यह बुकिंग चलने के दौरान ऊपर **सुरक्षा** (ढाल / shield) बटन में मिलता है।
- **Hinglish:** App ka SOS khud kisi ko alert **nahi** karta. Khatre mein seedha **112** par call karo. SOS dabane par 3 button aate hain: **Call 112**, **Call FixKaro support**, **Share my location (WhatsApp / SMS)**. Call aur message khud karna / bhejna padta hai. Customer app mein ye chalu booking ki screen par **Safety** (shield) button se khulta hai.

## 8. वेबसाइट पर QR कोड से लॉगिन कैसे करें?
*(तभी उपलब्ध जब एडमिन ने `login_qr_web_enabled` चालू किया हो — `admin.controller.ts:3357`)*
1. लैपटॉप/ब्राउज़र में FixKaro वेबसाइट खोलें और QR लॉगिन चुनें (`customer_web_auth_modal.dart:412`, `web_qr_login_panel.dart:52-94`)।
2. अपने **Android Customer ऐप** में **Profile → Scan QR** खोलें और स्क्रीन का QR स्कैन करें (`profile_screen.dart:398-413`, `qr_scan_screen.dart:11-66`)।
3. ऐप में दिखने वाला ब्राउज़र और शहर जाँचें, लैपटॉप पर दिख रहा **3 अंकों का कोड** डालें और **Approve** दबाएँ (`qr_scan_screen.dart:69-197`)। *(QR 120 सेकंड में एक्सपायर होता है और 3 गलत कोड पर लॉक हो जाता है — `qr-login.service.ts:8-9,166-174`।)*

## 9. अपना खाता (Account) कैसे हटाएँ?
- Customer ऐप में **Profile → Delete Account** पर जाएँ (`profile_screen.dart:433-450,1437-1505`)।
- सुरक्षा जाँच (`Step-Up` OTP/Truecaller, यदि `login_step_up_enabled` चालू हो) पूरी करें (`customer-profile.routes.ts:35-36`)।
- ध्यान दें: अगर कोई **बुकिंग चालू है, कोई शिकायत/विवाद खुला है, या रिफ़ंड बाकी है**, तो खाता तब तक नहीं हटेगा जब तक वह पूरा न हो जाए (`account-erasure.service.ts:43-112`)। खाता हटने पर नाम, फ़ोन, पते, फ़ोटो और चैट तुरंत हटा दिए जाते हैं (`account-erasure.service.ts:171-250`)।

---

## 10. संस्थापक सत्यापन तालिका (Numbers Used in This Document)
| मान (Value) | विवरण | स्रोत (`file:line`) |
|---|---|---|
| `₹599` / `₹199` | AC फ़ोम-जेट / नल रिपेयर बेस रेट | `backend/prisma/pilot_config.json:26,28` |
| `18%` (`1800` bps) | GST दर (GSTIN पक्का होने पर) | `backend/prisma/pilot_config.json:3`, `docs/PILOT_CONFIRM_SHEET.md:16-17` |
| `474001, 474002, 474003, 474004, 474011` | Express समर्थित पिनकोड | `backend/prisma/pilot_config.json:10-13,17` |
| `₹100` (`10000` paise) | Express शुल्क | `backend/prisma/pilot_config.json:49` |
| `₹50` / `₹299` | कूपन `GWALIOR50` छूट / न्यूनतम ऑर्डर | `backend/prisma/pilot_config.json:40,42` |
| `₹0` (नकद) | निकलने के बाद रद्द करने पर ग्राहक शुल्क (पायलट) | `PILOT_POLICIES.md` P2; ₹99 `cancellationFeePaise` (`pilot_config.json:50`) नकद में तभी लगता है जब `late_fee_cash_enabled` ON हो (डिफ़ॉल्ट OFF) |
| `3 कार्यदिवस` | रिफ़ंड UPI से | `PILOT_POLICIES.md` P6 |
| `₹2,000` (`200000` paise) | सीनियर एडमिन रिफ़ंड सीमा | `backend/prisma/pilot_config.json:52`, `docs/ops/COMPLAINT_SOP.md:19` |
| `30 दिन` | सर्विस रीवर्क वारंटी | `docs/ops/PRICE_CARD_AND_FAQ.md:34` |
| `112` | आपातकालीन हेल्पलाइन | `docs/ops/PRICE_CARD_AND_FAQ.md:38` |
| `3` अंक / `3` प्रयास / `120 सेकंड` | QR वेब लॉगिन कोड, लॉक सीमा व TTL | `backend/src/services/qr-login.service.ts:8-9,166-174` |
| `false` | `payment_youpi_enabled` डिफ़ॉल्ट | `backend/src/controllers/admin.controller.ts:3361` |
