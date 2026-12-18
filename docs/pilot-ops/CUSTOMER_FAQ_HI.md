# FixKaro ग्राहक सवाल-जवाब (FAQ — हिंदी)

> **रेट कार्ड और शर्तें:** कीमतें [`backend/prisma/pilot_config.json`](../../backend/prisma/pilot_config.json) और [`docs/ops/PRICE_CARD_AND_FAQ.md`](../ops/PRICE_CARD_AND_FAQ.md) के अनुसार हैं। नीति दस्तावेज़: [`docs/legal/PRIVACY_POLICY.md`](../legal/PRIVACY_POLICY.md), [`docs/legal/TERMS.md`](../legal/TERMS.md), [`docs/legal/DATA_DELETION.md`](../legal/DATA_DELETION.md)।

---

## 1. बुकिंग कैसे करें?
- **FixKaro** Android ऐप या वेबसाइट खोलें, अपना मोबाइल नंबर डालें और OTP से लॉगिन करें (`PRICE_CARD_AND_FAQ.md:28`)। *(अगर Android पर Truecaller चालू हो तो 1-टैप से भी लॉगिन कर सकते हैं — `truecaller_login_section.dart:31-32`।)*
- अपनी सेवा चुनें, पता और समय स्लॉट चुनें और बुकिंग पक्की करें (`booking_summary_screen.dart:226-392`)।
- ऐप न चले तो हेल्पलाइन पर कॉल/WhatsApp करें: `[[FILL: ops number]]` (`[[FILL: helpline hours]]`, `PILOT_DAY1.md:14-15`)।

## 2. कीमत (Price) और टैक्स क्या है?
- हर सेवा का बेस रेट पहले से तय है (जैसे AC फ़ोम-जेट ₹599, नल रिपेयर ₹199 — पूरा चार्ट [`PRICE_CARD_AND_FAQ.md`](../ops/PRICE_CARD_AND_FAQ.md) में देखें)।
- चेकआउट पर **18% GST** (`taxRateBasisPoints = 1800`, `PILOT_CONFIRM_SHEET.md:16-17`) जुड़ता है *(नोट: GSTIN पक्का होने पर ही लागू — `CA_QUESTIONS.md` / `PRICE_CARD_AND_FAQ.md:22`)*।
- Express पिनकोड (`474001`, `474002`, `474003`, `474004`, `474011`) में उसी दिन सेवा के लिए **₹100** अतिरिक्त एक्सप्रेस शुल्क लगता है (`pilot_config.json:10-17,49`)।
- **पहली बुकिंग कूपन `GWALIOR50`:** ₹299 से ऊपर के ऑर्डर पर फ्लैट ₹50 की छूट (`pilot_config.json:36-44`)।
- अगर काम के दौरान अतिरिक्त पार्ट या काम की ज़रूरत हो, तो प्रोफ़ेशनल ऐप में **Extra Work Quote** भेजेगा — आपकी मंज़ूरी के बिना कोई अतिरिक्त पैसा नहीं लगेगा (`PRICE_CARD_AND_FAQ.md:18`)।

## 3. नकद भुगतान (Cash Payment) कैसे काम करता है?
- आप काम पूरा होने पर **नकद** (या जब ऑनलाइन चालू हो तो Razorpay से) भुगतान कर सकते हैं (`PRICE_CARD_AND_FAQ.md:30`, `GWALIOR_LAUNCH_PLAN.md:19`)।
- प्रोफ़ेशनल को केवल ऐप में दिखने वाली कुल राशि दें। **किसी भी प्रोफ़ेशनल के निजी UPI पर पैसे न भेजें** (`CASH_SOP.md:6`, `PRICE_CARD_AND_FAQ.md:30`)।
- नकद देने के बाद ऐप में **"Paid in Cash"** से पुष्टि करें (`active_booking_tracking_screen.dart:869-914`) — यह तभी पक्का होता है जब इंटरनेट चालू हो और सर्वर से पुष्टि हो जाए।

## 4. बुकिंग का समय कैसे बदलें (Reschedule)?
- प्रोफ़ेशनल के निकलने (`WORKER_EN_ROUTE`) या काम शुरू होने से पहले आप ऐप में बुकिंग पर जाकर **Reschedule** चुन सकते हैं (`reschedule_booking_modal.dart:89-92`, `booking.controller.ts:1443-1477`)।
- बीती तारीख़ चुनने की अनुमति नहीं है (`PAST_DATE_NOT_ALLOWED`, `booking.controller.ts:1467-1477`)।

## 5. बुकिंग रद्द (Cancel) करने पर शुल्क क्या है?
- प्रोफ़ेशनल के निकलने से पहले रद्द करना **मुफ़्त** है (`PILOT_CONFIRM_SHEET.md:58`, `PRICE_CARD_AND_FAQ.md:32`)।
- प्रोफ़ेशनल के निकलने (`WORKER_EN_ROUTE`) के बाद रद्द करने पर **₹99 कैंसलेशन शुल्क** लागू होता है (`pilot_config.json:50`, `booking.controller.ts:1863,1895`)।
- एक बार प्रोफ़ेशनल घर पहुँच जाए (`WORKER_ARRIVED`) या काम शुरू हो जाए (`WORK_IN_PROGRESS`), तो ग्राहक ऐप से बुकिंग रद्द नहीं कर सकता — सहायता टीम से संपर्क करें (`booking.controller.ts:1787-1800`)।

## 6. रिफ़ंड (Refund) कब और कैसे मिलता है?
- ऑनलाइन भुगतान की गई बुकिंग रद्द होने पर (लागू कैंसलेशन शुल्क काटकर) रिफ़ंड प्रोसेस होता है (`booking.controller.ts:1894-1906`)। ₹2,000 से अधिक के रिफ़ंड के लिए सीनियर एडमिन मंज़ूरी लगती है (`pilot_config.json:52`, `COMPLAINT_SOP.md:19`)।
- रिफ़ंड बैंक खाते में आने का समय: `[[FILL: e.g. 5–7 कार्यदिवस]]` (Razorpay सेटलमेंट नियम अनुसार)।
- नकद बुकिंग का रिफ़ंड कंपनी के आधिकारिक UPI से किया जाता है — प्रोफ़ेशनल की जेब से नहीं (`COMPLAINT_SOP.md:19,23`)।

## 7. शिकायत (Complaint) या वारंटी दावा कैसे करें?
- काम पूरा होने के **30 दिनों** के अंदर वही समस्या वापस आए, तो बिना अतिरिक्त मज़दूरी के दोबारा सेवा मिलती है (`PRICE_CARD_AND_FAQ.md:34`)।
- ऐप में बुकिंग के अंदर **Support / Report Issue** से टिकट बनाएँ, या हेल्पलाइन `[[FILL: ops number]]` पर कॉल/WhatsApp करें (`COMPLAINT_SOP.md:5-6`)।
- सुरक्षा से जुड़ी किसी भी आपात स्थिति में ऐप का **SOS** दबाएँ और **112** पर कॉल करें (`PRICE_CARD_AND_FAQ.md:38`)।

## 8. वेबसाइट पर QR कोड से लॉगिन कैसे करें?
*(तभी उपलब्ध जब एडमिन ने `login_qr_web_enabled` चालू किया हो — `admin.controller.ts:3357`)*
1. लैपटॉप/ब्राउज़र में FixKaro वेबसाइट खोलें और QR लॉगिन चुनें (`customer_web_auth_modal.dart:412`, `web_qr_login_panel.dart:52-94`)।
2. अपने **Android Customer ऐप** में **Profile → Scan QR** खोलें और स्क्रीन का QR स्कैन करें (`profile_screen.dart:398-413`, `qr_scan_screen.dart:11-66`)।
3. ऐप में दिखने वाला ब्राउज़र और शहर जाँचें, लैपटॉप पर दिख रहा **3 अंकों का कोड** डालें और **Approve** दबाएँ (`qr_scan_screen.dart:69-197`)। *(QR 120 सेकंड में एक्सपायर होता है और 3 गलत कोड पर लॉक हो जाता है — `qr-login.service.ts:8-9,166-174`।)*

## 9. अपना खाता (Account) कैसे हटाएँ?
- Customer ऐप में **Profile → Delete Account** पर जाएँ (`profile_screen.dart:433-450,1437-1505`)।
- सुरक्षा जाँच (`Step-Up` OTP/Truecaller, यदि `login_step_up_enabled` चालू हो) पूरी करें (`customer-profile.routes.ts:35-36`)।
- ध्यान दें: अगर कोई **बुकिंग चालू है, कोई शिकायत/विवाद खुला है, या रिफ़ंड बाकी है**, तो खाता तब तक नहीं हटेगा जब तक वह पूरा न हो जाए (`account-erasure.service.ts:43-112`)। खाता हटने पर नाम, फ़ोन, पते, फ़ोटो और चैट तुरंत हटा दिए जाते हैं (`account-erasure.service.ts:171-250`)।
