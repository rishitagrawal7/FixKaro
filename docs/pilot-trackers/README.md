# Pilot trackers: roz kaise use karein

Ye khaali CSV templates hain. Excel mein khul jaate hain (UTF-8 BOM, isliye Hindi sahi dikhti hai).

## Pehle ye 3 rules

1. **Bhari hui sheet git mein kabhi commit mat karo.** Template ki copy banao (Google Drive / apne PC) aur wahi bharo.
2. **Aadhaar number, PAN number, bank number, OTP ya photo kabhi mat likho.** Sirf "documents dekhe: Y/N".
3. `FAKE` wali 2 example rows sirf samjhane ke liye hain. Copy banate hi delete karo.

Paise aur time ke rules (cancel, no-show, refund, rounding, credits) **sirf** [`PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) se lo.

## Din ka routine

| Time | Kya karna hai | Sheet |
|---|---|---|
| 9 am | Triggers check, open SOS, kal ke pending issues, aaj ke workers | `DAY1_STOP_TRIGGERS`, `ISSUES_LOG` |
| 12 pm | Triggers dobara, unassigned / late jobs | `DAY1_STOP_TRIGGERS` |
| 9 pm | Din ka total, cash milaan, feedback | `BOOKINGS_DAILY_LOG`, `DAILY_CASH_RECON`, `FEEDBACK_LOG` |
| Jab bhi ho | Naya worker / customer / problem | `WORKER_PIPELINE`, `CUSTOMER_LIST`, `ISSUES_LOG` |

**SOS:** app ka SOS button kisi ko alert nahi bhejta. Naye build mein wo sirf 112 call, support call aur location share ke options deta hai, aur Admin screen par kuch **nahi** aata (purana build ab bhi alert bana sakta hai). Isliye `openSos = 0` ka matlab "sab safe" nahi: emergency phone / WhatsApp se hi pata chalegi, support phone chalu rakho. Workers aur customers ko batao: **emergency mein 112**.

## Numbers kahan se aayenge

**Stop triggers aur booking counts** (ADMIN ya STAFF login chahiye):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://<api> -Login
```

Ye `GET /api/v1/admin/diagnostics/pilot-health` padhta hai aur triggers ki table dikhata hai. Saare `info.*` fields chahiye to engineer se poora JSON lo.

**Cash milaan:** `GET /api/v1/admin/cash-collection/reconciliation?date=YYYY-MM-DD&format=csv`. Admin app mein is report ka button nahi mila, isliye engineer se CSV download karwao. `DAILY_CASH_RECON.csv` ke pehle 20 columns usi CSV ke hain, to rows seedha paste ho jaati hain. Aakhri columns haath se bharo.

## Padhte waqt dhyaan

- `*_paise` wale columns paise mein hain (100 paise = ₹1).
- Cash report mein sirf **completed** jobs aate hain. `worker_unsettled_over_24h_paise` har row mein worker ka poora balance hai, isliye jod (sum) mat karo.
- `info.bookings.last24h` pichhle 24 ghante hai, calendar din nahi. `first20` pehli 20 bookings hai.
- App ke triggers aur runbook ke rules **alag** hain: jaise app cancel+fail 30% se upar par trip karta hai, runbook 25% cancellation par pause kehta hai; app complaints 3 se **zyada** par, runbook 3 ya zyada no-shows par. **Jo pehle lage, wahi maano.**
- Thresholds badal sakte hain. App ke response ka `threshold` aur source document hi sahi hain; sheet mein 2026-12-24 ki value hai.

## Files

| File | Kaam |
|---|---|
| `WORKER_PIPELINE.csv` | Worker lead se pehli job tak |
| `CUSTOMER_LIST.csv` | Invite kiye gaye customers |
| `BOOKINGS_DAILY_LOG.csv` | Har din ki ek row |
| `DAILY_CASH_RECON.csv` | Har worker, har din cash |
| `ISSUES_LOG.csv` | Har problem, severity aur owner |
| `FEEDBACK_LOG.csv` | Customer aur worker feedback |
| `DAY1_STOP_TRIGGERS.csv` | Har stop / pause rule, aaj ki value, breached Y/N. Har din nayi copy |
