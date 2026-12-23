# Pilot Data to Collect (Soft Launch → Public Go / No-Go Evidence)

> **Linked repo docs:** [`docs/PILOT_DAY1.md`](../PILOT_DAY1.md) (§5) · [`docs/pilot-ops/PILOT_WEEK1_OPS.md`](../pilot-ops/PILOT_WEEK1_OPS.md) · [`docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`](../pilot-ops/LAUNCH_DAY_RUNBOOK.md) · [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md)

---

## 1. Exact Metrics, Source & Proposed Decision Thresholds

| Metric | Where to Read (Admin / Log / Sheet) | Proposed Public Go / No-Go Threshold *(Proposal — Founder Confirms)* |
|---|---|---|
| **Bookings Created / Completed / Completion %** | Admin **Dashboard** & **Live Bookings** (`PILOT_DAY1.md` §5) | **≥ 85%** completion (`GWALIOR_LAUNCH_PLAN.md:81`); `< 70%` for 2 days = pause (`PILOT_WEEK1_OPS.md:25`) |
| **Cancellations (Customer / Worker / Ops) & No-Shows** | Admin **Live Bookings** + `PILOT_DAY1.md` §5 | **< 15%** cancellations (`GWALIOR_LAUNCH_PLAN.md:81`); `> 25%` or `3+` no-shows/day = pause |
| **Average Customer Rating & Ratings ≤ 2** | Admin **Bookings / Reviews** + same-day phone log | **≥ 4.2** avg rating (`GWALIOR_LAUNCH_PLAN.md:81`); `< 3.5` for 2 days = pause |
| **Cash Collected vs. Settled Variance (₹)** | Admin **Cash Collection** *(not Money Hub per `PJ-13`)* + `20:30` sheet | **₹0 unexplained variance** (`> ₹500` mismatch = immediate STOP, `PILOT_WEEK1_OPS.md:46`) |
| **Refunds & Payouts Accuracy** | Admin **Money Hub → Cash refunds** & **Worker Payouts** + bank statement | **0** double payouts / lost refunds |
| **Support Tickets & SOS Incidents** | Admin **Support Inbox** & **Safety/SOS** | **0** unresolved P0 SOS; complaints **≤ 10%** of bookings (`PILOT_WEEK1_OPS.md:49`) |
| **Repeat / Referred Customers & Source** | `PILOT_DAY1.md` §5 + WhatsApp/society tracking sheet (`GWALIOR_LAUNCH_PLAN.md:61,82`) | **10+ repeat or referred bookings** (`GWALIOR_LAUNCH_PLAN.md:82`) |
| **SMS OTP Delivery & Crash-Free Sessions** | MSG91 delivery logs + Firebase Crashlytics (`KEY_RESTRICTION_CHECKLIST.md:72`) | `[[FILL: e.g. >= 98% OTP delivery, >= 99% crash-free]]` *(Proposal)* |
| **Server Uptime & Backup/Restore Health** | `/ready` checks + `deploy/staging/restore-test.sh` weekly log | `100%` weekly `RESTORE TEST PASSED`; `0` outages `> 30 min` |
