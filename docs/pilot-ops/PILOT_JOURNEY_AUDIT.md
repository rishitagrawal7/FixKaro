# Pilot journey audit (Gwalior: 10-20 workers, 30-50 customers, cash on service, Truecaller login)

| | |
|---|---|
| Date | 2026-12-23 |
| Base | `origin/main` @ `a60bd80` (PR #45 merged) |
| Branch | `pilot-journey-audit` |
| Findings list | `PILOT_JOURNEY_FINDINGS.csv`, same IDs |

**How the audit was done**
- Read-only, static trace of the backend (`backend/src`) and the Flutter app (`lib/`).
- No code changes, tests, Docker runs, `.env` reads or cloud actions.
- Four reviewers traced four areas in parallel: the state machine, messy real-life cases, money, and notifications/admin/content.
- I then re-traced every P0 and P1 myself and tried to disprove it ("Second pass").

**Severity**
- **P0**: blocks inviting real users.
- **P1**: fix in week 1.
- **P2**: later.

**Owners**
- **A1**: Agent 1 (Flutter).
- **A2**: Agent 2 (backend).
- **A3**: Agent 3 (scripts and deploy).
- **F**: a founder action.

**Status**
- **CONFIRMED**: traced end to end.
- **SUSPECTED**: not fully traced.

## Verdict

**NO-GO to invite users today.** Four items block the pilot:

| Blocker | What breaks | Fix |
|---|---|---|
| **PJ-01** | Workers only learn of new jobs through FCM push, and the app never polls. | Configure and test FCM end to end, or add a poll. |
| **LA-01** | The server bootstrap breaks the backend image. | Carried over from `LAUNCH_AUTOMATION_REVIEW.md`, still open on `main`. |
| **LA-02** | Nobody can create the first admin. | Same: carried over, still open on `main`. |
| **D-01** | If the pilot runs on the staging stack, real users' OTPs go to the stub. | Set the MSG91 settings in `staging.env`. Carried over from `DEPLOY_REVIEW_2.md`. |

Beyond those, 23 P1s are confirmed. They cluster in three areas:
- **Cancel and arrival:** cancelling after the worker arrives, the worker never being told of a cancel, a future job blocking every accept, and an auto-offer shown as "accepted" but taken back in 5 minutes.
- **Cash repair:** no admin "confirm or void cash", "Mark paid" is a fake success, and the customer still sees "Payment due" after paying.
- **Founder tools:** no booking search by phone, a force-status that skips the rules, and an Unassign that always fails.

None of them loses money silently in a way the founder cannot see. All of them create support calls.

## 1. Booking state machine (as the code really is)

Status enum, `backend/prisma/schema.prisma:30-42`:

`CREATED, PENDING_PAYMENT, PAYMENT_FAILED, CONFIRMED, ASSIGNING_WORKER, ASSIGNED, WORKER_EN_ROUTE, WORK_IN_PROGRESS, COMPLETED, CANCELLED, DISPUTED`.

The enum has **no** status for arrived, accepted, no-show, held or rescheduled:
- Arrival, acceptance, no-show and reschedule exist only as audit-log rows.
- A web hold (`PENDING_APP_CONFIRM`) is a separate `WebBookingHold` row.
- The transition map is `backend/src/services/booking-state.service.ts:6-20`. A transition to the status a booking already has is a silent no-op (`:54-55`).

```
[web hold PENDING_APP_CONFIRM] --app confirms (web-booking-hold.controller.ts)--> booking created
                               --15 min no answer--> hold expires (no booking)
CREATED --cash create + broadcast to <=20 eligible workers (booking.controller.ts:656; worker-dispatch.service.ts:547)--> CONFIRMED
CREATED/PENDING_PAYMENT --unpaid expiry job (online only, jobs/scheduler.ts:67)--> PAYMENT_FAILED
CONFIRMED|ASSIGNING_WORKER --worker accepts (row lock, worker.controller.ts:1310-1340)--> ASSIGNED   [audit WORKER_ACCEPTED_JOB]
CONFIRMED|ASSIGNING_WORKER|ASSIGNED --admin dispatch board (locked, admin.controller.ts:4545)--> ASSIGNED
non-terminal --admin assign (admin.controller.ts:535; ASSIGNED->ASSIGNED no-op, workerId overwritten)--> ASSIGNED   (PJ-06)
ASSIGNED --worker declines (worker.controller.ts:1942)--> ASSIGNING_WORKER --auto-offer next worker--> ASSIGNED [WORKER_REASSIGNED]
ASSIGNED (unaccepted offer) --5 min, every 60 s (scheduler.ts:108-125)--> next worker / ASSIGNING_WORKER   (PJ-05)
ASSIGNED --worker "start transit"--> WORKER_EN_ROUTE --[arrival = audit row only, status unchanged]--
WORKER_EN_ROUTE --start OTP--> WORK_IN_PROGRESS --completion PIN--> COMPLETED (worker.controller.ts:1534-1670)
WORK_IN_PROGRESS + READY --customer/admin confirm (booking.controller.ts:2277)--> COMPLETED
COMPLETED --> cash row PENDING_CONFIRMATION (worker-balance.service.ts:76-98) --worker "cash collected", exact amount--> CONFIRMED --admin settle--> settled
CREATED..WORKER_EN_ROUTE --customer cancels (booking.controller.ts:1746-1910; fee only at EN_ROUTE)--> CANCELLED   (PJ-02)
ASSIGNED|EN_ROUTE|WIP --worker cancels (worker.controller.ts:2321)--> CANCELLED
ASSIGNED|EN_ROUTE + arrival + 10 min + 2 calls --worker reports customer no-show (booking-cancellation.service.ts:196-238)--> CANCELLED (+Rs150 to worker)
ASSIGNED|EN_ROUTE after slot start --customer reports worker no-show (booking.controller.ts:1666-1727)--> reassign / ASSIGNING_WORKER
any non-terminal --admin cancel (admin.controller.ts:5370; bookings-command-center.controller.ts:754)--> CANCELLED
COMPLETED --> DISPUTED is in the map but nothing sets it (disputes are support tickets)
```

**These skip the map (direct `prisma.booking.update`):**
- `bookings-command-center.controller.ts`: reassign `:633`, force-status `:882`, bulk `:1170-1176`
- `admin.routes.ts`: override CANCEL `:4518`, REASSIGN_WORKER `:4530`
- `booking.controller.ts`: progress `:2141`

**Per transition:**
- **Money:**
  - COMPLETED books the earnings once (deduplicated) and creates the pending cash row.
  - Cancel refunds online payments minus the fee, cancels the pending cash row, reverses the coupon, and records the cash late fee against the customer's next booking (only if `late_fee_cash_enabled`, which is off by default).
  - A customer no-show charges the customer the fee and credits the worker ₹150.
- **Notifications:**
  - The customer gets a push on status changes (English only).
  - The worker gets a push only on new-job broadcast, auto-offer and admin assign.
- **Worker availability:** there is no busy flag. A worker counts as busy when any ASSIGNED, EN_ROUTE or WIP booking is theirs (PJ-04).
- **UI labels:**
  - Worker app (`lib/features/worker/domain/worker_task_model.dart:120-143`): ASSIGNED shows as "accepted" even for an offer nobody accepted (PJ-05). CANCELLED and DISPUTED show as "rejected". Any other status shows as "pending" with Accept and Decline buttons.
  - Customer app (`lib/features/booking/presentation/booking_tracking_sheet.dart:539-547`): unknown statuses (ASSIGNING_WORKER, PAYMENT_FAILED, DISPUTED) show as "Confirmed".

**Stuck states with no automatic exit:**
- CONFIRMED or ASSIGNING_WORKER after the slot has passed.
- ASSIGNED that was accepted, then the worker went silent.
- EN_ROUTE or WIP that never moves.
- COMPLETED with cash never confirmed.

In every case the founder has to find these by eye. The dispatch-board "issues" view covers late unassigned and late ASSIGNED bookings, not EN_ROUTE or WIP.

## 2. P0 and P1 findings

| ID | Sev | Finding | Backend | Flutter | Failure (2 lines) | Hurts | Owner | Status | Test |
|---|---|---|---|---|---|---|---|---|---|
| PJ-01 | **P0** | Workers learn of new jobs only through FCM push. The app never polls, and a missing FCM setup fails silently. | `services/push.service.ts:12,55-69`; `services/worker-dispatch.service.ts:547-553` (skipped when push is off); `config/env.ts` FIREBASE_* optional | `features/worker/data/worker_repository.dart:676` refresh runs only on open, tab, pull and reconnect (`worker_main_navigation.dart:40,62`; `worker_connectivity_service.dart:40`); no `google-services.json` in the repo | A worker with the app open, or in a pocket, never sees a new job. After 5 minutes the offer moves on, and the customer waits or nobody is assigned. | customer, worker | F (configure FCM and test one push per phone) + A1 (20-30 s foreground poll + sound) + A2 (push status in `/ready` or pilot-health, log worker push failures) | CONFIRMED | T11 (extend), **T25** |
| PJ-02 | P1 | A customer can cancel after the worker has arrived. The guard checks a `WORKER_ARRIVED` status that does not exist. | `controllers/booking.controller.ts:1787-1800, 1831-1839` (fee at `:1862, 1895`); arrival is only an audit row (`worker.controller.ts:6089`) | `booking_tracking_sheet.dart` cancel path | The customer sees the price at the door and cancels. The worker gets ₹0, the customer pays at most ₹99 against a future booking, and the error text claiming this is impossible is never shown. | worker, F | A2 (use `findArrival` as `:1705` does) + F (fee policy) | CONFIRMED | T14 (extend), **T26** |
| PJ-03 | P1 | The worker is never told of a customer or admin cancel, a reschedule, a reassignment or a KYC result. | `services/booking-state.service.ts:114-175` (customer only); `booking.controller.ts:1590, 1907`; `bookings-command-center.controller.ts:633, 644` (marks a push `DELIVERED` without sending) | the worker app has no job poll (PJ-01) | The customer cancels at 10am and the worker still rides over. After a reschedule the worker turns up at the old time. | worker, customer | A2 | CONFIRMED | **T27** |
| PJ-04 | P1 | One future job blocks every other accept. | `controllers/worker.controller.ts:1227-1263` (any ASSIGNED, EN_ROUTE or WIP booking means `WORKER_ALREADY_BUSY`; the time-overlap check after it is never reached) | `worker_task_details_screen.dart:1351` | A worker who accepts tomorrow 10am cannot accept today 4pm. With 10-20 workers, capacity drops to one booking per worker. | worker, F | A2 (block only overlapping slots, or a configurable `maxConcurrentJobs`) | CONFIRMED | **T28** |
| PJ-05 | P1 | An auto-offer appears as "accepted" with no Accept button, then is taken back 5 minutes later. | `jobs/scheduler.ts:100-125` (reclaims ASSIGNED offers with no `WORKER_ACCEPTED_JOB`); `worker-dispatch.service.ts:481-529` | `worker_task_model.dart:124-125` (ASSIGNED shows as accepted); `worker_task_details_screen.dart:1377-1423` | After a decline or a no-show, the next worker sees "accepted" for a job days away. It vanishes within 5 minutes, and the customer gets a "Professional assigned" push each time. | all | A1 (Accept button for unaccepted offers) + A2 (longer window for future slots; one customer push) | CONFIRMED | **T29** |
| PJ-06 | P1 | An admin assign can overwrite a worker who has just accepted. | `controllers/admin.controller.ts:525-545` (a same-status transition is a no-op, `booking-state.service.ts:54-55`, then `workerId` is overwritten) | `admin_bookings_view.dart:1106-1116` | The founder assigns B while A accepts. A has a 200 "accepted" and no push, so two workers may turn up. | worker, customer | A2 (re-check status and `workerId` under the lock, as `admin.controller.ts:4517` does) | CONFIRMED | **T30** |
| PJ-07 | P1 | "Unassign" always fails. | `controllers/admin.controller.ts:610-630` (moves to CONFIRMED, which the map forbids from ASSIGNED and EN_ROUTE) | `admin_bookings_view.dart:1126-1137` | The founder cannot pull back a silent worker. The UI says "Failed… retry". | F | A2 (go to ASSIGNING_WORKER, clear `workerId`, push the old worker) | CONFIRMED | **T30** |
| PJ-08 | P1 | Admin "Reassign worker" (override) is an unchecked direct write. | `routes/admin.routes.ts:4526-4535` | `admin_bookings_view.dart:336-342, 586-653` | It sets any `workerId` with no check, lock or push. A CONFIRMED booking with a worker set drops out of the dispatch board's unassigned queue (`admin.controller.ts:4310`). | F, customer | A2 (route it through the dispatch-assign handler) | CONFIRMED | **T30** |
| PJ-09 | P1 | "Mark paid" on a cash booking is a fake success. With a stale online attempt, it is a money leak. | `routes/admin.routes.ts:4609-4634` (`payments[0]` is undefined for cash, yet it returns 200); `bookings-command-center.controller.ts:1463-1490` | `admin_bookings_view.dart:353-364, 803`; `admin_bookings_center_view.dart:652` | The founder "marks paid" and nothing changes. If an abandoned online attempt exists, it becomes CAPTURED and the pending cash row is marked paid online, so revenue counts money nobody received. | F | A2 (refuse on cash bookings and point to the cash confirm) + A1 (hide the button) | CONFIRMED | **T31** |
| PJ-10 | P1 | The founder cannot confirm cash on a worker's behalf, and cannot void a wrong confirmation. | `controllers/cash-collection.controller.ts:555-665` (ADMIN is allowed but no UI calls it; STAFF fails; CONFIRMED is final) | `core/network/api_config.dart:341`: `cashCollectionConfirm` has no caller | The worker's phone dies after collecting. The pending amount blocks their accepts (`worker.controller.ts:1112`). A wrong "collected" tap makes the worker owe the full bill, with no undo. | worker, F | A2 (admin confirm and void with reason + audit) + A1 (buttons in booking detail) | CONFIRMED | **T31** |
| PJ-11 | P1 | A customer's "I paid in cash" after completion is never recorded. | `controllers/cash-collection.controller.ts:466-477` returns early because the PENDING row already exists from completion, so the audit at `:503-515` is skipped; the reconciliation relies on that audit (`services/cash-reconciliation.service.ts:82, 129, 134`) | `active_booking_tracking_screen.dart:912-918` ("request sent") | The worker pockets the cash and never confirms. The "customer says paid, worker silent" alert can never fire. | F, customer | A2 (write the audit even when a PENDING row exists) | CONFIRMED | T12 (extend) |
| PJ-12 | P1 | The customer still sees "Payment due ₹X" after the worker confirms cash. | `services/customer-booking-view.service.ts:46` sends `'Paid in Cash'` | `active_booking_tracking_screen.dart:814-816` and `customer_web_tracking_view.dart:891-893` hide the card only for `'Settled in Cash'` and `'Paid via Cash'` | After paying, the customer keeps seeing "Pay online" (ALREADY_PAID) and "Paid in cash" (request sent again). Support calls follow. | customer | A1 (add `'Paid in Cash'`, better to compare a status code) | CONFIRMED | T12 |
| PJ-13 | P1 | Money Hub shows ₹0 cash collected, ₹0 commission and ₹0 margin for the whole cash pilot. | `controllers/money-hub.controller.ts:1122-1142, 1199` sums `PAY_ON_DELIVERY` payments and `PLATFORM_COMMISSION` ledger rows; the cash flow creates neither | `admin_money_hub_view.dart:352-358` | The founder reads a ₹0 dashboard while workers hold thousands. Only the Cash Collection screen and the reconciliation are right. | F | A2 (compute from CashCollection and earnings) | CONFIRMED | **T32** |
| PJ-14 | P1 (policy) | Low-price jobs lose money. 18% GST is added on top, a flat ₹49.60 travel credit applies, and the platform absorbs coupons. | `services/pricing.service.ts:160-161, 210`; `prisma/pilot_config.json` `gstPercent: 18`; `services/worker-earnings.service.ts:15-21` (6.2 km hard-coded) | `pricing_engine.dart:113` | A ₹199 job: the customer pays ₹234.82 and the worker gets ₹208.80, so the platform keeps ₹26.02 but owes ₹35.82 GST. A ₹299 job with GWALIOR50 loses ₹39.80. | F | F (decide GST, travel credit and a minimum order) then A2 | CONFIRMED (arithmetic) | — |
| PJ-15 | P1 | A worker who accepts and then goes silent is never flagged. | `jobs/scheduler.ts` (accepted jobs skipped by design); no EN_ROUTE or WIP watch; issues queue `admin.controller.ts:4415` | none | The customer waits until the slot starts, then reports. The founder must notice this by eye at 10pm. | customer, F | A2 (flag when slot start + 15 min passes with no arrival; list late EN_ROUTE and WIP) | CONFIRMED | **T33** |
| PJ-16 | P1 | An offline "complete" stays shown as completed and credited even when the server later refuses it. | replay is idempotent (`worker.controller.ts:1482`) | `worker_repository.dart:958-964, 1016-1025`; `worker_offline_sync_service.dart:~290` (marked `failed`, task left completed) | A worker completes offline, but the job was reassigned or cancelled meanwhile, or the PIN was wrong. The app keeps showing completed and earned, while the server says otherwise. | worker, F | A1 (roll back the local state on a failed replay; show "needs attention") | CONFIRMED | T13 (extend) |
| PJ-17 | P1 | Duplicate booking after the app is killed, or after a slow 2G timeout. | the idempotency replay is solid (`booking.controller.ts:340-372`) but there is no check for the same customer, address and slot | `review_order_screen.dart:76-77` (key made per screen); 15 s request timeout (`api_config.dart:344`) | On a slow network the booking is created after the app gives up. The customer re-enters checkout and books again, so two workers are assigned. | customer, worker | A2 (409 when the same customer, address and `scheduledStartTime` is already active) + A1 (keep the key with the cart until success) | CONFIRMED | **T34** |
| PJ-18 | P1 | An address edited after booking moves the worker's destination with no check. | `controllers/address.controller.ts:144-230` (updates in place; no active-booking check); `Booking.addressId` is a reference (`schema.prisma:461`) | address edit screens | The customer edits the house number or pincode on an active booking. The worker goes to the new spot, even out of area, with no record of the original. | worker, customer | A2 (block edits of the location fields while a booking on that address is active, or keep a copy of the address on the booking) | CONFIRMED | **T35** |
| PJ-19 | P1 | The founder cannot find bookings by phone number. | `controllers/bookings-command-center.controller.ts:116-121` (reference or customer name only) | `admin_bookings_view.dart:888-894` (filters the loaded page only) | A customer calls at 10pm: "my number is …". The founder cannot get from the phone number to the booking. | F | A2 (add a phone match to the search) + A1 | CONFIRMED | **T36** |
| PJ-20 | P1 | The audit-log screen shows only the latest 100 rows, filtered in the app. | `controllers/admin.controller.ts:1928-1943` | `admin_audit_logs_view.dart:69-80` | By day 2, an older booking's history cannot be reached from that screen. The booking detail screen still shows 50 rows. | F | A2 (filter by entity on the server, with paging) | CONFIRMED | **T36** |
| PJ-21 | P1 | Force-status skips the state machine: no notifications, no worker release, no money rows. | `controllers/bookings-command-center.controller.ts:843-917` (raw update `:882`) | not called from the UI today (reassign at `:633` is) | Forcing COMPLETED leaves no earnings or cash row. A CANCELLED booking can be brought back. | F | A2 (route through `transitionBookingStatus`; block COMPLETED, or create the money rows) | CONFIRMED | — |
| PJ-22 | P1 | The worker's notification feed shows raw codes, misses events aimed at the worker, and "mark read" does nothing. | `controllers/worker.controller.ts:2366-2406, 2478` | `worker_repository.dart:1088`; `worker_notifications_view.dart:120` | The worker sees "WORKER_ACCEPTED_JOB" in English, never sees "admin assigned you", and read marks are lost. | worker | A2 + A1 | CONFIRMED | T18 (extend) |
| PJ-23 | P1 | The worker app has no privacy or terms link and records no consent for ID documents or location. | consent is not stored at worker registration | `core/l10n/strings_worker.dart:289` (text only, no link) | A worker uploads Aadhaar and is tracked by GPS without the consent the privacy policy (section 2) promises. Play Store review risk. | worker, F | A1 (checkbox + links before KYC) + A2 (store the consent time) | CONFIRMED | **T37** |
| PJ-24 | P1 (founder) | The legal documents are drafts with `[[FILL]]` (entity, grievance officer, retention, refund timeline). The in-app text omits Truecaller, Firebase, Maps, ID documents and tracking. | not applicable | `core/l10n/strings_common.dart:185-189` ("pending legal review") | The documents cannot be published as they are, and they are needed for the Play listing and DPDP notice. | F | F (fill the documents) then A1 (update the in-app text) | CONFIRMED | **T37** |

## 3. P2 findings

| ID | Finding | Where | Owner | Status |
|---|---|---|---|---|
| PJ-25 | Worker snackbars show the server's English error text. Downgraded from P1: the action still fails safely. | `worker_repository.dart:369, 836, 877, 1258`; `worker_task_details_screen.dart:1794` | A1 | CONFIRMED |
| PJ-26 | Customer pushes are English only, and the cancellation push includes the admin's raw internal reason. | `booking-state.service.ts:124-132`; `admin.controller.ts:5375` | A2 | CONFIRMED |
| PJ-27 | GST is charged before the coupon is taken off. Extra work adds no GST, and a price adjustment leaves `taxPaise` stale. | `pricing.service.ts:161`; `booking.controller.ts:2878`; `admin.routes.ts:4604` | A2 / F | CONFIRMED |
| PJ-28 | Bills end in odd paise (for example ₹706.82), but cash is checked to the paisa. The app passes the server's figure, so confirm works, but the worker collects ₹707. | `cash-collection.controller.ts:628` | F (round to whole rupees) → A2 | CONFIRMED |
| PJ-29 | Extra-work commission is hard-coded at 20% on labour and 0% on parts, with no upper limit on a quote. | `worker.controller.ts:8333, 8485` | A2 / F | CONFIRMED |
| PJ-30 | Admin override CANCEL has no status guard. A completed, cash-confirmed booking can be cancelled and drops out of the reconciliation. | `admin.routes.ts:4517-4524`; `cash-reconciliation.service.ts:68` | A2 | CONFIRMED |
| PJ-31 | "Payout offset" settlement is not capped at what the worker earned. The admin dialog pre-fills the full cash amount. | `cash-collection.controller.ts:207-273`; `admin_cash_collection_view.dart:62, 97` | A2 / A1 | CONFIRMED |
| PJ-32 | The worker is shown a "₹99 penalty" that is never charged. | `worker.controller.ts:2335`; `strings_worker.dart:594` | A2 / F | CONFIRMED |
| PJ-33 | A customer can report a worker no-show the minute the slot starts. Slots are 2 hours long, so there is no grace period. | `booking.controller.ts:1692-1698`; `booking_tracking_sheet.dart:790` | A2 / F | CONFIRMED |
| PJ-34 | The admin Command Center status filter sends `IN_PROGRESS`, which Prisma rejects (500), and it has no CONFIRMED, ASSIGNING_WORKER or EN_ROUTE options. The customer app shows ASSIGNING_WORKER as "Confirmed". | `admin_bookings_center_view.dart:50`; `bookings-command-center.controller.ts:92, 162`; `booking_tracking_sheet.dart:539-547` | A1 | CONFIRMED |
| PJ-35 | Admin screens with hard-coded numbers: ops feed "142 / 89", reconciliation-audit "₹8.5 lakh, 0 discrepancies", rating 4.88, and a document-status route that saves nothing. Whether they are visible depends on module flags. | `admin.routes.ts:3007-3009, 4177, 4180, 4198` | A2 | CONFIRMED (code), SUSPECTED (visible) |
| PJ-36 | Push goes to one device per user (the last registered), so with two phones the other gets nothing. | `push.service.ts:58`; `customer-profile.controller.ts:232` | A2 | SUSPECTED |
| PJ-37 | No change-phone-number flow. A new number means a new account, and history is orphaned. | not present | F / A2 | CONFIRMED |
| PJ-38 | No server check for a wrong device clock. Slots are sent as device time, so a phone set days off gets confusing refusals. | `booking_repository.dart:549`; `booking.controller.ts:501` | A2 | SUSPECTED |
| PJ-39 | The notification settings offer "Email and SMS alerts", which the backend never sends. | `notifications_screen.dart:107` | A1 | CONFIRMED |
| PJ-40 | Customer web "start" and "complete" buttons fake a success when the server refuses. | `booking_repository.dart:359-379` | A1 | SUSPECTED |
| PJ-41 | The Terms do not match the code on fees: no no-show fee is mentioned, the worker gets ₹150 against a ₹99 fee, and the cash late fee is off by default. | `booking-cancellation.service.ts:146, 219-239`; `admin.controller.ts:3366` | F | CONFIRMED |
| PJ-42 | The worker performance and incentive screens load every audit row, so they slow down as logs grow. | `worker.controller.ts:4444, 4763` | A2 | CONFIRMED |
| PJ-43 | No visible disclosure for worker precise location beyond the OS prompt, although the privacy policy promises one. | `lib/features/worker` | A1 | CONFIRMED |
| PJ-44 | The customer tracking screen shows no "offline / stale" banner. It polls every 10 s. | `active_booking_tracking_screen.dart:96` | A1 | SUSPECTED |
| PJ-45 | Admin assignment skips the worker cash-in-hand limit. Only worker accept enforces it. | `worker.controller.ts:1111-1125` vs `admin.controller.ts:535` | A2 | CONFIRMED |

## 4. Disproved or downgraded

| Claim | Result |
|---|---|
| "Worker OTP send result is ignored" | **Disproved.** The routed handler is `worker.controller.ts:126` (imported at `routes/worker.routes.ts:148`), and it returns `OTP_SEND_FAILED` (`:215-223`). `worker-auth.controller.ts` is dead code that nothing imports. |
| "KYC and proof photos are 3-5 MB on 2G" | **Disproved.** Every `pickImage` sets `maxWidth` 800-1600 and `imageQuality` 75-85 (`worker_kyc_screen.dart:81-84`, `worker_task_details_screen.dart:1944-1947`, and the others). |
| Two workers accepting the same job | Safe: a row lock plus a status re-check (`worker.controller.ts:1310-1340`). |
| Double taps on accept, start, complete or cash | Safe: in-flight locks (`worker_repository.dart:404-423`), server idempotency (`worker.controller.ts:1127, 1482`), one cash row per booking. |
| A booking outside the service area | Blocked at quote and at create (`pricing.service.ts:80-86`, fail-closed). |
| Truecaller missing or down | The OTP option is always shown, and an outage returns 503 with "use your phone number" (`truecaller-auth.controller.ts:102`). If SMS is down too, there is no fallback (founder runbook). |
| The app trusting a price sent by the client | Safe: cash amounts are set by the server (`cash-collection.controller.ts:413, 441, 628`), and every screen reads `totalPaise` from the server. |
| Fake bookings or demo data in release builds | Gated by `kDebugMode`. |
| Web holds getting stuck | They expire after 15 minutes and never become bookings (`web-booking-hold.controller.ts:107-139`). |

## 5. Where the numbers disagree

| Number | Customer app | Worker app | Admin | DB truth |
|---|---|---|---|---|
| Payment status after cash confirm | "Payment due" (PJ-12) | cash collected | paid | CashCollection CONFIRMED |
| Customer said "paid" | "request sent" | – | reconciliation shows 0 (PJ-11) | no audit row |
| Cash collected / commission | – | – | Money Hub ₹0 (PJ-13) | CashCollection + earnings |
| Worker earning per job | – | ledger (includes ₹49.60 travel and extra work) | economics: subtotal × (1 − current %) | ledger |
| Platform margin | – | receipt "commission", can be ₹0 | ₹49 platform fee × jobs (fee never added to the total) | total − GST − worker credits |
| Tax | GST on the price before the coupon | – | `taxPaise` stale after extra work or a price change | – |
| "Mark paid" on a cash booking | unchanged | unchanged | "success" (PJ-09) | unchanged |

## 6. Notifications: event → what is actually sent

There is no SMS for any booking event; SMS is used only for OTP. Push is FCM only, and a failure is silent: `sendPushToUser` returns false.

| Event | Customer | Worker |
|---|---|---|
| Booking confirmed | push (English) | – |
| New job | – | push to up to 20 eligible workers (only if FCM is set up) |
| Assigned (auto or admin) | push | push (failure not logged) |
| Worker accepted | none; the app polls every 10 s | – |
| En route / started / completed | push (English) | – |
| Arrived | none (no status change) | – |
| Extra-work quote | push | approved or rejected: **none** |
| Cash confirmed | none | none |
| Cancelled by customer | push about their own action | **none** (PJ-03) |
| Cancelled by admin | push with the raw internal reason | **none** |
| Rescheduled | none | **none** |
| No-show | generic "cancelled" | – |
| Dispute opened or resolved | none | – |
| Refund | in the feed only | – |
| Payout status, KYC approved or rejected | – | **none** |

**What the founder can do at 10pm:**
- **Works:** global search finds a person by name or phone, and a booking by reference (`admin.routes.ts:4064`). Booking detail shows 50 audit rows. Reassign (command center), cancel with fee and refund choice, price-adjust with approval, reschedule, create on someone's behalf, revoke a session, unblock a worker.
- **Day-1 repair actions that are missing:**
  - confirm cash on a worker's behalf (PJ-10)
  - void a wrong cash confirmation (PJ-10)
  - a working Unassign (PJ-07)
  - booking search by phone (PJ-19)
  - a "late EN_ROUTE / WIP" list (PJ-15)
  - a resend-to-worker "you were cancelled" (PJ-03)
  - a UI button for the settlement void that already exists in the backend (`admin.routes.ts:4294`)

## 7. Content and legal

**Good:**
- `tr()` has English and Hindi parity, enforced by a test.
- Customer screens map server codes to translated text (`lib/core/network/user_message.dart:59-70`).
- Hard-coded English is rare.

**Gaps:**
- Worker error text is English (PJ-25).
- Worker feed titles are raw codes (PJ-22).
- Pushes are English only (PJ-26).
- The "₹99 penalty" is fake (PJ-32).
- The Email and SMS toggle is misleading (PJ-39).
- The legal drafts are unfinished (PJ-24).
- The worker app has no consent or links (PJ-23).
- The Truecaller consent is the short line only; it does not mention the IP record.
- A worker "cancel deletion request" route exists, but erasure is immediate.

## 8. Test mapping and the new tests T25+

**Existing tests and the findings each should catch:**

| Test | Findings |
|---|---|
| T11 | PJ-01: add "worker phone gets the new-job alert within 30 s". |
| T12 | PJ-11, PJ-12 |
| T13 | PJ-16 |
| T14 | PJ-02 |
| T18 | PJ-22, PJ-25 |
| T01-T04 | D-01 on the pilot stack (OTP must arrive by SMS, not through the stub). |

### Printable: new tests

| ID | Area | Steps | Expected | Pass / Fail |
|---|---|---|---|---|
| T25 | New-job alert | 1. Worker B online, app on the dashboard and screen on. 2. Customer A books a cash job in B's area. 3. Repeat with B's app in the background and the phone locked. | B sees and hears the new job within 30 s both times. Admin pilot-health shows push as configured. | [ ] PASS [ ] FAIL |
| T26 | Cancel after arrival | 1. Worker marks arrived. 2. Customer taps Cancel. | Cancel is refused ("contact support"), or follows the founder's arrival-fee policy. The worker is not left with ₹0 without a record. | [ ] PASS [ ] FAIL |
| T27 | Worker told of changes | 1. Assign worker B. 2. Customer cancels. 3. On a second booking, customer reschedules. | B's phone shows a "cancelled" alert, then a "new time" alert, within 1 minute. | [ ] PASS [ ] FAIL |
| T28 | Two jobs, different days | 1. Worker accepts a job for tomorrow 10:00. 2. Offer them a job today 16:00. | The second accept succeeds. Overlapping slots are still refused. | [ ] PASS [ ] FAIL |
| T29 | Auto-offer after a decline | 1. Worker A declines. 2. Worker B receives the offer. 3. Wait 6 minutes without touching B's phone. | B sees an Accept button, not "accepted". The job is not silently taken away before the agreed window. The customer gets at most one "assigned" push. | [ ] PASS [ ] FAIL |
| T30 | Admin repair: assign, unassign, reassign | 1. Worker A accepts. 2. Admin assigns B at the same moment. 3. Admin Unassign. 4. Admin Reassign to C. | Step 2 is refused or clearly overrides with a push to A. Unassign works and the booking returns to the pool. Reassign checks C and notifies both workers. | [ ] PASS [ ] FAIL |
| T31 | Cash repair | 1. Worker completes but does not tap "collected". 2. Admin confirms cash for the worker. 3. Admin voids a wrong confirmation with a reason. 4. Admin taps "Mark paid" on a cash booking. | Steps 2 and 3 work with an audit entry. Step 4 is refused or sent to the cash confirm, never a false "success". | [ ] PASS [ ] FAIL |
| T32 | Money Hub | Complete and confirm 3 cash jobs. | Money Hub cash collected, commission and margin match the Cash Collection screen to the rupee. | [ ] PASS [ ] FAIL |
| T33 | Silent worker | Worker accepts, then goes offline. Wait until slot start + 20 minutes. | Admin sees the booking flagged as late, with no hunting. | [ ] PASS [ ] FAIL |
| T34 | Slow-network duplicate | Throttle the customer phone to 2G. Book, kill the app at the spinner, reopen and book the same slot again. | There is exactly one booking. The second attempt shows "you already have this booking". | [ ] PASS [ ] FAIL |
| T35 | Address edit on an active booking | With an assigned booking, edit that address's house number or pincode. | The edit is refused while the booking is active, or the booking keeps its original address and the worker is told. | [ ] PASS [ ] FAIL |
| T36 | Founder 10pm lookup | With only the customer's phone number, find their booking and open its full history from yesterday. | Found in 1 search, with the full history visible. | [ ] PASS [ ] FAIL |
| T37 | Legal and consent | Fresh worker install, then registration and KYC. Fresh customer install, then login. | Privacy and terms links are shown and open the final text (no `[[FILL]]`). The worker ticks consent before uploading ID. The consent time is stored. | [ ] PASS [ ] FAIL |

## 9. P0/P1 summary

| ID | Sev | One line | Owner |
|---|---|---|---|
| PJ-01 | P0 | New-job alerts depend on FCM, which fails silently; the app never polls | F + A1 + A2 |
| LA-01 | P0 (carried) | The bootstrap's umask breaks the image's file permissions | A3 + A2 |
| LA-02 | P0 (carried) | No way to create the first admin | A2 |
| D-01 | P0 if the pilot runs on the staging stack (carried) | OTPs go to the stub | A3 + F |
| PJ-02 | P1 | Cancel after the worker has arrived | A2 + F |
| PJ-03 | P1 | Worker not told of cancel, reschedule or reassign | A2 |
| PJ-04 | P1 | A future job blocks all accepts | A2 |
| PJ-05 | P1 | Auto-offer shown as accepted, taken back in 5 minutes | A1 + A2 |
| PJ-06 | P1 | Admin assign overwrites a just-accepted worker | A2 |
| PJ-07 | P1 | Unassign always fails | A2 |
| PJ-08 | P1 | Unchecked override reassign | A2 |
| PJ-09 | P1 | "Mark paid" is a fake success on cash bookings | A2 + A1 |
| PJ-10 | P1 | No admin cash confirm or void | A2 + A1 |
| PJ-11 | P1 | Customer's cash claim is not recorded | A2 |
| PJ-12 | P1 | "Payment due" still shown after cash is paid | A1 |
| PJ-13 | P1 | Money Hub shows ₹0 for cash | A2 |
| PJ-14 | P1 | Low-price jobs lose money (GST and travel) | F → A2 |
| PJ-15 | P1 | Silent worker is never flagged | A2 |
| PJ-16 | P1 | Offline completion not rolled back | A1 |
| PJ-17 | P1 | Duplicate booking on a slow network | A2 + A1 |
| PJ-18 | P1 | Address edit moves an active job | A2 |
| PJ-19 | P1 | No booking search by phone | A2 + A1 |
| PJ-20 | P1 | Audit screen limited to 100 rows | A2 |
| PJ-21 | P1 | Force-status skips the rules | A2 |
| PJ-22 | P1 | Worker feed shows raw codes, and "mark read" does nothing | A2 + A1 |
| PJ-23 | P1 | No worker consent or legal links | A1 + A2 |
| PJ-24 | P1 | Legal documents still drafts | F |

## 10. Fix prompts (short, scoped)

### Agent 2 (backend)

1. **PJ-01.**
   - Add `push: configured|not_configured` to pilot-health and `/ready` details, without failing readiness.
   - Log a startup warning when FIREBASE_* is missing.
   - In `worker-dispatch.service.ts`, log failed worker pushes, the way `NotificationDeliveryAttempt` already records customer pushes.
   - Add tests.
2. **PJ-02.** In `cancelCustomerBookingHandler` (`booking.controller.ts:1787-1839`), replace the `WORKER_ARRIVED` status checks with `findArrival(prisma, booking.id, assigned.userId)`, both before and inside the transaction. Refuse with `CANCELLATION_NOT_ALLOWED` (or apply the founder's arrival fee). Add a test.
3. **PJ-03.** Call `sendFcmNotificationToWorker` for the assigned worker in these places, and add tests:
   - customer cancel and admin cancel
   - reschedule (`booking.controller.ts:1590`)
   - reassign and unassign (notify both workers)
   - extra-work quote decision
   - KYC review
4. **PJ-04.** In `acceptJob` (`worker.controller.ts:1227-1263`), block only bookings whose time window overlaps the new one, or at least `maxConcurrentJobs` active ones. Apply the same rule in `worker-dispatch.service.ts:139`. Add a test: tomorrow's job does not block today's.
5. **PJ-05.** For an offer to a future slot, keep the 5-minute reclaim only when the slot is less than 2 hours away; otherwise allow 30 minutes. Send the customer one "assigned" push only after `WORKER_ACCEPTED_JOB`. Add a test.
6. **PJ-06 / PJ-07 / PJ-08.**
   - Admin assign: re-read the status and `workerId` under the row lock, and refuse when another worker has accepted (unless `force`, with a push to the old worker).
   - Unassign: go to ASSIGNING_WORKER, clear `workerId` and the claimed IDs, and push the old worker.
   - Override REASSIGN_WORKER: call the dispatch-assign path.
   - Add tests.
7. **PJ-09 / PJ-10 / PJ-11.**
   - Mark paid: refuse on bookings with no online payment, with `USE_CASH_CONFIRM`.
   - Add `POST /admin/bookings/:id/cash/confirm` and `/cash/void`. Both need a reason, write an audit row, are allowed for ADMIN and FINANCE, and void only within 48 h before settlement.
   - Cash request: write the customer-claim audit even when a PENDING row exists.
   - Add tests. Do not change the schema.
8. **PJ-13.** Compute Money Hub cash collected from CashCollection CONFIRMED, and commission from the earnings or ledger the cash flow writes. Add a test that matches the Cash Collection screen.
9. **PJ-15.** In `jobs/scheduler.ts`, flag bookings past slot start + 15 minutes with no arrival, and EN_ROUTE or WIP bookings older than N hours, into the dispatch-board issues queue (`admin.controller.ts:4415`). Add a test.
10. **PJ-17 / PJ-18.**
    - Booking create: return 409 `DUPLICATE_ACTIVE_BOOKING` when the same customer, address and `scheduledStartTime` is already active.
    - Address update: refuse changes to pincode, lat/lng or house fields while a booking on that address is active.
    - Add tests.
11. **PJ-19 / PJ-20 / PJ-21.**
    - Add `customer.user.phone contains` to the command-center search.
    - Give the audit logs an `entityId` filter and paging on the server.
    - Route force-status through `transitionBookingStatus`, and refuse COMPLETED.
    - Add tests.
12. **PJ-22.** Build the worker feed from events about the worker's jobs (assigned to me, cancelled, rescheduled, quote decided, KYC). Return a code plus parameters with no English title. Make `mark-read` persist.

### Agent 1 (Flutter)

1. **PJ-01.** In the worker app, while the dashboard is in the foreground and the worker is online, call `refreshTasksFromBackend` every 25 s, with backoff when offline. Play a sound and vibrate for a new eligible job. Stop when the app is in the background.
2. **PJ-05.** In `worker_task_model.dart`, map an ASSIGNED job that has no acceptance flag from the server to "pending" with Accept and Decline. This needs Agent 2 to send `accepted: bool`.
3. **PJ-12.** In `active_booking_tracking_screen.dart:814-816` and `customer_web_tracking_view.dart:891-893`, hide the payment card when `paymentStatus == 'Paid in Cash'`. Better: compare a status code from the server, not a label.
4. **PJ-16.** When a queued offline start or complete fails on replay, restore the task's previous status and earnings, and show a "needs your attention" banner.
5. **PJ-09 / PJ-10 / PJ-19.**
   - Admin booking detail: hide "Mark paid" on cash bookings, and add "Confirm cash" and "Void cash (reason)" buttons calling the new endpoints.
   - Make the bookings search send the phone number to the server.
6. **PJ-17.** Keep the checkout idempotency key with the cart (in storage) until the booking succeeds or the cart changes.
7. **PJ-23.** Before the worker's KYC upload, add a consent checkbox with links to the privacy policy and terms, and send the consent time.
8. **PJ-22 / PJ-25.** Word worker feed titles and error snackbars from codes through `tr()`, using `userMessage()`, never the server's message text.

### Agent 3 (scripts and deploy)

1. **LA-01 and D-01 (carried over).**
   - In `deploy/staging/bootstrap_server.sh`, put `( umask 022; git clone/pull )` around the clone and pull.
   - Add `--mode pilot`, which requires the MSG91 settings and `SMS_ADAPTER=msg91`.
2. **PJ-01.** After step 5, print a "send one test push to each pilot phone" step, plus the readiness push field. Refuse `--mode pilot` when FIREBASE_* is empty.

## 11. Founder decisions (with a recommended default)

| # | Question | Recommended default for the pilot |
|---|---|---|
| 1 | Customer cancels after the worker is on the way | ₹0 to the customer during the pilot, but credit the worker ₹50 for the trip (the platform pays). |
| 2 | Customer cancels after the worker has arrived | Not allowed in the app: "call support". Support decides, and by default the worker gets ₹100 for the visit. |
| 3 | Customer no-show (worker arrived, 10 min wait, 2 calls) | Keep the ₹150 to the worker (the platform pays). Charge the customer nothing during the pilot, and warn them on a second no-show. |
| 4 | Worker no-show | No money penalty in the pilot. One warning, and on a second offence suspend them from the pool for 7 days. Reassign the customer and give a ₹50 coupon. |
| 5 | Refund rule (cash) | Cash is never refunded in cash by the worker. Any refund the founder approves goes to UPI within 3 working days, and is logged as "cash refund owed". |
| 6 | Cash dispute ("I paid" vs "not paid") | Admin decides within 24 h, using the call log and audit. Admin can void a confirmation within 48 h, with a reason. |
| 7 | Extra-work dispute | Extra work needs the customer's in-app approval before it starts. Anything unapproved is not owed. |
| 8 | GST | If you are not GST-registered, set `gstPercent` to 0. If you are, charge GST on the price after the coupon. |
| 9 | Rounding | Round the customer total to the nearest rupee on the server. |
| 10 | Minimum order / travel credit | ₹249 minimum order, or travel credit only above ₹299. Do not keep a flat ₹49.60 on every job. |
| 11 | How long an auto-offer stays open | 30 minutes for slots more than 2 h away, 5 minutes for urgent ones. |
| 12 | Grace period before a customer can report a worker no-show | Slot start + 30 minutes. |

## 12. Second pass (trying to disprove each P0/P1)

All the P1s were re-read in the cited code; "held" means the claim survived.

| ID | Result |
|---|---|
| PJ-01 | **Held.** The only worker timers are GPS, countdowns and reminders (`worker_location_service.dart:258`, `worker_dashboard_view.dart:1081`). Dispatch skips worker push when push is off. No `google-services.json` is in the repo. Lowered to "fixed by configuration" once the founder proves FCM on each phone (T25), but it is still a P0 until then. |
| PJ-02 | **Held.** Arrival writes only an audit row (`worker.controller.ts:6089`), and the status stays WORKER_EN_ROUTE. The cancel guard compares the status with a value not in the enum. |
| PJ-03 | **Held.** `notifyBookingStatus` pushes only to `result.customer.userId`. |
| PJ-04 | **Held.** The busy check returns 409 before the overlap check, for any active booking regardless of date. |
| PJ-05 | **Held.** ASSIGNED maps to "accepted" in the app, and the scheduler reclaims ASSIGNED bookings with no `WORKER_ACCEPTED_JOB`. The happy path (broadcast, then accept) is unaffected; only offers after a decline or no-show are. |
| PJ-06 | **Held.** A same-status transition is a no-op (`booking-state.service.ts:54-55`), then `workerId` is overwritten. |
| PJ-07 | **Held.** ASSIGNED → CONFIRMED is not in the map. |
| PJ-08 | **Held.** A raw `booking.update({ workerId })`. |
| PJ-09 | **Held.** It updates only when `payments[0]` exists. |
| PJ-10 | **Held.** `cashCollectionConfirm` has no Flutter caller, and no code moves a CONFIRMED row back. |
| PJ-11 | **Held.** It returns early at `:466-477`. |
| PJ-12 | **Held.** The label strings differ. |
| PJ-13 | **Held.** Nothing in the cash flow creates a `PAY_ON_DELIVERY` payment. |
| PJ-14 | **Held** (arithmetic); policy-dependent. |
| PJ-15 | **Held** (the scheduler skips accepted jobs by design). |
| PJ-16 | Held, from the reviewer's trace of the offline sync service. |
| PJ-17 | **Held:** no semantic duplicate check. |
| PJ-18 | **Held:** no booking check in the address update. |
| PJ-19 | **Held** (`:116-121`). |
| PJ-20 | Held, from the reviewer's trace. |
| PJ-21 | **Held:** a raw update. |
| PJ-22 | Held, from the reviewer's trace. |
| PJ-23 | **Held:** the terms line has no link. |
| PJ-24 | Held: `[[FILL]]` is present in the drafts. |
| Worker OTP ignored | **Dropped** (see section 4). |
| Photo size | **Dropped** (see section 4). |
| Worker English errors | Downgraded to P2 (PJ-25). |
