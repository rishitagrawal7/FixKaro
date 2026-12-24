# Pilot Data to Collect (Soft Launch → Public Go / No-Go Evidence)

> **Linked repo docs:** [`docs/PILOT_DAY1.md`](../PILOT_DAY1.md) (§5) · [`docs/pilot-ops/PILOT_WEEK1_OPS.md`](../pilot-ops/PILOT_WEEK1_OPS.md) · [`docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`](../pilot-ops/LAUNCH_DAY_RUNBOOK.md) · [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md)

---

## 1. Exact Metrics, Source & Proposed Decision Thresholds

| Metric | Where to Read (Admin / Log / Sheet) | Public Go / No-Go Threshold |
|---|---|---|
| **Bookings Created / Completed / Completion %** | Admin **Dashboard** & **Live Bookings** (`PILOT_DAY1.md` §5) | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Cancellations (Customer / Worker / Ops) & No-Shows** | Admin **Live Bookings** + `PILOT_DAY1.md` §5 | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Average Customer Rating & Ratings ≤ 2** | Admin **Bookings / Reviews** + same-day phone log | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Cash Collected vs. Settled Variance (₹)** | Admin **Cash Collection** *(not Money Hub per `PJ-13`)* + `20:30` sheet | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Refunds & Payouts Accuracy** | Admin **Money Hub → Cash refunds** & **Worker Payouts** + bank statement | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Support Tickets & SOS Incidents** | Admin **Support Inbox** & **Safety/SOS** | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Repeat / Referred Customers & Source** | `PILOT_DAY1.md` §5 + WhatsApp/society tracking sheet (`GWALIOR_LAUNCH_PLAN.md:61,82`) | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **SMS OTP Delivery & Crash-Free Sessions** | MSG91 delivery logs + Firebase Crashlytics (`KEY_RESTRICTION_CHECKLIST.md:72`) | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
| **Server Uptime & Backup/Restore Health** | `/ready` checks + `deploy/staging/restore-test.sh` weekly log | [[VERIFY: go/no-go threshold, founder; proposals in `docs/GWALIOR_LAUNCH_PLAN.md` and `PILOT_WEEK1_OPS.md`]] |
