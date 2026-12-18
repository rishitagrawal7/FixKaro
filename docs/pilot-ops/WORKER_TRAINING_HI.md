# FixKaro पार्टनर (वर्कर) ट्रेनिंग गाइड — हिंदी

> **नोट:** Numbers in this document come from `pilot_config.json` and code on 2026-12-18; founder must confirm against `PILOT_CONFIRM_SHEET.md` before sharing.

> **आधिकारिक संदर्भ:** नियम और सीमाएँ [`docs/PILOT_CONFIRM_SHEET.md`](../PILOT_CONFIRM_SHEET.md) और [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md) §8 से ली गई हैं। भर्ती स्क्रिप्ट के लिए देखें [`docs/ops/WORKER_RECRUITMENT_AND_ONBOARDING.md`](../ops/WORKER_RECRUITMENT_AND_ONBOARDING.md)।

---

## 1. ऐप इंस्टॉल और लॉगिन
1. अपने Android फ़ोन में **FixKaro Partner** ऐप (`in.fixkaro.worker`) इंस्टॉल करें (`docs/PLAY_STORE_CHECKLIST.md:3-4`)।
2. **Truecaller से लॉगिन (अगर चालू हो):** अगर फ़ोन में Truecaller है और `login_truecaller_enabled` चालू है, तो **"Continue with Truecaller"** दबाएँ (`truecaller_login_section.dart:31-32,100`) और सहमति दें। *(ध्यान दें: ग्राहक नंबर से वर्कर ऐप में लॉगिन नहीं होगा — `PHONE_REGISTERED_AS_CUSTOMER`, `worker.controller.ts:400-402`।)*
3. **OTP से लॉगिन:** अपना 10 अंकों का मोबाइल नंबर डालें और SMS में आया 6 अंकों का OTP दर्ज करें (`ADMIN_RUNBOOK.md:113`)।
4. पहली बार लॉगिन पर **नाम, फ़ोटो, काम की श्रेणी** (AC / प्लंबिंग / बिजली / अप्लायंस) और **पिनकोड** चुनें (`ADMIN_RUNBOOK.md:114`)।
5. **KYC पूरा करें:** आधार/PAN और बैंक खाते (अपने नाम का) की साफ़ फ़ोटो अपलोड करें (`ADMIN_RUNBOOK.md:117`)। KYC मंज़ूर होने से पहले आप **ऑनलाइन नहीं** जा सकते (`ADMIN_RUNBOOK.md:119`)।

---

## 2. जॉब लेना और ग्राहक तक पहुँचना
1. डैशबोर्ड पर **Go Online** दबाएँ (`ADMIN_RUNBOOK.md:122`)।
2. नया जॉब आने पर **पता, समय और कमाई** देखकर **Accept Job** दबाएँ (`worker_task_details_screen.dart:1345-1371`)।
   - *कमाई:* जॉब सबटोटल का **80%** आपका (20% कंपनी कमीशन) + यात्रा भत्ता **₹8/km** (`pilot_config.json:47,57`, `PILOT_CONFIRM_SHEET.md:55,68`)।
3. घर से निकलते समय **On the way (Start Transit)** दबाएँ (`worker_task_details_screen.dart:1393-1412`)।
4. ग्राहक के पते से **300 मीटर के अंदर** पहुँचकर GPS चालू रखते हुए **Arrived** दबाएँ (`worker_task_details_screen.dart:1440-1486`, `pilot_config.json:55`)। *(अगर GPS 150 मीटर से कम सटीक हो तो दोबारा कोशिश करें — `pilot_config.json:56`।)*
5. काम शुरू करने से पहले ग्राहक से **4 अंकों का Start Job OTP** पूछकर ऐप में डालें (`worker_task_details_screen.dart:1825-1920`)।

---

## 3. अतिरिक्त काम का Quote भेजना
- पहले से तय रेट के अलावा कोई अतिरिक्त काम या पार्ट लगे तो **अपने मन से कीमत न लें**।
- ऐप में **Extra Work Quote** भेजें और ग्राहक की मंज़ूरी मिलने के बाद ही काम करें (`ADMIN_RUNBOOK.md:125`, `worker_extra_work_quotes_screen.dart:48-165`)।

---

## 4. काम पूरा करना, कैश लेना और Confirm करना
1. काम खत्म होने पर **Complete Service** दबाएँ, **1 से 3 काम की फ़ोटो (`AFTER_PHOTO`)** अपलोड करें और ग्राहक से **4 अंकों का Completion PIN** लेकर डालें (`worker_task_details_screen.dart:1922-2230`)। *(नोट: ऐप में अभी केवल `AFTER_PHOTO` अपलोड है, `BEFORE_PHOTO` अपलोड उपलब्ध नहीं है — `worker_task_details_screen.dart:1964`।)*
2. **कैश कलेक्शन (`docs/ops/CASH_SOP.md:3-8`):**
   - ग्राहक को ऐप में दिखने वाली **सही कुल राशि** दिखाएँ और ठीक उतना ही नकद लें।
   - तुरंत ऐप में **Confirm Cash Received** दबाकर राशि दर्ज करें (`worker_task_details_screen.dart:1518-1595`)।
   - **कभी भी अपने निजी UPI पर पैसा न लें।**
   - **₹5,000 कैश लिमिट:** अगर आपके पास ₹5,000 या उससे ज़्यादा अनसेटल कैश जमा हो गया, तो **नए जॉब बंद** हो जाएँगे (`pilot_config.json:51`, `PILOT_CONFIRM_SHEET.md:59`)। समय पर ऑफ़िस में जमा करें।

---

## 5. जॉब रद्द करना (Cancel)
- अगर आप किसी कारण से काम नहीं कर सकते, तो पहले ऑफ़िस/हेल्पलाइन को फ़ोन करें (`PILOT_DAY1.md:14` `[[FILL: helpline]]`)।
- ग्राहक द्वारा काम शुरू होने (`WORK_IN_PROGRESS`) या पहुँचने (`WORKER_ARRIVED`) के बाद ऐप से रद्द करना बंद है (`booking.controller.ts:1787-1800`)।

---

## 6. नेटवर्क कमज़ोर या ऑफ़लाइन होने पर
- नेटवर्क जाने पर ऊपर लाल **No Internet Connection** पट्टी दिखेगी (`worker_main_navigation.dart:346-371`) और Jobs टैब पर पेंडिंग एक्शन गिनती दिखेगी (`:437-458`)।
- स्टेटस अपडेट या खर्च ऑफ़लाइन होने पर **कतार (queue)** में सेव हो जाते हैं और नेटवर्क आते ही अपने-आप सिंक होते हैं (`worker_offline_sync_service.dart:263-323`, `worker_connectivity_service.dart:36-42`)।
- **सावधानी:** कैश कन्फ़र्मेशन (`Confirm Cash Received`) **ऑफ़लाइन नहीं** होता — नेटवर्क आने पर ही करें (`worker_task_details_screen.dart:1559-1563`)।

---

## 7. पेआउट (Payout) और सुरक्षा (Safety)
- **पेआउट:** कम से कम **₹500** कमाई होने पर ऐप से पेआउट मांग सकते हैं (दिन में अधिकतम **3 बार**, `pilot_config.json:58-59`)। बैंक खाते की जानकारी बदलने या पेआउट पर **Step-Up OTP / Truecaller** जाँच आ सकती है (`worker.routes.ts:185-193`)। पेआउट साइकिल: `[[FILL: e.g. साप्ताहिक / हर शुक्रवार]]`।
- **सुरक्षा:** किसी भी ख़तरे में ऐप का **SOS** बटन दबाएँ और **112** पर कॉल करें (`ADMIN_RUNBOOK.md:140`)। ऑफ़िस हेल्पलाइन: `[[FILL: number]]` (`[[FILL: hours]]`, `PILOT_DAY1.md:14-15`)।

---

## 8. क्या करें और क्या न करें (Do / Don't)
| ज़रूर करें (Do) | बिल्कुल न करें (Don't) |
|---|---|
| समय पर पहुँचें; देर हो तो ग्राहक व ऑफ़िस को पहले बताएँ (`ADMIN_RUNBOOK.md:135`)। | ऐप के बाहर ग्राहक से काम या पैसा न लें — खाता बंद हो सकता है (`ADMIN_RUNBOOK.md:136`)। |
| साफ़ कपड़े पहनें, डिजिटल ID साथ रखें, सम्मान से बात करें (`ADMIN_RUNBOOK.md:137`)। | अपने निजी UPI पर भुगतान न माँगें (`CASH_SOP.md:6`)। |
| कैश लेने पर तुरंत ऐप में सही राशि दर्ज करें (`CASH_SOP.md:5`)। | WhatsApp या चैट में पूरा 12 अंकों का आधार नंबर न भेजें (`kyc-number.ts:2`)। |

---

## 9. संस्थापक सत्यापन तालिका (Numbers Used in This Document)
| मान (Value) | विवरण | स्रोत (`file:line`) |
|---|---|---|
| `10` अंक / `6` अंक | मोबाइल नंबर / SMS OTP लंबाई | `docs/ADMIN_RUNBOOK.md:113`, `worker_validators.dart:14` |
| `80%` / `20%` | वर्कर हिस्सा / कंपनी कमीशन | `backend/prisma/pilot_config.json:47`, `docs/PILOT_CONFIRM_SHEET.md:55` |
| `₹8/km` (`800` paise) | यात्रा भत्ता | `backend/prisma/pilot_config.json:57`, `docs/PILOT_CONFIRM_SHEET.md:68` |
| `300 m` / `150 m` | Arrival GPS सीमा / खराब GPS सीमा | `backend/prisma/pilot_config.json:55-56`, `docs/PILOT_CONFIRM_SHEET.md:66-67` |
| `4` अंक | Start Job OTP और Completion PIN | `lib/features/worker/presentation/worker_task_details_screen.dart:1854,2138-2148` |
| `1–3` फ़ोटो | काम पूरा करने पर `AFTER_PHOTO` | `lib/features/worker/presentation/worker_task_details_screen.dart:1922-1968` |
| `₹5,000` (`500000` paise) | अधिकतम अनसेटल कैश सीमा | `backend/prisma/pilot_config.json:51`, `docs/PILOT_CONFIRM_SHEET.md:59` |
| `₹500` (`50000` paise) | न्यूनतम पेआउट अनुरोध | `backend/prisma/pilot_config.json:58`, `docs/PILOT_CONFIRM_SHEET.md:69` |
| `3` बार प्रतिदिन | अधिकतम दैनिक पेआउट अनुरोध | `backend/prisma/pilot_config.json:59`, `docs/PILOT_CONFIRM_SHEET.md:70` |
| `112` | आपातकालीन कॉल नंबर | `docs/ADMIN_RUNBOOK.md:140` |
| `12` अंक | पूर्ण आधार संख्या (मास्किंग के लिए निषिद्ध) | `backend/src/utils/kyc-number.ts:2,11` |
