# Fix prompts, ready to paste (money first)

Date: 2026-12-24, against `origin/main` @ `6de36a4`. Details per ID: `API_CONTRACT_AUDIT.md`, `LAUNCH_BLOCKERS_TRACKER.csv`, `PR64_FINAL_REVIEW.md`.

Order: **Agent 2** S0, S1, S2, S3, S4, S5, S6. **Agent 1** B-01 alone first, then F1, F2, F3, F4, F5. **Agent 3** T1.

**DEFERRED (web only, do not fix for the pilot):** UX1-11, UX2-9, UX1-1, UX2-12, PJ-40, UX1-42, UX2-3, A-02, B-05, A-11, A-12, A-15, B-11.

## Agent 2

### S0 (FIRST): admin can sign in (LA-02) and admin web can reach the API (A-01)

```text
Branch fix-s0 from latest origin/main. You are Agent 2 (backend only; no Flutter or Caddy change is needed). Launch blocker, do before S1.

1) A-01 (P0). Admin web (https://staging-admin.<domain>) calls https://staging-api.<domain> cross-origin. The app sends x-device-id and x-device-label on every request (lib/core/network/api_client.dart:66-68) and x-step-up-proof after step-up; backend/src/app.ts:216-226 allowedHeaders lacks all three, so the browser preflight fails before sign-in. CORS_ORIGINS already lists the admin origin (deploy/staging/bootstrap_server.sh:241): do not change env or add "*".
   Fix: add 'x-device-id', 'x-device-label', 'x-step-up-proof' to allowedHeaders.
   Test: app.inject OPTIONS /api/v1/admin/auth/login with an allowed Origin, access-control-request-method POST and access-control-request-headers "content-type,x-request-id,x-device-id,x-device-label,x-step-up-proof"; expect 204 and every requested header in access-control-allow-headers. Also a disallowed Origin gets no access-control-allow-origin.

2) LA-02 (P0). On an empty production database no first admin can be created: assign-super-admin.ts needs an existing user and never sets User.role; set-admin-password.ts lists only ADMIN/STAFF; login accepts only ADMIN/STAFF (admin.controller.ts:5757); seed_gwalior_pilot.ts refuses NODE_ENV=production (keep that guard).
   Fix: backend/scripts/assign-super-admin.ts, given a phone: create the user if missing; set role ADMIN and isActive; keep the AdminUser + SUPER_ADMIN linking; refuse a phone that is a WORKER account or a CUSTOMER with bookings (that number could no longer use the customer app). Print no secrets. Keep set-admin-password.ts as is. Update docs/STAGING_RUNBOOK.md step 10: no OTP sign-in needed first; use a number that is not your customer/worker number.
   Test (local test DB only; confirm DATABASE_URL is local without printing it): empty DB, run the assign logic, set a password, POST /api/v1/admin/auth/login returns 200 with permissions ["*"]; then /api/v1/admin/governance/totp/setup and /verify succeed and the next login without a code returns 403 TOTP_REQUIRED.

Files: backend/src/app.ts, backend/scripts/assign-super-admin.ts, backend/tests/admin_password_auth.test.ts (plus one CORS test), docs/STAGING_RUNBOOK.md.
Minimal diff, existing patterns. No schema change or migration. No deploy. No merge. Auth change: needs relevant tests and one QA review. Report changed files, checks run, risks.
```

### S1: Approvals: one backend PR (M-05, N-01..N-03, M-02, with M-09 and N-11)

```text
Branch fix-s1 from latest origin/main. You are Agent 2. Money. ONE PR: M-02 makes the Approve button appear, so every item must be in it (M-09 and N-11 are reachable through the same button). Update the tests added by PR #49 that expect 200 for APPROVED_PENDING.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-02 (P1) Approval inbox filters `PENDING`, server sends `PENDING_APPROVAL` (also D-05). Fix: GET approvals returns PENDING_APPROVAL as PENDING (server change; the app stays as is).
- M-05 (P1) Approvals list shows ₹0 and a wrong action. Fix: GET approvals returns amountRupees = amountPaise/100 and actionType derived from entityType.
- N-01 (P2) New approval status APPROVED_PENDING is shown as success. Fix: When the result is APPROVED_PENDING (first call and replay) answer 409 APPROVED_NOT_EXECUTED with the advice text, so the app cannot show success.
- N-02 (P1) Over-limit refund without a payment ID can never be executed. Fix: At request creation resolve and store the captured paymentId; refuse a refund type that has none.
- N-03 (P1) Over-limit customer credit is posted to the worker instead. Fix: Branch on payload.type: a customer credit goes to the customer wallet as the direct path does; do not swallow ledger errors.
- M-09 (P1) Approved price changes are never applied. Fix: Execute SERVICE_PRICE_CHANGE and SERVICE_BULK_PRICE_CHANGE; unknown types must not end APPROVED.
- N-11 (P1) Approving a price adjustment reports executed although the write was skipped or failed. Fix: Set executed only when the update happened; else APPROVED_PENDING with a reason.

Files: backend/src/routes/admin.routes.ts, backend/src/controllers/admin.controller.ts (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S2: Payment truth

```text
Branch fix-s2 from latest origin/main. You are Agent 2. Money. M-03 first (P0).

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-03 (P0) "Verify with Gateway" marks any payment CAPTURED without asking the gateway. Fix: Query the gateway; change status only on its answer.
- M-04 (P1) Bookings Center "Mark Paid" leaves the booking unconfirmed and does not check the amount due. Fix: Check the amount against the amount due and move the booking status in the same transaction.
- M-10 (P1) Customer told a refund is processed before approval, or after rejection. Fix: Ignore `REJECTED`; map `PENDING_APPROVAL` to `PENDING`.
- M-15 (P1) Worker compensation on cancel is discarded. Fix: Post a WORKER_EARNING credit, or remove the field.
- N-07 (P2) Refund approve with no clear gateway answer shows nothing. Fix: Answer 409 REFUND_PENDING_RECONCILE like Retry.

Files: backend/src/controllers/money-hub.controller.ts, backend/src/controllers/bookings-command-center.controller.ts, backend/src/services/customer-booking-view.service.ts (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S3: Retry-After header for admin web

```text
Branch fix-s3 from latest origin/main. You are Agent 2. Small; rebase on S0 (same file).

Fix, in this order (re-read file:line first; skip and report any already fixed):
- X-01 (P2) CORS does not expose Retry-After to web clients. Fix: Add Retry-After to exposedHeaders.

Files: backend/src/app.ts (plus its test).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S4: Money Hub server side

```text
Branch fix-s4 from latest origin/main. You are Agent 2. Money.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-16a (P1) Server accepts an invented worker id for bonus/penalty and writes tables the balance never reads. Fix: Reject an unknown workerId; post to financialLedger.
- M-18a (P1) Reconciliation endpoint returns a bare list and sample rows. Fix: Return {items,summary}; delete sample rows.
- M-19a (P1) Money Hub search uses a field that does not exist (bookingCode). Fix: Search bookingReference.
- M-20 (P1) Commission rules have no effect. Fix: Read rules in earnings, or hide the tab.
- M-21 (P1) Money Hub limits are not the enforced ones. Fix: One source for these limits.
- M-24 (P2) Second wallet-adjust route has no approval limit. Fix: Same limit; atomic `increment`.
- M-29 (P2) Coupon validate cannot check per-user limits. Fix: Optional auth on validate.
- M-32 (P2) Founder may be refused on settings. Fix: Also accept `isSuperAdmin`.
- D-25b (P1) Generic service PATCH accepts a price, bypassing approval and pricing permission. Fix: Reject basePricePaise there.

Files: backend/src/controllers/money-hub.controller.ts, backend/src/controllers/admin.controller.ts, backend/src/controllers/customers-360.controller.ts, backend/src/routes/coupon.routes.ts (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S5: Safety, KYC and worker-facing server gaps

```text
Branch fix-s5 from latest origin/main. You are Agent 2. D-16 and D-12 before the first KYC approval.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- D-16 (P1) Server injects fake SOS, fraud, chat and review records when empty. Fix: Delete the sample seeding.
- D-12 (P1) KYC queue omits documentUrl. Fix: Return an access-controlled (signed) document URL.
- D-32 (P1) EMERGENCY flag update requires role === 'ADMIN', excluding effective SUPER_ADMIN. Fix: Allow SUPER_ADMIN / isSuperAdmin.
- A-07 (P1) Platform maintenance is not the maintenance flag the apps read. Fix: Merge the operational gate and its message into GET /api/v1/app-config/:app.
- B-02 (P1) Booking disputes share the worker support-ticket table with no origin filter either way. Fix: Separate by origin: customer GET returns only customer-raised tickets; worker list excludes them (or redacts); duplicate check counts only customer disputes.
- B-09 (P1) No push to worker on customer/admin cancel or reschedule, though app handles JOB_CANCELLED. Fix: Send JOB_CANCELLED / JOB_RESCHEDULED with bookingId.
- B-14 (P2) Worker notification list built only from the worker's own audit actions. Fix: Query events for the worker's bookings and return newState.status.

Files: backend/src/controllers/support-safety.controller.ts, backend/src/controllers/admin.controller.ts, backend/src/controllers/app-control-plane.controller.ts, backend/src/controllers/booking.controller.ts, backend/src/controllers/worker.controller.ts (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S6: Remaining admin server fixes

```text
Branch fix-s6 from latest origin/main. You are Agent 2. A-09 and A-14 need a schema change: stop and ask before any migration.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-11 (P2) Admin wallet adjust always fails. Fix: Use real columns, `{code,message}` errors and `oldState/newState` in the audit row.
- D-06 (P2) Maker-checker lost after restart: requesterId kept only in memory, not in conditionJson. Fix: Persist requesterId; reject when unknown.
- D-08b (P1) SLA treats WORK_IN_PROGRESS as breached. Fix: Check WORK_IN_PROGRESS in calculateSla.
- D-09 (P2) Payment mode filter queries nonexistent Payment.paymentMethod. Fix: Filter on a real column or remove the filter.
- D-11 (P2) Escalate-to-dispute writes columns SupportDispute lacks, omits required disputeNumber/reason. Fix: Create with {disputeNumber, bookingId, reason}.
- D-18 (P1) SLA Escalations tab is stub data: queries invalid status ESCALATED (caught to 0), hardcodes 47 min, resolve is a no-op. Fix: Compute from real tickets or hide tab.
- D-20 (P2) Bulk assign writes `assignedToId`; model column is `assignedTo`. Fix: `data: { assignedTo: assignedToId }`.
- D-22 (P1) Staff note on a dispute goes to a seed-only handler and fails silently. Fix: Note against workerSupportTicket; Agent 1 drop UNDER_REVIEW.
- D-23a (P1) Reviews queue is a hardcoded record and the PATCH route is missing. Fix: Serve real reviews; add PATCH /admin/reviews/moderation/:id.
- D-24 (P1) Catalog edit drops imageUrl/subcategory/eligibility/commission silently (create likewise). Fix: Persist or reject unsupported fields.
- D-27 (P2) Fraud Flags tab calls /customers-360/:id/fraud-flags (missing). Fix: Add the :id route.
- D-30 (P1) Worker App Controls / Auto-Dispatch Rules are stored in process memory and read by nothing. Fix: Persist and consume, or remove the dialogs.
- D-31 (P1) Customer notify / worker nudge only insert a log row with status DELIVERED. Fix: Send via notification service.
- D-33 (P2) Task Workflow tab (shown inside Tasks hub) is backed by an in-memory array. Fix: Persist or hide tab.
- A-08 (P2) Worker session list: no device fields, no current marker. Fix: Return deviceLabel, lastUsedAt, current (as the customer handler does) and exclude/mark current; Agent 1 reads them.
- A-09 (P1) Profile preferences are accepted but never stored. Fix: Persist and return the four fields (schema change needs approval) or hide the toggles.
- A-14 (P2) Address custom label, contactNumber, locality are not stored. Fix: Store them (needs migration approval) or remove the inputs.

Files: backend/src/controllers/advanced-admin.controller.ts, backend/prisma/schema.prisma, backend/src/routes/admin.routes.ts, backend/src/controllers/bookings-command-center.controller.ts, backend/src/controllers/support-safety.controller.ts, backend/src/controllers/admin.controller.ts, backend/src/controllers/customers-360.controller.ts, backend/src/controllers/workers-360.controller.ts, backend/src/controllers/worker.controller.ts, backend/src/controllers/customer-profile.controller.ts, backend/src/controllers/address.controller.ts (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

## Agent 1

### F1: Money screens that show a false result

```text
Branch fix-f1 from latest origin/main. You are Agent 1. Money. M-16b, M-18b, M-19b after S4.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-06 (P1) Service price change awaiting approval shown as done. Fix: Check `data.status == 'PENDING_APPROVAL'`.
- M-12 (P1) Financial adjustment awaiting approval shown as recorded. Fix: Check `pendingApproval`.
- N-05 (P1) REFUND_PENDING_RECONCILE on an adjustment is shown as rejected. Fix: Show the server message for this code.
- N-06 (P1) Customer cancel returns 409 although the booking is cancelled. Fix: Treat REFUND_PENDING_RECONCILE on cancel as cancelled, refund processing.
- M-14 (P1) Booking price adjust always 400 (also D-10). Fix: Add an amount field, rename the key, show PENDING (D-10 pass rated it P2 because the 400 is visible).
- M-16b (P1) Bonus/penalty screen invents a worker id. Fix: Pick a real worker.
- M-17 (P2) Credit note always 400. Fix: Ask for amount and reason.
- M-18b (P1) Reconciliation screen falls back to invented figures. Fix: Read items/summary; remove the fallbacks.
- M-19b (P1) Money Hub filter sends PENDING, not a PaymentStatus. Fix: Send CREATED.
- N-04 (P1) Unconfirmed refund has no Re-check button. Fix: Call POST /admin/money-hub/refunds/:id/reconcile.
- N-08 (P2) FOUNDER_APPROVAL_REQUIRED shown as self-approval denial. Fix: Show the server message.

Files: lib/features/admin/data/admin_repository.dart, lib/features/admin/presentation/admin_services_catalog_view.dart, lib/features/admin/presentation/admin_refund_policy_view.dart, lib/features/booking/presentation/bookings_list_view.dart, lib/features/customer_web/presentation/views/customer_web_booking_details_modal.dart, lib/core/network/user_message.dart, lib/features/admin/presentation/admin_bookings_center_view.dart, lib/features/admin/presentation/admin_money_hub_view.dart, lib/features/admin/presentation/admin_approval_engine_view.dart (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F2: Money lists and customer money views

```text
Branch fix-f2 from latest origin/main. You are Agent 1. Money. M-07/M-08 only matter before a UPI pilot.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- M-13 (P1) Adjustments list, and B17 payment-rule / withdrawal / bank-change lists, always empty. Fix: Accept `res is List`.
- M-07 (P2) YouPI admin desk always empty. Fix: `_data`: return `res` itself when it is a Map.
- M-08 (P2) Customers are never offered UPI. Fix: Read `res` directly.
- M-22 (P2) Settlement ledger route missing. Fix: Point to the money-hub ledger; remove the fake cycles.
- M-23 (P2) New withdrawals missing from the ops queue. Fix: Include `REQUESTED`.
- M-25 (P2) Money Hub coupons tab wrong fields. Fix: Use `type,valuePaise,redemptionCount,status`.
- M-26 (P2) Payment rows and adjustments read fields never sent. Fix: Use `gatewayPaymentId`, `approvedByName`.
- M-27 (P2) Paid payouts look pending. Fix: Test `PAID`.
- M-28 (P2) Any 403 while booking says "session expired". Fix: Switch on `code`.
- M-30 (P2) Payout key changes every 10 s. Fix: Keep one key until success.
- M-31 (P2) Money Hub lists stop at 20 rows. Fix: Page the lists.
- D-25a (P1) Price edit sends the new price in the generic PATCH, skipping approval. Fix: Do not send basePricePaise in the PATCH.

Files: lib/features/admin/data/admin_repository.dart, lib/features/admin/data/admin_money_hub_repository.dart, lib/features/booking/data/youpi_payment_repository.dart, lib/features/admin/presentation/admin_operations_queue_view.dart, lib/features/admin/presentation/admin_money_hub_view.dart, lib/features/worker/presentation/worker_earnings_view.dart, lib/features/booking/presentation/booking_summary_screen.dart, lib/features/worker/data/worker_repository.dart, lib/features/admin/presentation/admin_services_catalog_view.dart (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F3: Worker and booking day-of-job

```text
Branch fix-f3 from latest origin/main. You are Agent 1. B-01 is P0 and independent: ship it first, even before F1. No server change for B-01: build the time from scheduledStartTime/scheduledEndTime.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- B-01 (P0) Worker app reads `timeSlot`, which no worker endpoint sends. Fix: Build timeSlot from scheduledStartTime/EndTime with toLocal (as booking_model.dart:804 does).
- TGA-03 (P1) Release app treats reschedule status 0 or 404 as success. Fix: Do not treat status 0 or 404 as success on reschedule.
- B-16 (P2) Reschedule treats HTTP 404 as offline success. Fix: Treat 404 as failure.
- B-03 (P1) Checklist update sends row `id`, server keys on `itemKey`. Fix: Send `itemKey` as itemId.
- B-04 (P1) Customer "confirm" buttons can never succeed: worker app never sends READY_FOR_COMPLETION. Fix: Worker app sends progress READY_FOR_COMPLETION; show button only then.
- B-10 (P1) "Start travel" swallows server refusals and shows On the Way. Fix: Return false on _isServerRefusal.
- A-04 (P1) KYC PAN is sent as PAN_CARD, server enum is PAN. Fix: Use value 'PAN'.
- A-10 (P1) Worker OTP errors are masked. Fix: Check resendOtp result; map lastLoginErrorCode and daily-cap code to their own texts.
- A-06 (P1) Worker app never calls FeatureFlagService.refresh(). Fix: Call FeatureFlagService.instance.refresh() at worker startup.

Files: lib/features/worker/domain/worker_task_model.dart, lib/features/booking/data/booking_repository.dart, lib/features/worker/presentation/worker_task_details_screen.dart, lib/features/booking/presentation/booking_tracking_sheet.dart, lib/features/worker/data/worker_repository.dart, lib/features/worker/presentation/worker_kyc_screen.dart, lib/features/worker/presentation/worker_otp_screen.dart, lib/worker_main.dart, lib/features/auth/truecaller/truecaller_login_section.dart, lib/features/auth/step_up/step_up_dialog.dart (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F4: Admin screens

```text
Branch fix-f4 from latest origin/main. You are Agent 1. D-01 first (kill switches screen is empty).

Fix, in this order (re-read file:line first; skip and report any already fixed):
- D-01 (P1) Feature Flags screen is always empty: ApiClient already returns the `data` List, repo requires a Map. Fix: Parse with `unwrapList(res)`.
- D-02 (P1) Same wrapper bug on App Control lists (versions, flags, messages, cities, incident banners). Fix: Same `unwrapList` fix for every `res is Map && apiData(res) is List` site.
- D-03 (P2) Same wrapper bug on staff roles and login history. Fix: Same.
- D-04 (P2) Legacy Customers directory always empty: needs Map, gets List. Fix: Accept List (keep meta/pagination via a raw-envelope get).
- D-07 (P2) Dispatch Board assigns through legacy route that checks only verificationStatus, not accountStatus. Fix: Call POST /admin/dispatch/assign {bookingId,workerId,reason}.
- D-08a (P1) Booking filter sends IN_PROGRESS, not a BookingStatus. Fix: Send WORK_IN_PROGRESS; offer CONFIRMED, ASSIGNING_WORKER, WORKER_EN_ROUTE.
- D-13 (P2) KYC "Verified" filter sends VERIFIED; DB/queue value is APPROVED. Only page 1 (20, newest first) loaded. Fix: Filter/label APPROVED; add paging.
- D-14 (P1) SOS respond: statuses RESPONDING/ESCALATED/DISMISSED rejected; blank fields sent as null (optional() rejects). Fix: Send DISPATCHED_RESPONDER/RESOLVED/FALSE_ALARM, omit nulls, reason min 5.
- D-15 (P1) SOS card reads severity/triggeredBy/description; server sends escalationLevel/customerName/timelineNotes/lat/lng. Fix: Read server field names.
- D-17 (P1) Fraud Dismiss/Escalate never call the server but report success. Fix: Call fraud-cases/:id/action.
- D-19 (P1) Support "Escalated" chip filters status; escalate only sets isEscalated. Only page 1 loaded, search is local. Fix: Send isEscalated=true; add paging.
- D-21 (P2) Canned replies: app sends free-text category + `body`; server needs enum category + `content`. Fix: Send/read `content`, category dropdown.
- D-23b (P1) Moderate button crashes on a short review id. Fix: Truncate safely; read server keys.
- D-26 (P2) Customer merge preview sends sourceId/targetId; server wants primaryId/duplicateId. Fix: Rename keys.
- D-28 (P2) Exports lost: 360 customer export indexes a CSV String; worker export discards result but says exported. Fix: Save the returned string.
- D-29 (P2) Customers 360, Workers 360 and Workers lists only ever request page 1 (20). Fix: Add paging.
- D-34 (P2) Support field names: customerName/slaHoursRemaining/internalNotes vs customerId/slaDeadline/agentNotes; reason min 3 vs 5. Fix: Align names and minimum.

Files: lib/features/admin/data/admin_repository.dart, lib/core/network/api_client.dart, lib/features/admin/presentation/admin_customers_view.dart, lib/features/admin/presentation/admin_live_dispatch_board_view.dart, lib/features/admin/presentation/admin_bookings_center_view.dart, lib/features/admin/presentation/admin_kyc_review_view.dart, lib/features/admin/presentation/admin_issues_escalations_view.dart, lib/features/admin/data/admin_support_safety_repository.dart, lib/features/admin/presentation/admin_support_inbox_view.dart, lib/features/admin/presentation/admin_review_moderation_view.dart, lib/features/admin/data/admin_customers_360_repository.dart, lib/features/admin/presentation/admin_workers_360_view.dart, lib/features/admin/presentation/admin_customers_360_view.dart (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F5: Remaining app fixes

```text
Branch fix-f5 from latest origin/main. You are Agent 1. 

Fix, in this order (re-read file:line first; skip and report any already fixed):
- B-06 (P2) Worker ticket categories are not the server's, all stored as OTHER. Fix: Send PAYMENT, JOB_ISSUE, ACCOUNT, TECHNICAL, OTHER.
- B-07 (P1) Certificate submit omits required certificateType and issueDate; reads title/verificationStatus. Fix: Collect and send certificateType, issueDate; read certificateType and status.
- B-08 (P1) Reviews screen reads rating/comment/totalRatings/breakdown; server sends score/reviewText/totalReviews. Fix: Read score, reviewText, totalReviews; drop breakdown or add it server side.
- B-12 (P2) Mobile ticket list reads resolutionNotes/adminReply; model has agentNotes. Fix: Read agentNotes as web repository does.
- B-13 (P2) Worker chat time printed from UTC string. Fix: Parse and toLocal.
- B-15 (P2) DISPUTED not mapped, falls back to confirmed (nothing found that sets it). Fix: Map DISPUTED.
- A-03 (P1) Address create/update errors are swallowed and reported as saved. Fix: Rethrow ApiException; do not add the local copy on failure.
- A-05 (P1) Force-update compares a hardcoded '1.0.0'; no caller passes the build version. Fix: Pass the real package version to initialize().
- A-13 (P2) Auth error codes not mapped. Fix: Add DAILY_OTP_LIMIT; use userMessage() in the web modal.
- N-09 (P2) Two-step enrolment rollout: roles cannot reach the screen and refusals are mislabelled. Fix: Give every staff role an enrolment entry; show the server message (flag admin_totp_required, default off).
- N-10 (P2) verify-worker now returns 501. Fix: Remove the screen.

Files: lib/features/worker/presentation/worker_support_screen.dart, lib/features/worker/presentation/worker_certificates_screen.dart, lib/features/worker/presentation/worker_reviews_screen.dart, lib/features/profile/presentation/customer_support_screen.dart, lib/features/worker/presentation/worker_job_chat_screen.dart, lib/features/booking/domain/booking_model.dart, lib/features/booking/data/booking_repository.dart, lib/features/booking/presentation/address_form_sheet.dart, lib/core/services/app_config_service.dart, lib/main.dart, lib/worker_main.dart, lib/app.dart, lib/customer_web_main.dart, lib/core/network/user_message.dart, lib/features/customer_web/presentation/views/customer_web_auth_modal.dart, lib/features/admin/presentation/admin_shell.dart, lib/features/admin/presentation/admin_feature_flags_view.dart, lib/features/booking/presentation/trust_worker_verification_screen.dart (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

## Agent 3

### T1: PR #64 follow-ups

```text
Branch fix-t1 from latest origin/main. You are Agent 3. R5 with or after S3.

Fix, in this order (re-read file:line first; skip and report any already fixed):
- R1 (P2) go_nogo exits 0 for a staging-only GO. Fix: Exit 2 in staging mode.
- R2 (P2) Stale-container proof can be passed with an older staging.env (mtime). Fix: Also compare ctime.
- R3 (P2) Server proof reports the checkout commit, not the running image. Fix: Tie the commit to the running image or fail.
- R4 (P2) Redeploying the same commit overwrites the rollback point. Fix: Keep the recorded previous commit and image.
- R5 (P1) Smoke CORS check misses the headers the apps send, so go_nogo passes while admin web is blocked. Fix: Request x-device-id, x-device-label, x-step-up-proof in the preflight.

Files: scripts/release/go_nogo.ps1, scripts/release/build_all.ps1, deploy/staging/server_env_check.sh, scripts/release/preflight_release.ps1, deploy/staging/deploy_update.sh, scripts/staging/smoke.sh, scripts/staging/smoke.ps1 (plus their tests).
Minimal diff, existing patterns, one regression test per fix using the real server response shape. No schema change or migration without approval. No deploy. No merge. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

---

## v4 (from the scenario trace): only items not in any queue, money first

Start after `backend-admin-s0` and `backend-contracts-1` are merged (same files). Agent 2 order: V1, V2, V3. Agent 1: G1 after F4. Agent 3: T2 any time.

### Agent 2, V1: cash and cancel

```text
Branch fix-v1 from latest origin/main. You are Agent 2 (backend only). Money.
1) PJ-02: backend/src/controllers/booking.controller.ts:1787 checks a WORKER_ARRIVED status that does not exist. Use findArrival (already used near :1706) so a customer cannot cancel after arrival; ADMIN still can. Test: arrive, customer cancel -> 400 CANCELLATION_NOT_ALLOWED.
2) PJ-11: backend/src/controllers/cash-collection.controller.ts:466 returns early because completion already created the PENDING row, so the customer's "I paid cash" is never recorded. Write the CUSTOMER_CASH_HANDOVER_REQUESTED audit once. Test in phase3_coupons_cash_collection.test.ts: complete, request twice, exactly one audit.

Minimal diff, existing patterns, one regression test per fix. Re-read file:line first; skip and report anything already fixed or already in your queue. No schema change or migration without approval. No deploy. No merge. Run the relevant tests (confirm DATABASE_URL is local without printing it) and one QA review. Report changed files, checks run, risks.
```

### Agent 2, V2: unassign and reassign

```text
Branch fix-v2 from latest origin/main. You are Agent 2 (backend only). Booking.
1) C-T04: admin.controller.ts:623 transitions to CONFIRMED, which booking-state.service.ts:13 forbids, so Unassign always 409s. Use ASSIGNING_WORKER, clear workerId and job codes, push the old worker. Refuse WORK_IN_PROGRESS.
2) C-T01/02/03: bookings-command-center.controller.ts:608-700. Allow only CONFIRMED, ASSIGNING_WORKER, ASSIGNED, WORKER_EN_ROUTE; reuse the checks of POST /admin/bookings/:id/assign (overlap included); add BOOKING_WORKER_REASSIGNED to isUnacceptedOffer (worker-dispatch.service.ts:350) as a founder assignment; push old worker, new worker and customer with the existing push service; remove the writes to fields the delivery model does not have.
Tests in b3_bookings_command_center.test.ts and e2e_pilot_money_assign_noshow.test.ts: timeout job does not undo a founder reassign; pushes sent; bad statuses refused; unassign works.

Minimal diff, existing patterns, one regression test per fix. Re-read file:line first; skip and report anything already fixed or already in your queue. No schema change or migration without approval. No deploy. No merge. Run the relevant tests (confirm DATABASE_URL is local without printing it) and one QA review. Report changed files, checks run, risks.
```

### Agent 2, V3: unclaimed bookings and busy workers

```text
Branch fix-v3 from latest origin/main. You are Agent 2 (backend only). Booking.
1) C-T07: dispatchBookingToCandidate (worker-dispatch.service.ts:221) has no caller and scheduler.ts:110 skips CONFIRMED. Offer CONFIRMED pay-after-service bookings unclaimed for 5 minutes (keep the advisory lock).
2) C-T08: when no candidate is left, or a booking is unclaimed for 15 minutes, raise it once in GET /api/v1/admin/alerts (admin.routes.ts:4724). No new provider. Say which admin screen shows it.
3) PJ-04: worker.controller.ts:1229-1258 and worker-dispatch.service.ts:139 treat any active job, on any date, as busy. Use the same time-overlap rule as admin assign.
Tests in worker_dispatch.test.ts: fake clock for 5 and 15 minutes; job tomorrow does not block today; overlap still 409.

Minimal diff, existing patterns, one regression test per fix. Re-read file:line first; skip and report anything already fixed or already in your queue. No schema change or migration without approval. No deploy. No merge. Run the relevant tests (confirm DATABASE_URL is local without printing it) and one QA review. Report changed files, checks run, risks.
```

### Agent 1, G1: founder can assign and can read complaints

```text
Branch fix-g1 from latest origin/main. You are Agent 1 (lib/, test/). Skip anything in F1-F5 or your current queue.
1) C-T05: admin_bookings_view.dart:1115 shows Assign only for CONFIRMED. Show it for ASSIGNING_WORKER too.
2) C-T06: admin_live_dispatch_board_view.dart:81 hides workers at maxConcurrentJobs, counting all dates. List them (mark "has a job") and show the server's overlap refusal.
3) B-T01: admin_support_inbox_view.dart:475 and admin_disputes_incidents_view.dart:435 show subject only. Show description and messages from the server response; if the list response lacks them, stop and report for Agent 2.

Minimal diff, existing patterns, one regression test per fix. Re-read file:line first; skip and report anything already fixed or already in your queue. No schema change or migration without approval. No deploy. No merge. Run the relevant tests (confirm DATABASE_URL is local without printing it) and one QA review. Report changed files, checks run, risks.
```

### Agent 3, T2: daily check matches the admin app

```text
Branch fix-t2 from latest origin/main. You are Agent 3 (scripts/ only).
1) scripts/ops/pilot_daily.ps1:112 sends the founder to "Admin > Cash reconciliation", a screen that does not exist. Point to Admin > Cash Collection plus the sheet in DAY1_FOUNDER_SHEET.md section 5.
2) Add a read-only check using GET /api/v1/admin/dispatch/board: list booking references in CONFIRMED or ASSIGNING_WORKER older than 15 minutes; exit 1 if any. Print no names or phone numbers.

Minimal diff, existing patterns, one regression test per fix. Re-read file:line first; skip and report anything already fixed or already in your queue. No schema change or migration without approval. No deploy. No merge. Run the relevant tests (confirm DATABASE_URL is local without printing it) and one QA review. Report changed files, checks run, risks.
```
