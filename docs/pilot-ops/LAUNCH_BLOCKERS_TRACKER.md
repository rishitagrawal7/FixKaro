# Launch blockers tracker (v4)

| | |
|---|---|
| Date | 2026-12-24 |
| Checked against | `origin/main` @ `ae398c6` (#76). Unmerged branches are not counted as fixed |
| Full data | `LAUNCH_BLOCKERS_TRACKER.csv` (new columns: scenario, decision, reason, workaround, queue) |
| New prompts | `FIX_PROMPTS.md` section "v4" |

## Verdict

**NO-GO to invite real users** until the FIX rows below are merged and the founder workarounds are in use.

Open or partial: **333** (P0 12, P1 139, P2 154, P3 28). Open P0/P1: **151** = fix 18, workaround 94, accept 39.

**Correction:** v3 had 624 rows with many exact repeats (390 unique), and two audits used the same `D-` ids. v4 removes the repeats and renames the deploy-review ones to `DR-D-..`. Do not quote v3 counts.

**Not seen:** branches `flutter-contracts-2` and `flutter-pilot-polish` are not in this repo or on origin, so their queues are assumed to be Agent 1 prompts F1-F5. Each new prompt says to skip anything already queued.

## 1. FIX BEFORE PILOT

| # | ID | Owner | file:line | What | Test | Where it is queued |
|---|---|---|---|---|---|---|
| 1 | LA-02, A-01 | Agent 2 | backend/scripts/assign-super-admin.ts:41; backend/src/app.ts:216 | Admin can sign in; admin web can call the API | OPTIONS preflight with x-device-id, x-device-label, x-step-up-proof returns them; empty test DB: create admin, set password, login 200 | branch `backend-admin-s0`: review and merge |
| 2 | M-03 | Agent 2 | backend/src/controllers/money-hub.controller.ts (verify handler) | Never mark paid without the gateway answer | gateway says not paid: 409, payment unchanged | branch `backend-contracts-1` (wip, untested) |
| 3 | B-01 | Agent 1 | lib/features/worker/domain/worker_task_model.dart:194 | Worker sees appointment time | model from real server JSON (scheduledStartTime, no timeSlot) shows local time | FIX_PROMPTS F3 |
| 4 | PJ-02 | Agent 2 | backend/src/controllers/booking.controller.ts:1787 | No free cancel at the door | arrive, then customer cancel: 400 CANCELLATION_NOT_ALLOWED; admin can still cancel | NEW V1 |
| 5 | PJ-11 | Agent 2 | backend/src/controllers/cash-collection.controller.ts:466 | Customer cash claim is recorded | complete job, customer "I paid": one CUSTOMER_CASH_HANDOVER_REQUESTED audit; second call adds none | NEW V1 |
| 6 | C-T04 | Agent 2 | backend/src/controllers/admin.controller.ts:623; backend/src/services/booking-state.service.ts:13 | Unassign works | unassign an ASSIGNED booking: 200, ASSIGNING_WORKER, workerId null, old worker pushed; WORK_IN_PROGRESS: 409 | NEW V2 |
| 7 | C-T01, C-T02, C-T03 | Agent 2 | backend/src/controllers/bookings-command-center.controller.ts:608,663,689; backend/src/services/worker-dispatch.service.ts:350 | Reassign is safe and notifies | auto-offer, founder reassigns, run timeout job: founder choice stays; old, new worker and customer pushed; CREATED and WORK_IN_PROGRESS refused | NEW V2 |
| 8 | C-T07, C-T08 | Agent 2 | backend/src/jobs/scheduler.ts:110; backend/src/services/worker-dispatch.service.ts:221,440 | Unclaimed booking is offered and raised | fake clock: CONFIRMED cash booking older than 5 min gets an offer; no candidate after 15 min appears once in admin alerts | NEW V3 |
| 9 | PJ-04 | Agent 2 | backend/src/controllers/worker.controller.ts:1229,1254; backend/src/services/worker-dispatch.service.ts:139 | A future job does not block a non-overlapping one | worker with a job tomorrow accepts one today: 200; overlapping slot: 409 | NEW V3 |
| 10 | C-T05, C-T06 | Agent 1 | lib/features/admin/presentation/admin_bookings_view.dart:1115; admin_live_dispatch_board_view.dart:81 | Founder can always assign | widget test: ASSIGNING_WORKER row has Assign; worker with a job on another day is in the board list | NEW G1 |
| 11 | B-T01 | Agent 1 | lib/features/admin/presentation/admin_support_inbox_view.dart:475; admin_disputes_incidents_view.dart:435 | Founder reads the complaint text | widget test with real server JSON: description and messages visible | NEW G1 |
| 12 | B-02 | Agent 2 | backend/src/controllers/booking.controller.ts:2407,2559 | Customer and worker do not see each other's complaint | worker report exists: customer GET omits it and can still file | FIX_PROMPTS S5 |
| 13 | D-16 | Agent 2 | backend/src/controllers/support-safety.controller.ts | No invented SOS or fraud rows | empty tables return empty lists, nothing seeded | FIX_PROMPTS S5 |

## 2. WORKAROUND (steps: `PILOT_KNOWN_ISSUES_WORKAROUNDS.md`)

| IDs | Reason | Steps |
|---|---|---|
| PJ-01 | FCM setup and a per-phone test is a founder action; 25 s poll covers the open app | W-01 |
| SOS-01, SOS-03 | Server sender is a stub; apps no longer call it. Use 112 and phone | W-24 |
| UX1-7, UX1-20, UX1-26, UX1-6, UX2-33 | Ops phones when a screen is blank or offline; no false success is assumed | W-30 |
| UX2-7, UX1-43, A-03, A-04, A-06, B-03, B-07 | Onboard workers and addresses with ops present; ops checks the result | W-28 |
| PJ-03 | Push helps but a phone call covers 5-10 workers (server push is queued in S5) | W-08 |
| PJ-05, PJ-15, B-T04 | Founder can watch 5-10 jobs and call | W-09 |
| PJ-06 | Founder handles by phone or admin search | W-11 |
| PJ-09, PJ-10, PJ-13, A-T06 | Founder keeps the cash sheet; no undo button yet | W-03 |
| PJ-17 | Ops checks each new booking for a duplicate | W-13 |
| PJ-18 | Customer calls support; support phones the new address | W-14 |
| PJ-19, PJ-20 | Ask for the booking reference; open the booking detail | W-15 |
| PJ-22 | Workers use the Jobs tab and phone, not the notification screen | W-16 |
| PJ-23, PV-04, PV-08, PV-09 | Founder or ops does it on paper at onboarding | W-28 |
| PJ-24, SR-05, SR-11 | Founder action before day 1 | W-28 |
| PR-2, PR49-F3, SR-03, SR-07, TGA-01, M-05, M-06, M-09, M-10, M-12, M-13, M-14, M-15, M-20, M-21, N-02, N-03, N-04, N-05, M-16a, M-16b, M-18a, M-18b, M-19a, M-19b, D-25a, D-25b, N-11 | Cash pilot: do not use these money screens or approvals; record in the sheet | W-22 |
| PV-02, PV-06, PV-07, SR-26 | Deletion requests are rare; founder handles each one with engineering | W-27 |
| A-07, D-01, D-02, D-18, D-24, D-30, D-31, D-32, D-08a, D-08b | Do not edit catalog, flags, app-control or dispatch settings; use kill_switch.ps1 | W-25 |
| A-10 | Ask the customer to read the PIN screen aloud; ops checks the OTP or PIN by phone | W-29 |
| N-06 | Ops checks in Admin whether the booking is cancelled before the customer retries | W-31 |
| D-12 | Founder checks ID and documents in person before approving | W-23 |
| D-14, D-15, D-17, D-23a, D-23b | Do not use these admin tabs; use phone and sheet | W-24 |
| D-19 | Open all complaints and search by hand; do not rely on the Escalated chip | W-21 |
| D-22, B-T02, B-T03 | Notes and replies are not delivered; reply by phone and write it in the sheet | W-21 |
| R5 | After go_nogo, sign in once on admin web by hand | W-32 |
| A-T02 | Test one photo upload per worker phone before day 1 | W-26 |
| B-T05 | Do not use admin Reschedule; customer reschedules in the app | W-20 |
| A-T01 | Ask the customer to reopen the screen | W-29 |

## 3. ACCEPT FOR NOW

| IDs | Reason |
|---|---|
| UX1-11, UX2-9, UX1-1, UX2-12, A-02, B-05 | Web only; customer web is not in the pilot |
| UX1-12, UX1-16, UX1-21, UX1-24, UX1-25, UX1-27, UX1-29, UX1-30, UX1-31, UX1-32, UX1-33, UX1-36, UX1-37, UX1-38, UX2-1, UX2-11, UX2-13, UX2-14, UX2-17, UX2-19, UX2-20, UX2-21, UX2-32, UX2-34, UX2-36, UX2-37 | Language, layout or error-handling polish from the UX audit; accepted for 10-20 invited users without a per-item recheck |
| PJ-14 | Price loss is small at pilot volume; founder decision P9-P11 |
| PR-3 | Admin cash figures do not decide anything; no GST change mid-pilot without the CA |
| TGA-02 | SMS outage is noticed by phone complaints at this size |
| A-05 | No force update planned in a one-build pilot |
| A-09 | Preference toggles do not affect a booking |
| B-04 | Button cannot succeed but the job completes with the customer PIN; no money effect |
| B-08 | Reviews display only; no booking or money effect |

## 4. Rules

One owner per row. Agent 1: `lib/`, `test/`. Agent 2: `backend/`. Agent 3: `deploy/`, `scripts/`. One writer per file. Every booking or money PR needs tests and one QA review. No migration or deploy without approval.

"Fixed by #75/#63" means read in the diff or code, not run.
