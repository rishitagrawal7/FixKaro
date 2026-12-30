# Copy glossary: one word per idea

For the customer, web and partner apps. New strings use these words. Hindi needs the founder's native check (HINDI_NATIVE_CHECK.csv).

| Idea | English | Hindi | Do not use |
|---|---|---|---|
| Booking | booking | बुकिंग | ऑर्डर (only the payment gateway's "order ID") |
| Person doing the work, seen by the customer | professional | प्रोफ़ेशनल | worker, specialist, technician, partner, कारीगर, तकनीशियन, टेक्नीशियन, विशेषज्ञ |
| Same person, in the partner app | partner | पार्टनर | वर्कर |
| Customer | customer | ग्राहक | कस्टमर |
| Paying after the job | cash | नकद | कैश |
| Money to a partner | payout | पेआउट | भुगतान निकासी |
| Payment | payment | भुगतान | पेमेंट |
| Money back | refund | रिफंड | रिफ़ंड, धनवापसी |
| Cancel | cancel | रद्द करें | कैंसल |
| Reschedule | change the time | समय बदलें | रीशेड्यूल |
| Confirm | confirm | पक्का करें / पुष्टि | कन्फर्म |
| Verified | verified | सत्यापित | वेरिफ़ाइड |
| One-time password (SMS) | OTP | OTP | ओटीपी |
| Code shown in a booking | PIN | PIN | पिन (पिन is only for PIN code and map pin) |
| Identity documents | KYC | KYC | केवाईसी |
| Support team | support | सपोर्ट | सहायता |
| Help (the act) | help | मदद | |
| SOS | Emergency help | इमरजेंसी मदद | SOS as a button label: nothing is alerted automatically |
| Photo / check | photo / check | फ़ोटो / जांच | फोटो, जाँच |

Style: short sentences, say what the button does next, never show an error code or exception text.

Legal and policy text (privacy and most of terms) was **not** edited, even where it uses an old word. The cancellation rule (Terms section 3, refund policy tiers, late fee, FAQ, support) now comes from the `cancel_rule.*` strings and states only what the server enforces; [[DECIDE]] D12/D13; see the `legal` and `money` rows in HINDI_NATIVE_CHECK.csv.

Admin panel: English only; it calls the person a **worker**. App notification titles and messages are English only for now.
