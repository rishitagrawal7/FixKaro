# Test gap audit: where a real bug could ship with every test green

| | |
|---|---|
| Date | 2026-12-23 |
| Base | `origin/main` @ `d264ae8` |
| Method | Read test bodies and code. **No test was run.** Five reviewers, then an adversarial pass on the top 10 |
| Data | `TEST_GAP_AUDIT.csv` (top 30, flow map and test-quality rows) |

**CONFIRMED** means the test or code was read, or a grep proof exists. **SUSPECTED** means only a title or a search hit.
PR #49 (`backend-security-1`, unmerged) adds `security1_real_db.test.ts`. Where it covers a gap, the gap still counts for `main`.

## Read this first

These are **live defects found while auditing**, not only missing tests:

| # | Defect | Where |
|---|---|---|
| D1 | **Worker SOS sends nothing.** The SMS/WhatsApp provider returns success without sending, and nothing replaces it. The worker is told "Operations alerted" and the app shows "SOS SENT" | `backend/src/services/sos-alert.service.ts:13-24`; `worker.controller.ts:6258-6310` |
| D2 | Customer SOS sends no push or SMS and is not in admin alerts | `customer-sos.controller.ts:45-58` |
| D3 | The admin SOS tab shows an invented active incident ("Priya Verma") when there are none | `support-safety.controller.ts:609-627` |
| D4 | Price-change approve answers success after any failure, with no transaction | `bookings-command-center.controller.ts:1070-1072` |
| D5 | A failed OTP SMS deletes its row, so the OTP outage trigger cannot see an outage | `auth.controller.ts:286` |
| D6 | In release builds, a reschedule answered with 404 or no network counts as done | `booking_repository.dart:1291-1299` |
| D7 | Full phone number in an info log | `auth.controller.ts:295` |

Until D1 is fixed, tell workers in training that the SOS button does **not** call anyone: dial 112.

**Why green tests mislead here**
- Several "race" and "webhook" tests run only their own mocks (`security_group2_duplicates_races.test.ts`), so deleting the lock or the signature check keeps them green.
- Five `step35`-`step41` files import no source code at all.
- Some tests assert the old bug: `b12` (accepts a mocked mark-paid on a cash-style booking), `step49` (hard-coded trust score), `founder_control_layer` (approval writes a refund with no gateway).
- Flutter booking, cancel, reschedule and payment have test-only branches that turn failure into success. In release builds only the reschedule case (D6) does.
- The role matrix regex skips nested admin routes; a reproduction matched 416 of 766.
- Payment kill switches have no refusal test.

## 1. Which tests cover each pilot flow

### Backend

### Backend flow coverage map (backend/tests, origin/main d264ae8)
No tests were run. File names are relative to backend/tests. "real" = real Postgres; "mock" = hand-written mock Prisma.
CONFIRMED = test body or code read, or grep proof. SUSPECTED = test title / grep hit only (body not read).

| flow | risk | tests (file:line name) | what they actually assert | gap | conf |
|---|---|---|---|---|---|
| Login: Truecaller | security | truecaller_login_real_db:93,:147,:156,:175; pilot3_real_db "code exchange is tried once" :333 area | number comes from Truecaller only, unverified refused, state single-use, 503 on slow/5xx, no code in body/logs | strong on main | SUSPECTED (titles + :333 body) |
| Login: OTP | security | security_group1_otp_auth:34,:56,:92; pilot3 per-phone/device/IP caps | OTP hashed, lockout, cooldown 429, caps | provider send failure only otp_send_failure | SUSPECTED |
| Login: admin password / TOTP | security | login_and_job_otp_security:98-145; admin_password_auth | code demanded once enabled, single-use, lock after 5 | "admin_totp_required" enforcement is only in PR #49 security1_real_db:301,:388 (SR-05 open on main) | CONFIRMED (grep admin_totp_required/totp) |
| Login: step-up | security/money | session_stepup_real_db:208-340; step_up_flag_fail_closed:28-59; audit_fixes_real_db:344 | proof bound to person/session/purpose, one-use under parallel, 503 when flag unreadable, OFF path unchanged | admin money actions have no step-up to test | SUSPECTED |
| Login: QR web | security | qr_web_login_real_db:96-462; :321 generated walk of all routes | flag OFF 404; >300 non-allowlisted routes return WEB_SESSION_RESTRICTED; lockout; one-time handover | strong | CONFIRMED (:321) |
| Sessions / refresh | security | session_stepup_real_db:102-195; load_takeover_real_db:123-136; refresh_deadlock_real_db:38 | no false theft sweep, reuse revokes, max 5 live | POST /auth/logout only in master-25/step2/auth_contract: revocation after logout not evidently asserted | SUSPECTED |
| Role isolation (login) | security | worker_login_role_safety_real_db:98-198 | customer number refused by worker login, data kept, no dual accounts under parallel | strong | SUSPECTED |
| Role matrix: admin routes | security | p2_runtime_rbac_matrix:84; item2_role_route_matrix:436 (48 entries) | p2: every admin route 401/403 for no-token/customer/worker/deactivated; admin sub-roles flagged ONLY if 2xx | p2 probes fake ids so a leaked role gets 404 and passes | CONFIRMED |
| Role matrix: customer/worker routes | security | customer-zero-trust-idor:136-455 (real); worker-job-security-idor:125-487 | listed cases 403, no orphan rows | no generated role x route test for /api/v1/worker, /bookings, /payments, /customer | CONFIRMED (grep printRoutes/registeredRoutes: only p2 and qr) |
| Booking create | money | booking_clock_and_reference_real_db:87-167; load_race_and_resilience:261,:306; pilot4_races:195; security_group3:48,:70 | 50 parallel unique refs; coupon limit 1; same key = one booking; server price | cross-customer idempotency key reuse (SR-01) untested on main; PR #49 security1:126,:146 | CONFIRMED |
| Booking hold/confirm (web) | money/security | audit_fixes_real_db:99-217; pilot4_races:178 | nothing booked until app confirm, one booking under double confirm, price rechecked | strong | SUSPECTED |
| Customer confirm service | money | step23:221-264 (mock); cash_payout_integrity:411 (real) | status guards; worker credited and cash netted | guards only against mock | SUSPECTED |
| Cancel (customer) | money | load_takeover:91; cash_payout_integrity:224; step22:280; load_race:224 | six parallel cancels = one refund; refunded amount; payment REFUNDED + ledger DEBIT | cancel after worker arrived (PJ-02) has no policy test | CONFIRMED (step22, cash_payout read) |
| Cancel (worker / admin) | money | cash_payout_integrity:155,:234; gwalior:394; item3_remaining:429 | full refund PROCESSED; command-center cancel refunds | - | CONFIRMED (:155) |
| Reschedule | data/UX | booking_clock...:117; step21 (mock); customer-zero-trust-idor:369 | slot open until start minute; IDOR 403 | step37 tests a local function, not the server; no real-DB test that reschedule keeps price/offer consistent or two reschedules race | CONFIRMED (step37) / SUSPECTED (race) |
| Dispatch auto-offer timeout | data/money | booking_payment_critical_fixes:154-190; cross_process_advisory_lock:110-158 | offer moves to next worker; accept during timeout keeps job; one process runs job | PJ-05 auto-offer shows accepted: no test of what the app is told | SUSPECTED |
| Accept | data | load_race:138 (20 workers); pilot4_races:106,:150; step12 | exactly one wins | one future job blocks other accepts (PJ-04): no test found | SUSPECTED |
| Admin assign / dispatch | data | e2e_pilot_money_assign_noshow:190; item1_smoke:318,:360; step30:287 | assignment + audit row | no admin-assign vs worker-accept race (PJ-06) | CONFIRMED (grep admin assign routes; pilot4_races titles) |
| Admin unassign / reassign | data | step30:358-382 | only 400 on COMPLETED and 403 for customer | NO success test; code always fails from ASSIGNED/EN_ROUTE (admin.controller.ts adminUnassignWorkerHandler -> CONFIRMED not allowed by booking-state.service.ts:13,:15) (PJ-07) | CONFIRMED (grep "/unassign") |
| Decline / worker cancel | data | step10:342; step21:320; step13:223 (all mock) | status codes / mock state | decline with real DB and redispatch not covered | SUSPECTED |
| Worker status steps | money/security | login_and_job_otp_security:240-321; worker_contract (~:185-200); step23:163-209 | start OTP + completion PIN, 3 guesses parallel; earning credit = offered; offline replay not covered | server refusing a queued offline complete (PJ-16) is Flutter side | CONFIRMED (worker_contract) |
| Extra work / quote | money | cash_payout_integrity:204,:256,:493; job_money_writes:62; worker-job-security-idor:295,:414 | balance only after prepaid; no earnings without owner approval; one credit under parallel | customer REJECT path and quote expiry: not seen | SUSPECTED |
| Cash confirm | money | cash_payout_integrity:326-391; pilot4_races:125 | wrong amount/worker refused; parallel = one record and audit | customer "I paid cash" after completion (PJ-11) no test | SUSPECTED |
| Cash settle / void | money | pilot2:187; pilot3:147,:176; pilot4_races:136; admin-day-in-life:462-485 | one settlement per key; never exceed cash held; void stamps voidedAt | void then re-settle / balance restored not asserted; phase3:159 accepts 500 | CONFIRMED (day-in-life, phase3) |
| Cash reconciliation | money | pilot4_real_db:280-349; step17 | per worker per day mismatches, unsettled >24h, CSV masked | strong for report; no action/repair test | SUSPECTED |
| Online payment + webhooks (Razorpay) | money | money_correctness:132-290; booking_payment_critical_fixes:221-316 | real DB status, ledger row, replay, bad signature, amount mismatch | ledger amount/uniqueness not asserted; parallel duplicate webhook not tested | CONFIRMED (money_correctness) |
| YouPI UPI | money | youpi_attack_real_db:132-406; youpi_pilot_real_db | caps, one credit per UTR, kill switch, refunds once | strong | SUSPECTED |
| Refunds (admin) | money | security_refund_lock:118 (real); item1_smoke:418; day-in-life:428 | one of two parallel refunds; OPS/customer 403; DB + audit | /payments/refund over founder limit (SR-02) untested on main (PR #49 security1:172,:186) | CONFIRMED |
| Refund approvals | money | founder_control_layer:620-720 (mock); e2e_pilot_money_assign_noshow:89,:207 (real, money-hub); step44:247-290 | mock refund row count; money-hub approve pays once | /approvals/requests/:id/process never checked against real DB or gateway (SR-03); /approvals/:id/action zero tests; parallel double approval untested | CONFIRMED (grep) |
| Failed refund retry | money | e2e_pilot_money:207; item5_failed_refunds:196 | real: same refund retried, paid once; item5 accepts 200/202/400 | - | CONFIRMED (item5) |
| Mark paid / price override | money | pilot_open_items:153; youpi_attack:207,:248; b12:418 (mock) | UPI excluded | OPS can mark paid / approve price change (SR-04) untested on main (PR #49 :256,:277); mark-paid on cash booking (PJ-09) encoded as 200 | CONFIRMED (b12) |
| Payouts | money | cash_payout_integrity:519-554; e2e_pilot_payout_batch; payout_failed_final:44,:54; step25/26 (mock) | no overdraw in parallel; one status change wins | payout destination change alert/cooling (SR-11) none | SUSPECTED |
| Support tickets | UX/data | customer-support:52-118 (real); pilot_polish:133,:151; step43:108; step15:1293-1321 | create/list/own only | admin PATCH/assign/resolve/escalate only mock or status (step43); no notify-on-reply | SUSPECTED |
| Notifications / FCM | UX | push_uploads_proxy:48-110 | sendPush signing, retry, dead token removal, token takeover | NO test that assign/offer/cancel/reschedule/KYC triggers a push or a notification row for the worker (PJ-01, PJ-03) | CONFIRMED (grep "sendPush\|push.service\|fcm.googleapis\|FCM_": one file) |
| Admin repair actions | money/data | pilot_open_items; youpi_attack:207; day-in-life:476 | mark-paid/failed guards, void | unassign (above), confirm cash for worker / void wrong confirmation (PJ-10) no route test | SUSPECTED |
| Flags / kill switches | money/security | pilot-controls:358,:592; founder_control_layer (BOOKINGS/COD/COUPONS/MAINTENANCE/SIGNUP, mock); admin-feature-flags-view-as:120-170 (mock); youpi_attack:365 | gate returns 503 codes; flag write audited (mock) | online_payments_enabled OFF and emergency_disable_* never exercised; no real-DB "toggle via admin API then booking refused" | CONFIRMED (grep PAYMENTS_SUSPENDED, emergency_disable: 0) |
| Erasure | data | account_erasure_real_db:97-151 | refused while active/cash held; PII gone, accounting stays | restore re-applying erasures (SR-26) none | SUSPECTED |
| Export | data | step72_admin_csv_export; pilot4_real_db:301 | CSV masked, formula escaped, logged (pilot4) | per-user data export: no route/test found | SUSPECTED |
| Uploads / avatar | security | step33:126; push_uploads_proxy:138-157; storage_private_real_db:115-167 | type/size, ownership, signed URL | POST/DELETE /worker/profile/photo: zero tests | CONFIRMED (grep profile/photo) |
| KYC + consent | data/security | kyc_aadhaar_masking_real_db:44-79; admin_playwright_fixes:69 | last-4 only, migration idempotent | worker consent for ID/location not recorded or tested (PJ-23) | SUSPECTED |
| Verify worker (trust) | security | step49:205-230 | asserts hard-coded reliabilityScore 94 | encodes SR-06 fabricated data | CONFIRMED |
| Pilot health | UX/ops | pilot4_real_db:133-225 | 401/403, counts only, read-only, thresholds from config | no alert/push when breached (nothing to test) | SUSPECTED |
| Migrations | data | pilot3:210-281 (ready check); migration_service_dedupe; kyc:79 | 503 when unapplied/stuck; two data migrations idempotent | no test upgrading a populated previous schema (44 migrations); fresh apply is left to CI/scripts | SUSPECTED |


### Flutter, end-to-end and scripts

### Flutter / script test map (origin/main d264ae8). Nothing was run. CONFIRMED = read test/code. No integration_test/ and no Playwright/e2e folder exists (git ls-files).

| flow | risk | tests (file:name) | what they assert | gap |
|---|---|---|---|---|
| Truecaller login | security | truecaller_login_test.dart: flag off/unknown/iOS hidden; 'each failure has its own message'; 'success: the code goes to our server with the server's own state'; 'different state ... not accepted' | UI visibility, messages EN/HI, state check, fake gateway | Good. Native SDK/plugin not exercised. CONFIRMED |
| OTP login | security | auth_contract_parsing_test.dart:93,126 (parse recorded responses); worker_app_test.dart 'verifyOtp never signs in without the server' (:51); customer_login_navigation_test.dart (opens screen) | response parsing; offline = no session | WorkerOtpScreen has no widget test (grep WorkerOtpScreen in test/: 0); no wrong-OTP/429/resend test of the OTP screens' messages (SUSPECTED for customer screens) |
| Step-up | security | step_up_test.dart (flag off/on, cancel, refused proof no loop, dialog messages, 503) | requests, headers, dialog text | Good on client. CONFIRMED |
| QR web login | security | qr_login_test.dart (payload, approve once, expired/429/drop, locked, wrong number) | controller + screens with fake API | Good. qr_web flag OFF covered for panel only |
| Sessions / refresh / logout | security | security_compat_flutter_test.dart:21,96,137,198; worker_honest_actions_test.dart:82,118; customer_session_restoration_test.dart:22-82; production_security_gate_test.dart:30,100 | rotation, retry, cleanup, restore | Customer logout purge covered; force-logout from admin staff not tested in UI (grep force-logout: 0) |
| Role isolation | security | customer_worker_role_isolation_test.dart:17,45,56; customer_no_admin_test.dart; admin_auth_dashboard_test.dart:62,95 | no worker entry; OPS/FINANCE sidebar hidden | :45 only checks AuthUser default role (never feeds role=WORKER); sidebar hiding is not per-action (approve/refund buttons per role untested) |
| Booking create | money | booking_flow_test.dart:66 'Full Service Booking Flow'; cart_checkout_payment_parity_test.dart | reaches "Booking Confirmed!" with every API call but eligibility returning 400 | Passes via FLUTTER_TEST local fallback (booking_summary_screen.dart:406-438): server create failure/success is not distinguished. CONFIRMED |
| Booking hold / confirm | money/UX | audit_fixes_ui_test.dart (hold confirm HOLD_NOT_FOUND ~:77); customer_contract_test.dart:54 price | hold-expired message; price shown = charged | No test of createBookingFromApi timeout + same idempotency key on retry through the screen (grep createBookingFromApi in test/: not found by grep of createBooking*Backend/Remote; SUSPECTED) |
| Cancel | money | customer_web_booking_actions_test.dart:32,40 (buttons/fee text); e2e_defect_regression_test.dart:56 and arrival_noshow_tracking_test.dart:106 (`isA<Function>`) | which buttons show; method exists | No test of server-refused/offline cancel: cancelBookingOnBackend returns fake success under FLUTTER_TEST (booking_repository.dart:1014-1019). CONFIRMED |
| Reschedule | money/UX | booking_reschedule_test.dart:49-373 | local conflict rules, modal calls through | Server failure = success under FLUTTER_TEST, and in release statusCode 0 or 404 is also success (booking_repository.dart:1291-1299). Product bug, no test can catch it. CONFIRMED |
| Offers / accept / decline | UX/money | worker/worker_honest_actions_test.dart:43,51,58,66,129; worker/batch3_offer_completeness_test.dart | refused/failed accept not shown accepted; double tap one result | Offer expiry countdown/timeout screen behaviour SUSPECTED untested; admin reassign: admin_bookings_center_phone_test.dart:68 (search only, not the POST) |
| Worker status steps | UX/money | worker_app_test.dart:273,280 (no server); worker_arrival_refusal_test.dart:56,76,86; worker/phase3_offline_replay_test.dart:9 | local status change; arrival refusals; queue replay | startTransit server refusal (403/409) untested and code queues it and shows en route (worker_repository.dart:914-950, no _isServerRefusal). CONFIRMED. startTask/completeTask refusal/wrong PIN: no test found (grep startTask|completeTask: only happy path) |
| Extra work / quote | money | extra_work_quotes_card_test.dart:49,55; worker_daily_use_features_test.dart:50,55; worker/item1_specific_feature_tests.dart:79 | approve + balance offer; offline create returns null | Customer reject, approve failure/409, double-tap approve: not covered (only 2 card tests). CONFIRMED |
| Cash confirm / settle | money | cash_confirmation_test.dart:18-120; admin_cash_collection_phone_test.dart:48; worker/worker_completion_sheet_test.dart:43 | one request, same key on retry, offline fails, admin amount bounds and reason | Good. Screen wiring is checked only by source-string match (:66,:119) |
| Online pay / YouPI | money | youpi_choice_test.dart; payment_repository_config_test.dart; payment_repository_dev_web_test.dart; payment_cancellation_test.dart:8 | flag on/off, disclosure; key resolution; simulated result | Real Razorpay success/failure callbacks and server verify failure not tested; processPayment returns success under FLUTTER_TEST when server order is missing (payment_repository.dart:303-317). switchToCash failure path untested (grep switchToCash in test/ SUSPECTED) |
| Refunds / approvals (admin) | money | item5_failed_refunds_test.dart:188-224 | FAILED row, Retry calls repo once | approveRefund/reject, approvePayoutBatch, AdminCashRefundsDialog, AdminApprovalEngineView: no test invokes them (mock only overrides; grep AdminCashRefundsDialog|AdminApprovalEngine: 0). CONFIRMED |
| Support tickets | UX | support_ticket_test.dart:11-82; worker_kyc_support_ui_test.dart:24,37 | model, unsent ticket is error; render | Admin reply/resolve and AdminLogComplaintDialog untested (grep: 0); worker ticket send failure untested (SUSPECTED) |
| Notifications / FCM | UX | customer_notifications_test.dart:27; worker/batch5_notifications_permissions_test.dart:37,75; worker_startup_test.dart:34,48 | list/read; worker payload routing; startup order | CustomerFcmService and token registration: no test (grep CustomerFcmService|fcm-token: 0). CONFIRMED |
| Admin repair actions | money/data | item5 retry refund only | one retry call | force-status, delivery-log retry, integration/webhook retry, force-logout: no test (grep forceStatus|force-status|Force Status|reassignBooking: 0). CONFIRMED |
| Feature flags | UX/money | customer_contract_test.dart:86; admin_feature_flags_test.dart:24-66; youpi/truecaller/step_up/qr tests | value reaches service; admin modules hidden | Kill-switch getters (newBookingsEnabled, onlinePaymentsEnabled, emergency*Disabled) are used by NO UI in lib (grep outside feature_flag_service.dart: 0); only maintenance banner notifier is wired, and no widget test of the maintenance screen (test asserts notifier only). CONFIRMED |
| Erasure / deletion | data | batch2_customer_gap_test.dart:90 (dialog shown); worker/batch8_field_readiness_test.dart:10 | dialog opens | Confirm -> DELETE, failure message, purge: untested (grep deleteAccount(|requestAccountDeletion in test/: 0). CONFIRMED |
| Uploads / avatar | data | upload_content_type_test.dart; flutter_contracts_test.dart:152-230; worker_registration_photo_test.dart (source strings); review_photo_upload_test.dart (constants only) | content type, avatar refusal/offline | Review photo upload/size/type rejection never executed. CONFIRMED |
| KYC consent | data/legal | worker_kyc_support_ui_test.dart:9; admin_kyc_workers_test.dart; worker_signup_refusal_test.dart:50,63 | render; rejection reason; online refused | No test of consent capture (grep kyc.*consent|consentAccepted in lib+test found nothing); consent UI existence SUSPECTED missing |
| Deploy / backup / restore / bootstrap | data | none for deploy/staging/*.sh except local_check.sh + image_checks.sh via .github/workflows/docker-smoke.yml (CI blocked); backend/tests/backup-restore.test.ts covers backend/scripts/*.ts, not the .sh | - | backup.sh, backup_offsite.sh, restore-test.sh, deploy_update.sh, rollback.sh, migrate.sh, bootstrap_server.sh, server_env_check.sh, ops_lib.sh, monitor.sh, install_monitoring.sh: no test/check reference. CONFIRMED (grep of basenames in .github, local_check.sh, scripts/ci, backend/tests, test) |
| Release / ops scripts | security/UX | scripts/staging/selftest/fake_staging.mjs (manual, for smoke.*; nothing runs it automatically) | - | scripts/release/*.ps1 (8) and scripts/ops/*.ps1 incl. kill_switch.ps1: no test. CONFIRMED |

## 2. Test quality: tests that would not fail

### Backend

### Backend test quality (read, not run). Paths relative to backend/tests.

#### Would a real bug pass?
| file:line | problem | why a real bug would pass | conf |
|---|---|---|---|
| security_group2_duplicates_races.test.ts:224-275 | "parallel cancel+accept / double accept / pay+cancel" call a vi.fn-mocked transitionBookingStatus | only tests the mock; removing row locks changes nothing | CONFIRMED |
| security_group2...:297-371 | DB unique, atomic coupon, coupon reversal: test calls its own mocks | no server code executed | CONFIRMED |
| security_group2...:373-421 | refund single-shot / amount cap / lock set are local arithmetic and a local Set | refund cap can be deleted from src and stays green | CONFIRMED |
| security_group2...:464-527 | webhook HMAC, replay, forged, amount check re-implemented inside the test | webhook verification could be removed | CONFIRMED |
| security_group2...:276 | "SELECT FOR UPDATE" only checks $executeRaw was called | any raw call (wrong SQL, no lock) passes | CONFIRMED |
| security_group2...:114-175,:428-462 | getIdempotencyRecord looked up by bare key, no user | encodes SR-01 (global keys) | CONFIRMED |
| step37_booking_reschedule.test.ts:17-70 (whole file) | tests a rescheduleBooking() defined in the test; no src import; fixed "today"=2026-09-01 (:48) | server reschedule can be broken | CONFIRMED |
| step35, step38, step39, step40, step41 *.test.ts | no src import at all | same class: cannot fail on server change | CONFIRMED (grep for src import); bodies not read |
| founder_control_layer.test.ts:620-712 | mock prisma; SuperAdmin approval asserted by one row in mockPaymentRefunds | admin.routes.ts process handler writes a PROCESSED refund with fake appr_rfnd_ id, no gateway, .catch(()=>{}) and still executed:true; test encodes SR-03 | CONFIRMED |
| step44_admin_indexes_21_25.test.ts:278-290 | approves seeded in-memory id app_req_101, asserts only status | no money effect checked | CONFIRMED |
| step44...:277 | expects 400 SELF_APPROVAL_DENIED; the only code path I found returns 403 (admin.routes.ts:1476) | either failing or passing for a reason not found: run it | SUSPECTED |
| step49_customer_five_features.test.ts:205-216 | asserts isIdentityVerified true, reliabilityScore 94 | 94 is hard-coded (customer-profile.controller.ts:603); encodes SR-06 | CONFIRMED |
| b12_ops_people_console.test.ts:418-435 | mark-paid on COD/PENDING booking expects 200, replay note only (mock) | encodes PJ-09 fake success; no payment row checked | CONFIRMED |
| p2_runtime_rbac_matrix.test.ts:~140-158 | disallowed admin role fails only if response is 2xx, with fake ids | missing permission check returns 404/400 and passes (OPS/FINANCE leak) | CONFIRMED |
| security_group3_pricing_auth.test.ts:88-312 | ownership helper with mocks only | proves helper, not that routes call it | CONFIRMED |
| phase3_coupons_cash_collection.test.ts:159-161 | over-settle expects [400,500], code checked only if 400; nonexistent worker id | crash counts as rejection | CONFIRMED |
| phase3...:236,:245 | FINANCE access expects [200,500] | endpoint can 500 for finance | CONFIRMED |
| phase3...:94-95 | [201,409,500], rest inside if(201) | assertions skipped on failure | CONFIRMED |
| item5_failed_refunds_alert_retry.test.ts:196-207 | "retry returns 200 or 202" also accepts 400 | retry can be completely broken | CONFIRMED |
| security_refund_lock.test.ts:118-165 | good (real, two apps), but ADMIN token carries a CUSTOMER userId and amount under limit | does not cover limit (SR-02) | CONFIRMED |
| money_correctness.test.ts:160-165 | ledger only "not null" | wrong amount or duplicate entry passes | CONFIRMED |
| money_correctness.test.ts:314-316 | expired >= 1 on a shared DB | another stale row satisfies it; own booking not checked | CONFIRMED |
| step22_arrival_noshow_refund.test.ts:~298-303 | ledger DEBIT "not null", amount unchecked | wrong debit passes | CONFIRMED |
| item1_pilot_critical_mutations_smoke.test.ts:460 | refunds length >= 2 | duplicate third refund passes | CONFIRMED |
| b0_foundation.test.ts:83,:101,:120,:131,:145,:154; b2:140 | accept 200 or 500 | any crash passes | CONFIRMED |
| production-4-issues-batch2.test.ts:147-175 | [403,404] on a nonexistent booking id | ownership check can be removed, 404 still | CONFIRMED |
| step25 :224 / step26 / step29 / step24 / b6 / b17 | money flows on mock prisma | SQL, locks, constraints, BigInt behaviour untested; b6 (39/91 expects are status) | CONFIRMED mock (counts); impact SUSPECTED |
| b6_money_hub.test.ts:~566 | maker-checker step wrapped in if (ref) | invariant silently skipped if mock lookup misses | SUSPECTED |
| step26...:176-240 | payout lifecycle depends on earlier it() blocks (shared mock state) | order-dependent | SUSPECTED |

Good (would fail if broken): cash_payout_integrity, pilot2/3/4*_real_db, youpi_attack/pilot, load_takeover, account_erasure, session_stepup, qr_web_login.

#### Shared state / hard-coded ids
| file:line | problem | conf |
|---|---|---|
| youpi_attack_real_db.test.ts:114; youpi_pilot_real_db.test.ts:139 | deleteMany({}) on youpiObserverState (global wipe) | CONFIRMED |
| item5_failed_refunds_alert_retry.test.ts:~40-110 | fixed ids/phones +91900000005x upsert; second run accumulates refunds on PAYMENT_ID | CONFIRMED |
| phase3...:~150,~170 | fixed idempotency keys 'idemp_over_settle_test', 'zero_amt_key' | CONFIRMED |
| security_refund_lock.test.ts | fixed referralCode RACE123 and fixed phone | CONFIRMED |
| ~106 files | literal +9190000000xx / 99999xxxxx / 98765xxxxx phones (mix of mock and real) | SUSPECTED (grep count) |
| vitest.config.ts | fileParallelism:false: suite relies on serial execution | CONFIRMED |

#### Clock/random phones and codes (TEST_HYGIENE_TODO class)
- 92 lines build tags/phones/refs from Date.now(); 37 use only last 4-6 digits (collide with leftovers every 10s-17min). CONFIRMED (grep). 560 Date.now() uses in total; 45 Math.random.
- Worst: customer_golden_path_e2e:11 (4 digits); cross_app_lifecycle_e2e:13; customer-zero-trust-idor:14; money_correctness:13; load_race_and_resilience_real_db:37,141,177,227,262; phase3:75; qr_web_login:19; race_safety_two_connections:23; step12:14; step14:14; step16:23; session_stepup:17; security/item1:27; security_scan_abuse_headers:31; item2_role_route_matrix:138.

#### Timing / date flakes
| file:line | pattern | conf |
|---|---|---|
| youpi_attack_real_db:186 | sleep 700ms to force interleaving; on slow machine the race is not exercised (false pass) | CONFIRMED |
| pilot4_races_real_db:188 | sleep 900ms waiting for a hold to expire | CONFIRMED |
| load_takeover_real_db:43-57 | pg_sleep(3) + sleep 300/400 with 100ms tx timeout | CONFIRMED |
| cross_process_advisory_lock:45,:176 | 15s guard, 700ms sleep | CONFIRMED |
| step72_admin_csv_export:82,:106,:142; admin-day-in-life:524; admin_unsaved_tools:65; worker_eligible_query_count:45; backend-resilience:465 | fixed 20-100ms sleeps for background writes | CONFIRMED |
| pilot3_real_db:~338 | wall-clock < 2500ms | CONFIRMED |
| p2_runtime_rbac_matrix:~165 | 240s timeout, ~55s normal | CONFIRMED |
| contract_management:88-89 | endDate 2027-02-28: possible time bomb from March 2027 | SUSPECTED |
| b12:107,:333; step15:~1698 | 2026-12-25 literal (2 days away); past after that | SUSPECTED (no past-date check seen in controller) |
| customer-zero-trust-idor:375,:477; security_group1:311; step21:375 | past literal dates; pass only if refused for another reason first | SUSPECTED |
| 168 process.env assignments across tests | leakage between tests if not restored | SUSPECTED |


### Flutter

### Flutter money/auth tests that would not fail if the code broke (main d264ae8, read, not run)

| sev | file:line | why it cannot fail | fix |
|---|---|---|---|
| P1 | test/booking_flow_test.dart:66 with lib/features/booking/presentation/booking_summary_screen.dart:406-438 | every API call except eligibility returns 400, yet "Booking Confirmed!" is asserted: test-only local fallback. CONFIRMED | inject a server-success mock; add a failure case expecting no confirmation; remove FLUTTER_TEST branch |
| P1 | lib/features/booking/data/booking_repository.dart:1014-1019, :1291-1299; payment_repository.dart:303-317; review_order_screen.dart:194-210; customer_web_booking_view.dart:487-545,648-670 | production code turns failure into success when FLUTTER_TEST: failure paths untestable. :1294-1299 also treats statusCode 0/404 as rescheduled in release. CONFIRMED (first two; others: branch exists, effect SUSPECTED) | delete branches; inject fake client |
| P1 | test/arrival_noshow_tracking_test.dart:106-118; test/e2e_defect_regression_test.dart:56-59 | `expect(repo.method, isA<Function>())`: compile check only; name claims "backend-first cancel" | MockClient: 500 -> status unchanged |
| P1 | test/security_group2_idempotency_test.dart:117-139 | builds header maps inside the test and asserts them; no app code involved. CONFIRMED | capture real request headers |
| P1 | test/security_group2_idempotency_test.dart:36-112; test/phase2a_booking_safety_test.dart:131 | idempotency of local in-memory createBooking, not the server request | assert X-Idempotency-Key reused across two HTTP attempts |
| P2 | test/payment_cancellation_test.dart:8,50 | pay-on-completion and forced simulated failure; local cancel sets 'Refund Processing' itself. No server | test processPayment with mocked order/verify failure |
| P2 | test/worker_app_test.dart:59 'rejects invalid OTP' | no server at all, so ANY OTP is rejected. CONFIRMED | MockClient returns 401 for wrong, 200 for right |
| P2 | test/worker_app_test.dart:157-169, :273-285 | accept/start/complete/earnings on mock tasks with unreachable or absent server; passes because failures are queued. CONFIRMED for startTransit | assert request sent; 409 -> status unchanged |
| P2 | test/worker_app_test.dart:303,309,315 | isNotNull / length unchanged | assert parsed content |
| P2 | test/worker_daily_use_features_test.dart:50 | `isA<List>` of a no-server fetch | mock a response |
| P2 | test/admin_money_hub_view_test.dart:475,491,507,524-528 | `A.evaluate().isNotEmpty || find.textContaining('Coupon'/'Sync'/'Revenue'/'Financial')`: the tab title satisfies it | assert data values from a fake repo |
| P2 | test/features/admin/b6_money_hub_test.dart:33; b3_bookings_center_test.dart:28; b2_catalog_pricing_test.dart:51 | only takeException isNull | assert error text + Retry |
| P2 | test/cash_confirmation_test.dart:66-74,119-122 | greps source text for wiring; behaviour change keeping the string passes, rename fails | widget test tapping the button |
| P2 | test/worker_registration_photo_test.dart:8-17 | source-string checks (behaviour partly covered in flutter_contracts_test.dart:179-230) | drop or convert |
| P3 | test/review_photo_upload_test.dart:6-25 | constants, exception message, singleton; validation never run | call upload with 6 MB / .gif |
| P3 | test/customer_worker_role_isolation_test.dart:45 | never supplies role WORKER, so "cannot be coerced" is not tested (fromJson without role) | pass role: 'WORKER' and check rejection (session test :82 in restoration covers part) |
| P3 | test/admin_rbac_widget_test.dart:6 | client preset lists only; not what server enforces or which buttons show | per-role button visibility test |
| P3 | DateTime.now() as booking date: booking_reschedule_test.dart:62-386, phase2a_booking_safety_test.dart:74-222, customer_web_booking_actions_test.dart:58 | wall-clock dependent near midnight/slot edges. SUSPECTED flaky | fixed clock |
| P3 | shared singletons (BookingRepository/WorkerRepository.instance) without full reset in payment_cancellation_test.dart, phase2a_booking_safety_test.dart | order dependence within a file. SUSPECTED | clearAll in setUp |

Good (would fail if broken): cash_confirmation_test.dart:18-117, step_up_test.dart, qr_login_test.dart, truecaller_login_test.dart, admin_cash_collection_phone_test.dart, worker_honest_actions_test.dart, security_compat_flutter_test.dart.

## 3. Untested or lightly tested code

### Backend

### Untested backend (origin/main d264ae8; read-only, no tests run)
Paths are under backend/. ac=src/controllers/admin.controller.ts, ar=src/routes/admin.routes.ts. "Hit" means a test sends a request; it may use mock Prisma or only assert a denial.

#### 1. Routes with no request (CONFIRMED by script a script; money/auth rows re-grepped in tests/)
About 1,030 routes, about 222 never requested (heuristic count). By file: admin.routes 48/388, catalog-pricing 31/47, b17 27/59, b16 21/37, worker.routes 19/118, b15 19/35, advanced-admin 8/27, workers-360 7/18, governance 6/24, inventory 5/6, customers-360 5/17, attendance 4/6, money-hub 3/33. Full list: a scratch list (youpi-admin template routes not extracted; they are tested).

| Kind | Route | file:line |
|---|---|---|
| money | POST payments/retry | src/routes/payment.routes.ts:46 |
| money | POST admin/approvals/:id/action (tests use /requests/:id/process) | ar:1613 |
| money | POST admin/loyalty/adjust (only adjust-points tested) | ar:648 |
| money | POST bookings-center/:id/price-adjust/:adjId/approve | src/controllers/bookings-command-center.controller.ts:1032 |
| money | PATCH vendors/bills/:id/pay, POST vendors/bills | src/controllers/b15-admin.controller.ts:447,438 |
| money | POST workers-360/:id/payout-hold, .../payout-methods/:methodId/verify | src/controllers/workers-360.controller.ts:726,483 |
| money | PATCH money-hub/invoices/:id/mark-sent | src/controllers/money-hub.controller.ts:938 |
| money | PATCH peak-pay/rules/:id; surge-rules PATCH/DELETE; services import | ar:605; catalog-pricing:684,712,984 |
| auth | POST staff/:id/force-logout, staff/bulk-disable-tests (preHandler requireAuth only) | ar:559,561 |
| auth | PATCH admin/workers/:id/sessions/revoke (customers variant is tested) | ar:525 |
| auth | workers-360/:id/force-logout, reset-device | workers-360:745,763 |
| auth/PII | POST governance/pii-reveal; PATCH/DELETE governance/roles/:id; DELETE ip-allowlist/:id | governance.controller.ts:412,192,220,326 |
| repair | queue/dlq/:id/retry, dlq/purge | ar:547,548 |
| repair | bookings-center/:id/redo, /escalate | bookings-command-center:1402,1437 |
| repair | PATCH admin/support/tickets/:id | ar:707 |
| stock | inventory parts create/adjust, worker/job-materials | src/routes/inventory.routes.ts:15,16,18 |
| worker | POST worker/sos/:id/resolve; schedule/breaks; certificates DELETE; profile photo | src/routes/worker.routes.ts:291,277,272,298 |

#### 2. Services (CONFIRMED import grep)
- Zero tests import most services, but many run through HTTP tests (session, worker-balance, booking-cancellation, request-idempotency, pilot-health, cash-reconciliation, youpi-reconciliation).
- No src importer and no test (dead code, SUSPECTED): most `fetch*Dashboard` services, security-hardening, payment-gateway-abstraction.
- Live with thin cover (SUSPECTED): worker-earnings (only worker_earnings_transactions mentions earnings fields); cache-queue-management purge (routes above unhit).

#### 3. Error branches
- CONFIRMED BUG, untested: price-adjust approve `catch` returns `success:true, "Price adjustment approved"` after any failure (bookings-command-center.controller.ts:1070-1072). The adjustment can be APPROVED with the booking total unchanged; no transaction. It also does not check adjustment.bookingId = id (read 1045-1055). PR #49 tests the ownership/role side.
- Same pattern, non-DB errors fall to in-memory success (SUSPECTED per route): catalog-pricing:254-718, workers-360:257-519, bookings-command-center:401-823. rethrowIfDatabaseError limits this to non-DB errors.
- Swallowed reads that return empty/zero as success: worker.controller.ts:4449-4863, 6439-6448; customer-profile.controller.ts:309,392.
- No test mentions storage-not-configured/upload failure (grep StorageNotConfigured|STORAGE_(NOT_CONFIGURED|UNAVAILABLE)|UPLOAD_FAILED: 0).
- Codes never asserted (controllers/services money grep): GATEWAY_PAYMENT_MISSING, MANUAL_REFUND_REQUIRED, REFUND_FAILED_BOOKING_CANCELLED, REFUND_METHOD_UNSUPPORTED, BILL_CLOSED, ALREADY_VOIDED, SLOT_CONFLICT, SLOT_UNAVAILABLE, BOOKING_CHANGED, IDEMPOTENCY_CONFLICT.
- Covered: OTP send failure, DB outage 503, step-up unavailable.

#### 4. Flags (CONFIRMED by grep; "OFF/ON" means a test sets it)
| Flag | Status |
|---|---|
| login_qr_web, login_step_up, login_truecaller, payment_youpi, late_fee_cash, unsaved_tools | tested via constants (QR, step-up, youpi OFF paths read) |
| platform controls bookings/cod/coupons/workerSignup/maintenance | OFF tested (founder_control_layer 371-491) |
| new_bookings_enabled | only pilot_check report and admin toggle; booking refusal via the flag not found |
| online_payments_enabled, emergency_disable_payments | no PAYMENTS_SUSPENDED assertion anywhere: OFF untested |
| emergency_disable_bookings, emergency_disable_coupons | no test |
| rescheduling/reviews/chat/referrals_enabled | no test; src grep finds no reader apart from the admin list, so toggles may do nothing (SUSPECTED) |
| KILL_SWITCH_ACTIVE | ON tested (pilot-controls-drafts-privacy:592) |

#### 5. Migrations (CONFIRMED)
- Fresh DB: ci.yml:67 `migrate deploy` (CI currently billing-blocked). No `migrate diff` drift check in .github or scripts.
- Upgrade with old data: only service de-dup (migration_service_dedupe.test.ts) and Aadhaar masking. pilot3 covers readiness on missing/stuck migrations.
- Untested on data: 20261124170000_schema_gap_fill (changes worker_payment_methods PK/id types); 20261214090000 bank encryption upgrade not found (SUSPECTED).
- Two folders share timestamp 20261219100000.

#### 6. Concurrency
Race tests exist: accept, cash confirm/settle, booking replay, coupon, refund approve/request/retry, payout batch create/mark-paid/item fail, payout status, youpi, QR, web-hold confirm, late-fee paid.
No race test found (grep of Promise.all blocks, CONFIRMED absent there; SUSPECTED overall): price-adjust approve, approval process/action, wallet-adjust, loyalty adjust, financial-adjustments (sequential duplicate only), money-hub payments/:id/mark-paid, no-show-resolve, reschedule, extra-work quote approval, admin assign vs worker accept.

#### 7. Role matrix (CONFIRMED by reading)
| Test | Covers | Misses |
|---|---|---|
| p2_runtime_rbac_matrix | admin routes from printRoutes; no-token, customer, worker, deactivated; SUPER/ADMIN/OPS/FINANCE/STAFF | regex at line 56 needs the full path on one tree line, so nested children (`/:id`...) are skipped: reproduction with fastify 5.12.7 and the source route list captured 416 of 766, missing 350 (105 money/staff-like, incl. refund approve, payout mark-paid, staff permissions). Leak flagged only on 2xx (400/404 passes); SUPPORT, CONTENT not checked |
| item2_role_route_matrix | ~40 listed admin routes, 9 identities | everything else; no SUPPORT/CONTENT |
| admin/item5 | ~14 routes | rest |
| admin_complete_rbac_matrix | 10 routes, incl. SUPPORT | rest |
| security/item1 sweep | every `:param` route via app.registeredRoutes, one token each | asserts only <500 and no Prisma text, not authorization |
| rbac_matrix, rbac runner | helper functions only | no HTTP |

No generated matrix for non-admin routes (worker/customer/payment): grep registeredRoutes|printRoutes finds only p2, item1 and security_route_level (schema audit). Fix for p2: iterate app.registeredRoutes and fail on anything but 403.


The full list of routes never requested is not copied here; the count is heuristic.

### Flutter and scripts

### Untested Flutter screens and script gaps (main d264ae8)
Method: every lib/**/*_{screen,view,dialog,sheet}.dart; widget class names grepped as whole words in test/**/*.dart. 258 files, 137 with no class named in any test. Caveat: a name match is not proof of testing, and a view reached only through AdminShell by menu tap would count as unreferenced.

#### Priority (money/auth/booking), CONFIRMED by grep
| P | screen | risk | note |
|---|---|---|---|
| 1 | booking/presentation/select_schedule_screen.dart (SelectScheduleScreen, 667 lines) | money | only traversed by title text in booking_flow_test.dart, never named |
| 1 | worker/presentation/worker_otp_screen.dart | auth | catch at :100 untested |
| 1 | admin/presentation/admin_cash_refunds_dialog.dart | money | records refunds owed/paid |
| 1 | admin/presentation/admin_youpi_dialog.dart | money | admin enters UTR; catches :30 (silent), :77, :217 |
| 1 | admin/presentation/admin_approval_engine_view.dart | money/security | processApprovalRequest :131; catch :47 silent |
| 1 | booking/presentation/payment_receipt_screen.dart | money | catches :39, :81 |
| 2 | worker/presentation/worker_registration_screen.dart | auth/data | catches :55,:57,:228; only source-string tests |
| 2 | worker/presentation/worker_customer_no_show_screen.dart | money | |
| 2 | admin/presentation/admin_financial_settlement_view.dart, admin_tax_reconciliation_view.dart, admin_revenue_leakage_view.dart | money | |
| 2 | admin/presentation/admin_recovery_view.dart (691) | data | catch :59 |
| 2 | admin/presentation/admin_log_complaint_dialog.dart, admin_customer_safety_sos_view.dart | UX/safety | |
| 2 | admin/presentation/admin_platform_settings_view.dart, admin_feature_flags_view.dart | security | admin_feature_flags_test.dart tests sidebar gating, not this view |
| 3 | customer_web/views/customer_web_{home,catalog,profile}_view.dart; worker_activity_view.dart; worker_verification_summary_screen.dart; profile/referral_screen.dart; core/widgets/load_failed_view.dart | UX | |

#### Error mapping / catch branches
| item | status |
|---|---|
| core/network/user_message.dart | covered: user_message_test.dart:13,26 |
| api_client.dart:157-182 timeout/no-network/500 mapping | no direct test found by grep statusCode 408/500 in test/ (SUSPECTED) |
| booking_repository.dart (53 catch/onError), admin_money_hub_repository.dart (29), admin_bookings_center_repository.dart (14), admin_support_safety_repository.dart (14) | failure branches largely untested; test-env branches make several untestable (CONFIRMED for cancel/reschedule) |
| startTransit / startTask / completeTask server refusal | untested (CONFIRMED happy path only) |

#### Scripts with no test or check (CONFIRMED: basename grep in .github, scripts/ci, local_check.sh, backend/tests, test)
| script | risk |
|---|---|
| deploy/staging/{backup,backup_offsite,restore-test}.sh | data loss |
| deploy/staging/{deploy_update,rollback,migrate}.sh, ops_lib.sh | outage/data |
| deploy/staging/{bootstrap_server,server_env_check}.sh | security |
| deploy/staging/monitoring/{monitor,install_monitoring}.sh | pilot blind spot |
| scripts/release/{build_all,build_apks,build_web,go_nogo,preflight_release,make_keystore,make_release_bundle,setup_local_secrets}.ps1 | wrong/unsigned build, secrets |
| scripts/ops/{kill_switch,pilot_daily,ops_common}.ps1 | kill switch may not work on the day |
| no shellcheck / bash -n / PSScriptAnalyzer anywhere in .github or scripts | syntax errors found only on the server |

## 4. What the founder would see on pilot day

### Pilot-day observability (origin/main d264ae8, read-only static trace; nothing run)

Paths: B/ = backend/src/, A/ = lib/features/admin/presentation/. CONFIRMED = read in code; SUSPECTED = inferred.
Verdict: VISIBLE = the founder is told or it is on a screen he opens daily; HARD-TO-SEE = the data exists but he must hunt; INVISIBLE = no trace of the failure.

#### 0. What can actually alert the founder (CONFIRMED)

| channel | what it covers | limits |
|---|---|---|
| deploy/staging/monitoring/monitor.sh (Telegram/email, every 1 min) | health, ready, disk, containers, restarts, cert, backup (CHECKS line) | Infra only. No app event, 5xx, SOS, OTP, push, booking or cash. With no channel configured, log file only. Weekly self-test. |
| B/services/pilot-health.service.ts, 8 triggers | p0_manual (never trips, value null), cash_mismatch_today, cash_mismatch_amount_today, cancel_fail_first20, cancel_fail_last24h, worker_complaints_today, login_fail_truecaller_15m, login_fail_otp_15m | Pull only, via scripts/ops/pilot_daily.ps1. No push, no admin screen (grep "pilot-health|pilotHealth" in lib/: 0). |
| GET /admin/alerts (B/routes/admin.routes.ts:4673), shown on A/admin_dashboard_view.dart:80 | worker SOS, low rating, failed payment, failed refund, KYC>24h, past-end SLA | No customer SOS. No timer on the dashboard: seen only on open or refresh. |
| Admin bell (B/controllers/b15-admin.controller.ts:40-95) | past-end SLA, failed payment, low rating, cash over limit, KYC, pending refund/payout | No SOS or tickets. Low-rating query uses `rating` (field is `score`, schema.prisma:810), error swallowed (b15:44,58). Cash-over-limit reads workerProfile.cashInHandPaise, which nothing in src writes (b15:65). Count refreshes only on init. |
| Dashboard "Today" tiles (B/controllers/admin.controller.ts:355-426) | unassigned, late, open SOS, cash due, KYC, ticket SLA breaches | App-created tickets get no slaDeadline (B/controllers/customer-support.controller.ts create; schema.prisma:897 no default), so they never count as breaches. |
| Cash reconciliation (/admin/cash-collection/reconciliation) | JSON/CSV | No Flutter caller (grep in lib/), although pilot_daily.ps1 step 5 says "Admin > Cash reconciliation". |

#### 0b. Safety and pilot-health holes found while verifying (not in PJ list)

| id | finding (CONFIRMED) | verdict |
|---|---|---|
| OB-1 | Worker SOS "SMS/WhatsApp" is a stub: DefaultSosAlertProvider returns true and sends nothing (B/services/sos-alert.service.ts:13-24). setSosAlertProvider has no caller (grep B/). The worker is told "FixKaro Operations alerted" and the audit WORKER_TRIGGERED_SOS stores delivered:true (B/controllers/worker.controller.ts:6258-6310). | INVISIBLE unless the dashboard is opened |
| OB-2 | Customer SOS: one error log + CUSTOMER_SOS_RAISED audit, no SMS or push (B/controllers/customer-sos.controller.ts:45-58). Not in /admin/alerts or the bell. Visible only in the "Open SOS" tile and Issues > SOS tab. | HARD-TO-SEE |
| OB-3 | SOS tab shows a fabricated ACTIVE incident "Priya Verma" when there are no real ones, with no environment check (B/controllers/support-safety.controller.ts:609-627). | misleading |
| OB-4 | OTP SMS outage cannot trip login_fail_otp_15m: a failed send deletes the otpVerification row (B/controllers/auth.controller.ts:286-288) and the trigger counts only rows (pilot-health.service.ts:75-80). | INVISIBLE to triggers |
| OB-5 | Raw phone number in info log: request.log.info({ phone }) at B/controllers/auth.controller.ts:295; redact list has only body.phone (B/app.ts:90-130). | PII leak |

#### 1. PJ-01..PJ-45

Unless noted, a failed request leaves only the generic Fastify request log (status code) or `request.log.warn` at B/app.ts:442 for thrown errors.

| id | scenario | log | audit | screen | alert | verdict |
|---|---|---|---|---|---|---|
| PJ-01 | Worker never gets new job (FCM off or failing) | B/server.ts:57 once at start (production, FIREBASE unset). Send failures: none (B/services/push.service.ts:56-72) | none for push; WORKER_DISPATCH_ASSIGNED / WORKER_REASSIGNED only | A/admin_live_dispatch_board_view (unassigned, late only) | none; pilot-health has no push field | INVISIBLE (cause); HARD-TO-SEE (effect) |
| PJ-02 | Cancel after worker arrived | none | BOOKING_STATUS_TRANSITION; WORKER_ARRIVED earlier | A/admin_bookings_center_view history | only cancel_fail_* share | HARD-TO-SEE |
| PJ-03 | Worker not told of cancel/reschedule/reassign (reassign records push DELIVERED, B/controllers/bookings-command-center.controller.ts:644) | none | the change is audited; the missing push is not | history shows the change; fake "DELIVERED" | none | INVISIBLE |
| PJ-04 | Future job blocks all accepts (409 WORKER_ALREADY_BUSY, worker.controller.ts:1256) | request log 409 only | none | booking just stays unassigned | none | INVISIBLE (reason) |
| PJ-05 | Auto-offer shown accepted, reclaimed in 5 min | B/jobs/scheduler.ts:~160 info "Assignment timeout job completed" (count) | WORKER_REASSIGNED / DISPATCH_OFFER_RELEASED | history | none | HARD-TO-SEE |
| PJ-06, 08 | Admin assign/override overwrites worker | none | ADMIN_WORKER_ASSIGNED (admin.controller.ts:545), MANUAL_OVERRIDE_REASSIGN_WORKER (admin.routes.ts:4659); old worker's acceptance not flagged | history | none | HARD-TO-SEE |
| PJ-07 | Unassign always fails | request log / warn | none | error snackbar to founder | none | VISIBLE (to the person clicking) |
| PJ-09 | "Mark paid" on cash is fake success | none | BOOKING_MARKED_PAID / MANUAL_OVERRIDE_* even though nothing changed (bookings-command-center.controller.ts:1489) | shows success | none | INVISIBLE |
| PJ-10 | No admin cash confirm/void; wrong confirmation is final | none | WORKER_CONFIRMED_CASH_COLLECTION (cash-collection.controller.ts:670) | A/admin_money_hub_view tab 4 (balances, no repair) | cash_mismatch_* only for amount or claimed-cash cases | HARD-TO-SEE |
| PJ-11 | Customer "I paid cash" not recorded after completion | none | none (early return, cash-collection.controller.ts:466-477) | none | cash_mismatch_* cannot see it | INVISIBLE |
| PJ-12 | "Payment due" after paying | none | cash confirm audit only | admin shows paid | only a support call | INVISIBLE (the display bug) |
| PJ-13 | Money Hub shows Rs 0 | none | none | A/admin_money_hub_view shows 0, no warning | none | HARD-TO-SEE |
| PJ-14, 27, 28, 29, 31 | Loss-making price, GST/rounding, commission, offset over cap | none | booking/settle audits (SETTLE_CASH_COLLECTION) | amounts only, no margin warning | none | HARD-TO-SEE |
| PJ-15 | Accepted worker goes silent | none | WORKER_ACCEPTED_JOB only | dashboard "Late Jobs"; board issuesQueue covers unassigned + ASSIGNED past start, not EN_ROUTE/WIP (admin.controller.ts:~4430) | bell/alerts only after scheduledEndTime | HARD-TO-SEE |
| PJ-16 | Offline completion refused but shown done on phone | request log 4xx only (START_JOB_OTP_FAILED / COMPLETION_PIN_FAILED audits for wrong codes, service-otp.service.ts:307,441) | partial | booking not completed | none | HARD-TO-SEE (wrong PIN) / INVISIBLE (reassigned) |
| PJ-17 | Duplicate booking on slow network | none | two BOOKING_CREATED (booking.controller.ts:591) | two rows in bookings | none | HARD-TO-SEE |
| PJ-18 | Address edited mid-job | none | none (no auditLog in address.controller.ts) | new address only | none | INVISIBLE |
| PJ-19, 20 | No search by phone; audit screen 100 rows | none | n/a | A/admin_audit_logs_view filters 100 rows (admin.controller.ts:1943) | none | VISIBLE (as a limitation when used) |
| PJ-21, 30 | Force-status / admin cancel skips rules | none | FORCE_STATUS_CHANGE (bookings-command-center.controller.ts:894), MANUAL_OVERRIDE_CANCEL; missing money rows not flagged | history; cancelled booking leaves reconciliation | none | HARD-TO-SEE |
| PJ-22, 25, 26, 39 | Worker feed codes, English errors/pushes, fake Email/SMS toggle | none | none | none | none | INVISIBLE |
| PJ-23, 24, 41, 43 | No consent/links, draft legal text, terms mismatch | none | TERMS_CONSENT for customers only (auth.controller.ts:274); no worker consent | none | none | INVISIBLE |
| PJ-32 | Fake Rs 99 worker penalty | none | none | none | complaint ticket only | INVISIBLE |
| PJ-33 | No-show reported at slot start | none | CUSTOMER_REPORTED_WORKER_NO_SHOW (booking.controller.ts:1716) | history | counted in worker_complaints_today note only, not in value | HARD-TO-SEE |
| PJ-34 | Command Center IN_PROGRESS filter 500 | B/app.ts:428 error "Unexpected server error" | none | error on screen | none (no 5xx alert) | VISIBLE (to the person filtering) |
| PJ-35 | Hard-coded admin numbers | none | none | looks real | none | INVISIBLE |
| PJ-36 | Only the last device gets push (SUSPECTED in audit) | none | none | none | none | INVISIBLE |
| PJ-37, 38 | No phone change; wrong device clock | 400 request log (warn for quote refusals, booking.controller.ts:247) | none | none | none | INVISIBLE |
| PJ-40, 44 | Web buttons fake success; no stale banner | none (server 4xx in request log) | none | server state differs from phone | none | INVISIBLE |
| PJ-42 | Worker screens slow as audit grows | request durations in log | n/a | none | none | INVISIBLE until complaints |
| PJ-45 | Admin assign ignores cash limit | none | ADMIN_WORKER_ASSIGNED | Money Hub cash balance (isAboveRiskLimit) | bell cash alert broken (above) | HARD-TO-SEE |

#### 2. Top 15 events that must be logged/alerted and are not

"Alert" means sent to the founder's phone. Suggested path: Agent 2 writes an audit row / pilot-health trigger; Agent 3 adds a monitor.sh check that reads it (monitor today cannot see app events).

| # | event | where to add (file:line) | owner |
|---|---|---|---|
| 1 | Worker SOS not delivered (stub provider) | backend/src/services/sos-alert.service.ts:13-24 (real sender; return false if unconfigured); log at backend/src/controllers/worker.controller.ts:6270 | Agent 2 (provider), Agent 3 (credentials) |
| 2 | Any SOS raised: push/SMS the founder now | backend/src/controllers/customer-sos.controller.ts:57; worker.controller.ts:6258; monitor CHECKS in deploy/staging/monitoring/monitor.sh | Agent 2 + Agent 3 |
| 3 | OTP SMS send failed (count + trigger) | backend/src/controllers/auth.controller.ts:285-288; worker.controller.ts:219; new trigger in services/pilot-health.service.ts:~140 | Agent 2 |
| 4 | Push not configured / worker push failed | backend/src/services/push.service.ts:56-72; pilot-health.service.ts info block ~165 | Agent 2 |
| 5 | New booking with zero eligible or zero notified workers | backend/src/services/worker-dispatch.service.ts:547-560 (also the silent catch) | Agent 2 |
| 6 | Offer released, no candidate left | worker-dispatch.service.ts:~440-470 (audit exists, add warn + alert; catch `(_) {}` swallows failures) | Agent 2 |
| 7 | Slot start + 15 min with no arrival; stuck EN_ROUTE/WIP | new job in backend/src/jobs/scheduler.ts:~134-170 | Agent 2 |
| 8 | Customer says cash paid (also when PENDING row exists) | backend/src/controllers/cash-collection.controller.ts:466-477 | Agent 2 |
| 9 | Cash confirm refused: amount mismatch | cash-collection.controller.ts:629-637 (audit CASH_AMOUNT_MISMATCH) | Agent 2 |
| 10 | Worker blocked from accepting (cash limit / busy) | worker.controller.ts:1112-1121 and 1256 | Agent 2 |
| 11 | Booking changed but worker push not sent (cancel, reschedule, reassign) | booking.controller.ts:1590 and 1907; admin.controller.ts:~5418; bookings-command-center.controller.ts:644 (stop writing fake DELIVERED) | Agent 2 |
| 12 | 5xx / unexpected errors spike | backend/src/app.ts:424-440 (counter exposed in pilot-health); monitor.sh check | Agent 2 + Agent 3 |
| 13 | Pilot-health trigger breached (today pull-only) | deploy/staging/monitoring/monitor.sh CHECKS (needs a machine credential or localhost summary endpoint) | Agent 3 (+ Agent 2 endpoint) |
| 14 | New support ticket / dispute; set slaDeadline | backend/src/controllers/customer-support.controller.ts:~85-99; booking.controller.ts:2478 | Agent 2 |
| 15 | Scheduler job failing or not running (heartbeat) | backend/src/jobs/scheduler.ts runCycle catches ("job failed" warn only) + monitor.sh | Agent 2 + Agent 3 |

Also fix (not events): OB-3 sample SOS, OB-5 phone in log, bell low-rating and cash-over-limit queries (Agent 2).

## 5. Top 30 missing tests (money and auth first)

Batches do not share files: **A** = money, **B** = access, dispatch, safety and alerts, **C** = Flutter. Merge PR #49 before starting A or B, because it edits the same backend files. New tests go in new files: `money_gap_real_db.test.ts` (A), `access_gap_real_db.test.ts` (B), `test/gap_*_test.dart` (C).
Effort: S under half a day, M about a day, L more.
Most of these tests **fail on today's code**: each prompt includes the fix.

| Rank | ID | Test | Scenario | Expected | Owner | Batch | Effort | Basis |
|---|---|---|---|---|---|---|---|---|
| 1 | TG-09 | `worker_sos_really_sends_or_says_not` | SOS with no SMS provider configured, and with a failing one | Response and app say not delivered; delivered:false in audit; founder alerted by another channel | Agent 2 | B | M | CONFIRMED |
| 2 | TG-01 | `cross_customer_idempotency_key` | Customer B books with customer A's Idempotency-Key | B gets own new booking; never A's data | Agent 2 | A | M | CONFIRMED |
| 3 | TG-02 | `approved_refund_calls_gateway_once` | Approve an over-limit refund with a fake gateway, twice in parallel | Gateway called once; no PROCESSED row without a gateway refund id | Agent 2 | A | M | CONFIRMED |
| 4 | TG-03 | `founder_limit_covers_every_refund_route` | Non-founder refunds above the limit via money-hub request+approve, split calls, and cancel-with-refund | Each path is refused or needs the founder | Agent 2 | A | M | CONFIRMED |
| 5 | TG-11 | `payment_and_booking_kill_switches_refuse` | Turn off online payments / new bookings via the admin API, then call as a customer | 503 or 403 with the switch code; nothing created | Agent 2 | B | S | CONFIRMED |
| 6 | TG-22 | `booking_create_failure_shows_no_confirmation` | Server returns 400/500/timeout on create | Error shown; no 'Booking Confirmed!' | Agent 1 | C | M | CONFIRMED |
| 7 | TG-04 | `price_adjust_approve_fails_loudly` | Booking update throws during approve; adjustment belongs to another booking | Non-2xx; adjustment stays PENDING; booking total unchanged | Agent 2 | A | S | CONFIRMED |
| 8 | TG-05 | `mark_paid_on_cash_booking_refused` | Admin 'Mark paid' (both routes) on a cash booking | Refused with a code pointing to cash confirm; no audit saying paid | Agent 2 | A | S | CONFIRMED |
| 9 | TG-23 | `reschedule_and_cancel_failure_is_failure` | Server returns 404, 409 or no network | Booking unchanged and an error shown | Agent 1 | C | S | CONFIRMED |
| 10 | TG-12 | `rbac_matrix_every_admin_route` | Every route in app.registeredRoutes under /api/v1/admin, per role incl. SUPPORT and CONTENT | 403 for roles without permission; fail on any other status | Agent 2 | B | M | CONFIRMED |
| 11 | TG-10 | `customer_sos_alerts_and_no_sample_incident` | Customer raises SOS; SOS tab opened with no incidents | Founder gets a push/SMS; empty list returns empty, never 'Priya Verma' | Agent 2 | B | S | CONFIRMED |
| 12 | TG-06 | `customer_cash_claim_after_completion_recorded` | Customer taps 'I paid cash' after the PENDING cash row exists | Audit row written; reconciliation shows the claim | Agent 2 | A | S | CONFIRMED |
| 13 | TG-24 | `payment_order_failure_not_success` | create-order fails | Payment shown as failed; booking not marked paid | Agent 1 | C | S | CONFIRMED |
| 14 | TG-14 | `admin_assign_vs_worker_accept_race` | Admin assigns worker B while worker A accepts | Exactly one wins; the loser is told; no silent overwrite | Agent 2 | B | M | CONFIRMED |
| 15 | TG-25 | `worker_step_refused_by_server` | startTransit/startTask/completeTask get 403, 409 or wrong PIN | Task status and earnings unchanged; message shown | Agent 1 | C | M | CONFIRMED |
| 16 | TG-13 | `rbac_matrix_non_admin_routes` | Every customer, worker and payment route with the wrong role and no token | 401/403; no row written | Agent 2 | B | M | CONFIRMED |
| 17 | TG-16 | `cancel_after_arrival_blocked` | Customer cancels after the worker marked arrived | Refused (or founder's arrival fee applied); booking unchanged | Agent 2 | B | S | CONFIRMED |
| 18 | TG-19 | `otp_outage_trips_pilot_health` | SMS provider fails for 15 minutes | login_fail_otp_15m breaches | Agent 2 | B | S | CONFIRMED |
| 19 | TG-07 | `cash_void_restores_balance` | Settle, void, void again in parallel, settle again | One reversal; cash-in-hand returns to the right figure | Agent 2 | A | M | SUSPECTED |
| 20 | TG-08 | `razorpay_duplicate_webhook_parallel` | Same capture webhook delivered twice at once | One capture, one ledger row with the exact amount | Agent 2 | A | M | CONFIRMED |
| 21 | TG-26 | `approval_inbox_shows_pending_approval` | Server returns status PENDING_APPROVAL; approve returns 202/APPROVED_PENDING | Approve button shown; unpaid result not shown as success | Agent 1 | C | S | CONFIRMED |
| 22 | TG-18 | `worker_told_of_assign_cancel_reschedule` | Assign, cancel, reschedule, reassign with a fake push sender | One push to the right worker each time; no fake DELIVERED row | Agent 2 | B | M | CONFIRMED |
| 23 | TG-15 | `unassign_returns_booking_to_pool` | Unassign from ASSIGNED and from WORKER_EN_ROUTE | 200; status ASSIGNING_WORKER; workerId null; old worker told | Agent 2 | B | S | CONFIRMED |
| 24 | TG-17 | `future_job_does_not_block_today` | Worker with tomorrow's job accepts one today; then an overlapping one | First accept succeeds; overlap is refused | Agent 2 | B | M | CONFIRMED |
| 25 | TG-27 | `admin_money_dialogs` | Cash refunds dialog and YouPI dialog: success, server error, double tap | One request; error visible; no fake success | Agent 1 | C | M | CONFIRMED |
| 26 | TG-20 | `logs_never_contain_phone` | Request OTP (customer and worker) and capture logs | No full phone number in any log line | Agent 2 | B | S | CONFIRMED |
| 27 | TG-28 | `web_complaint_failure_not_registered` | Web complaint create fails | Error and retry; never 'complaint registered' | Agent 1 | C | S | CONFIRMED |
| 28 | TG-30 | `delete_account_confirm_and_failure` | Confirm delete; server refuses (cash held) or is offline | One DELETE; refusal reason shown; stays signed in | Agent 1 | C | M | CONFIRMED |
| 29 | TG-29 | `worker_otp_screen_errors` | Wrong OTP, 429 and resend on the worker OTP screen | Right message; no session stored | Agent 1 | C | S | CONFIRMED |
| 30 | TG-21 | `upgrade_populated_database` | Apply all migrations to a database with data from the previous release | Applies cleanly; counts and bank/KYC data intact | Agent 2 | B | L | SUSPECTED |

### Paste-ready prompts

**Batch A: Agent 2, money**

TG-01

> Add to backend/tests/money_gap_real_db.test.ts: customer B reuses A's Idempotency-Key on POST /bookings.
> Assert B's response never contains A's booking id, reference or totals, and B gets a new booking.
> Starts green only after PR #49; port the case if #49 already covers it.

TG-02

> Real DB test on /admin/approvals/requests/:id/process with an injected fake gateway.
> Approve twice in parallel: expect one gateway call, one refund row with the gateway's id.
> Gateway failure must leave no PROCESSED row and never report executed:true.

TG-03

> Real DB test: as ADMIN/FINANCE, try to refund above refundApprovalLimitPaise by money-hub, split amounts and override.
> Expect 202/403 on every path and no gateway call.
> Fix money-hub.controller.ts and admin.controller.ts where it passes today.

TG-04

> Test POST /admin/bookings-center/:id/price-adjust/:adjId/approve with a failing update and a foreign adjId.
> Expect an error status, nothing half-applied.
> Fix the catch at bookings-command-center.controller.ts:1070 and use one transaction.

TG-05

> Real DB test for bookings-center mark-paid and the /override MARK_PAID action on a cash booking.
> Expect refusal and unchanged cash/payment rows.
> Update b12_ops_people_console.test.ts which now expects 200.

TG-06

> Real DB test: complete a job, then POST the customer cash request.
> Expect CUSTOMER_CASH_HANDOVER_REQUESTED audit and a mismatch after the threshold hours.
> Fix the early return at cash-collection.controller.ts:466.

TG-07

> Real DB test on settle then void then void in parallel then settle.
> Assert ledger rows and cash-in-hand after each step, to the paisa.
> Make void conditional inside the transaction if two DEBIT rows appear.

TG-08

> Real DB test: fire two identical signed webhooks in parallel.
> Assert exactly one ledger entry and its amountPaise, not just not-null.
> Also tighten money_correctness.test.ts:160.

**Batch B: Agent 2, access, dispatch, safety, alerts**

TG-09

> Test POST /worker/sos with the default provider: notifications must not be delivered:true.
> Fix sos-alert.service.ts so an unconfigured provider returns false and wire a real sender.
> The response must not say Operations alerted when nothing was sent.

TG-11

> Real DB test: toggle online_payments_enabled, emergency_disable_payments, emergency_disable_bookings, new_bookings_enabled.
> After each, create-order / booking must be refused and no row written.
> Toggle through PATCH /admin/feature-flags/:key, not the DB.

TG-12

> In p2_runtime_rbac_matrix use app.registeredRoutes instead of the printRoutes regex.
> Assert the route count matches, and that disallowed roles get 401/403 only.
> List any route that fails and fix its guard.

TG-10

> Test customer SOS creates an outbound alert, and GET SOS list is empty on a clean DB.
> Remove the sample incident at support-safety.controller.ts:609.
> Add the SOS to /admin/alerts.

TG-14

> Real DB race, 20 rounds, assign vs accept.
> Assert one workerId, one assignment audit, the other call gets 409.
> Fix admin assign to re-check status and workerId under the lock.

TG-13

> New test walking app.registeredRoutes for /api/v1/{worker,customer,bookings,payments}.
> Keep an explicit allowlist of public routes.
> Fail when a new route appears without a declared role.

TG-16

> Real DB test: arrive, then customer cancel.
> Use findArrival in the cancel handler, before and inside the transaction.
> Expect CANCELLATION_NOT_ALLOWED.

TG-19

> Test request-otp with a failing provider, then GET pilot-health.
> Record a failed-send event instead of only deleting the row.
> Count it in the OTP trigger.

TG-18

> Inject a fake FCM sender and assert the calls for each event.
> Add the missing worker pushes.
> Stop bookings-command-center writing DELIVERED without sending.

TG-15

> Real DB test of the unassign route from both states.
> It fails today: CONFIRMED is not an allowed transition.
> Move to ASSIGNING_WORKER and clear workerId.

TG-17

> Real DB test with two non-overlapping and one overlapping booking.
> Block on time overlap, not on any active job.
> Apply the same rule in worker-dispatch.service.ts.

TG-20

> Capture the app logger in a test and run both request-otp routes.
> Assert no 10-digit number appears.
> Fix auth.controller.ts and worker.controller.ts to log the last 4 digits.

TG-21

> Script a test: migrate to an older migration, insert rows, migrate deploy.
> Cover schema_gap_fill and bank encryption.
> Use a throwaway local database, never the shared one.

**Batch C: Agent 1, Flutter**

TG-22

> Remove the FLUTTER_TEST success fallback in booking_summary_screen.dart and review_order_screen.dart; inject a fake client.
> Test 500 and timeout: no confirmation screen.
> Rewrite booking_flow_test.dart to use a success fake.

TG-23

> booking_repository.dart: statusCode 0/404 must not count as rescheduled; remove the FLUTTER_TEST branches.
> Test reschedule and cancel with 404, 409 and offline.
> Assert status and time unchanged.

TG-24

> Remove the simulated success in payment_repository.dart:303.
> Test processPayment with a failing order call.
> Assert the UI says it failed.

TG-25

> Test worker_repository with a fake client returning 409 and 403.
> startTransit must use _isServerRefusal like the others and not queue.
> Also replay a queued complete that is refused.

TG-26

> Widget test admin_approval_engine_view with the real server shape.
> Fix the PENDING filter.
> Show APPROVED_PENDING as not paid.

TG-27

> Widget tests for admin_cash_refunds_dialog and admin_youpi_dialog with a fake repo.
> Cover error and double tap.
> Replace silent catch blocks with a message.

TG-28

> Widget test customer_web_booking_details_modal with a failing create.
> Show the error, keep the text.
> Same for web My Tickets load failure.

TG-30

> Widget test the delete flow in customer and worker profile.
> Assert the request and the failure message.
> On success assert local session is purged.

TG-29

> Widget test WorkerOtpScreen with a fake client.
> Cover wrong code, rate limit and offline.
> Assert no token saved.

## 6. Before-merge checklist (local evidence while CI is blocked)

**Every PR**, from the repo root on the PR branch. Add `-BackendOwner` only if you own the shared test database at that moment.

```powershell
git fetch origin
powershell -ExecutionPolicy Bypass -File scripts\ci\local_evidence.ps1 -AllowedPaths '<globs for this PR>'
```

Know its limits (PR #54 review): it can PASS with gitleaks missing (check the report does not say FALLBACK), and it never applies migrations.

| PR type | Also run | Drop when CI is back |
|---|---|---|
| Backend: money, auth, booking | in `backend/`: `npm ci`; `npx prisma migrate deploy` on an **empty local** database; `npm run typecheck`; the touched test files; then `npx vitest run --fileParallelism=false`. One reviewer who did not write it reads the diff | the full vitest run and typecheck. Keep the reviewer |
| Backend: other | `npm run typecheck`; touched test files; full run before merge | full run, typecheck |
| Flutter | `flutter pub get`; `flutter analyze --no-fatal-infos`; `flutter test`. For money or auth screens, try it on one phone | analyze and test. Keep the phone check |
| Scripts / deploy | `bash -n` on every changed `.sh`; PowerShell parse of every changed `.ps1`; `bash deploy/staging/local_check.sh --image-checks` if the image or compose changed | nothing: CI does not run these |
| Docs only | `gitleaks git --redact --log-opts="origin/main..HEAD" .`; `git diff --name-only origin/main...HEAD` shows only docs | the gitleaks run. Some backend tests read `docs/ops/`: run `npx vitest run tests/ops_price_card.test.ts` if you touched it |

A merge made without CI should say so in the PR, with the report's head SHA.

## 7. Second pass on the top 10

A separate reviewer tried to find a test that already covers each. None was disproved.

| Gap | Result |
|---|---|
| Worker SOS sends nothing (TG-09) | Held |
| Approved refund with no gateway call (TG-02) | Held on `main`; PR #49 covers it |
| Cross-customer idempotency key (TG-01) | Held on `main`; PR #49 covers it |
| Founder limit bypass (TG-03) | Held; PR #49 covers `/payments/refund` only, not Money Hub |
| Price-change approve (TG-04) | Held for approve; price-adjust **create** is tested (`b3_bookings_command_center.test.ts:236`). PR #49 covers the ownership check |
| Payment and booking kill switches (TG-11) | **Partly:** `founder_control_layer.test.ts:413` and `pilot-controls-drafts-privacy.test.ts:592` test booking refusal through other switches. Payment switches have no refusal test |
| Role matrix skips nested admin routes (TG-12) | Held; payout status and `/payments/:id/refund` do have role tests, approval processing and Money Hub approve or mark-paid do not |
| No generated matrix for non-admin routes (TG-13) | Held |
| Mark-paid on a cash booking (TG-05) | Held; `b12` only partly encodes it (mock returns one updated row) |
| Flutter false success (TG-22 to TG-24) | Held; payment has simulated-failure tests only |
