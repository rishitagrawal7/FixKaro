# Soft launch calendar: day 0 se day 14

**Launch date (D0): `[[FILL: date]]`**

Ye kaam ki list hai, result ka vaada nahi. Sheets: [`docs/pilot-trackers/`](../pilot-trackers/README.md). Paise aur time ke rules: [`PILOT_POLICIES.md`](PILOT_POLICIES.md). Stop rules: [`PILOT_WEEK1_OPS.md`](PILOT_WEEK1_OPS.md) §4. Data list: `docs/public-launch/PILOT_DATA_TO_COLLECT.md` (PR #57; merge hone tak wahan).

## D0 se pehle (go / no-go)

Sab "haan" hone chahiye, warna date aage badhao:

- [ ] [`LAUNCH_BLOCKERS_TRACKER.md`](LAUNCH_BLOCKERS_TRACKER.md) ke launch blockers band hain ya founder ne likh kar accept kiye hain. (2026-12-24: tracker mein SOS, account deletion, pehla admin khule likhe hain; SOS fix PR #67 se merge hua hai, phone par test baaki.)
- [ ] [`LAUNCH_DAY_RUNBOOK.md`](LAUNCH_DAY_RUNBOOK.md) ke checks aur `PILOT_DAY1.md` §1 poore.
- [ ] Policies approve: `PILOT_POLICIES.md` ke boxes tick.
- [ ] Har phone par naya build, aur har worker ko bataya: emergency mein **112**; SOS button khud kisi ko call ya alert nahi karta.

## Roz ke 3 checks

| Time | Check |
|---|---|
| **9 am** | `pilot_daily.ps1` (triggers), support phone ke missed calls / WhatsApp, Admin Safety/SOS screen, `/ready`, kal ka backup, aaj ke workers online |
| **12 pm** | Triggers, bina worker wali aur late jobs, payment / OTP failure, naye complaints |
| **9 pm** | `BOOKINGS_DAILY_LOG`, `DAILY_CASH_RECON` (har rupaya), refunds, `ISSUES_LOG`, `FEEDBACK_LOG`, kal ka plan |

Koi **STOP** trigger lage to turant: bookings band, open booking wale customers ko call, phir wajah dhoondo.

## Din-wise

| Day | Founder ka kaam | Feedback / data |
|---|---|---|
| **D0** `[[FILL: date]]` | Pehle sirf jaan-pehchaan wale customers. 12 pm par har soft-open job check karke public ka faisla (`PILOT_DAY1.md` §2) | Har customer ko call |
| **D1** | Sab 3 checks. Shaam: invite badhana hai? (neeche rule) | Har job ka phone feedback |
| **D2** | `restore-test.sh` chalwao. Pehli 10 completed jobs customer se phone par confirm | Worker se: app mein kya atka |
| **D3** | **Review 1** (neeche sawal) | Week-1 numbers vs triggers; kya toota, kya badla |
| **D4** | Jo trade / pincode kamzor hai wahan worker dhoondo | Top 3 complaints |
| **D5** | Worker pipeline: agle workers ka verification aur training | Payout aur credits haath se jodo (policy ke hisaab se) |
| **D6** | Cash settlement aur pending refunds saaf karo | Repeat customer kaun |
| **D7** | **Review 2** | Weekly: jobs per worker per day, repeat customers, worker drop-outs, top 3 complaints, agle hafte ka badlaav |
| **D8** | Review 2 ke actions shuru | Source-wise bookings (`CUSTOMER_LIST`) |
| **D9** | Low rating (2 ya kam) wale har case par call | Rating aur wajah |
| **D10** | Workers ke saath 30 minute baithak | Unki dikkatein `ISSUES_LOG` mein |
| **D11** | Unit cost dekho: travel credit, coupon, SMS, server bill | Rate card ke UNVERIFIED daam local mein check karo |
| **D12** | Backup se restore dobara; open issues band karo | Server uptime, backup |
| **D13** | Do hafte ke numbers ek sheet mein jodo | `PILOT_DATA_TO_COLLECT.md` ka har metric bharo; jo nahi mila wahan "data nahi" likho |
| **D14** | **Review 3**: aage kya | Customers aur workers dono se: dobara use / kaam karoge? |

## Worker aur customer kab badhayein

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](STOP_THRESHOLDS.md).

- Sirf tab jab **koi stop trigger nahi laga** aur completion **70% se upar** hai (`LAUNCH_DAY_RUNBOOK.md`, D1 evening).
- Worker pehle, customer baad mein: jis trade / pincode mein backup worker nahi, wahan invite mat badhao.
- Ek baar mein chhota batch: `[[FILL: kitne customers]]`. Phir 2 din dekho.
- Naya worker: documents, training aur 1 supervised test job ke baad hi.

## Review ke sawal

Har review mein jawab likho: **Continue / Pause / Stop**, wajah ke saath.

**D3**
1. Koi safety, data ya paise wala incident? (Haan = aage mat badho.)
2. Har cash rupaya aur har refund mil gaya?
3. Kaunsi bookings cancel / fail hui aur kyun?
4. OTP / login aur app crash ki shikayat?
5. Workers ko job notification time par mil raha hai?

**D7**
1. Completion, cancellation, no-show, rating: har ek runbook ki limit ke andar?
2. Kaunsa trade ya pincode baar-baar fail ho raha hai?
3. Kitne workers active, kitne chhod gaye?
4. Complaints ki top 3 wajah aur unka fix?
5. Support akele sambhal pa rahe ho?

**D14**
1. 14 din mein koi stop trigger? Kya pakki fix hui?
2. Repeat / referral bookings kitni (number, andaza nahi)?
3. Har job par kamai / nuksaan kya raha?
4. Legal, GST (CA), privacy ke khule sawal band hue?
5. Agla kadam: isi scale par aur 2 hafte, naya area, ya rukna?

`PILOT_DATA_TO_COLLECT.md` ke thresholds **proposal** hain; D14 se pehle founder final kare: `[[FILL: final thresholds]]`.
