# Stop thresholds: one table

Two sets of rules exist and they do not match. **Use whichever trips first.** No code was changed to make them agree.

- **App** = `GET /api/v1/admin/diagnostics/pilot-health` (values from `backend/prisma/pilot_config.json` `pilotHealth`; defaults in `backend/src/config/pilot-settings.ts`, both the same today). A trigger trips when the value is **more than** the number.
- **Runbook** = the rules people apply by hand (`PILOT_DAY1.md` §3, `pilot-ops/PILOT_WEEK1_OPS.md` §4).

Values as of 2026-12-24. The app response's `threshold` field and the source file win over this page.

| Signal | App | Runbook | Action | Sources |
|---|---|---|---|---|
| Cancellations | cancelled **plus payment-failed** over **30%** (first 20 bookings, and last 24 h; needs 5 bookings) | cancellation rate above **25%** | Pause | `pilot_config.json`; `PILOT_DAY1.md` §3 |
| Completion | not measured | below **70%** for 2 days | Pause trade / pincode | `PILOT_DAY1.md` §3 |
| Average rating | not measured | below **3.5** for 2 days | Pause | `PILOT_DAY1.md` §3 |
| Worker no-shows | not a trigger (count shown in a note) | **3 or more** in a day | Pause trade / pincode | `pilot-health.service.ts`; `PILOT_DAY1.md` §3 |
| Complaints | more than **3** a day | more than **10%** of bookings in a day | Pause | `pilot_config.json`; `PILOT_DAY1.md` §3 |
| Cash mismatch, rupees | over **₹500** a day | over **₹500** | Stop | `pilot_config.json`; `PILOT_DAY1.md` §3 |
| Cash mismatch, count | more than **2** a day | any money wrong | Stop | `pilot_config.json`; `PILOT_DAY1.md` §3 |
| Cash handed over, worker not confirmed | counts as a mismatch after **2 h** | none | Check | `pilot_config.json` |
| Double charge, lost refund, wrong worker payment | not detected | any one | Stop | `PILOT_DAY1.md` §3 |
| Login failures (Truecaller, OTP, each) | over **20%** in 15 min (needs 5 attempts) | failing for more than **15 min** | Switch off / Stop | `pilot_config.json`; `PILOT_DAY1.md` §3 |
| App or server down | not a trigger (`info.ready` only) | more than **30 min** | Stop | `pilot-health.service.ts`; `PILOT_DAY1.md` §3 |
| Safety incident, data or key leak | never trips by itself (`p0_manual`) | any one | Stop | `pilot-health.service.ts`; `PILOT_DAY1.md` §3 |

**Hinglish:** App aur runbook ke numbers alag hain (cancellation: app 30%, runbook 25%). **Jo pehle lage, wahi maano.**

SOS note: the app's SOS alerts nobody, so a safety incident reaches you by phone. Wider-launch targets in `GWALIOR_LAUNCH_PLAN.md` are goals, not stop triggers.
