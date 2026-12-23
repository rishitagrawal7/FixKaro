# FixKaro Pilot Week 1 Operations & Kill-Switch Guide

> **Canonical references (linked, not duplicated):**
> - Day-by-day 4-week plan: [`docs/GWALIOR_LAUNCH_PLAN.md`](../GWALIOR_LAUNCH_PLAN.md)
> - Launch day (D0) schedule, manual fallback & metrics table: [`docs/PILOT_DAY1.md`](../PILOT_DAY1.md)
> - Admin daily routine (08:30 / dispatch / KYC / cash / payouts / 20:30): [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md) §7
> - Confirmed prices, fees & limits: [`docs/PILOT_CONFIRM_SHEET.md`](../PILOT_CONFIRM_SHEET.md)

---

## 1. Daily Routine (Founder & Ops)
| Time (IST) | Owner | Actions (see `ADMIN_RUNBOOK.md` §7 & `PILOT_DAY1.md` §2) |
|---|---|---|
| **08:00–08:30** | Tech / Ops | Verify `/ready` returns `200`; open Admin Dashboard (alerts, failed refunds, cash >₹5,000, pending payouts), Live Bookings (next 2h assigned), Safety/SOS (0 open), and Workers online (`ADMIN_RUNBOOK.md:52-56`, `PILOT_DAY1.md:46-47`). |
| **Every 30 min (day)** | Ops | Check Live Dispatch: unassigned >15m → call worker & reassign; worker late >20m → call worker & inform customer (`ADMIN_RUNBOOK.md:58-63`). |
| **11:00 & 17:00** | Ops | Clear Admin **KYC Approvals** queue (`ADMIN_RUNBOOK.md:65-68`); never approve unmet/uncalled workers. |
| **Real-time** | Ops / Founder | P0 SOS within **2 min** (`ADMIN_RUNBOOK.md:96`); P1 money tickets within **30 min**; P2 quality within **2 h** (`COMPLAINT_SOP.md:10-12`). |
| **20:30** | Ops + Founder | Run Cash Collection reconciliation (`CASH_SOP.md:10-19`), verify refunds/payouts against bank, fill the daily row in `PILOT_DAY1.md` §5, and hold a 15-min debrief (`PILOT_DAY1.md:52-53`). |
| **03:00 (cron, 21:30 UTC)** | Automated | `deploy/staging/backup.sh` dumps Postgres to Lightsail bucket (`STAGING_RUNBOOK.md:105`); run `./restore-test.sh` weekly (`:108`). |

---

## 2. Weekly Routine (End of Week 1)
1. **Metrics review (`PILOT_DAY1.md:98-99`, `GWALIOR_LAUNCH_PLAN.md:3,81`):**
   - Completion % (target **85%+**; pause trigger **<70% for 2 days**).
   - Average rating (target **4.2+**; pause trigger **<3.5 for 2 days**).
   - Cancellation rate (target **<15%**; pause trigger **>25%**).
   - Jobs per worker per day, repeat/referred customers, worker drop-outs, top 3 complaint causes.
2. **Customer & worker calls (`GWALIOR_LAUNCH_PLAN.md:75-77`):** Call every customer who rated ≤3, call 5 non-repeat customers, and recruit in any trade/pincode where wait time exceeded 2 hours.
3. **Backup restore drill:** Confirm `restore-test.sh` (or `backend/scripts/backup_now.ps1`) passed this week (`GWALIOR_LAUNCH_PLAN.md:49`).

---

## 3. Metrics to Track (Source: `PILOT_DAY1.md:84-96`)
Track daily in `PILOT_DAY1.md` §5 from Admin **Dashboard / Money Hub / Live Bookings**:
- Bookings, Completed, Completion % (`completed ÷ (bookings − cancelled before dispatch)`), Cancelled (`customer / worker / ops`), No-shows.
- Avg rating, Ratings ≤ 2, Cash ₹, Online ₹, Refunds (`count / ₹`), Complaints, SOS.

---

## 4. Stop / Rollback Triggers & Kill Switches

> **App aur runbook ke thresholds alag hain: jo pehle lage, wahi maano.** (The app's and the runbook's numbers differ: use whichever trips first.) Table: [`STOP_THRESHOLDS.md`](STOP_THRESHOLDS.md).

### Immediate STOP Triggers (`PILOT_DAY1.md:55-68`)
- **STOP bookings immediately** if:
  1. Any P0 safety incident (assault, theft, injury, harassment, active SOS).
  2. Money wrong: customer double-charged, refund lost, worker paid wrong, or cash mismatch **> ₹500**.
  3. App/server down **>30 min** or login/OTP failing **>15 min** (switch to manual WhatsApp fallback in `PILOT_DAY1.md:70-82`).
  4. Customer data exposed to another user, or any leaked key/secret.
- **Pause & review affected trade/pincode** if: 3+ worker no-shows/day, completion <70% for 2 days, cancellations >25%, avg rating <3.5 for 2 days, or complaints >10% of daily bookings.

### How to Execute Kill Switches & Flags
In **Admin Web → App Control / Feature Flags** (`lib/features/admin/presentation/admin_feature_flags_view.dart:140-209`, `PATCH /api/v1/admin/feature-flags/:key` at `backend/src/routes/admin.routes.ts:556`):
1. **Stop new bookings / Maintenance Mode (`PILOT_DAY1.md:57,72`):** Toggle **`maintenance_mode` = ON** (or **`new_bookings_enabled` = OFF** in **App Control Panel**, `PILOT_CONFIRM_SHEET.md:81`). Finish already-started jobs and call customers with open bookings (`PILOT_DAY1.md:57-58`).
2. **Auth/feature kill switches (if a specific auth flow misbehaves):**
   - Toggle **`login_truecaller_enabled` = OFF** (falls back to OTP; `docs/TRUECALLER_SETUP.md:43`).
   - Toggle **`login_qr_web_enabled` = OFF** (disables QR web login; `admin.controller.ts:3357`).
   - Toggle **`login_step_up_enabled` = OFF** (only if emergency SMS/step-up outage blocks critical ops; prefer fixing OTP first).
3. **Code / DB rollback:** Follow [`docs/MIGRATION_RUNBOOK.md`](../MIGRATION_RUNBOOK.md) (`:45-46`) and [`docs/pilot-ops/DEPLOYMENT_REVIEW.md`](./DEPLOYMENT_REVIEW.md) (take backup first; remember Aadhaar masking migration is irreversible).
