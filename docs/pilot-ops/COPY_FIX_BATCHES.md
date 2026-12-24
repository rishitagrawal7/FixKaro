# Copy fixes, P0 only

From `COPY_REVIEW_HI_EN.csv` (branch `review-3`), code at main @ aafcf7c. 96 P0 rows: **66 ready to paste below**, 30 wait for the founder (questions at the end).

Rules: change both language blocks of each key; keep `{placeholders}` as written; run `flutter test test/l10n_test.dart` (not run here). No row needs a new value from code. 13 rows are reworded from the review so they need no new value and claim nothing unverified; where they differ from the CSV, use this file.

## Batch 1 (24 rows)

### lib/core/l10n/strings_common.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 237 / 731 | cancel_notice_fee | Your professional is already on the way, so cancelling costs ₹{fee}. You will get ₹{refund} back the same way you paid. | प्रोफ़ेशनल रास्ते में हैं, इसलिए रद्द करने पर ₹{fee} कटेंगे। ₹{refund} उसी तरीके से वापस आएँगे जिससे आपने पैसे दिए थे। |
| 281 / 775 | express_service | Express service (extra fee) | एक्सप्रेस सेवा (अतिरिक्त शुल्क) |
| 377 / 871 | worker_sos | Emergency help | इमरजेंसी मदद |
| 268 / 762 | support_desc | In the app | ऐप में मदद |
| 413 / 907 | app.offline_banner | No internet. Some things will not work until you are back online. | इंटरनेट नहीं है। नेट आने तक कुछ काम नहीं होंगे। |
| 92 / 586 | location_msg.web_only | We cannot read your location here. Type your address. | यहाँ लोकेशन नहीं मिल सकती। अपना पता लिखें। |

### lib/core/l10n/strings_customer.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 127 / 1220 | review_order.verify_failed | Payment not confirmed yet. Do not pay again; check My Bookings in a few minutes. | भुगतान अभी पक्का नहीं हुआ। दोबारा पैसे न दें; कुछ मिनट बाद 'मेरी बुकिंग' देखें। |
| 802 / 1895 | home.100_priority_fee_in_serviceable | Extra fee. Only if a partner is free. | अलग से शुल्क। पार्टनर खाली हो तभी। |
| 933 / 2026 | profile.tiers_99_dispatch_fee_refund | Cancel charge and refund rules | रद्द करने का शुल्क और रिफंड के नियम |
| 1014 / 2107 | refund_policy.partial_refund_99_dispatch_fee | Part refund (a fee is cut) | कुछ पैसे वापस (शुल्क कटेगा) |
| 1016 / 2109 | refund_policy.when_you_cancel_after_the | If you cancel after the partner has started for your home, a travel fee is cut. The rest is refunded. | पार्टनर आपके घर के लिए निकल चुके हों, तब रद्द करने पर आने-जाने का शुल्क कटेगा। बाकी पैसे वापस। |
| 331 / 1424 | active_booking_tracking.matching_a_background_verified_specialist | Finding a partner near {locality}... | {locality} के पास पार्टनर ढूंढ रहे हैं... |
| 664 / 1757 | trust_worker_verification.report_submitted_to_trust_safety | Report sent. Our team will check it. In danger, call 112. | शिकायत भेज दी। टीम इसे देखेगी। खतरा हो तो 112 पर कॉल करें। |
| 675 / 1768 | trust_worker_verification.fixkaro_privacy_guarantee_partner_sensitive | We check partner documents and do not show their ID numbers to customers. | हम पार्टनर के दस्तावेज़ जाँचते हैं और उनके ID नंबर ग्राहकों को नहीं दिखाते। |
| 18 / 1111 | checkout.verify_failed | Could not check your area. Check your internet and try again. | आपका इलाका चेक नहीं हो पाया। इंटरनेट देखें और फिर कोशिश करें। |
| 71 / 1164 | profile.faq4_q | What is the 30-day FixKaro warranty? | 30 दिन की FixKaro वारंटी क्या है? |
| 177 / 1270 | select_address.verify_failed | Could not check your area. Check your internet and try again. | आपका इलाका चेक नहीं हो पाया। इंटरनेट देखें और फिर कोशिश करें। |
| 222 / 1315 | payment_method_selector.online_desc | Pay now by UPI or card (Razorpay) | अभी UPI या कार्ड से पैसे दें (Razorpay) |
| 679 / 1772 | warranty_claim.30_day_fixkaro_guarantee | 30-day warranty | 30 दिन की वारंटी |
| 801 / 1894 | home.express_repair_60_min_priority | Express repair: faster partner search | एक्सप्रेस रिपेयर: पार्टनर जल्दी ढूंढेंगे |
| 864 / 1957 | customer_support.30_day_fixkaro_guarantee | 30-day warranty | 30 दिन की वारंटी |
| 866 / 1959 | customer_support.30_day_service_warranty_guarantee | 30-day service warranty | 30 दिन की सेवा वारंटी |
| 1021 / 2114 | refund_policy.30_day_fixkaro_service_guarantee | 30-day FixKaro warranty | 30 दिन की FixKaro वारंटी |
| 74 / 1167 | profile.faq2_a | You can change the time from My Bookings until the partner starts for your home. | पार्टनर के निकलने से पहले तक आप 'मेरी बुकिंग' से समय बदल सकते हैं। |

## Batch 2 (39 rows)

### lib/core/l10n/strings_customer_web.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 7 / 951 | web.booking.youpi_done | I have sent the money | मैंने पैसे भेज दिए हैं |
| 14 / 958 | web.booking.youpi_disclosure | UPI trial: you pay our UPI ID {vpa}. Checking can take {minutes} minutes or more. If a refund is due, our team sends it by hand; it is not automatic. Limit {cap} per booking. You can also pay cash. | UPI अभी ट्रायल में है: पैसे हमारी UPI ID {vpa} पर भेजें। जाँच में {minutes} मिनट या ज़्यादा लग सकते हैं। पैसे वापस करने हों तो हमारी टीम खुद भेजती है, अपने-आप नहीं आते। एक बुकिंग पर सीमा {cap} है। आप नकद भी दे सकते हैं। |
| 279 / 1218 | web.booking_details.are_you_sure_you_want | Cancel booking #{bookingId}? Free until the partner starts for your home. After that a charge applies. | बुकिंग #{bookingId} रद्द करें? पार्टनर के निकलने तक मुफ़्त है। उसके बाद शुल्क लगेगा। |
| 512 / 1450 | web.home.inspect_the_completed_work_share | Check the work, tell the 4-digit PIN, then pay. 30-day warranty applies. | काम देखें, 4 अंकों का PIN बताएँ, फिर पैसे दें। 30 दिन की वारंटी। |
| 806 / 1742 | web.support.cancellation_policy_instant_refund_credit | Cancel rules and refund time | रद्द करने के नियम और रिफंड का समय |
| 822 / 1758 | web.support.how_to_download_official_gst | How to get your receipt | रसीद कैसे मिलेगी |
| 130 / 1069 | web.booking.background_checked_trained_professional | ID checked by FixKaro | FixKaro ने पहचान पत्र जाँचा है |
| 283 / 1222 | web.booking_details.background_checked_trained_professional | ID checked by FixKaro | FixKaro ने पहचान पत्र जाँचा है |
| 477 / 1414 | web.home.a_background_checked_uniformed_technician | A partner whose ID we checked comes to your home. You can follow them on the map. | पहचान जाँचा हुआ पार्टनर आपके घर आएगा। आप नक्शे पर देख सकते हैं। |
| 538 / 1476 | web.home.short_circuit_burst_pipe_water | Short circuit or burst pipe? Switch off power or water first. Then book a partner. | शॉर्ट सर्किट या पाइप फटा? पहले बिजली या पानी बंद करें। फिर पार्टनर बुक करें। |
| 546 / 1484 | web.home.stress_free_home_repairs_executed | Home repairs in Gwalior | ग्वालियर में घर की मरम्मत |
| 19 / 963 | web.booking.express_duration | Express (if a partner is free) | एक्सप्रेस (पार्टनर खाली हो तो) |
| 170 / 1109 | web.booking.fixkaro_service_guarantee | 30-day service warranty | 30 दिन की सेवा वारंटी |
| 190 / 1129 | web.booking.not_satisfied_we_make_it | Same problem within 30 days? We redo the work. | 30 दिन में वही दिक्कत? काम दोबारा करेंगे। |
| 228 / 1168 | web.booking.same_issue_recurs_within_30 | Same problem within 30 days? No labour charge for the redo. | 30 दिन में वही दिक्कत? दोबारा काम की मज़दूरी नहीं लगेगी। |
| 231 / 1171 | web.booking.satisfaction_promise | 30-day warranty | 30 दिन की वारंटी |
| 335 / 1273 | web.booking_details.not_satisfied_we_make_it | Same problem within 30 days? We redo the work. | 30 दिन में वही दिक्कत? काम दोबारा करेंगे। |
| 346 / 1284 | web.booking_details.same_issue_within_30_days | Same problem within 30 days? No labour charge for the redo. | 30 दिन में वही दिक्कत? दोबारा काम की मज़दूरी नहीं लगेगी। |
| 348 / 1286 | web.booking_details.satisfaction_promise | 30-day warranty | 30 दिन की वारंटी |
| 430 / 1367 | web.catalog.fixkaro_30_day_rework_guarantee | FixKaro 30-day warranty | FixKaro 30 दिन की वारंटी |
| 454 / 1391 | web.catalog.verified_technicians_transparent_billing_and | Price shown before you book. Extra work only if you approve. | बुक करने से पहले कीमत दिखेगी। अतिरिक्त काम आपकी हाँ के बाद ही। |
| 475 / 1412 | web.home.60_min_express | EXPRESS | एक्सप्रेस |
| 476 / 1413 | web.home.60_min_express_dispatch | EXPRESS SERVICE | एक्सप्रेस सेवा |
| 491 / 1430 | web.home.choose_your_service_with_transparent | Choose a service, then a date and time, or ask for Express. | सेवा चुनें, फिर तारीख और समय, या एक्सप्रेस चुनें। |
| 540 / 1478 | web.home.short_circuit_pipe_burst_water | Short circuit or burst pipe? Switch off power or water first. Then book a partner. | शॉर्ट सर्किट या पाइप फटा? पहले बिजली या पानी बंद करें। फिर पार्टनर बुक करें। |
| 551 / 1489 | web.home.urgent_breakdown_pro_at_doorstep | Urgent problem? Ask for Express. | जल्दी चाहिए? एक्सप्रेस चुनें। |
| 553 / 1491 | web.home.urgent_breakdown_pro_at_your | Urgent problem? Ask for Express. | जल्दी चाहिए? एक्सप्रेस चुनें। |
| 816 / 1752 | web.support.fixkaro_30_day_rework_guarantee | 30-day warranty details | 30 दिन की वारंटी की जानकारी |
| 113 / 1052 | web.auth.too_many_attempts_please_wait | Too many attempts. Please wait a minute and retry. | बहुत बार कोशिश हुई। एक मिनट रुककर फिर करें। |

### lib/core/l10n/strings_worker.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 11 / 908 | worker.tax.tds | TDS cut | कटा TDS |
| 108 / 1005 | worker.customer_no_show.150_guaranteed_visit_fee | Visit fee if the customer is not there | ग्राहक न मिले तो विज़िट का शुल्क |
| 118 / 1015 | worker.customer_no_show.no_show_resolved_150 | Report accepted. The visit fee is added to your earnings. | रिपोर्ट मान ली गई। विज़िट का शुल्क आपकी कमाई में जुड़ गया। |
| 421 / 1318 | worker.referrals.share_your_referral_code | Share your code. You get a bonus when they finish their first jobs. | अपना कोड भेजें। वे अपने पहले काम पूरे करें तो आपको बोनस मिलेगा। |
| 629 / 1526 | worker.tax_document.audited | Recorded | दर्ज |
| 630 / 1527 | worker.tax_document.authoritative_tax_statement_for | Earnings and TDS summary for {selectedYear} saved. It is not a tax certificate. | {selectedYear} का कमाई और TDS का हिसाब सेव हुआ। यह टैक्स सर्टिफिकेट नहीं है। |
| 631 / 1528 | worker.tax_document.download_form_26as_tds | Download TDS summary | TDS का हिसाब डाउनलोड करें |
| 703 / 1600 | worker.customer_no_show.submit_no_show_claim | Customer not found: claim visit fee | ग्राहक नहीं मिला: विज़िट का शुल्क माँगें |
| 272 / 1169 | worker.language_voice.control_app_flow_with | Controlling the app by voice is not available yet. | आवाज़ से ऐप चलाना अभी उपलब्ध नहीं है। |
| 354 / 1251 | worker.profile.emergency_sos_protocol | Emergency help | इमरजेंसी मदद |

## Batch 3 (3 rows)

### lib/core/services/pdf_receipt_service.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 155 | (typed in code) | 'FixKaro receipt - ${booking.id}' | (English only) |
| 94 | (typed in code) | FixKaro 30-day service warranty | (English only) |

### lib/features/admin/presentation/admin_payments_payouts_view.dart
| Line EN / HI | Key | English | Hindi |
|---|---|---|---|
| 156 | (typed in code) | decision == 'PAID' ? 'Mark this payout as paid? Check the amount and name first.' : 'Reject this payout?' | (English only) |

## Founder questions (15, covering 30 rows)
If there is no answer, use the default.

1. **Which checks does every partner really get (ID, police, skills)?**
   Default: Say only "ID documents checked". The "ID checked" rows in the batches assume ID is checked for every partner: confirm that.
   Rows: `profile.faq3_a`, `home_hero_subtitle`
2. **What does Express promise?**
   Default: Faster partner search for an extra fee shown before booking. No time, no refund promise.
   Rows: `booking_summary.faster_dispatch_for_an_extra`, `home.express_repair_60_min_priority_2`
3. **How many days does a refund take?**
   Default: No number: "We will tell you when your refund is sent."
   Rows: `pay_msg_verify_failed`, `refund_policy.t_upi`, `refund_policy.t_credit`, `web.support.refund_timeframe_for_cancelled_bookings`
4. **Is money refunded if the customer cancels after the partner arrives?**
   Default: Say "contact support" (as the terms do), not "non-refundable".
   Rows: `refund_policy.non_refundable`, `refund_policy.once_the_technician_has_arrived`
5. **Does the 30-day warranty cover parts, and which services?**
   Default: No labour charge for the same problem; parts only after the customer approves the price.
   Rows: `profile.faq4_a`, `refund_policy.free_rework_on_every_completed`
6. **What is the real support number, WhatsApp and email?**
   Default: Use only the number set in the app build (SUPPORT_PHONE); remove 1800-123-FIXKARO.
   Rows: `customer_support.official_support_tickets_are_linked`
7. **What are support hours and reply time?**
   Default: State neither; remove 24x7 and 4 hours.
   Rows: `support_24_7`, `profile.support_24x7`, `customer_support.support_24x7`, `customer_support.email_response_within_4_hours`
8. **What are the real referral reward and offers?**
   Default: Show no amounts; list only live coupons.
   Rows: `refer_earn_desc`, `web.home.save_up_to_flat_100`
9. **Which payment methods are live, and where does a partner hand in cash?**
   Default: Cash and UPI only; remove the Partner Hub line.
   Rows: `web.support.accepted_payment_modes_upi_cards`, `worker.cash_upi_earnings.2_or_deposit_cash`
10. **What is the no-show visit fee, and when is it paid?**
   Default: Partner can send a report; promise no amount or date.
   Rows: `worker.customer_no_show.if_the_customer_does`
11. **How long does a partner payout take?**
   Default: No time: "sent to your verified UPI or bank account".
   Rows: `worker.support.payouts_are_processed_within`
12. **Is FixKaro GST registered, and at what rate (CA)?**
   Default: Label "Taxes" / "टैक्स" with no rate.
   Rows: `tax`
13. **Which TDS section and rate apply (CA)?**
   Default: "TDS may be cut; see your summary." No section or rate.
   Rows: `worker.tax_document.tds_deducted_under_section`
14. **When will final Terms, Privacy Policy and Partner Terms be published?**
   Default: Keep the DRAFT notice and do not launch publicly until they are.
   Rows: `legal_terms_body`, `legal_privacy_body`, `legal_draft_notice`, `worker.login.by_continuing_you_agree`
15. **How long are ID documents kept, and how does a partner withdraw consent?**
   Default: Keep "only to verify me as a partner"; withdrawal by contacting support; no period stated.
   Rows: `worker.consent.id_text`
