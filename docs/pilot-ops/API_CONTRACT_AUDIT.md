# API contract audit: Flutter apps vs backend

Base: origin/main `baa3180` (traced at `c688d59`, then every finding touched by PR #49 and #71 re-checked; M-01 is fixed there and removed). Date: 2026-12-24. Static reading of both sides; no code changed, no tests, servers or builds run.

## Verdict

**Not ready: 4 P0, 52 P1, 49 P2 (105 total).** Fix before the pilot: A-01 (CORS preflight does not allow x-device-id, x-device-label, x-step-up-proof), A-02 (Web booking with a newly typed address sends state:null), B-01 (Worker app reads `timeSlot`, which no worker endpoint sends), M-03 ("Verify with Gateway" marks any payment CAPTURED without asking the gateway).

**Ship order:** M-05, N-01, N-02 and N-03 before or together with M-02. Fixing only the `PENDING` filter exposes an Approve button that now sends real money while showing ₹0.

A-01 and A-02 affect web apps only.

## Coverage and limits

- CSV `row_type`: `FINDING`, `ROUTE` (1012 backend routes), `APP_CALL` (1013 Flutter call sites: 851 matched, 147 unmatched, 15 method differs).
- ROUTE and APP_CALL columns (fields, response keys, error and status codes, pagination, idempotency) are extracted by script. Blank means "not detected", not "none". Verify before relying on one row.
- Unmatched calls include false positives (generated `registerAdminResource` routes, computed paths). An unmatched row is a finding only if listed below.
- Guard `NONE` under `/api/v1/admin` is covered by the hook at `backend/src/routes/admin.routes.ts:281` (auth, default-deny RBAC, postponed modules 404); `app.ts:262` adds module flags (403 `FEATURE_NOT_ENABLED`).
- Findings were traced by hand in four areas (money, auth/config, booking/worker, admin). Every P0/P1 then had a second pass that tried to disprove it: none rejected, several downgraded, three wordings corrected.
- Not checked: runtime behaviour, live flag and role data, `ADVANCED_MODULES=true` builds, payment history/receipt fields, location payload units, offline queue replay bodies, admin service areas, governance, content, communications, audit logs, settings bodies, customer CRM, View As.

Path short forms: `L/` lib/features, `W/` lib/features/worker, `pres/` `P/` lib/features/admin/presentation, `data/` `R/` lib/features/admin/data, `C/` `ctl/` backend/src/controllers, `svc/` backend/src/services, `routes/` backend/src/routes, `RT` routes/admin.routes.ts, `B/` backend/src.

## P0: breaks money, login or booking

| ID | State | Pass 2 | Mismatch | App file:line | Server file:line | User sees | Owner | Fix |
|---|---|---|---|---|---|---|---|---|
| A-01 | CONFIRMED | upheld | CORS preflight does not allow x-device-id, x-device-label, x-step-up-proof | lib/core/network/step_up_coordinator.dart:19,78; lib/core/network/api_client.dart:66,220 | backend/src/app.ts:216-226 | Customer web and admin web: browser blocks every API call on a cross-origin deploy (staging/prod web and API are separate hosts; deploy/staging/Caddyfile adds no CORS). Android unaffected | Agent 2 | Add the three headers to allowedHeaders; add an OPTIONS preflight test |
| A-02 | CONFIRMED | upheld | Web booking with a newly typed address sends state:null | lib/features/customer_web/presentation/views/customer_web_booking_view.dart:506,524; lib/features/booking/domain/booking_model.dart:274 | backend/src/controllers/address.controller.ts:31 (zod .default() rejects null) | "Unable to save address", booking cannot be placed. Widget tests hide it (isFlutterTest fallback) | Agent 1 | Omit state when null/empty (or accept nullable server-side) |
| B-01 | CONFIRMED | upheld | Worker app reads `timeSlot`, which no worker endpoint sends | W/domain/worker_task_model.dart:194; shown W/presentation/worker_dashboard_view.dart:686,983, worker_task_details_screen.dart:512, worker_tasks_view.dart:451 | C/worker.controller.ts:963-1042,1695-2226 (scheduledStartTime/End only) | Worker sees the date but never the appointment time (no other time display) | Agent 1 | Build timeSlot from scheduledStartTime/EndTime with toLocal (as booking_model.dart:804 does) |
| M-03 | CONFIRMED | upheld | "Verify with Gateway" marks any payment CAPTURED without asking the gateway | pres/admin_money_hub_view.dart:581, 600-604 | backend/src/controllers/money-hub.controller.ts:1406-1417 | "Payment verified with payment gateway" for a FAILED or unpaid order. YouPI is excluded | Agent 2 | Query the gateway; change status only on its answer |

## P1: a feature breaks silently

| ID | State | Pass 2 | Mismatch | App file:line | Server file:line | User sees | Owner | Fix |
|---|---|---|---|---|---|---|---|---|
| A-03 | CONFIRMED | upheld | Address create/update errors are swallowed and reported as saved | lib/features/booking/data/booking_repository.dart:811-846; lib/features/booking/presentation/address_form_sheet.dart:337-348 [booking_repository.dart now :880-915] | backend/src/controllers/address.controller.ts:110-123 (400/404) | "Address saved" though nothing is on the server; a new one has id '' so booking then fails | Agent 1 | Rethrow ApiException; do not add the local copy on failure |
| A-04 | CONFIRMED | upheld | KYC PAN is sent as PAN_CARD, server enum is PAN | lib/features/worker/presentation/worker_kyc_screen.dart:390,404,413 | backend/src/controllers/worker.controller.ts:2502,2516 | Every PAN submission fails (400 INVALID_DOCUMENT_TYPE, generic message) | Agent 1 | Use value 'PAN' |
| A-05 | CONFIRMED | upheld | Force-update compares a hardcoded '1.0.0'; no caller passes the build version | lib/core/services/app_config_service.dart:88; lib/main.dart:95; lib/worker_main.dart:40 (also app.dart:21, customer_web_main.dart:29) | backend/src/controllers/app-control-plane.controller.ts:294 (minAppVersion, forceUpdate) | When admin forces a minimum above 1.0.0, updated apps stay locked on the update screen | Agent 1 | Pass the real package version to initialize() |
| A-06 | CONFIRMED | upheld | Worker app never calls FeatureFlagService.refresh() | lib/worker_main.dart:34-65; truecaller_login_section.dart:58; step_up_dialog.dart:88 (lib/features/auth) | backend/src/controllers/admin.controller.ts:3373 | Turning Truecaller ON does nothing in the worker app (login and step-up) | Agent 1 | Call FeatureFlagService.instance.refresh() at worker startup |
| A-07 | CONFIRMED | upheld | Platform maintenance is not the maintenance flag the apps read | lib/core/services/app_config_service.dart:110; lib/core/network/user_message.dart:7 (no MAINTENANCE_MODE_ACTIVE); feature_flag_service.dart:127 has no UI reader | backend/src/app.ts:313; services/feature-flag.service.ts checkOperationalGate vs app-config publishedConfig.maintenanceMode | With maintenance ON, no maintenance screen; writes (incl. worker OTP login) fail with a generic/server error | Agent 2 | Merge the operational gate and its message into GET /api/v1/app-config/:app |
| A-09 | CONFIRMED | upheld | Profile preferences are accepted but never stored | lib/features/profile/data/profile_repository.dart:112; notifications_screen.dart:100,113 | backend/src/controllers/customer-profile.controller.ts:79-82,139-163 | Notification/email toggles revert to ON on next profile load; language shows English | Agent 2 | Persist and return the four fields (schema change needs approval) or hide the toggles |
| A-10 | CONFIRMED | upheld | Worker OTP errors are masked | lib/features/worker/presentation/worker_otp_screen.dart:80-82,118-126 | backend/src/controllers/worker.controller.ts:189 (429 DAILY_OTP_LIMIT), :412 (403 WORKER_SUSPENDED) | Resend says "OTP sent again" after a 429/503; a suspended worker is told "invalid OTP" | Agent 1 | Check resendOtp result; map lastLoginErrorCode and daily-cap code to their own texts |
| B-02 | CONFIRMED | upheld | Booking disputes share the worker support-ticket table with no origin filter either way | L/booking/presentation/report_issue_sheet.dart:94,310-384 | backend/src/controllers/booking.controller.ts:2518-2569 | Customer opening Report Issue sees the worker's private obstacle report (and gets it instead of a new-complaint form); worker sees the customer's complaint text in Support. SOS/GPS exposure is not reachable from the current UI | Agent 2 | Separate by origin: customer GET returns only customer-raised tickets; worker list excludes them (or redacts); duplicate check counts only customer disputes |
| B-03 | CONFIRMED | upheld | Checklist update sends row `id`, server keys on `itemKey` | W/presentation/worker_task_details_screen.dart:647-721 | C/worker.controller.ts:3787-3848 (upsert bookingId_itemKey) | Ticked item stays unticked after reload; an extra item titled with a UUID appears | Agent 1 | Send `itemKey` as itemId |
| B-04 | CONFIRMED | upheld | Customer "confirm" buttons can never succeed: worker app never sends READY_FOR_COMPLETION | L/booking/presentation/booking_tracking_sheet.dart:201,784; W (no caller of PATCH /bookings/:id/progress) | backend/src/controllers/booking.controller.ts:2054-2324 | "Confirm service" is offered during work and always errors | Agent 1 | Worker app sends progress READY_FOR_COMPLETION; show button only then |
| B-05 | CONFIRMED | upheld | Customer web confirm start/completion call wrong method, role and body; errors swallowed | L/booking/data/booking_repository.dart:363-386; L/customer_web/presentation/views/customer_web_tracking_view.dart:831,857 [booking_repository.dart now :364-387] | PATCH /bookings/:id/progress is WORKER only, body {progress}; /confirm needs WORK_IN_PROGRESS or COMPLETED | Screen shows completed or confirmed; server unchanged | Agent 1 | Use POST /confirm in the allowed states only and surface the error |
| B-07 | CONFIRMED | upheld | Certificate submit omits required certificateType and issueDate; reads title/verificationStatus | W/presentation/worker_certificates_screen.dart:116-120,194-200 | C/worker.controller.ts:5256; schema.prisma:1014-1024 (status) | Every submission fails "not saved"; chip would always read PENDING | Agent 1 | Collect and send certificateType, issueDate; read certificateType and status |
| B-08 | CONFIRMED | upheld | Reviews screen reads rating/comment/totalRatings/breakdown; server sends score/reviewText/totalReviews | W/presentation/worker_reviews_screen.dart:38-42,135-139 | C/worker.controller.ts:4115-4159 | Every review 0 stars with no comment; total shows jobs completed; breakdown empty | Agent 1 | Read score, reviewText, totalReviews; drop breakdown or add it server side |
| B-09 | CONFIRMED | upheld | No push to worker on customer/admin cancel or reschedule, though app handles JOB_CANCELLED | W/services/worker_fcm_service.dart (handleForegroundPayload) | backend/src/controllers/admin.controller.ts:565,4627 | Backgrounded worker can travel to a cancelled job (25 s poller covers foreground only) | Agent 2 | Send JOB_CANCELLED / JOB_RESCHEDULED with bookingId |
| B-10 | CONFIRMED | upheld | "Start travel" swallows server refusals and shows On the Way | W/data/worker_repository.dart:964-1004 (no _isServerRefusal, unlike :1020) | updateWorkerJobStatusHandler C/worker.controller.ts:1408-1693 | Refused transition looks successful and is queued for replay | Agent 1 | Return false on _isServerRefusal |
| M-02 | CONFIRMED | upheld; re-checked baa3180 | Approval inbox filters `PENDING`, server sends `PENDING_APPROVAL` (also D-05) | pres/admin_approval_engine_view.dart:144-145 | routes/admin.routes.ts:1392 | Pending requests sit under "Resolved" with no Approve button. Reachable: admin_shell.dart:1803 | Agent 1 | Treat only PENDING_APPROVAL/PENDING as pending and show APPROVED_PENDING separately. Merge only after M-05, N-01, N-02, N-03: Approve now sends real money |
| M-04 | CONFIRMED | downgraded to P1 | Bookings Center "Mark Paid" leaves the booking unconfirmed and does not check the amount due | pres/admin_bookings_center_view.dart:648-657 | ctl/bookings-command-center.controller.ts:1488-1523 | Payment shows captured but the booking stays CREATED/PENDING_PAYMENT; new refusals 403 MONEY_APPROVAL_REQUIRED, 409 NOTHING_TO_MARK_PAID | Agent 2 | Check the amount against the amount due and move the booking status in the same transaction |
| M-05 | CONFIRMED | upheld | Approvals list shows ₹0 and a wrong action | pres/admin_approval_engine_view.dart:230, 243, 286 | routes/admin.routes.ts:1389-1391 | Payloads store `amountPaise`; the mapper reads `amountRupees`. Approver sees ₹0 and "EXCEPTIONAL_REFUND" | Agent 2 | Map amountPaise/100 and derive the action from entityType. Must ship before M-02 |
| M-06 | CONFIRMED | upheld | Service price change awaiting approval shown as done | data/admin_repository.dart:1533-1542, 1494-1515; pres/admin_services_catalog_view.dart:460-465, 1217, 1761 | backend/src/controllers/admin.controller.ts:1490,1810 | 202 `pendingApproval` is dropped, so a green "Price updated successfully". Bulk is the same | Agent 1 | Check `data.status == 'PENDING_APPROVAL'` |
| M-09 | CONFIRMED | upheld | Approved price changes are never applied | (approval inbox) | routes/admin.routes.ts:1579-1632; ctl/admin.controller.ts:1448, 1770 | Marked APPROVED with executed:false, which the app ignores; price unchanged | Agent 2 | Add both branches; fail on an unknown type |
| M-10 | CONFIRMED | upheld | Customer told a refund is processed before approval, or after rejection | lib/core/l10n/status_labels.dart:20-32; lib/features/booking/domain/booking_model.dart:901 | svc/customer-booking-view.service.ts:33-44 | `PENDING_APPROVAL` and `REJECTED` rows fall through to `PROCESSED`; a cancelled booking shows "Refunded" | Agent 2 | Ignore `REJECTED`; map `PENDING_APPROVAL` to `PENDING` |
| M-12 | CONFIRMED | upheld | Financial adjustment awaiting approval shown as recorded | pres/admin_refund_policy_view.dart:239-245 | ctl/admin.controller.ts:4987-4992 | 202 gives "authorized and recorded in ledger". Reachable: admin_settings_hub_view.dart:115 | Agent 1 | Check `pendingApproval` |
| M-13 | CONFIRMED | upheld | Adjustments list, and B17 payment-rule / withdrawal / bank-change lists, always empty | data/admin_repository.dart:8811-8821, 9620-9625 | backend/src/controllers/admin.controller.ts:4857 | Code requires a Map but gets a List: "No withdrawal requests" | Agent 1 | Accept `res is List` |
| M-14 | CONFIRMED | upheld | Booking price adjust always 400 (also D-10) | pres/admin_bookings_center_view.dart:717-720 | ctl/bookings-command-center.controller.ts:939; approve :1050-1100 | App sends `newTotalPaise`, server wants `adjustedTotalPaise`. The dialog has no amount field, so it would send the unchanged total. A non-super-admin request becomes PENDING and I found no approval screen for it | Agent 1 | Add an amount field, rename the key, show PENDING (D-10 pass rated it P2 because the 400 is visible) |
| M-15 | CONFIRMED | upheld | Worker compensation on cancel is discarded | pres/admin_bookings_center_view.dart:458 | backend/src/controllers/bookings-command-center.controller.ts:753,808,852 | Admin enters ₹, sees "Booking cancelled"; no ledger entry is written | Agent 2 | Post a WORKER_EARNING credit, or remove the field |
| M-16 | CONFIRMED | upheld | Bonus/penalty never reaches the worker | pres/admin_money_hub_view.dart:1112 | backend/src/controllers/money-hub.controller.ts:1451 | App invents `workerId: wkr_<time>`; the server accepts it and writes tables the balance never reads | Both | App: real worker picker. Server: validate the id, post to `financialLedger` |
| M-18 | CONFIRMED | upheld | Reconciliation shows invented figures | pres/admin_money_hub_view.dart:1277-1279, 1309-1324 | backend/src/controllers/money-hub.controller.ts:898-913 | `data` is a List, parsing fails, screen falls back to 245/1/246. Server also returns sample rows, and "sync" only writes an audit row | Both | Return `{items,summary}`; remove fallbacks and samples |
| M-19 | CONFIRMED | upheld | Money Hub payment filter and search fail | pres/admin_money_hub_view.dart:475, 489 | backend/src/controllers/money-hub.controller.ts:1297 | `PENDING` is not a PaymentStatus and `bookingCode` is not a field: 500, uncaught, list unchanged | Both | App: use `CREATED`. Server: search `bookingReference` |
| M-20 | CONFIRMED | upheld | Commission rules have no effect | pres/admin_money_hub_view.dart:1708-1712 | backend/src/controllers/money-hub.controller.ts:259 | UI says it applies to new bookings; earnings never read the table | Agent 2 | Read rules in earnings, or hide the tab |
| M-21 | CONFIRMED | upheld | Money Hub limits are not the enforced ones | pres/admin_money_hub_view.dart:1572-1579 | backend/src/controllers/money-hub.controller.ts:1574; admin.controller.ts:2341 | Refund and cash limits "updated successfully"; enforcement reads platform controls | Agent 2 | One source for these limits |
| N-02 | CONFIRMED | upheld | Over-limit refund without a payment ID can never be executed | pres/admin_refund_policy_view.dart (payment ID optional) | ctl/admin.controller.ts:4941-4950; routes/admin.routes.ts:1582 | Approval ends APPROVED_PENDING and cannot be run again; customer is not refunded | Agent 2 | Resolve the captured payment when the request is created |
| N-03 | CONFIRMED | upheld | Over-limit customer credit is posted to the worker instead | pres/admin_refund_policy_view.dart (type CUSTOMER_CREDIT) | ctl/admin.controller.ts:4943; routes/admin.routes.ts:1603-1616 | On approval the worker gets a WORKER_EARNING credit and the customer wallet gets nothing; ledger errors are swallowed. P0 once M-02 ships | Agent 2 | Branch on payload.type; surface ledger errors |
| N-04 | CONFIRMED | upheld | Unconfirmed refund has no Re-check button | pres/admin_money_hub_view.dart:797-852 (no repo method) | ctl/money-hub.controller.ts:491-518 | Refund stays PENDING with no action, though the server says to re-check it from Money Hub. A refund.processed webhook still settles it, so it sticks only if that never arrives | Agent 1 | Call POST /admin/money-hub/refunds/:id/reconcile |
| N-05 | CONFIRMED | upheld | REFUND_PENDING_RECONCILE on an adjustment is shown as rejected | data/admin_repository.dart:8822-8850; pres/admin_refund_policy_view.dart:248-254 | ctl/admin.controller.ts:5095-5101 | "Adjustment rejected"; admin may pay by hand although the money may have left | Agent 1 | Show the server message for this code |
| N-06 | CONFIRMED | upheld | Customer cancel returns 409 although the booking is cancelled | bookings_list_view.dart:347-358; customer_web_booking_details_modal.dart:300-314; lib/core/network/user_message.dart | ctl/booking.controller.ts:1958-1964 | App and web show an error and keep the booking active until the next sync | Agent 1 | Treat REFUND_PENDING_RECONCILE on cancel as cancelled, refund processing |
| D-01 | CONFIRMED | upheld | Feature Flags screen is always empty: ApiClient already returns the `data` List, repo requires a Map | R/admin_repository.dart:8598; lib/core/network/api_client.dart:280 | backend/src/controllers/admin.controller.ts:3473 | No flags or kill switches to view or toggle on this screen | Agent 1 | Parse with `unwrapList(res)` |
| D-02 | CONFIRMED | upheld | Same wrapper bug on App Control lists (versions, flags, messages, cities, incident banners) | R/admin_repository.dart:9450,9470,9495,9525,9530 | C/b16-app-control.controller.ts:186,265,330,537,558 | Lists look empty even when rows exist | Agent 1 | Same `unwrapList` fix for every `res is Map && apiData(res) is List` site |
| D-08 | CONFIRMED | upheld | Booking status filter IN_PROGRESS is not a BookingStatus; CONFIRMED, ASSIGNING_WORKER, EN_ROUTE not offered | P/admin_bookings_center_view.dart:50 | backend/src/controllers/bookings-command-center.controller.ts:110 (also :69) | Filter gives an error screen; running jobs show SLA BREACHED | Agent 2 | Map IN_PROGRESS to WORK_IN_PROGRESS; Agent 1 add missing statuses |
| D-12 | CONFIRMED | upheld | KYC queue omits documentUrl | P/admin_kyc_review_view.dart:66,103 | backend/src/controllers/admin.controller.ts:2814-2824 | Admin approves identity without seeing the document | Agent 2 | Return an access-controlled (signed) document URL |
| D-14 | CONFIRMED | upheld | SOS respond: statuses RESPONDING/ESCALATED/DISMISSED rejected; blank fields sent as null (optional() rejects) | P/admin_issues_escalations_view.dart:150,175-179; R/admin_support_safety_repository.dart:127 | C/support-safety.controller.ts:642-645 | SOS action fails with 400 (default choice, and RESOLVED with blank fields) | Agent 1 | Send DISPATCHED_RESPONDER/RESOLVED/FALSE_ALARM, omit nulls, reason min 5 |
| D-15 | CONFIRMED | upheld | SOS card reads severity/triggeredBy/description; server sends escalationLevel/customerName/timelineNotes/lat/lng | P/admin_issues_escalations_view.dart:200-224 | C/support-safety.controller.ts:615-626 | Every card "HIGH", "Unknown", no location | Agent 1 | Read server field names |
| D-16 | CONFIRMED | upheld | Server injects fake SOS, fraud, chat and review records when empty | P/admin_issues_escalations_view.dart:267 and SOS tab | C/support-safety.controller.ts:610-630,720,935 | Founder sees an active CRITICAL SOS from "Priya Verma" that does not exist | Agent 2 | Delete the sample seeding |
| D-17 | CONFIRMED | upheld | Fraud Dismiss/Escalate never call the server but report success | P/admin_issues_escalations_view.dart:~270-320 | C/support-safety.controller.ts:740 (unused) | "Case dismissed (audit logged)", nothing recorded | Agent 1 | Call fraud-cases/:id/action |
| D-18 | CONFIRMED | upheld | SLA Escalations tab is stub data: queries invalid status ESCALATED (caught to 0), hardcodes 47 min, resolve is a no-op | P/admin_sla_escalation_view.dart:33,50 | routes/admin.routes.ts:2273-2291, 2322-2325 | Breaches never shown; "resolved" does nothing | Agent 2 | Compute from real tickets or hide tab |
| D-19 | CONFIRMED | upheld | Support "Escalated" chip filters status; escalate only sets isEscalated. Only page 1 loaded, search is local | P/admin_support_inbox_view.dart:289; R/admin_support_safety_repository.dart:10 | C/support-safety.controller.ts:74-84,217 | Escalated list always empty; old tickets unreachable | Agent 1 | Send isEscalated=true; add paging |
| D-22 | CONFIRMED | upheld | Staff note on a dispute goes to a seed-only handler and fails silently | P/admin_disputes_incidents_view.dart:177,385 | backend/src/controllers/admin.controller.ts:785,4739-4750; routes/admin.routes.ts:598 | Note on a real ticket is not saved, nothing is shown. Customer SupportDispute rows are not listed | Agent 2 | Note against workerSupportTicket; Agent 1 drop UNDER_REVIEW |
| D-23 | CONFIRMED | upheld | Reviews queue is a hardcoded record; reviewId 'rev_101' is 7 chars but app does substring(0,8); PATCH /reviews/moderation/:id does not exist | P/admin_review_moderation_view.dart:47; R/admin_repository.dart:5026 | routes/admin.routes.ts:3601-3603, 4201 | Fake review shown; Moderate throws RangeError; real reviews never appear | Agent 2 | Serve real reviews + PATCH route; Agent 1 safe truncation, read server keys |
| D-24 | CONFIRMED | upheld | Catalog edit drops imageUrl/subcategory/eligibility/commission silently (create likewise) | R/admin_repository.dart:1348,1385 | backend/src/controllers/admin.controller.ts:1223,1307 | "Updated successfully", fields unchanged; unknown CSV category falls back to first | Agent 2 | Persist or reject unsupported fields |
| D-25 | CONFIRMED | upheld | Price edit calls generic PATCH with new price first, then price endpoint: approval threshold and pricing permission bypassed | P/admin_services_catalog_view.dart:1201,1216 | backend/src/controllers/admin.controller.ts:1307,1396-1528 | Large price change applies without approval; history old=new | Agent 1 + Agent 2 | Do not send price in PATCH; server rejects basePricePaise there |
| D-30 | CONFIRMED | upheld | Worker App Controls / Auto-Dispatch Rules are stored in process memory and read by nothing | P/admin_workers_360_view.dart:141; P/admin_live_dispatch_board_view.dart:~225 | C/workers-360.controller.ts:19,556 | "Saved", dispatch behaviour unchanged, lost on restart | Agent 2 | Persist and consume, or remove the dialogs |
| D-31 | CONFIRMED | upheld | Customer notify / worker nudge only insert a log row with status DELIVERED | P/admin_customers_360_view.dart:609 | C/customers-360.controller.ts:614-620; C/workers-360.controller.ts:787 | "Notification sent"; nothing sent | Agent 2 | Send via notification service |
| D-32 | CONFIRMED | upheld | EMERGENCY flag update requires role === 'ADMIN', excluding effective SUPER_ADMIN | P/admin_feature_flags_view.dart:97 | backend/src/controllers/admin.controller.ts:3519 | Assigned super admin gets 403 on kill switches | Agent 2 | Allow SUPER_ADMIN / isSuperAdmin |

## P2: cosmetic or latent

| ID | State | Pass 2 | Mismatch | App file:line | Server file:line | User sees | Owner | Fix |
|---|---|---|---|---|---|---|---|---|
| A-08 | CONFIRMED | downgraded to P2 | Worker session list: no device fields, no current marker | lib/features/worker/presentation/worker_security_sessions_screen.dart:180,203-205 | backend/src/controllers/worker.controller.ts:4928-4956 (id, createdAt, expiresAt, deviceInfo) | All rows read "Mobile Device / India"; this phone is listed under "other devices" and can be logged out by mistake | Agent 2 | Return deviceLabel, lastUsedAt, current (as the customer handler does) and exclude/mark current; Agent 1 reads them |
| A-11 | CONFIRMED (flag login_qr_web_enabled, default OFF) | downgraded to P2 | QR web session may create bookings but not addresses | customer_web_booking_view.dart:524 | backend/src/services/web-session-policy.ts:20-59 (POST /api/v1/addresses absent) | QR-signed-in customer with a new address gets 403, cannot book | Agent 2 | Decide: allow POST /api/v1/addresses, or Agent 1 restricts web-session booking to saved addresses with a clear text |
| A-12 | CONFIRMED | not required (P2) | Web session is refused public config because the token is attached | lib/core/network/api_client.dart:69-72 | web-session-policy.ts:20-59 (no /config/flags, /app-config/:app, /public/pricing-config) | After reload, QR web session silently runs on built-in flag/config/GST defaults | Agent 2 | Add those public GETs to the allowlist |
| A-13 | CONFIRMED | not required (P2) | Auth error codes not mapped | lib/core/network/user_message.dart:7-57; customer_web_auth_modal.dart:118-127 [user_message.dart now :7-58] | auth.controller.ts:245 (DAILY_OTP_LIMIT), :450 area (PHONE_REGISTERED_AS_WORKER) | Daily cap shows "failed, try again"; web login with a worker's number says "invalid or expired OTP" | Agent 1 | Add DAILY_OTP_LIMIT; use userMessage() in the web modal |
| A-14 | CONFIRMED | not required (P2) | Address custom label, contactNumber, locality are not stored | lib/features/booking/domain/booking_model.dart:261-283 | backend/src/controllers/address.controller.ts:23-35 (label HOME/WORK/OTHER only; extras stripped) | Custom label returns as HOME; the address contact number is lost | Agent 2 | Store them (needs migration approval) or remove the inputs |
| A-15 | CONFIRMED (same flag as A-11) | not required (P2) | WEB_LOGIN push says "end the session in Settings"; no app screen calls /customer/sessions | lib (no reference to /api/v1/customer/sessions) | backend/src/controllers/qr-login.controller.ts:136; routes/customer-profile.routes.ts:39 | Customer cannot end an unknown web session from the app | Agent 1 | Add a customer sessions screen before enabling QR login |
| B-06 | CONFIRMED | downgraded to P2 | Worker ticket categories are not the server's, all stored as OTHER | W/presentation/worker_support_screen.dart:152-156 | C/worker.controller.ts:4164, 4166-4250 | Payment, KYC and app issues all show as OTHER; ops cannot triage | Agent 1 | Send PAYMENT, JOB_ISSUE, ACCOUNT, TECHNICAL, OTHER |
| B-11 | CONFIRMED | not required (P2) | WEB_BOOKING_CONFIRM push has no bookingId; customer tap does nothing | L/profile/services/customer_fcm_service.dart (_handleNotificationTap) | C/web-booking-hold.controller.ts:74-78 | Tapping "confirm your web booking" opens nothing (WEB_LOGIN likewise) | Agent 1 | Route that type to PendingWebBookingsScreen |
| B-12 | CONFIRMED | not required (P2) | Mobile ticket list reads resolutionNotes/adminReply; model has agentNotes | L/profile/presentation/customer_support_screen.dart:502 | schema.prisma:894; C/customer-support.controller.ts:15-19 | Office reply shows on web, not in the app | Agent 1 | Read agentNotes as web repository does |
| B-13 | CONFIRMED | not required (P2) | Worker chat time printed from UTC string | W/presentation/worker_job_chat_screen.dart:252 | ISO UTC createdAt | Times 5h30 behind | Agent 1 | Parse and toLocal |
| B-14 | CONFIRMED | not required (P2) | Worker notification list built only from the worker's own audit actions | W/data/worker_repository.dart:1139, workerNotificationText | C/worker.controller.ts:2351-2387 | Admin assignments never listed; status changes read as generic update | Agent 2 | Query events for the worker's bookings and return newState.status |
| B-15 | CONFIRMED | not required (P2) | DISPUTED not mapped, falls back to confirmed (nothing found that sets it) | L/booking/domain/booking_model.dart:117-147 | schema.prisma:30 | A disputed booking would look upcoming | Agent 1 | Map DISPUTED |
| B-16 | CONFIRMED | not required (P2) | Reschedule treats HTTP 404 as offline success | L/booking/data/booking_repository.dart:1296 [booking_repository.dart now :1365; booking.controller.ts:1134-1620] | reschedule handler C/booking.controller.ts:1133-1619 | "Rescheduled" although server has no such booking | Agent 1 | Treat 404 as failure |
| M-07 | CONFIRMED (gated by UPI flag, off by default) | downgraded to P2 | YouPI admin desk always empty | data/admin_money_hub_repository.dart:67, 77, 79, 81-82 | ctl/youpi-admin.controller.ts:46-68, 98, 104 | Zeros, no pending payments, so "Confirm UTR" is unreachable; blank report | Agent 1 | `_data`: return `res` itself when it is a Map |
| M-08 | CONFIRMED (same gate) | downgraded to P2 | Customers are never offered UPI | lib/features/booking/data/youpi_payment_repository.dart:64-66 | ctl/youpi.controller.ts:378-383 | Always "unavailable" even with the pilot on | Agent 1 | Read `res` directly |
| M-11 | CONFIRMED | downgraded to P2 | Admin wallet adjust always fails | pres/admin_customer_wallet_ledger_view.dart:123; data/admin_repository.dart:9096 | ctl/advanced-admin.controller.ts:323, 343, 347; schema.prisma:2773 | `createdBy` and `idempotencyKey` are not columns and `requestedByName` is required, so Prisma rejects it and no money moves. `error` is a string, so the app shows a type-cast error. b14 tests pass only because Prisma is mocked | Agent 2 | Use real columns, `{code,message}` errors and `oldState/newState` in the audit row |
| M-17 | CONFIRMED | downgraded to P2 | Credit note always 400 | pres/admin_money_hub_view.dart:1466; repo :387 | backend/src/controllers/money-hub.controller.ts:939-941 | Body `{}`; error uncaught, nothing shown | Agent 1 | Ask for amount and reason |
| M-22 | CONFIRMED | downgraded to P2 | Settlement ledger route missing | data/admin_repository.dart:5346 | routes/admin.routes.ts:3457-3466 | Ledger always empty (shell:1935). Settlement cycles are an in-memory list; Approve pays nothing (routes/admin.routes.ts:3407-3416) | Both | Point to the money-hub ledger; remove the fake cycles |
| M-23 | CONFIRMED | downgraded to P2 | New withdrawals missing from the ops queue | pres/admin_operations_queue_view.dart:43 | ctl/worker.controller.ts:3325 | Counts only `PROCESSING`; new requests are `REQUESTED`. Money Hub batches do pick them up | Agent 1 | Include `REQUESTED` |
| M-24 | CONFIRMED | not required (P2) | Second wallet-adjust route has no approval limit | data/admin_customers_360_repository.dart:76 | ctl/customers-360.controller.ts:306-360 | The ₹500 limit applies only on the other route; the balance is read then overwritten, so parallel edits can lose one | Agent 2 | Same limit; atomic `increment` |
| M-25 | CONFIRMED | not required (P2) | Money Hub coupons tab wrong fields | pres/admin_money_hub_view.dart:1247-1253 | ctl/coupon.controller.ts:256 | "Rs null OFF", always ACTIVE. The main coupons screen is correct | Agent 1 | Use `type,valuePaise,redemptionCount,status` |
| M-26 | CONFIRMED | not required (P2) | Payment rows and adjustments read fields never sent | pres/admin_money_hub_view.dart:571-572, 651-655, 1057 | backend/src/controllers/money-hub.controller.ts:1307 | "Customer (ONLINE)", blank gateway id, "Approved by: null" | Agent 1 | Use `gatewayPaymentId`, `approvedByName` |
| M-27 | CONFIRMED | not required (P2) | Paid payouts look pending | lib/features/worker/presentation/worker_earnings_view.dart:503-504 | ctl/worker.controller.ts:2985 | App tests `PROCESSED`; server sends `PAID` | Agent 1 | Test `PAID` |
| M-28 | CONFIRMED | not required (P2) | Any 403 while booking says "session expired" | lib/features/booking/presentation/booking_summary_screen.dart:450-453 [booking_summary_screen.dart now :469-472; booking.controller.ts:320-327] | ctl/booking.controller.ts:319-326 | A blocked customer is told to log in again. 503 (cash or coupons suspended) shows a generic failure | Agent 1 | Switch on `code` |
| M-29 | CONFIRMED | not required (P2) | Coupon validate cannot check per-user limits | lib/features/booking/data/coupon_repository.dart:63 | routes/coupon.routes.ts | Accepted at validate, then refused at quote with `COUPON_LIMIT_REACHED` or `COUPON_FIRST_ORDER_ONLY` | Agent 2 | Optional auth on validate |
| M-30 | CONFIRMED | not required (P2) | Payout key changes every 10 s | lib/features/worker/data/worker_repository.dart:1359 | ctl/worker.controller.ts:3300 | A retry after a timeout can create a second request (limited by balance) | Agent 1 | Keep one key until success |
| M-31 | CONFIRMED | not required (P2) | Money Hub lists stop at 20 rows | data/admin_money_hub_repository.dart:42, 254 | ctl/money-hub.controller.ts | Older rows hidden | Agent 1 | Page the lists |
| M-32 | SUSPECTED | not required (P2) | Founder may be refused on settings | pres/admin_money_hub_view.dart:1575 | backend/src/controllers/money-hub.controller.ts:1577 | 403 if the login role is ADMIN with only the super-admin flag; depends on assigned role data | Agent 2 | Also accept `isSuperAdmin` |
| N-01 | CONFIRMED | downgraded to P2 | New approval status APPROVED_PENDING is shown as success | data/admin_repository.dart:2579-2594; pres/admin_approval_engine_view.dart:131-135 | routes/admin.routes.ts:1597-1601, 1659 | Green "Request marked APPROVED" although nothing was paid or confirmed | Agent 1 | Return data.status/executed/executionDetails.next and show the advice |
| N-07 | CONFIRMED | not required (P2) | Refund approve with no clear gateway answer shows nothing | pres/admin_money_hub_view.dart:1910-1917 | ctl/money-hub.controller.ts:480-483 | 200 "Refund pending successfully"; app shows no message | Agent 2 | Answer 409 REFUND_PENDING_RECONCILE like Retry |
| N-08 | CONFIRMED | not required (P2) | FOUNDER_APPROVAL_REQUIRED shown as self-approval denial | pres/admin_approval_engine_view.dart:136 | routes/admin.routes.ts:1512-1527 | Wrong reason shown | Agent 1 | Show the server message |
| N-09 | CONFIRMED | not required (P2) | Two-step enrolment rollout: roles cannot reach the screen and refusals are mislabelled | pres/admin_shell.dart:1742-1762; pres/admin_feature_flags_view.dart:98-118 | ctl/admin.controller.ts:3526-3555; routes/admin.routes.ts:339-342 | OPS/STAFF/FINANCE cannot open Settings > Governance; TOTP refusals read "Only SUPER_ADMIN can alter" | Agent 1 | Give every staff role an enrolment entry; show the server message (flag admin_totp_required, default off) |
| N-10 | CONFIRMED | not required (P2) | verify-worker now returns 501 | trust_worker_verification_screen.dart:38 (no caller) | ctl/customer-profile.controller.ts:590-599 | Raw exception if ever opened | Agent 1 | Remove the screen |
| D-03 | CONFIRMED | downgraded to P2 | Same wrapper bug on staff roles and login history | R/admin_repository.dart:1153,1175 | backend/src/controllers/governance.controller.ts:173 | Custom roles never offered (presets only); login history always blank | Agent 1 | Same |
| D-04 | CONFIRMED | downgraded to P2 | Legacy Customers directory always empty: needs Map, gets List | R/admin_repository.dart:922-957; P/admin_customers_view.dart:56 | backend/src/controllers/admin.controller.ts:1976 | "No customers" with customers in DB | Agent 1 | Accept List (keep meta/pagination via a raw-envelope get) |
| D-06 | CONFIRMED | downgraded to P2 | Maker-checker lost after restart: requesterId kept only in memory, not in conditionJson | R/admin_repository.dart:2556 | routes/admin.routes.ts:1402-1441, 1444-1485 | requesterId is not stored for inbox-created requests (those carry no amount, so approval pays nothing). Server-created requests do store it | Agent 2 | Persist requesterId; reject when unknown |
| D-07 | CONFIRMED | downgraded to P2 | Dispatch Board assigns through legacy route that checks only verificationStatus, not accountStatus | R/admin_repository.dart:647-658; P/admin_live_dispatch_board_view.dart:126 | backend/src/controllers/admin.controller.ts:~491-503; routes/admin.routes.ts:594 | A worker SUSPENDED/BANNED from Workers 360 can still be assigned; failures show only "Assignment failed" | Agent 1 | Call POST /admin/dispatch/assign {bookingId,workerId,reason} |
| D-09 | CONFIRMED | downgraded to P2 | Payment mode filter queries nonexistent Payment.paymentMethod | P/admin_bookings_center_view.dart:939 | backend/src/controllers/bookings-command-center.controller.ts:115 | COD/ONLINE filter errors | Agent 2 | Filter on a real column or remove the filter |
| D-11 | CONFIRMED | downgraded to P2 | Escalate-to-dispute writes columns SupportDispute lacks, omits required disputeNumber/reason | P/admin_bookings_center_view.dart:670 | backend/src/controllers/bookings-command-center.controller.ts:1470 | Always fails | Agent 2 | Create with {disputeNumber, bookingId, reason} |
| D-13 | CONFIRMED | downgraded to P2 | KYC "Verified" filter sends VERIFIED; DB/queue value is APPROVED. Only page 1 (20, newest first) loaded | P/admin_kyc_review_view.dart:44,281,365 | backend/src/controllers/admin.controller.ts:2797-2807 | Verified tab always empty; older pending docs hidden | Agent 1 | Filter/label APPROVED; add paging |
| D-20 | CONFIRMED | downgraded to P2 | Bulk assign writes `assignedToId`; model column is `assignedTo` | R/admin_support_safety_repository.dart:169 | C/support-safety.controller.ts:1055-1058; schema.prisma:895 | Bulk assign fails 500 | Agent 2 | `data: { assignedTo: assignedToId }` |
| D-21 | CONFIRMED | downgraded to P2 | Canned replies: app sends free-text category + `body`; server needs enum category + `content` | P/admin_support_inbox_view.dart:518,639,673 | C/support-safety.controller.ts:332-337 | Create always 400; inserting a reply gives empty text | Agent 1 | Send/read `content`, category dropdown |
| D-26 | CONFIRMED | downgraded to P2 | Customer merge preview sends sourceId/targetId; server wants primaryId/duplicateId | R/admin_customers_360_repository.dart:165 | C/customers-360.controller.ts:581 | Always 400 | Agent 1 | Rename keys |
| D-27 | CONFIRMED | downgraded to P2 | Fraud Flags tab calls /customers-360/:id/fraud-flags (missing) | R/admin_customers_360_repository.dart:175 | C/customers-360.controller.ts:604 (no :id) | Tab shows error | Agent 2 | Add the :id route |
| D-28 | CONFIRMED | downgraded to P2 | Exports lost: 360 customer export indexes a CSV String; worker export discards result but says exported | R/admin_customers_360_repository.dart:199-200; P/admin_workers_360_view.dart:451 | C/customers-360.controller.ts:524; C/workers-360.controller.ts:576 | "Export failed" / no file | Agent 1 | Save the returned string |
| D-29 | CONFIRMED | downgraded to P2 | Customers 360, Workers 360 and Workers lists only ever request page 1 (20) | P/admin_customers_360_view.dart:23-45; R/admin_repository.dart:539 | backend/src/controllers/admin.controller.ts:964 | Records past 20 unreachable except by search (where offered) | Agent 1 | Add paging |
| D-33 | CONFIRMED | not required (P2) | Task Workflow tab (shown inside Tasks hub) is backed by an in-memory array | P/admin_tasks_approvals_view.dart:148 | routes/admin.routes.ts:2880-2896 | Tasks vanish on restart | Agent 2 | Persist or hide tab |
| D-34 | CONFIRMED | not required (P2) | Support field names: customerName/slaHoursRemaining/internalNotes vs customerId/slaDeadline/agentNotes; reason min 3 vs 5 | P/admin_support_inbox_view.dart:475,531 | C/support-safety.controller.ts:72-260 | SLA "-", notes hidden, short reasons rejected | Agent 1 | Align names and minimum |
| X-01 | CONFIRMED | not required (P2) | CORS does not expose Retry-After to web clients | lib/core/network/api_client.dart:300 | backend/src/app.ts:227 (exposedHeaders: x-request-id only) | Web apps cannot read the wait time on 429/503 | Agent 2 | Add Retry-After to exposedHeaders |

## Cross-cutting contracts

| Area | Server | Apps | Result |
|---|---|---|---|
| Error shape | `{success:false,error:{code,message,requestId}}` | parsed by api_client / worker_api_client | matches on traced routes; M-11 returns a string `error` |
| Success shape | `{success,data,...}` | `ApiClient` returns `data` only | siblings (`pendingApproval`, `summary`) are dropped; several repos unwrap twice (M-06/07/13, D-01/02) |
| Idempotency header | accepts `idempotency-key` and `x-idempotency-key` | booking and cash send `X-Idempotency-Key`; one worker call sends `Idempotency-Key` | matches |
| Retry-After | rate limit, 503 Truecaller | read by both clients | not exposed to browsers (X-01) |
| Request id | `x-request-id` in and out, exposed | sent and read | matches |
| Auth / step-up | Bearer; 403 step-up code with purpose; `x-step-up-proof` | sent | CORS blocks on web (A-01) |
| Truecaller 503, step-up purposes, QR codes | | | match |
| OTP daily cap | 429 `DAILY_OTP_LIMIT` | not mapped | A-10, A-13 |
| Feature flag keys | `login_truecaller_enabled`, `login_qr_web_enabled`, `payment_youpi_enabled`, default off | same keys | keys match; worker app never loads them (A-06) |
| Push types | JOB_ASSIGNED NEW_TASK BOOKING_LIFECYCLE BOOKING_CONFIRMED EXTRA_WORK_QUOTE WEB_LOGIN WEB_BOOKING_CONFIRM | expects also JOB_CANCELLED BOOKING_CANCELLED BOOKING_ASSIGNED | B-09, B-11, A-15 |
| WebSocket / SSE | none | none | n/a |

## Enum mismatches

### Auth and config

| enum | server values (file:line) | mismatch in app |
|---|---|---|
| KYC documentType | schema.prisma:740-751; worker.controller.ts:2502 | 'PAN_CARD' does not exist (A-04); other 3 offered values match |
| KycStatus | PENDING, APPROVED, REJECTED (schema.prisma:753) plus NOT_SUBMITTED | none: APPROVED is mapped to VERIFIED |
| UserRole | CUSTOMER, WORKER, ADMIN, STAFF (schema.prisma:16) | none found in login flows |
| Address label | HOME, WORK, OTHER (address.controller.ts:26) | custom titles collapse to HOME (A-14) |
| app-config target | CUSTOMER_APP, CUSTOMER_WEB, WORKER_APP | match (sent lower-case, server upper-cases) |
| step-up purpose | BANK, PAYOUT, DELETE (step-up.service.ts:10) | match |
| flag keys read by apps | login_truecaller_enabled, login_qr_web_enabled, payment_youpi_enabled (admin.controller.ts:3357-3362), default false both sides | keys match; maintenance/emergency/chat/reviews etc. getters have no UI reader |

### Booking and worker

| enum | server (schema.prisma) | app mismatch |
|---|---|---|
| BookingStatus :30 | CREATED PENDING_PAYMENT PAYMENT_FAILED CONFIRMED ASSIGNING_WORKER ASSIGNED WORKER_EN_ROUTE WORK_IN_PROGRESS COMPLETED CANCELLED DISPUTED | customer ignores DISPUTED (B-15); worker shows DISPUTED as rejected |
| Offer/assignment | no enum; open pool + assignment | open-offer decline is local only |
| Worker ticket category (C/worker.controller.ts:4164) | PAYMENT JOB_ISSUE ACCOUNT TECHNICAL OTHER | JOB_PAYMENT DISPATCH_ASSIGNMENT CUSTOMER_DISPUTE TECHNICAL_APP KYC_ACCOUNT (B-06) |
| SupportTicketStatus :830 / Priority :837 | OPEN IN_PROGRESS RESOLVED CLOSED / LOW MEDIUM HIGH URGENT | none |
| VerificationStatus :23 / KycStatus :753 | PENDING VERIFIED REJECTED SUSPENDED / PENDING APPROVED REJECTED | unreachable documents screen compares 'Verified' |
| Certificate status :1024 | PENDING VERIFIED REJECTED EXPIRED | reads verificationStatus (B-07) |
| Push types | JOB_ASSIGNED NEW_TASK BOOKING_LIFECYCLE BOOKING_CONFIRMED EXTRA_WORK_QUOTE WEB_LOGIN WEB_BOOKING_CONFIRM | app expects JOB_CANCELLED BOOKING_CANCELLED BOOKING_ASSIGNED, never sent (B-09) |

### Money

| Enum | Server values | App mismatch |
|---|---|---|
| PaymentStatus | CREATED, AUTHORIZED, CAPTURED, FAILED, REFUNDED (schema.prisma:50) | `PENDING` filter does not exist (M-19) |
| PaymentRefund.status | PENDING_APPROVAL, PENDING, PROCESSED, FAILED, REJECTED | Admin correct. Customer labels lack PENDING_APPROVAL and REJECTED; the server hides them as PROCESSED (M-10) |
| Approval status | PENDING_APPROVAL, APPROVED, APPROVED_PENDING, REJECTED | `PENDING` (M-02) |
| Approval entityType | PAYMENT_REFUND, PAYOUT_ADJUSTMENT, ADJUST_PRICE, SERVICE_PRICE_CHANGE, SERVICE_BULK_PRICE_CHANGE | The last two have no executor (M-09) |
| Worker payout | REQUESTED, PROCESSING, PAID, FAILED, CANCELLED (schema.prisma:2276) | `PROCESSED`, `APPROVED` do not exist (M-27); REQUESTED ignored (M-23) |
| Extra-work quote | PENDING_CUSTOMER_APPROVAL, APPROVED, REJECTED, EXECUTED | None |
| Settlement method | CASH_DEPOSIT, UPI, ADJUSTED_AGAINST_PAYOUT | None |
| Cash refund | OWED, PAID; paidBy ADMIN, WORKER | None |
| Coupon type | FLAT, PERCENTAGE | None in the customer app or main coupons screen; Money Hub tab wrong (M-25) |

### Admin

| Enum | Server values | App mismatch |
|---|---|---|
| BookingStatus (schema.prisma:30) | CREATED, PENDING_PAYMENT, PAYMENT_FAILED, CONFIRMED, ASSIGNING_WORKER, ASSIGNED, WORKER_EN_ROUTE, WORK_IN_PROGRESS, COMPLETED, CANCELLED, DISPUTED | IN_PROGRESS in filter; others not filterable |
| KycStatus (schema.prisma:753) | PENDING, APPROVED, REJECTED | VERIFIED used for filter/badge |
| SOS respond (support-safety:642) | DISPATCHED_RESPONDER, RESOLVED, FALSE_ALARM | RESPONDING, ESCALATED, DISMISSED |
| Worker ticket status (admin.controller:782) | OPEN, IN_PROGRESS, RESOLVED, CLOSED | UNDER_REVIEW |
| Customer ticket status | OPEN, IN_PROGRESS, RESOLVED, CLOSED | ESCALATED used as status |
| Canned category (support-safety:334) | GENERAL, BILLING, DELAY, SAFETY, TECHNICAL | free text |
| Approval status (RT:~1420) | PENDING_APPROVAL (DB), PENDING (memory), APPROVED, APPROVED_PENDING, REJECTED | only PENDING treated as pending |

## Worked example: create booking, quote, cash, settle, refund, approve

**1. Create booking.** The app quotes first, then creates.
- `POST /api/v1/bookings/quote`, app booking_repository.dart:515-535, server booking.controller.ts:55-65
  - Request: `{"items":[{"serviceId":"…","quantity":1}],"addressId":"uuid","isExpress":false,"couponCode":"X"?}`
  - Response `data`: `subtotalPaise, subtotalRupees, taxPaise, taxRupees, discountPaise, discountRupees, expressFeePaise, expressFeePaiseRupees, isExpress, isExpressSupported, totalPaise, totalRupees, items, address` (:220-243)
  - App reads all of these (:1584-1601), including the odd `expressFeePaiseRupees`. **Match.** A carried late fee is not in the quote; the app shows it separately from `/customer/late-fee` (`enabled, duePaise, feePaise`).
- `POST /api/v1/bookings`, header `X-Idempotency-Key`, app :549-601
  - Request: quote fields plus `"scheduledStartTime":"…Z"`, `"paymentMethod":"Pay on Completion (Cash / UPI at Doorstep)"`, `"notes"?`. The server normalises that label to `COD` (utils/payment-method.ts:11). **Match.**
  - Response 201 `data`: `id, bookingReference, status, scheduledStartTime, subtotalPaise, discountPaise, expressFeePaise, taxPaise, totalPaise, totalRupees, isExpress, itemsCount` plus the customer view (:637-654). **Match.** Status is `CONFIRMED` for cash, `CREATED` for online.
  - Replay: 200, same `data`. Web session: 202 `{status:"PENDING_APP_CONFIRM",holdId,expiresAt,message}`, handled at :585.
- Online only: create-order returns `bookingId, paymentId, gatewayOrderId, keyId, amountPaise, currency`; verify returns `paymentId, bookingId, status:"CAPTURED"`. App reads `gatewayOrderId, keyId, amountPaise, status`. **Match.**

**2. Extra-work quote**
- Worker `POST /worker/jobs/:id/extra-work-quotes`: `{"title","description","partsCostPaise":int,"laborCostPaise":int}`. 201 has top-level `quote`, status `PENDING_CUSTOMER_APPROVAL` (worker.controller.ts:8321). The worker client does not unwrap. **Match.**
- Customer `POST /bookings/:id/extra-work-quotes/:quoteId/respond`: `{"action":"APPROVE"|"REJECT"}` returns `{id,bookingId,status,totalAmountPaise}`. **Match.**

**3. Cash confirm**
- Customer `POST /cash-collections/request`: `{"bookingId","amountPaise"}` returns `{bookingId,amountPaise,status:"CASH_COLLECTION_REQUESTED"}`. The server ignores the client amount; the app uses success only.
- Worker `POST /worker/jobs/:id/collect-cash`: `{"amountPaise":49900}` (worker_api_client.dart:305-310). Response `{bookingId,amountPaise,status:"COLLECTED",paymentStatus:"Settled in Cash",alreadyConfirmed?}` (cash-collection.controller.ts:708-718). **Match.** The amount comes from job details `cashDuePaise`. `CASH_AMOUNT_MISMATCH`, `BOOKING_CHANGED` and `ALREADY_PAID_ONLINE` all show one generic "not recorded" message.

**4. Settle**
- `POST /admin/cash-collection/settle` (admin_cash_collection_view.dart:151-158; server :207-214)
  - Request: `{"workerId":"uuid","amountPaise":49900,"method":"CASH_DEPOSIT|UPI|ADJUSTED_AGAINST_PAYOUT","idempotencyKey":"…","reason":"…"}`
  - Response 201: settlement row; replay 200 with `idempotent:true`; key reused 409 `IDEMPOTENCY_KEY_REUSED`; too much 400 `OVER_SETTLEMENT`. **Match.**

**5. Refund request and approve**
- Cash booking: `POST /admin/money-hub/cash-refunds` `{"booking","amountPaise","reason","statementUtr"?}` returns 201, `OWED`. Then `/:id/paid` `{"paidBy":"ADMIN|WORKER","paidOn":"YYYY-MM-DD","proofNote","reimburseWorker"}` returns `PAID`. **Match.**
- Online booking: `POST /admin/money-hub/refunds/request` `{"bookingId":"<reference or id>","amountPaise","reason"}` creates `PENDING_APPROVAL`. Then `/:id/approve` `{"decision":"APPROVE|REJECT","reason"}` sends the money: `PROCESSED`, or 502 `GATEWAY_ERROR` with status `FAILED`; the requester cannot approve (403 `MAKER_CHECKER_VIOLATION`). **Match.** Gaps: the app sends no idempotency key, does not reload after the 502, and the customer sees the wrong status meanwhile (**M-10**).
- Financial adjustment over the limit: `POST` `{"bookingId","paymentId"?,"workerId"?,"type":"FULL_REFUND|…","amountPaise","reason"}` returns 202 `{pendingApproval:true,approvalId,message}` with no `data`. **DISAGREE:** shown as done (M-12), hidden in the inbox (M-02), shown as ₹0 (M-05), approval behaviour: see the updates below.

**Updates at `baa3180` (these replace the statements above where they differ):**
- Create replay: 200 with the same data; on a retry the app re-reads the booking and refuses a cancelled one (`REPLAYED_BOOKING_CLOSED`, app-only code). Lines moved: app create booking_repository.dart:553-608, quote :522-544; server quote response booking.controller.ts:221-244, create :638-655.
- Online refund with no clear gateway answer: approve returns 200 with `PENDING`; retry and reconcile return 409 `REFUND_PENDING_RECONCILE`.
- Over-limit adjustment: approval now refunds through the gateway only if a payment ID was given (N-02); a customer credit goes to the worker (N-03).
- Approval statuses are now PENDING_APPROVAL, APPROVED, APPROVED_PENDING, REJECTED (app handles neither PENDING_APPROVAL nor APPROVED_PENDING).
- Idempotency keys are now scoped per user and route; no app change needed.

## Prevention without CI (description only)

1. **One enum contract file**, `contracts/api_enums.json`: every Prisma enum (generated from `schema.prisma`) plus the string sets that are not Prisma enums (approval status, SOS actions, ticket categories, push types, error codes, flag keys, document types).
2. **Backend test:** each zod enum and string constant equals its list in the file.
3. **Flutter test:** the apps declare wire strings in one Dart file (e.g. `lib/core/contract/`); the test asserts each is in the JSON. New literals go only there.
4. **Route manifest:** a backend test dumps `app.registeredRoutes` (already collected in `app.ts`) to `contracts/routes.txt`; a Flutter test asserts every `ApiConfig` path and method is in it. This would have caught the missing routes.
5. **Response fixtures** for money and list endpoints: the backend test writes the real JSON, the Flutter parser test reads it through `ApiClient`. This catches the double unwrap and `PENDING` class; hand-written mocks do not (M-11, A-02 tests pass on mocks).
6. Run both with one local pre-push script and paste its output in the PR.

## Fix prompts (ready to paste)

Batches own disjoint files inside one owner, so Agent 1 batches and Agent 2 batches can run side by side. Where an ID appears in two batches, each does its own side. Order: S1 M-03, S3 A-01, F4 B-01, F5 A-02; then the rest; M-02 last. S2 before S5 (shared admin.controller.ts).

### F1 admin data layer (Agent 1)

```text
Branch from latest origin/main. Fix D-01, D-02, D-03, D-04, D-07, M-06, M-13, D-25, D-23, M-22, N-01, N-05, N-08 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: lib/features/admin/data/admin_repository.dart and only the views it serves (services catalog, customers, live dispatch, review moderation) (plus their tests).
Parse every list with one helper that accepts the already-unwrapped body; add a test per parser.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F2 Money Hub screens (Agent 1)

```text
Branch from latest origin/main. Fix M-07, M-16, M-17, M-18, M-19, M-25, M-26, M-31, N-04 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: admin_money_hub_repository.dart, admin_money_hub_view.dart (plus their tests).
M-16/M-18/M-19 also need S1 merged.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F3 admin ops screens (Agent 1)

```text
Branch from latest origin/main. Fix M-02, M-12, M-14, M-23, D-08, D-13, D-14, D-15, D-17, D-19, D-21, D-22, D-26, D-28, D-29, D-34, N-08, N-09, N-10 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: approval engine, bookings center, refund policy, operations queue, KYC, issues, disputes, support inbox views; admin_support_safety_repository.dart, admin_customers_360_repository.dart (plus their tests).
Do M-02 LAST, only after M-05, N-02, N-03 (S2/S5) and N-01 (F1) are merged.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F4 worker app (Agent 1)

```text
Branch from latest origin/main. Fix B-01, B-03, B-04, B-06, B-07, B-08, B-10, B-13, A-04, A-05, A-06, A-10, M-27, M-30 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: lib/features/worker/**, lib/worker_main.dart, lib/core/services/app_config_service.dart (plus their tests).
B-01 first. B-04 here = send READY_FOR_COMPLETION. A-05 here = app_config_service and worker_main.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### F5 customer app and web (Agent 1)

```text
Branch from latest origin/main. Fix A-02, A-03, A-05, A-13, A-15, B-04, B-05, B-11, B-12, B-15, B-16, M-08, M-28, N-06 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: lib/features/{booking,customer,customer_web,profile,auth}/**, lib/main.dart, lib/customer_web_main.dart, lib/core/network/user_message.dart (plus their tests).
A-02 first. A-05 here = entry points only (after F4). B-04 here = show confirm only in the allowed state.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S1 money controllers (Agent 2)

```text
Branch from latest origin/main. Fix M-03, M-04, M-10, M-15, M-16, M-18, M-19, M-20, M-21, M-32, D-08, D-09, D-11, N-07 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: money-hub.controller.ts, bookings-command-center.controller.ts, services/customer-booking-view.service.ts (plus their tests).
M-03 first. No schema change.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S2 approvals and admin routes (Agent 2)

```text
Branch from latest origin/main. Fix M-05, M-09, D-06, D-18, D-23, D-33, M-22, N-02, N-03 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: routes/admin.routes.ts (plus their tests).
M-05, N-02 and N-03 must merge before F3 ships M-02. N-02 also touches admin.controller.ts: agree with S5 and run S2 first.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S3 CORS, config, web session (Agent 2)

```text
Branch from latest origin/main. Fix A-01, A-07, A-11, A-12, X-01 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: app.ts, services/web-session-policy.ts, app-control-plane.controller.ts (plus their tests).
A-01 first; add an OPTIONS preflight test.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S4 booking and worker controllers (Agent 2)

```text
Branch from latest origin/main. Fix B-02, B-09, B-14, A-08 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: booking.controller.ts, worker.controller.ts (plus their tests).
B-09 for admin cancel lives in the command-center file: do that part after S1.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```

### S5 admin and support controllers (Agent 2)

```text
Branch from latest origin/main. Fix A-09, A-14, M-11, M-24, M-29, D-12, D-16, D-20, D-24, D-25, D-27, D-30, D-31, D-32, N-02 from docs/pilot-ops/API_CONTRACT_AUDIT.md (read each row, re-verify file:line first).
Only edit: admin.controller.ts, advanced-admin, customers-360, workers-360, support-safety, coupon.routes.ts, address and customer-profile controllers (plus their tests).
A-09 and A-14 need a schema change: stop and ask before any migration.
Minimal diff, follow existing patterns, a regression test per fix using the real server response shape. No schema changes or migrations without approval. No deploy. Booking, payment or cash changes need relevant tests and one QA review. Report changed files, checks run, risks.
```
