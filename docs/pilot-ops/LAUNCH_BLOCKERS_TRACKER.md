# Launch blockers tracker (v3)

| | |
|---|---|
| Date | 2026-12-24 |
| Checked against | `origin/main` @ `6de36a4` (PR #73 merged) |
| Full data | `LAUNCH_BLOCKERS_TRACKER.csv` |
| Fix prompts | `FIX_PROMPTS.md` |

## Verdict

**NO-GO to invite real users.** The 10 gates below are open. Customer web is not offered in the pilot, so web-only items are DEFERRED; the **admin web is used**, so A-01 is not.

## 1. Pilot gates, in order

| # | ID | Sev | What | Owner | Change | Files | Fix PR |
|---|---|---|---|---|---|---|---|
| 1 | LA-02 | P0 | Admin cannot sign in on a production database | Agent 2 | Server | backend/scripts/assign-super-admin.ts; backend/scripts/set-admin-password.ts | S3 |
| 2 | A-01 | P0 | Admin web cannot call the API (CORS) | Agent 2 | Server | backend/src/app.ts | S3 |
| 3 | B-01 | P0 | Worker sees no appointment time | Agent 1 | App | lib/features/worker/domain/worker_task_model.dart | F3 |
| 4 | M-03 | P0 | "Verify with Gateway" marks unpaid orders paid | Agent 2 | Server | backend/src/controllers/money-hub.controller.ts | S2 |
| 5 | M-02 | P1 | Over-limit refunds cannot be approved (S1 bundle) | Agent 2 | Server | backend/src/routes/admin.routes.ts | S1 |
| 6 | M-10 | P1 | Customer is told a refund is processed before approval or after rejection | Agent 2 | Server | backend/src/services/customer-booking-view.service.ts | S2 |
| 7 | TGA-03 | P1 | Failed reschedule shown as done | Agent 1 | App | lib/features/booking/data/booking_repository.dart | F3 |
| 8 | N-06 | P1 | Cancel that succeeded is shown as failed | Agent 1 | App | lib/features/booking/presentation/bookings_list_view.dart; lib/features/customer_web/presentation/views/customer_web_booking_details_modal.dart; lib/core/network/user_message.dart | F1 |
| 9 | D-16 | P1 | Fake SOS and fraud records appear when tables are empty | Agent 2 | Server | backend/src/controllers/support-safety.controller.ts | S5 |
| 10 | D-12 | P1 | KYC can be approved without seeing the document | Agent 2 | Server | backend/src/controllers/admin.controller.ts | S5 |

Founder actions, also before the first invite:

| ID | Action |
|---|---|
| PJ-01 | Set up FCM; test a job alert on two phones |
| PJ-24 | Fill and publish the legal documents |
| PJ-14 | Check low-price job margins |
| SR-11 | Decide payout-change controls, or approve payout changes by hand |
| SOS-01/03 | Tell workers and customers: the app calls nobody, dial 112 |

P0 rows marked partial and not gates: PJ-01, SOS-01, UX1-12, UX1-7, UX2-7. The UX ones were not re-traced for v3: re-check them on the phone test.

## 2. Already fixed since v2

| PR | Closed | Still open from it |
|---|---|---|
| #49 | SR-01, 02, 04, 06, PR49-R1, PR49-R2 (server); audit M-01 (approval now sends real money); double capture in Mark Paid | SR-03, 05, 07 partial; app side M-02, N-01..N-09 |
| #63 | Release-readiness rows marked "partly #63" or fixed in the CSV | "Pay online" stays hidden after "paid in cash" until the worker confirms; worker consent keys on logout not re-proven fixed |
| #67 | SOS-02; apps send no SOS | SOS-01 server stub |
| #71 | Retried checkout no longer shows a cancelled booking as booked; PAYMENT_FAILED keeps the booking | none in this tracker |
| #72 | Honest copy; dead SOS code removed; unique checkout keys; no-show message | none in this tracker |

PR #64 (scripts) is merged: see `PR64_FINAL_REVIEW.md` (MERGE-OK, R1-R5).

## 3. Burn-down (duplicates excluded)

| Severity | open | partial | unverified | deferred | fixed | won't fix | total |
|---|---|---|---|---|---|---|---|
| P0 | 12 | 5 | 0 | 3 | 18 | 0 | 38 |
| P1 | 214 | 29 | 0 | 3 | 15 | 0 | 261 |
| P2 | 222 | 13 | 2 | 7 | 23 | 0 | 267 |
| P3 | 24 | 3 | 1 | 0 | 6 | 5 | 39 |

`fixed`/`partial` for branch rows come from the branch review of the merged PR, not a new trace. Rows with `rechecked = no (v2 status)` were **not** re-traced for v3.

## 4. Enum and field mismatches: which side changes

| Finding | Mismatch | Change |
|---|---|---|
| B-01 | Worker app reads `timeSlot`; server sends `scheduledStartTime/End` | App only |
| M-02 | `PENDING_APPROVAL` vs `PENDING` | Server |
| M-05 | `amountPaise` vs `amountRupees`, missing `actionType` | Server |
| M-10 | `PENDING_APPROVAL`/`REJECTED` refund shown as processed | Server |
| A-04 | `PAN_CARD` vs `PAN` | App |
| B-03 | checklist `id` vs `itemKey` | App |
| B-06 | worker ticket categories | App |
| B-07 | certificate fields | App |
| B-08 | `rating/comment` vs `score/reviewText` | App |
| B-12 | `resolutionNotes` vs `agentNotes` | App |
| B-15 | `DISPUTED` not mapped | App |
| M-07/08/13, D-01..04 | double unwrap / Map expected, List sent | App |
| M-14 | `newTotalPaise` vs `adjustedTotalPaise` | App |
| M-19 | `PENDING` PaymentStatus; `bookingCode` | App (b) and Server (a) |
| M-23 | `REQUESTED` payout ignored | App |
| M-25, M-26 | coupon and payment field names | App |
| M-27 | `PROCESSED` vs `PAID` | App |
| D-08 | `IN_PROGRESS` vs `WORK_IN_PROGRESS` | App (a) and Server (b) |
| D-09 | `paymentMethod` not on Payment | Server |
| D-11 | dispute columns | Server |
| D-13 | `VERIFIED` vs `APPROVED` KYC | App |
| D-14, D-15 | SOS statuses and fields | App |
| D-19 | `ESCALATED` status vs `isEscalated` | App |
| D-20 | `assignedToId` vs `assignedTo` | Server |
| D-21 | canned reply `body` vs `content` | App |
| D-26 | `sourceId` vs `primaryId` | App |
| D-34 | support field names | App |
| A-08 | session fields not sent | Server |
| A-09 | preferences not stored | Server |
| D-12 | `documentUrl` not sent | Server |
| D-24 | edit fields dropped | Server |

## 5. Deferred (web only)

UX1-11, UX2-9, UX1-1, UX2-12, PJ-40, UX1-42, UX2-3, A-02, B-05, A-11, A-12, A-15, B-11

## 6. Duplicates folded

| Audit row | Same as |
|---|---|
| B-16 | TGA-03 |
| B-09 | PJ-03 |
| B-14 | PJ-22 |
| M-04 | PJ-09 |

## 7. Rules

One owner per row (founder actions PJ-14, PJ-24, SR-11 stay with the founder). Agent 1: `lib/`, `test/`. Agent 2: `backend/`. Agent 3: `deploy/`, `scripts/`. Within one owner, fix PRs run in order, one writer per file. Every money PR needs tests and one QA review. No migration or deploy without approval.
