# FixKaro Gwalior Pilot Playbook (First 10–20 Workers)

*(Grounded in implemented behavior in `backend/prisma/seed_gwalior_pilot.ts`, `backend/src/services/platform-control.service.ts`, `backend/src/config/businessRules.config.ts`, `backend/src/controllers/b17-app-control-extended.controller.ts`, and the Admin Operations Hub.)*

---

## 1. Pilot Scope (Gwalior Defaults in Code)
- **City:** Gwalior, Madhya Pradesh (`seed_gwalior_pilot.ts`)
- **Serviceable Pincodes (8):**
  - **Express-supported (5):** `474001` (Lashkar / Phool Bagh), `474002` (City Centre / Patel Nagar), `474003` (Morar), `474004` (Thatipur), `474011` (Jhansi Road / University Road)
  - **Standard only (3):** `474005` (Hazira / Birla Nagar), `474006` (DD Nagar / Maharajpura), `474009` (Bahodapur)
- **Launch Categories & Base Prices:** AC Service (`₹599` Foam-Jet, `₹2,499` Gas Refill), Plumbing (`₹199` Tap, `₹299` Sink), Electrical (`₹249` Fan, `₹199` MCB), Appliance (`₹449` RO, `₹349` Washing Machine).
- **Launch Coupon:** `GWALIOR50` (`₹50` off, min order `₹299`, first order only).

---

## 2. Worker Onboarding Checklist (First 10–20 Workers)
Target mix: **4 AC/Appliance**, **4 Plumbers**, **4 Electricians**, **3–4 Multi-skill backup** across Lashkar, City Centre, Morar, and Thatipur.
1. Install Worker App (`in.fixkaro.worker`), log in via OTP, complete **Partner Registration** (name, DOB, address, city `Gwalior`, pincode, selected services).
2. Upload KYC documents (Aadhaar + PAN + profile photo) and bank/UPI payout details.
3. **Admin KYC Review (Admin → Workers 360 / KYC Queue):**
   - Inspect document images with zoom; verify name matches bank/UPI holder.
   - Approve (`VERIFIED`) or Reject with structured reason template.
4. Set serviceable areas/pincodes for the worker and verify they toggle **Online**.
5. Run 1 internal ₹1/test job end-to-end with each new worker: Accept offer (within `90s` expiry) → En route → Arrive within `300m` geofence → Start OTP → Complete → Verify earnings credit in Worker Earnings History.

---

## 3. First-Week Daily Ops Routine (Admin **Today** View)
- **08:30 AM Morning Check (Admin → Today):**
  1. Review **Today's Bookings** and **Unassigned Jobs** (assign manually from suggested candidates if auto-dispatch hasn't matched).
  2. Check **Workers Online** count per category/zone; call standby workers if a category has < 2 online.
  3. Check **Late Jobs**, **Pending KYC**, **Open Support/Dispute Tickets** (sorted by SLA age), **SOS Alerts**, **Failed Refunds**, and **Cash Due** alerts.
- **Live Dispatch:**
  - Default offer expiry is `90s` (`SEQUENTIAL` mode, `maxConcurrentJobs: 2`). Assignment timeout job (`scheduler.ts`) flags/reassigns stuck jobs after `5` minutes (`ASSIGNMENT_TIMEOUT_MINUTES`).
  - Use Booking Detail timeline + one-click reassign / exception marking (`NO_SHOW`, `CUSTOMER_UNREACHABLE`) when needed.
- **08:00 PM Daily Close (Admin → Money Hub):**
  1. Reconcile **Online Collected**, **Cash Collected**, **Worker Cash Due**, **Refunds**, and **Pending Payouts**.
  2. Review workers approaching **`₹5,000`** (`cashInHandRiskLimitPaise: 500000`) cash-in-hand limit; collect/settle cash with variance check.
  3. Approve eligible withdrawal requests (min payout **`₹500`**, bank-change cooling verified) and export payout batch CSV.

---

## 4. SOS & Escalation Protocol
- **SOS Trigger:** Worker SOS sends alert to configured `sos_numbers` (default `['112']`) and creates an incident in Admin Support/SOS Queue.
- **Ops Response (< 2 minutes):**
  1. Call worker immediately; if unreachable or physical danger, call `112` / local Gwalior police with last known GPS/booking address.
  2. Freeze/reassign active booking, notify customer if safe, and log full resolution + reason in Admin Audit Log.
- **Failed Refunds / Payment Mismatches:**
  - Check Razorpay Dashboard + Admin Failed Refunds queue; retry or process manual refund with reason and audit trail.

---

## 5. Metrics to Watch Daily
1. **Job Acceptance Rate** (target > 80%; watch `90s` offer expiry timeouts)
2. **Booking Completion Rate** (target > 90%)
3. **Cancellation Rate** (split customer vs worker/unassigned)
4. **Average Customer Rating** (flag workers < `4.2`)
5. **Customer Repeat Rate**
6. **Worker Cash Due** (flag any worker > `₹3,500` before hitting `₹5,000` hard limit)

---

## 6. Pre-Launch Decisions Required (Current Code Values & File Locations)

| Decision Item | Current Code Value | File Location |
| :--- | :--- | :--- |
| **Seed Service Prices** | AC Foam `₹599`, AC Gas `₹2,499`, Tap `₹199`, Sink `₹299`, Fan `₹249`, MCB `₹199`, RO `₹449`, Washer `₹349` | [seed_gwalior_pilot.ts](file:///C:/FixKaro/fixkaro_app/backend/prisma/seed_gwalior_pilot.ts#L33-L42) |
| **Serviceable Pincodes** | `474001`, `474002`, `474003`, `474004`, `474005`, `474006`, `474009`, `474011` | [seed_gwalior_pilot.ts](file:///C:/FixKaro/fixkaro_app/backend/prisma/seed_gwalior_pilot.ts#L17-L26) |
| **Express Zones & Fee** | Express ON for `474001`, `474002`, `474003`, `474004`, `474011`; Fee `₹100` (`10000` paise) | [seed_gwalior_pilot.ts](file:///C:/FixKaro/fixkaro_app/backend/prisma/seed_gwalior_pilot.ts#L16-L25), [platform-control.service.ts](file:///C:/FixKaro/fixkaro_app/backend/src/services/platform-control.service.ts#L37) |
| **Arrival Geofence Radius** | `300` meters (`arrivalRadiusMeters: 300`, `geofence_checkin_radius_meters: 300`) | [businessRules.config.ts](file:///C:/FixKaro/fixkaro_app/backend/src/config/businessRules.config.ts#L51), [b17-app-control-extended.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/b17-app-control-extended.controller.ts#L401) |
| **Cash-in-Hand Limit** | `₹5,000` (`500000` paise) | [platform-control.service.ts](file:///C:/FixKaro/fixkaro_app/backend/src/services/platform-control.service.ts#L40) |
| **Offer Timeout & Mode** | `90` seconds (`SEQUENTIAL`, `30s` wait, `2` max concurrent jobs); assignment timeout `5` min | [b17-app-control-extended.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/b17-app-control-extended.controller.ts#L89-L92), [scheduler.ts](file:///C:/FixKaro/fixkaro_app/backend/src/jobs/scheduler.ts#L91) |
| **Rejection Penalty** | `1` penalty point per rejection | [b17-app-control-extended.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/b17-app-control-extended.controller.ts#L92) |
| **Cancellation Fee** | `₹99` (`9900` paise) when `WORKER_EN_ROUTE`; `₹0` before en route | [platform-control.service.ts](file:///C:/FixKaro/fixkaro_app/backend/src/services/platform-control.service.ts#L39), [booking.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/booking.controller.ts#L1854-L1856) |
| **Commission & Min Payout** | `20%` commission; `₹500` (`50000` paise) min payout, `3`/day max | [businessRules.config.ts](file:///C:/FixKaro/fixkaro_app/backend/src/config/businessRules.config.ts#L38-L41) |
| **Emergency & Support Numbers** | SOS: `['112']`; city `supportPhone` configured per city (`b16-app-control.controller.ts`) | [b17-app-control-extended.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/b17-app-control-extended.controller.ts#L401), [b16-app-control.controller.ts](file:///C:/FixKaro/fixkaro_app/backend/src/controllers/b16-app-control.controller.ts#L547) |
