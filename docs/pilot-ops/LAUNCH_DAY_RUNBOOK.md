# FixKaro Launch Day & First-72-Hours Runbook (Gwalior Invite-Only Pilot)

**Scope:** Invite-only Gwalior soft launch — **10–20 workers**, **30–50 customers**, **cash on service** (`payment_youpi_enabled = OFF`), **direct APK share**.  
**Rule:** Links existing canonical docs instead of duplicating them. Any threshold not sourced from code/docs is marked `[[FILL]]` or `UNVERIFIED`.

**Linked Runbooks:** [`FOUNDER_STEP_BY_STEP.md`](./FOUNDER_STEP_BY_STEP.md) · [`FOUNDER_CRITICAL_PATH.md`](./FOUNDER_CRITICAL_PATH.md) · [`REAL_PHONE_TEST_PLAN.md`](./REAL_PHONE_TEST_PLAN.md) · [`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md) · [`SUPPORT_SOP.md`](./SUPPORT_SOP.md) · [`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md) · [`STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md) · [`PILOT_DAY1.md`](../PILOT_DAY1.md)

---

## 1. Pre-Launch Go / No-Go Gates (T-24h to T-2h)

Run in order; **stop if any gate fails**:
1. **Server backup, migration & restore proof** (on Lightsail in `~/fixkaro/deploy/staging`, [`STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md)):
   ```bash
   ./backup.sh
   ./migrate.sh --dry-run   # must report no pending migrations
   ./restore-test.sh        # must print RESTORE TEST PASSED
   ```
2. **Release preflight & GO/NO-GO** (Windows PowerShell, repo root):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\release\preflight_release.ps1 -ApiBaseUrl https://staging-api.<domain> -ServerEnvFile <path-to-staging.env>
   powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<domain> -ServerEnvFile <path-to-staging.env> -Phone +919000000001 -ServerRestoreTested <yyyy-MM-dd>
   ```
   - Must exit `0` (`GO`) (`scripts/release/go_nogo.ps1:92-93`).
3. **Real-phone Stop/Go check:** All blockers in [`REAL_PHONE_TEST_PLAN.md`](./REAL_PHONE_TEST_PLAN.md) §5 marked `PASS` (no `BEFORE_PHOTO` dependency — still `NOT IMPLEMENTED` in `worker_task_details_screen.dart:1964`).

---

## 2. Feature Flags to Switch On in Order

Set in **Admin Web → App Control / Feature Flags** (`PATCH /api/v1/admin/feature-flags/:key`, [`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md)):

| Order | Flag | Pilot Value | Condition / Note |
|---|---|---|---|
| 1 | `payment_youpi_enabled` | **OFF** | Cash-on-service pilot only (`PILOT_CONFIRM_SHEET.md`). |
| 2 | `maintenance_mode` | **OFF** | Turn **ON** only as emergency stop switch. |
| 3 | `new_bookings_enabled` | **ON** | Turn **OFF** to pause intake while finishing active jobs. |
| 4 | `login_step_up_enabled` | **ON** | Requires OTP/Truecaller confirm on bank/payout/delete (`TRUECALLER_SETUP.md:39`). |
| 5 | `login_truecaller_enabled` | **ON** *(only if T01–T02 pass)* | Keep **OFF** (OTP fallback) until all 6 Truecaller credentials are verified (`FOUNDER_STEP_BY_STEP.md` §4). |
| 6 | `login_qr_web_enabled` | **OFF** *(or ON if web used)* | Enable only if customer web QR login is part of the invite (`REAL_PHONE_TEST_PLAN.md` T08–T10). |

---

## 3. Direct APK Distribution & Update Steps

1. **Build signed APKs** on Windows per [`STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md) (`:125-132`) with `android/key.properties` and `$env:GOOGLE_MAPS_API_KEY` set (`app-customer-release.apk`, `app-worker-release.apk`). Never distribute `app-admin-release.apk` (`RELEASE_KEYSTORE.md:59-60`).
2. **Distribute:** Share the customer APK only with the 30–50 invited customers and the worker APK only with the 10–20 KYC-approved workers via direct WhatsApp/Drive link; confirm each phone enables *"Install unknown apps"* (`UNVERIFIED` per-OEM label) and completes first OTP login.
3. **Update / Hotfix:** Rebuild with the **same** `fixkaro-upload.jks` keystore (`FOUNDER_STEP_BY_STEP.md` §1), bump version code, resend APK; if an old APK has a critical bug, set minimum version / force-update in App Control (`worker_maintenance_screen.dart`).

---

## 4. Who Calls Whom (Escalation Matrix)

| Situation | First Responder | Escalates To | Target Time | Reference |
|---|---|---|---|---|
| Job unassigned >15 min or worker late >20 min | Ops | Calls Worker → updates Customer | Immediately (`<15m`/`<20m`) | [`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):61-63 |
| P0 SOS / safety emergency | Ops / Founder | Calls user + **112** + local police | **≤ 2 min** | [`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):96-98 |
| P1 Money / cash dispute / double charge | Ops | Founder | **≤ 30 min** | [`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md):17, [`SUPPORT_SOP.md`](./SUPPORT_SOP.md) |
| P2 Quality / service complaint | Ops | Founder (if >24h open) | **≤ 2 h** | [`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):90-93 |
| Server `/ready` down >30m or OTP down >15m | Founder | Manual WhatsApp dispatch | **≤ 15–30 min** | [`PILOT_DAY1.md`](../PILOT_DAY1.md):70-82 |

---

## 5. Hour-by-Hour Launch Day (D0) & First 72 Hours

### Launch Day (D0)
- **07:30–08:30 (T-1.5h):** Verify `curl -fsS https://staging-api.<domain>/ready` returns `200`; open Admin Dashboard, Live Bookings, Safety/SOS (`0` open), and Workers online; confirm Gwalior pincodes (`474001` etc.) active ([`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):52-56).
- **09:00–12:00 (Launch + First-Job Supervision):** Watch the **first 3–5 bookings** live end-to-end: booking created → worker accepts (or manual assign) → `On the Way` → `Arrived` → `Complete` (`AFTER_PHOTO`) → customer & worker **cash confirm** → verify worker earnings and Admin Money Hub match.
- **11:00 & 17:00:** Clear Admin **KYC Approvals** queue; never approve unmet/uncalled workers ([`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):65-68).
- **Every 30 min (09:00–20:30):** Check Live Dispatch Board for unassigned (>15m) or late (>20m) jobs ([`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md):15).
- **20:30 Daily Reconciliation:** Settle worker **Cash Collection** (₹5,000 limit blocks new jobs; [`ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md):70-74), verify any refunds/payouts, fill `PILOT_DAY1.md` §5 daily metrics row, and run a 15-min Founder + Ops debrief ([`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md):18).

### Hours 24–72 (D1–D3)
- **02:30 IST (automated cron):** Confirm `backup.sh` succeeded in Lightsail bucket (`STAGING_RUNBOOK.md:120-121`).
- **D1 & D2 (08:30–20:30):** Repeat 08:30 morning check, 30-min dispatch checks, 11:00/17:00 KYC, and **20:30 reconciliation**; call every customer who rated `<= 3` ([`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md):29).
- **D3 (Hour 72 Drill & Review):** Run `./backup.sh && ./restore-test.sh` (`RESTORE TEST PASSED`), review 72h completion %, cancellations, cash variance, and apply Section 7 decision table.

---

## 6. Kill Switches, Incident Response & Rollback

1. **Pull Kill Switches (Admin Web → App Control):**
   - Stop new intake immediately: **`maintenance_mode = ON`** or **`new_bookings_enabled = OFF`**; finish in-progress jobs and call open customers ([`PILOT_WEEK1_OPS.md`](./PILOT_WEEK1_OPS.md):51-53).
   - Auth issue: **`login_truecaller_enabled = OFF`** (falls back to OTP) or **`login_qr_web_enabled = OFF`**.
2. **Rollback (`~/fixkaro/deploy/staging`, [`STAGING_RUNBOOK.md`](../STAGING_RUNBOOK.md):148-167):**
   - **Code-only:** `git checkout <previous-tag> && docker compose --env-file staging.env up -d --build`.
   - **With migrations:** Stop `backend caddy`, drop & recreate `fixkaro` DB, `pg_restore ... < backups/<pre-update-dump>`, checkout previous tag, `up -d --build`.
3. **Backup/Restore Drill:** Run `./backup.sh && ./restore-test.sh` after any incident and weekly (`STAGING_RUNBOOK.md:118-123`).

---

## 7. Stop / Continue Decision Table (72-Hour & Week-1 Gate)

| Signal | Continue | Pause Trade / Pincode | Immediate STOP (`maintenance_mode = ON`) |
|---|---|---|---|
| **P0 Safety / SOS / Data Leak** | `0` incidents | — | **Any 1** P0 safety incident or data leak (`PILOT_WEEK1_OPS.md:45,48`) |
| **Money / Cash Variance** | `₹0` unexplained variance | `[[FILL: ₹1–500]]` variance | Double-charge, lost refund, or cash mismatch **> ₹500** (`PILOT_WEEK1_OPS.md:46`) |
| **Server / OTP Outage** | `< 5 min` blip | `[[FILL: 5–15 min]]` degraded | Server down **> 30 min** or OTP failing **> 15 min** (`PILOT_WEEK1_OPS.md:47`) |
| **Completion Rate** | **≥ 85%** (`PILOT_WEEK1_OPS.md:25`) | **< 70%** for 2 days (or `[[FILL]]%` at 72h) | `[[FILL: < __% across all trades]]` |
| **Cancellation / No-Shows** | **< 15%** (`PILOT_WEEK1_OPS.md:27`) | **> 25%** or **3+ worker no-shows/day** (`:49`) | `[[FILL: > __% cancelled/no-show]]` |
| **Average Rating / Complaints** | **≥ 4.2** (`PILOT_WEEK1_OPS.md:26`) | **< 3.5** for 2 days or complaints **> 10%** (`:49`) | `[[FILL: repeated P1/safety complaints]]` |
