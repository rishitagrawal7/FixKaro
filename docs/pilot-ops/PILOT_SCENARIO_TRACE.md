# Pilot scenario trace (cash on service)

Static read of `origin/main` (ae398c6), 2026-12-24. Nothing was run; FCM and Storage production setup are unverified. Full list with user-visible text: [PILOT_SCENARIO_TRACE.csv](PILOT_SCENARIO_TRACE.csv).

**Open or partial: 68** (P0 3, P1 29, P2 31, P3 5). Fixed in merged PRs: 5.
Owners: Agent 1 27, Agent 2 38, Founder 3. Agent 1 = `lib/`, `test/`; Agent 2 = `backend/`; Agent 3 = `deploy/`, `scripts/`.

## Fix first (launch order)

A-01 matters only if admin or customer **web** is used; the Android APKs are not affected.

| # | id | sev | scen. | status | owner | finding | file:line |
|---|---|---|---|---|---|---|---|
| 1 | B-01 | P0 | 4;7;10 | OPEN | Agent 1 | Worker app reads timeSlot; no worker endpoint sends it, so the appointment time is blank | lib/features/worker/domain/worker_task_model.dart:194; lib/features/worker/presentation/worker_dashboard_view.dart:686; lib/features/worker/presentation/worker_task_details_screen.dart:512; backend/src/controllers/worker.controller.ts:2112 |
| 2 | PJ-01 | P0 | 1;7 | PARTIAL | Founder | Worker app now polls jobs every 25 s in front; with app closed still depends on FCM setup (unverified) | lib/features/worker/services/worker_job_poller.dart:64; lib/features/worker/presentation/worker_main_navigation.dart:70; backend/src/server.ts:56; backend/src/services/push.service.ts:56; backend/src/services/worker-dispatch.service.ts:548 |
| 3 | A-01 | P0 | 10 | OPEN | Agent 2 | CORS allowedHeaders lacks x-device-id, x-device-label, x-step-up-proof which the app sends on every request. Applies to a cross-origin admin web (and customer web) only, not the Android APK | backend/src/app.ts:216; lib/core/network/step_up_coordinator.dart:78; lib/core/network/api_client.dart:66 |
| 4 | C-T07 | P1 | 4 | OPEN | Agent 2 | A new booking is never auto-offered (dispatchBookingToCandidate has no caller): one push at creation, no retry. The scheduler skips CONFIRMED bookings, so an unclaimed one stays CONFIRMED forever, past its slot | backend/src/controllers/booking.controller.ts:657; backend/src/services/worker-dispatch.service.ts:221; backend/src/jobs/scheduler.ts:110; lib/features/booking/presentation/active_booking_tracking_screen.dart:758 |
| 5 | C-T08 | P1 | 4 | OPEN | Agent 2 | No alert to the founder when a worker declines, an offer times out, all candidates are used up or nobody claims a booking; Dispatch Board has no auto refresh | backend/src/services/worker-dispatch.service.ts:440; backend/src/controllers/worker.controller.ts:1941; lib/features/admin/presentation/admin_live_dispatch_board_view.dart:23 |
| 6 | PJ-02 | P1 | 2 | OPEN | Agent 2 | Cancel is still allowed after the worker has arrived: the guard tests WORKER_ARRIVED, a status that does not exist (arrival is only an audit row) | backend/src/controllers/booking.controller.ts:1787; backend/src/controllers/worker.controller.ts:6089 |
| 7 | PJ-03 | P1 | 2;7;10 | PARTIAL | Agent 2 | Worker gets no push on customer/admin cancel, reschedule or removal (same as B-09). Only a 25 s poll while the app is in front AND the worker is online | backend/src/services/booking-state.service.ts:122; lib/features/worker/presentation/worker_main_navigation.dart:40; backend/src/controllers/booking.controller.ts:1594; backend/src/controllers/admin.controller.ts:565; backend/src/controllers/admin.controller.ts:4627; lib/features/worker/services/worker_job_poller.dart:45; backend/src/services/booking-state.service.ts:131; lib/features/worker/services/worker_fcm_service.dart:176 |
| 8 | PJ-15 | P1 | 3 | PARTIAL | Agent 2 | Accepted worker who never arrives: no timer, job or push. Dispatch board lists late ASSIGNED only (not EN_ROUTE) and only while it is open | backend/src/jobs/scheduler.ts:100; backend/src/controllers/admin.controller.ts:4463 |
| 9 | B-T04 | P1 | 3 | OPEN | Agent 2 | No-show report after slot start: with no replacement the booking sits in ASSIGNING_WORKER for a past slot with no expiry or founder alert; with a replacement the new worker gets a past-slot offer that is reclaimed after 5 min. Customer cannot report again | backend/src/services/worker-dispatch.service.ts:440; backend/src/controllers/booking.controller.ts:1727; backend/src/jobs/scheduler.ts:100 |
| 10 | PJ-11 | P1 | 1;6 | OPEN | Agent 2 | Completion already creates the PENDING cash row, so the customer's 'I paid in cash' returns early and the CUSTOMER_CASH_HANDOVER_REQUESTED audit is never written; reconciliation and the pilot-health cash trigger cannot fire | backend/src/controllers/cash-collection.controller.ts:466; backend/src/controllers/cash-collection.controller.ts:506 |
| 11 | PJ-10 | P1 | 6 | OPEN | Agent 2 | No screen lets the founder confirm cash for a worker or void a wrong 'collected'; CONFIRMED is final | backend/src/controllers/cash-collection.controller.ts:555; lib/core/network/api_config.dart:368 |
| 12 | B-T01 | P1 | 9 | OPEN | Agent 1 | Neither admin screen shows the complaint text: Support Inbox detail shows subject/category only; Disputes cards show subject only and never load messages | lib/features/admin/presentation/admin_support_inbox_view.dart:475; lib/features/admin/presentation/admin_disputes_incidents_view.dart:435 |
| 13 | C-T01 | P1 | 10 | OPEN | Agent 2 | Bookings Center reassign writes audit action BOOKING_WORKER_REASSIGNED, which isUnacceptedOffer does not list. If the previous entry was an auto-offer, the timeout job treats the founder choice as an unaccepted offer and moves the job to another worker or back to the queue after 5 min (when the offer was in the last 24 h) | backend/src/controllers/bookings-command-center.controller.ts:689; backend/src/services/worker-dispatch.service.ts:350; backend/src/jobs/scheduler.ts:108 |
| 14 | C-T02 | P1 | 10 | OPEN | Agent 2 | Bookings Center reassign notifies nobody: no FCM to new worker, old worker or customer. It writes a delivery row with fields the model does not have (error swallowed) and dispatchTemplateNotification does the same | backend/src/controllers/bookings-command-center.controller.ts:663; backend/src/controllers/bookings-command-center.controller.ts:696; backend/src/controllers/communications.controller.ts:719; lib/features/admin/presentation/admin_bookings_center_view.dart:338 |
| 15 | C-T03 | P1 | 10 | OPEN | Agent 2 | Bookings Center reassign sets status ASSIGNED with a raw update for any non-terminal status (including CREATED/PENDING_PAYMENT and WORK_IN_PROGRESS), clearing job codes; no overlap or online check | backend/src/controllers/bookings-command-center.controller.ts:608; backend/src/controllers/bookings-command-center.controller.ts:651 |
| 16 | PJ-04 | P1 | 1;4;7 | OPEN | Agent 2 | Any ASSIGNED/EN_ROUTE/in-progress job, even a future one, makes accept return WORKER_ALREADY_BUSY | backend/src/controllers/worker.controller.ts:1254; backend/src/controllers/worker.controller.ts:1229; backend/src/controllers/worker.controller.ts:1258; backend/src/services/worker-dispatch.service.ts:139 |
| 17 | B-02 | P1 | 6;9 | OPEN | Agent 2 | Customer disputes are stored as worker tickets (workerId = worker), so the admin labels the worker as reporter and the worker can read the complaint; every one is HIGH and pauses that worker's payouts | backend/src/controllers/booking.controller.ts:2464; lib/features/admin/presentation/admin_disputes_incidents_view.dart:435; backend/src/controllers/booking.controller.ts:2407; backend/src/controllers/booking.controller.ts:2559; backend/src/controllers/worker.controller.ts:4266; lib/features/worker/presentation/worker_task_details_screen.dart:827 |
| 18 | A-T02 | P1 | 1 | OPEN | Founder | 'Complete' is disabled until a proof photo uploads; upload fails if Firebase Storage is not configured outside development or the network is weak (production config unverified) | lib/features/worker/presentation/worker_task_details_screen.dart:1992; lib/features/worker/presentation/worker_task_details_screen.dart:2200; backend/src/services/file-storage.service.ts:50 |
| 19 | B-T05 | P1 | 5 | OPEN | Agent 1 | Admin "Reschedule" has no date/time picker: it always moves the booking to now + 2 h (a next-week booking jumps to today), at any hour, and notifies nobody | lib/features/admin/presentation/admin_bookings_center_view.dart:641; backend/src/controllers/bookings-command-center.controller.ts:451 |
| 20 | C-T04 | P1 | 10 | OPEN | Agent 2 | Unassign calls transition to CONFIRMED, which is not allowed from ASSIGNED or WORKER_EN_ROUTE, so it always returns 409 for the statuses where the button is shown (workerId would not be cleared either) | backend/src/controllers/admin.controller.ts:623; backend/src/services/booking-state.service.ts:13; lib/features/admin/presentation/admin_bookings_view.dart:1135 |

## All other findings

| # | id | sev | scen. | status | owner | finding | first file:line |
|---|---|---|---|---|---|---|---|
| 21 | A-T01 | P1 | 1;6 | OPEN | Agent 1 | Customer tracking screen cancels its 10 s poll once the job is completed, so the worker's later cash confirmation never appears on the open screen | lib/features/booking/presentation/active_booking_tracking_screen.dart:137 |
| 22 | A-T05 | P1 | 6 | OPEN | Agent 1 | Admin disputes screen shows subject/category only: the customer's description and messages are never displayed and there is no reply | lib/features/admin/presentation/admin_disputes_incidents_view.dart:61 |
| 23 | A-T06 | P1 | 6 | OPEN | Agent 1 | The cash reconciliation endpoint has no admin screen, though the daily checklist tells the founder to open 'Admin > Cash reconciliation' | backend/src/routes/admin.routes.ts:549 |
| 24 | B-T02 | P1 | 9 | OPEN | Agent 1 | No staff reply reaches app users: resolutionNotes on a dispute/worker ticket go only to the audit log and no admin UI posts a ticket message | backend/src/controllers/admin.controller.ts:828 |
| 25 | B-T03 | P1 | 9 | OPEN | Agent 1 | Support Inbox "add note" clears the field and says "Note added" without any API call | lib/features/admin/presentation/admin_support_inbox_view.dart:449 |
| 26 | C-T05 | P1 | 4;10 | OPEN | Agent 1 | Bookings list shows Assign only for CONFIRMED; after a decline or timeout the booking is ASSIGNING_WORKER and the row has no Assign or Cancel button (Dispatch Board still can assign) | lib/features/admin/presentation/admin_bookings_view.dart:1115 |
| 27 | C-T06 | P1 | 4;10 | OPEN | Agent 1 | Dispatch Board dropdown hides any worker whose active job count reaches maxConcurrentJobs (default 1), counting jobs on any date; the server would allow a non-overlapping one | lib/features/admin/presentation/admin_live_dispatch_board_view.dart:81 |
| 28 | D-22 | P1 | 6;9 | OPEN | Agent 1 | 'Add internal note' on a dispute posts to a handler that only knows seed records; failure is ignored | lib/features/admin/presentation/admin_disputes_incidents_view.dart:177 |
| 29 | M-15 | P1 | 2 | OPEN | Agent 2 | Admin cancel dialog takes a worker compensation amount; server echoes it and writes no ledger entry | lib/features/admin/presentation/admin_bookings_center_view.dart:458 |
| 30 | PJ-05 | P1 | 4;7 | PARTIAL #63 | Agent 2 | Accept button now exists for unaccepted offers, but the server still reports the offer as ASSIGNED, sends no expiry, and the customer is told a professional is assigned before acceptance | lib/features/worker/data/worker_repository.dart:822 |
| 31 | PJ-09 | P1 | 6 | PARTIAL #49 | Agent 2 | Override MARK_PAID on a cash booking returns success but changes nothing; with an abandoned online attempt it (or bookings-center mark-paid) records money as CAPTURED that nobody received | backend/src/routes/admin.routes.ts:4661 |
| 32 | PJ-13 | P1 | 6 | OPEN | Agent 2 | Money Hub sums PAY_ON_DELIVERY payments and PLATFORM_COMMISSION ledger rows, which the cash flow never creates | backend/src/controllers/money-hub.controller.ts:1162 |
| 33 | A-10 | P2 | 1 | OPEN | Agent 1 | Server reason for a refused start OTP or completion PIN (not issued because customer has not opened the booking, expired, locked) is dropped | lib/features/worker/data/worker_repository.dart:1027 |
| 34 | A-T03 | P2 | 1 | OPEN | Agent 2 | Worker arrival alone sets executionProgress=IN_PROGRESS, so the customer badge says work is in progress before the start OTP | backend/src/services/location-distance.service.ts:456 |
| 35 | A-T04 | P2 | 1 | OPEN | Agent 1 | 'Payment due' card (text: your service has been completed) with pay and cash buttons is shown while work is still in progress | lib/features/booking/presentation/active_booking_tracking_screen.dart:813 |
| 36 | B-04 | P2 | 1 | OPEN | Agent 1 | 'Confirm Service Completed' shows during work, but the worker app never sends READY_FOR_COMPLETION, so the server always answers WORKER_NOT_READY | lib/features/booking/presentation/booking_tracking_sheet.dart:785 |
| 37 | B-06 | P2 | 9 | OPEN | Agent 1 | Worker ticket categories in the app are not the server's, so all are stored as OTHER | lib/features/worker/presentation/worker_support_screen.dart:152 |
| 38 | B-08 | P2 | 8 | OPEN | Agent 1 | Worker reviews screen reads rating/comment/totalRatings; server sends score/reviewText/totalReviews | lib/features/worker/presentation/worker_reviews_screen.dart:40 |
| 39 | B-12 | P2 | 9 | OPEN | Agent 1 | App "My tickets" reads resolutionNotes/adminReply; server sends agentNotes | lib/features/profile/presentation/customer_support_screen.dart:502 |
| 40 | B-T06 | P2 | 9 | OPEN | Agent 2 | Inbox text box is labelled internal note, but the resolve notes are stored as agentNotes and returned to customers who raised the ticket themselves (web shows them) | lib/features/admin/presentation/admin_support_inbox_view.dart:208 |
| 41 | B-T07 | P2 | 9 | OPEN | Agent 1 | App complaints need an eligible booking: no booking gives only an info dialog, and cancelled or unpaid bookings are listed but rejected (so a cancel-fee complaint cannot be raised in app) | lib/features/profile/presentation/customer_support_screen.dart:289 |
| 42 | B-T08 | P2 | 9 | OPEN | Agent 2 | Worker ticket "job reference" hint invites TSK/booking reference, but server looks up by UUID id only, so a reference errors and the ticket is not sent | lib/features/worker/presentation/worker_support_screen.dart:348 |
| 43 | B-T09 | P2 | 9 | OPEN | Agent 2 | Worker's own field-issue report is filed HIGH, which pauses that worker's payouts until resolved | lib/features/worker/presentation/worker_task_details_screen.dart:827 |
| 44 | B-T10 | P2 | 3 | OPEN | Agent 2 | Admin No-Show tab queries a relation that does not exist (workerProfile; the relation is assignedWorker) so it errors; its "Auto-Reassign" button only shows a snackbar | backend/src/controllers/advanced-admin.controller.ts:222 |
| 45 | B-T11 | P2 | 5 | OPEN | Agent 2 | After arrival the server still allows reschedule; tracking takes any WORKER_ARRIVED row (not the current slot or worker), so the new visit shows as already arrived | backend/src/controllers/booking.controller.ts:1445 |
| 46 | B-T12 | P2 | 5 | OPEN | Agent 2 | Reschedule conflict check derives the worker from old assignment logs (also after decline/release) and counts every job that worker was ever offered | backend/src/controllers/booking.controller.ts:1527 |
| 47 | C-T09 | P2 | 4;7 | OPEN | Agent 2 | Auto-offer and admin assign ignore the cash-in-hand limit, but Accept refuses a worker over it (CASH_HOLD_LIMIT_EXCEEDED). Relevant to a cash pilot | backend/src/controllers/worker.controller.ts:1115 |
| 48 | C-T10 | P2 | 4;7 | OPEN | Agent 1 | Open jobs are never removed from the worker list: eligible results are merged over old pending tasks and an empty result is ignored; assigned refresh keeps pending ones | lib/features/worker/data/worker_repository.dart:732 |
| 49 | C-T11 | P2 | 4 | OPEN | Agent 1 | Reject on an open (pending) job only hides it on the phone; nothing is sent and the next 25 s poll brings it back | lib/features/worker/data/worker_repository.dart:893 |
| 50 | C-T12 | P2 | 4;7 | OPEN | Agent 2 | A worker claiming an open job updates the status directly and never calls notifyBookingStatus | backend/src/controllers/worker.controller.ts:1332 |
| 51 | C-T13 | P2 | 7 | OPEN | Agent 2 | Offline availability toggle is queued and shown as done; server keeps the old value. A killed app stays isOnline=true with no heartbeat, so it keeps receiving offers | lib/features/worker/data/worker_repository.dart:465 |
| 52 | C-T14 | P2 | 7 | OPEN | Agent 1 | Job pushes name no Android notification channel and the app creates none (channel ids are constants only), so a new-job alert may not ring or pop up (device behaviour unverified) | backend/src/services/push.service.ts:31 |
| 53 | C-T15 | P2 | 4;10 | OPEN | Agent 2 | Admin "Accept Timeout" and auto-dispatch rules are saved but dispatch never reads them; the timeout is env ASSIGNMENT_TIMEOUT_MINUTES (default 5) | lib/features/admin/presentation/admin_live_dispatch_board_view.dart:229 |
| 54 | D-07 | P2 | 10 | OPEN | Agent 1 | Board and Bookings assign use the legacy route: checks only verificationStatus (not accountStatus, overlap, skill, area or online); errors are shown only as "Assignment failed" | backend/src/controllers/admin.controller.ts:509 |
| 55 | D-19 | P2 | 9 | OPEN | Agent 2 | Inbox "Escalated" chip filters status, but escalate only sets isEscalated; only page 1 is loaded | lib/features/admin/presentation/admin_support_inbox_view.dart:289 |
| 56 | D-23 | P2 | 8 | OPEN | Agent 2 | Admin review moderation reads ReviewModerationRecord (or a hardcoded sample), not the ratings customers submit | backend/src/controllers/support-safety.controller.ts:923 |
| 57 | PJ-17 | P2 | 1 | PARTIAL #63 | Agent 2 | Cart checkout keeps one idempotency key; Buy-now key is still per screen and there is no server same-customer/same-slot check | lib/features/booking/presentation/booking_summary_screen.dart:62 |
| 58 | PJ-30 | P2 | 6 | OPEN | Agent 2 | Override CANCEL has no status guard: a completed cash-confirmed booking can be cancelled and leaves reconciliation | backend/src/routes/admin.routes.ts:4567 |
| 59 | PJ-32 | P2 | 5 | OPEN | Agent 2 | Decline sheet warns of a Rs 99 penalty that decline never charges | lib/features/worker/presentation/worker_task_details_screen.dart:1792 |
| 60 | PJ-33 | P2 | 3 | OPEN | Agent 2 | No-show can be reported the minute a 2 h slot starts | backend/src/controllers/booking.controller.ts:1697 |
| 61 | PJ-34 | P2 | 3 | OPEN | Agent 1 | Full tracking sheet labels ASSIGNING_WORKER (after a no-show or decline) as "Confirmed" | lib/features/booking/presentation/booking_tracking_sheet.dart:546 |
| 62 | PJ-40 | P2 | 1;6 | OPEN | Agent 1 | Customer web fakes success: start/completion calls fail but are shown as done, and 'paid cash' is set to 'Settled in Cash' locally before the server call whose result is ignored | lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:831 |
| 63 | PJ-41 | P2 | 2 | OPEN | Founder | Cash pilot: late-cancel fee is not recorded unless late_fee_cash_enabled, yet the admin cancel dialog reports the fee applied; Terms differ from code | backend/src/services/late-fee.service.ts:25 |
| 64 | A-T07 | P3 | 8 | OPEN | Agent 1 | Full-view rating dialog reports any failure (including network) as 'Review already submitted' and closes, losing the text; the rate button also stays after rating | lib/features/booking/presentation/booking_tracking_sheet.dart:271 |
| 65 | D-34 | P3 | 9 | OPEN | Agent 1 | Inbox allows a 3-character reason and empty notes; server needs 5 and 2 characters | lib/features/admin/presentation/admin_support_inbox_view.dart:216 |
| 66 | N-06 | P3 | 2 | OPEN | Agent 1 | Online-paid cancel with an unconfirmed or failed refund returns 409/502 although the booking is cancelled | backend/src/controllers/booking.controller.ts:1962 |
| 67 | PJ-26 | P3 | 2 | OPEN | Agent 2 | Cancellation push includes the admin's internal reason text | backend/src/services/booking-state.service.ts:132 |
| 68 | PJ-31 | P3 | 6 | OPEN | Agent 2 | Payout-offset settlement is not capped at earnings; dialog pre-fills full cash in hand | lib/features/admin/presentation/admin_cash_collection_view.dart:62 |
| 69 | UX2-27 | P0 | 9 | FIXED #44 | Agent 1 | Worker ticket lost when offline | lib/features/worker/presentation/worker_support_screen.dart:357 |
| 70 | UX2-8 | P0 | 5 | FIXED #44 | Agent 1 | Reschedule modal spinner hung on weak network | lib/features/booking/presentation/reschedule_booking_modal.dart:140 |
| 71 | TGA-03 | P1 | 5 | FIXED #75 | Agent 1 | Offline/404 reschedule was reported as success (also B-16) | lib/features/booking/data/booking_repository.dart:1355 |
| 72 | PJ-12 | P2 | 1 | FIXED #63 | Agent 1 | 'Paid in Cash' now counted as settled in app and web | lib/features/booking/domain/booking_model.dart:636 |
| 73 | PJ-16 | P2 | 1 | FIXED #63 | Agent 1 | Offline start/complete refused on replay is now rolled back | lib/features/worker/services/worker_offline_sync_service.dart:305 |

## Scenario steps

### Scenario 1: cash booking, accept, complete, cash paid
| step | user sees | API | state change | notify |
|---|---|---|---|---|
|1 Customer places order (Pay on Completion)|Confirmation screen|POST /api/v1/bookings (idempotency header)|Booking CONFIRMED|Eligible workers push (FCM setup unverified); no customer push|
|2 Worker sees offer (25 s poll)|New job card|GET worker eligible/assigned jobs|none|sound in app|
|3 Worker accepts|Accepted, or busy/conflict message (PJ-04)|accept job|ASSIGNED, workerId, codes cleared|Customer: none from accept (handler writes directly)|
|4 On the way, then Arrived|Status steps; customer badge says In progress (A-T03)|PATCH job status; POST /worker/jobs/:id/arrive|WORKER_EN_ROUTE; WORKER_ARRIVED audit|Customer push on en route; none on arrival|
|5 Start with customer's OTP|OTP dialog (A-10)|job status WORK_IN_PROGRESS + startJobOtp|WORK_IN_PROGRESS|Customer push; payment card appears early (A-T04)|
|6 Complete with photo + PIN|Completion sheet (A-T02)|upload job-proof; job status COMPLETED + completionPin|COMPLETED, earning ledger, cash row PENDING_CONFIRMATION|Customer push 'rate your experience'|
|7 Worker taps Cash received|Amount dialog, then recorded|GET job details; POST /worker/jobs/:id/collect-cash|cash CONFIRMED, cashInHand updated|none; open customer screen not refreshed (A-T01)|
|8 Customer taps I paid in cash (optional)|'Waiting for professional'|POST /cash-collections/request|nothing recorded (PJ-11)|none|
|9 Admin|Cash Collection balances correct; Money Hub 0 (PJ-13)|admin cash-collection summary/workers|settle creates CashSettlement|none|

### Scenario 2A: customer cancels before the worker arrives

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Bookings list, Cancel, dialog with cost notice | none | none | none |
| 2 | Confirm, optional reason | POST /api/v1/bookings/:id/cancel | ASSIGNED / EN_ROUTE / earlier -> CANCELLED; coupon reversed; EN_ROUTE fee 99 kept from online refund; cash fee recorded only if late_fee_cash_enabled | customer push only |
| 3 | "Cancelled" | GET bookings | local status synced | none |
| 4 | Worker (app in front and online): "job no longer yours" within about 25 s | GET /worker/jobs/assigned, history | none | poll only, no push |
| 5 | Admin: booking shows CANCELLED | admin list | audit transition | none |

### Scenario 2B: customer cancels after the worker arrived

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Worker taps Arrived | POST /worker/jobs/:id/arrive | audit WORKER_ARRIVED only; status unchanged | none |
| 2 | Customer sees "arrived", Cancel still offered | tracking + booking GET | none | none |
| 3 | Cancel succeeds | POST /bookings/:id/cancel | CANCELLED; cash pilot: worker gets nothing | customer push; worker poll only |

### Scenario 3: worker accepted and never arrives

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Slot passes; no timeout or alert for an accepted job | none (scheduler reclaims unaccepted offers only) | none | none |
| 2 | Customer: tracking, map card, Full view, "Report no-show" | POST /bookings/:id/worker-no-show | audit CUSTOMER_REPORTED_WORKER_NO_SHOW | none |
| 3a | Another worker found | same | workerId replaced, status ASSIGNED (unaccepted offer) | customer push, new worker push; old worker poll only |
| 3b | Nobody found | same | ASSIGNING_WORKER, workerId null; scheduler retries each minute | customer push "Finding your professional" |
| 4 | Founder: dispatch board "Late / No-Show Alerts" (ASSIGNED and unassigned only, when the board is open) | GET dispatch board, assign | ASSIGNED | customer + new worker push |
| 5 | Founder: Intelligent Dispatch, No-Show tab | GET /admin/dispatch/no-show-candidates | none | none |

### 4. Worker rejects or ignores the offer

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Customer books cash: "Searching for Professional" | POST /api/v1/bookings | CONFIRMED (no auto-offer at booking) | one NEW_TASK push to free matching workers (max 20), only if FCM set |
| 2 | Worker (app open, online) sees open job within 25 s | GET /worker/jobs/eligible | none | poller sound + snackbar |
| 3a | Worker taps Reject on open job: card goes, returns on next poll | none | none | none |
| 3b | Worker accepts open job: job accepted | POST /worker/jobs/:id/accept | ASSIGNED + WORKER_ACCEPTED_JOB | no customer push; customer sees it by 10 s poll |
| 3c | Nobody takes it: customer keeps "Searching" | none | stays CONFIRMED; scheduler ignores it | none to admin |
| 4 | Assigned worker declines | POST /worker/jobs/:id/decline | ASSIGNING_WORKER, workerId null | customer "Finding your professional"; admin none |
| 5 | After about 5 min next untried online worker gets it | scheduler (60 s) | ASSIGNED + WORKER_REASSIGNED | customer "Professional Assigned"; worker JOB_ASSIGNED push / poll |
| 6 | New worker ignores for 5 min: job leaves their list | scheduler | next worker, or ASSIGNING_WORKER + DISPATCH_OFFER_RELEASED | poller "job removed"; customer push |
| 7 | All tried: customer "Searching" indefinitely; admin finds it on Dispatch Board (manual refresh) | GET /admin/dispatch/board | stays ASSIGNING_WORKER | none to admin |

### Scenario 5: reschedule

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Customer (app list / web modal): date + slot, not once en route | POST /bookings/availability-check, available-slots (web) | none | none |
| 2 | Confirm | POST /bookings/:id/reschedule | scheduledStart/End updated; same worker and status; audit | none to anyone |
| 3 | Worker (front and online): "job has a new time" | poll | none | poll only |
| 4 | Worker who cannot attend: Decline (ASSIGNED only) | POST /worker/jobs/:id/decline | ASSIGNING_WORKER, workerId null | customer push |
| 5 | Admin: Bookings Center, "Reschedule (+2h)" | POST /admin/bookings-center/:id/reschedule | start = now + 2 h | none |

### Scenario 6: cash dispute
| step | user sees | API | state change | notify |
|---|---|---|---|---|
|1a Worker says collected, customer disagrees|Customer: settled card; Report issue in bookings list or support|POST /bookings/:id/dispute|WorkerSupportTicket OPEN, HIGH; payouts paused (B-02)|none to admin or worker|
|1b Customer says paid, worker silent|Customer: waiting; worker: Confirm cash button on completed job|POST /cash-collections/request|no audit (PJ-11)|none|
|2 Admin opens Disputes|Subject and category only (A-T05)|GET /admin/disputes|none|none|
|3 Admin resolves|Status badge changes; note button fails silently (D-22)|PATCH /admin/disputes/:id/status|ticket RESOLVED, payout hold lifted; cash record unchanged (PJ-10)|none to customer or worker|
|4 Customer checks|Status visible in Report issue sheet|GET /bookings/:id/disputes|none|none|

### 7. Worker gets a booking while offline / backgrounded / killed

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Worker login registers push token | POST /worker/notifications/fcm-token | device_fcm_tokens upsert | none |
| 2 | Availability "offline": no open jobs, no polling | PATCH /worker/availability | isOnline=false; never auto-offered | admin can still assign by hand (push only) |
| 3 | No network while toggling: app shows the new state | queued UPDATE_AVAILABILITY | server unchanged until queue runs | pending-sync banner (unverified on screen) |
| 4 | Backgrounded / killed: nothing unless FCM delivers | none (poller stopped) | offer times out after 5 min | system notification if FCM set |
| 5 | Tap notification: opens job details | GET /worker/jobs/:id | none | none |
| 6 | Reopen: lists reload (assigned, active, eligible, history) | GET /worker/jobs/* | none | no sound for jobs that arrived while closed |
| 7 | Auto-offered / admin job shows Accept button on top | POST /worker/jobs/:id/accept | WORKER_ACCEPTED_JOB | none |

### Scenario 8: customer rates the worker
| step | user sees | API | state change | notify |
|---|---|---|---|---|
|1 Prompt|Completion push; Rate button in bookings list and full view|none|none|push to customer|
|2 Submit (list dialog or full view)|Thank you; duplicate refused (full view: A-T07)|POST /bookings/:id/review|WorkerRating APPROVED, ratingAvg recalculated|none to worker|
|3 Worker opens reviews|Average right; each review 0 stars, no text (B-08)|GET /worker/ratings, /summary|none|none|
|4 Admin|Moderation shows unrelated records (D-23)|GET /admin/support-safety/reviews|none|none|

### Scenario 9: support ticket

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Customer app: Support, topic, pick booking, Report Issue | POST /bookings/:id/disputes | WorkerSupportTicket (HIGH) + message | none |
| 2 | Customer "My tickets" (CustomerSupportTicket only: web and office-logged) | GET /customer/support/tickets | none | none |
| 3 | Founder: app complaints under Disputes and Incidents; web tickets under Support Inbox | GET /admin/disputes; /admin/support-safety/tickets | none | none |
| 4 | Founder notes / resolves | PATCH /admin/disputes/:id/status; POST support-safety/.../resolve | status; agentNotes (inbox only) | none |
| 5 | Customer reopens Report Issue to see thread and status | GET /bookings/:id/disputes | none | none |
| 6 | Worker: Profile, Support, create / reply | POST /worker/support/tickets, /:id/messages | WorkerSupportTicket | none |
| 7 | Worker sees status changes; no staff reply path in admin UI | GET /worker/support/tickets | none | none |

### 10. Founder assigns or reassigns manually

| step | user sees | API | state change | notify |
|---|---|---|---|---|
| 1 | Dispatch Board (Unassigned / Assigned / Issues), or Bookings list (Assign only on CONFIRMED) | GET /admin/dispatch/board, GET /admin/bookings | none | none |
| 2 | Picks worker (+ reason on board) | POST /admin/bookings/:id/assign | ASSIGNED, workerId, ADMIN_WORKER_ASSIGNED | new worker push; customer "Professional Assigned"; old worker no push |
| 3 | Bookings Center "Confirm Reassign" | POST /admin/bookings-center/:id/reassign | raw ASSIGNED, BOOKING_WORKER_REASSIGNED | none sent |
| 4 | Bookings list "Unassign" | POST /admin/bookings/:id/unassign | refused (409), nothing changes | none |
| 5 | Assigned worker sees job by poll (online, app open) or push | GET /worker/jobs/assigned | none | poller "new job" / "job removed" |
| 6 | Customer tracking shows worker | 10 s poll | none | none |
