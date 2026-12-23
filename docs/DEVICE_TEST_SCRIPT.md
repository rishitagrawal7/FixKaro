# FixKaro Real-Device Manual Test Script (Staging)

**Target:** Real Android phone (Customer & Worker release/staging APKs) + Mobile/Desktop Browser (Admin Web)  
**Environment:** Staging (`https://staging-api.fixkaro.in`)  
**Tester Name:** ______________________ **Date:** ______________ **Build Tag:** ______________

---

## 1. Pre-Test Setup

| # | Action | Expected Result | Pass / Fail |
|---|---|---|---|
| 0.1 | Install Customer APK (`app-release.apk` built from `lib/main.dart`) and Worker APK (`lib/worker_main.dart`) on the Android phone. | Both apps install cleanly without signature conflicts and display distinct icons/names. | [ ] Pass / [ ] Fail |
| 0.2 | Enable Location (GPS), Camera, and Notification permissions when prompted (or via Android Settings). | Permissions granted; no crash on startup. | [ ] Pass / [ ] Fail |
| 0.3 | Confirm Staging Admin Web (`https://staging-admin.fixkaro.in`) loads in Chrome. | Login screen renders with 0 console/CSP errors. | [ ] Pass / [ ] Fail |

---

## 2. Customer App Flow (Android Phone)

| # | Step & Action | Expected Result | Pass / Fail |
|---|---|---|---|
| C1 | **OTP Login:** Open Customer App, enter test phone number, tap **Send OTP**, enter received OTP (or staging OTP), tap **Verify**. | Customer lands on Home screen; JWT stored; profile loads without 401/500. | [ ] Pass / [ ] Fail |
| C2 | **Location & Serviceability:** Allow GPS or enter a pilot pincode (e.g. `474001`), tap **Confirm Location**. | Serviceable area confirmed; categories and services render for that zone. | [ ] Pass / [ ] Fail |
| C3 | **Browse & Add to Cart:** Open a category, select a service, add 1 unit to cart. | Cart badge updates to `1`; price matches backend catalog. | [ ] Pass / [ ] Fail |
| C4 | **Apply Coupon & Checkout:** Open Cart → Proceed to Checkout → select saved/new address → pick a time slot → apply a valid coupon (e.g. `GWALIOR50`). | Discount line item appears; final payable amount updates accurately. | [ ] Pass / [ ] Fail |
| C5 | **Razorpay Payment (Test/Staging Mode):** Tap **Pay & Book**, complete Razorpay test payment (UPI/Card test flow). | Payment succeeds; booking transitions to `CONFIRMED`; booking confirmation screen displays booking reference. | [ ] Pass / [ ] Fail |
| C6 | **Push Notification (Booking Confirmed):** Observe Android notification tray. | FCM push notification received for booking confirmation (if FCM live key configured). | [ ] Pass / [ ] Fail |
| C7 | **Live Tracking & Start/End OTP:** Open Booking Details → view status timeline. | Shows `CONFIRMED` / `ASSIGNED`; displays 4-digit **Start Job OTP** and **Completion PIN**. | [ ] Pass / [ ] Fail |
| C8 | **Extra-Work Quote Approval (if triggered by Worker):** When Worker submits an extra-work quote, open Booking Details and tap **Approve**. | Quote status updates to `APPROVED`; booking total updates. | [ ] Pass / [ ] Fail |
| C9 | **Before/After Photos & Rating:** After Worker completes the job, view before/after proof photos, then submit a 5-star review. | Proof images load via signed URLs; review submits cleanly (`200`). | [ ] Pass / [ ] Fail |
| C10 | **Cancellation & Refund Flow (Separate Test Booking):** Create a second booking, tap **Cancel Booking**, select reason, confirm. | Booking transitions to `CANCELLED`; refund record created; appears in Admin Money Hub → Refunds. | [ ] Pass / [ ] Fail |
| C11 | **Support Ticket:** Open Profile → Support → create a ticket with description. | Ticket created with ticket ID; visible in Admin Disputes/Support queue. | [ ] Pass / [ ] Fail |

---

## 3. Worker App Flow (Android Phone)

| # | Step & Action | Expected Result | Pass / Fail |
|---|---|---|---|
| W1 | **Worker OTP Login & Registration:** Open Worker App, log in with worker phone + OTP. | Worker lands on Dashboard (or KYC screen if unverified). | [ ] Pass / [ ] Fail |
| W2 | **KYC Document Upload (Camera / Gallery):** Open KYC screen, capture/select Aadhaar & PAN photo, submit. | Upload succeeds via signed URL (`magic-byte` validated); KYC status becomes `PENDING` in Admin KYC queue. | [ ] Pass / [ ] Fail |
| W3 | **Availability Toggle:** After Admin approves KYC (see A1), toggle **Go Online** switch on Worker Dashboard. | Switch stays ON (`isOnline: true`); persists across app restart. | [ ] Pass / [ ] Fail |
| W4 | **Job Feed & Race-Safe Accept:** View incoming job offer for the Customer booking (`C5`), tap **Accept Job** before countdown expires. | Job moves to **Active Tasks**; status changes to `ASSIGNED`; Customer sees worker details. | [ ] Pass / [ ] Fail |
| W5 | **En Route & Arrival (GPS):** Tap **Start Travel (`WORKER_EN_ROUTE`)**, then **Arrived**. | Status updates on backend & Customer tracking screen; GPS coordinates sent without error. | [ ] Pass / [ ] Fail |
| W6 | **Start Job via OTP:** Enter the Customer's 4-digit **Start Job OTP** from step `C7` and tap **Start Work**. | Status transitions to `WORK_IN_PROGRESS`; invalid OTP shows error without crashing. | [ ] Pass / [ ] Fail |
| W7 | **Before/After Photos & Extra-Work Quote:** Capture/upload **Before** photo, optionally submit extra-work quote (`C8`), then capture/upload **After** photo. | Photos upload cleanly and render in thumbnail preview. | [ ] Pass / [ ] Fail |
| W8 | **Offline Queue & Sync Test:** Enable **Airplane Mode**, perform a status/checklist action, disable Airplane Mode, tap **Retry Now** (or wait for auto-sync). | Pending-sync banner appears while offline; action syncs idempotently once online without duplicate records. | [ ] Pass / [ ] Fail |
| W9 | **Complete Job via PIN:** Enter Customer's **Completion PIN** (`C7`) and tap **Complete Job**. | Job transitions to `COMPLETED`; worker earnings wallet updates. | [ ] Pass / [ ] Fail |
| W10 | **Earnings & Payout Request:** Open **Earnings → Request Payout**, enter amount ≤ available balance, submit. | Payout request created with status `REQUESTED`; visible in Admin Payouts queue. | [ ] Pass / [ ] Fail |
| W11 | **Cash Collection (COD Booking):** For a COD booking, collect cash and confirm cash collected. | Worker `cashInHandPaise` increases; visible in Admin Cash Collection tab. | [ ] Pass / [ ] Fail |
| W12 | **SOS panel:** Open the emergency button (top bar, task details or Profile). Do not place a real call. | Sheet shows **Call 112**, **Call FixKaro support**, **Share my location**. No "alert sent" message; nothing new in Admin SOS. | [ ] Pass / [ ] Fail |
| W13 | **Hindi + English Localization & 360px Scale:** Switch language to **Hindi (हिन्दी)** in Profile/Language settings on a 360×640 screen with 1.3× font scale. | All worker tabs, job cards, permission dialogs, and error banners translate cleanly with 0 text overflow. | [ ] Pass / [ ] Fail |
| W14 | **Permissions & Mid-Job GPS-Off Detection:** Deny Location/Camera/Notifications once and permanently; turn GPS off mid-job. | Hindi+English explanation dialog appears with **Open Settings** button; no crash or blank screen; mid-job GPS-off banner prompts re-enabling. | [ ] Pass / [ ] Fail |
| W15 | **GPS Arrival Radius & Spoofing Detection:** Attempt **Arrived** >300m (or configured `arrivalRadiusMeters`) away from address, then retry with **Manual Override**; also test with Mock Location / poor accuracy. | Server rejects outside radius with `NOT_AT_LOCATION` (`422`); manual override, mock location (`isMockLocation`), or poor accuracy (>150m) flags arrival for admin review (`arrivalVerification.flaggedForReview: true` in Admin Booking Detail). | [ ] Pass / [ ] Fail |
| W16 | **Masked Call, Cash Limit Block & Earnings PDF:** Tap **Call Customer** on active job; exceed `cashLimit` and inspect Cash-in-Hand; download Earnings PDF. | Masked call/active-only number works; cash limit block + "How to Settle" instructions appear; PDF statement downloads cleanly. | [ ] Pass / [ ] Fail |
| W17 | **Skill Change Re-Approval & Account Deletion Guard:** Edit skills in Profile; attempt **Request Account Deletion** with an active job vs after completion. | Changing skills sets status to `PENDING` for admin review; deletion is blocked (`ACTIVE_JOBS_EXIST`) while active jobs exist. | [ ] Pass / [ ] Fail |
| W18 | **Real-Phone Hardware & Environment Checks:** Verify physical GPS geofence arrival (no dev override), live rear camera before/after photo capture, FCM push notification while app is backgrounded/killed, Hindi (`हिन्दी`) layout at Android font scale `1.3×+`, and outdoor sunlight contrast/legibility on Home/Job/Completion screens. | Geofence blocks outside radius and passes inside; camera captures without memory/orientation crash; background FCM wakes notification tray; 0 text clipping at `1.3×+` Hindi; primary CTAs remain legible in direct sunlight. | [ ] Pass / [ ] Fail |

---

## 4. Admin Web Flow (Chrome on Phone or Desktop)

| # | Step & Action | Expected Result | Pass / Fail |
|---|---|---|---|
| A1 | **Admin Login & Dashboard:** Log in with staging Admin credentials. | Dashboard loads KPIs, system alerts (including `PAYMENT_FAILED` / `REFUND_FAILED` if any), and pilot-critical sidebar modules. | [ ] Pass / [ ] Fail |
| A2 | **KYC Review Queue:** Open **KYC Review**, locate worker from `W2`, inspect document image, click **Approve** (or test **Reject** with reason). | Worker KYC status updates to `APPROVED`; audit log records `ADMIN_KYC_VERIFIED`. | [ ] Pass / [ ] Fail |
| A3 | **Booking Oversight & Reassign:** Open **Bookings**, search for booking from `C5`, test **Assign / Reassign** modal. | Booking worker assignment updates in DB; timeline & audit log updated. | [ ] Pass / [ ] Fail |
| A4 | **Worker Suspend / Reactivate:** Open **Workers 360**, suspend a test worker with reason, then reactivate. | `verificationStatus` flips to `SUSPENDED` (`isOnline: false`), then back to `VERIFIED`. | [ ] Pass / [ ] Fail |
| A5 | **Money Hub — Refunds & Failed Refund Retry:** Open **Money Hub → Refunds**, filter by `FAILED` (if present) or `PENDING_APPROVAL`; test **Approve/Reject** and **Retry** on a failed refund. | Refund action succeeds (`200`); audit log recorded. | [ ] Pass / [ ] Fail |
| A6 | **Payout Approval & Mark Paid:** Open **Money Hub → Worker Payouts** (or Payouts), approve payout from `W10`, mark **PAID** with UTR. | Payout status transitions `REQUESTED` → `PROCESSING` → `PAID`; Worker app shows `PAID`. | [ ] Pass / [ ] Fail |
| A7 | **Coupons & Pricing/Zones:** Create a test coupon, toggle it `INACTIVE`; update a service price; create a test service area pincode. | All 3 persist in DB and appear in Audit Logs. | [ ] Pass / [ ] Fail |
| A8 | **App Controls & Feature Flags:** Toggle a non-destructive feature flag (e.g. `promotional_sections_enabled`) and verify `GET /api/v1/admin/feature-flags`; test Maintenance Mode banner briefly and restore `false`. | Flag state persists; Customer app respects maintenance mode when enabled and recovers when disabled. | [ ] Pass / [ ] Fail |

---

## 5. Sign-Off

- **Total Passed:** ______ / 31
- **Critical Blockers Found:** ________________________________________________
- **Approved for Production Promotion:** [ ] Yes / [ ] No

---

## 6. Worker Polish Field Checks (`worker-polish`)
| # | Step & Action | Expected Result | Pass / Fail |
|---|---|---|---|
| WP1 | **Hindi Switch Persistence:** Switch language to Hindi (`हिंदी`), kill app, reopen. | Worker Dashboard, Tasks, SOS, and primary action buttons remain in Hindi. | [ ] Pass / [ ] Fail |
| WP2 | **320px / Small Screen:** Open Dashboard, Tasks, Earnings on a 320dp-wide phone. | Zero horizontal overflow (`RenderFlex`), all primary buttons >= 48dp tall. | [ ] Pass / [ ] Fail |
| WP3 | **Masked Pre-Accept Offer:** View a `PENDING` job offer before accepting. | Full street address is hidden (shows city/pincode only) until `Accept Job` succeeds. | [ ] Pass / [ ] Fail |
| WP4 | **Offline SOS panel:** Turn off mobile data/Wi-Fi and open the emergency button. | "No internet: call 112 now. Calls work without internet." shows; buttons work; nothing is queued or sent later. | [ ] Pass / [ ] Fail |
| WP5 | **Cash-in-Hand Warning:** With cash-in-hand >= ₹3,500 (70% of ₹5,000 limit). | Dashboard shows prominent Hindi/English warning banner before blocking new offers at ₹5,000. | [ ] Pass / [ ] Fail |
