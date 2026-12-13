# FixKaro launch readiness audit

- **Updated 14 Dec 2026** for branch `launch-blockers`; section 3 and section 6 reflect it. Scores in section 1 are from the original audit and were not recalculated.
- **Audited:** `origin/main` at `5c361bf` (13 Dec 2026). `launch-prep` (`5d723dd`: preflight, pilot check, backup check, launch plan) is **not** in main.
- **CI on main:** run 80 (id `49082918278`) passed: Flutter Analyze & Test (4m27s), Backend Migrations & Tests (4m11s), Secret Scan (5s).
- **Method:** read code, test file names/matches and CI. Nothing was built, run or deployed for this audit. Docs were not treated as proof. Line-level reading was targeted, not exhaustive.
- **Size:** 160 backend source files, 972 route registrations, 179 Prisma models, 36 migrations, 232 backend test files, 386 Dart files, 168 Flutter test files.

## 1. Scores

**Scoring basis:** each component is a checklist. 1 = code in main **and** automated tests; 0.5 = code exists but partial, untested, or the real service was never exercised; 0 = missing or not done. % = points ÷ items. These are judgement-based checklists, not coverage measurements.

| Component | % | Points |
|---|---|---|
| Customer app / web | 75% | 10.5 / 14 |
| Worker app | 71% | 8.5 / 12 |
| Admin panel | 83% | 10 / 12 |
| Backend | 75% | 7.5 / 10 |
| Database / migrations | 50% | 3 / 6 |
| Payments | 58% | 3.5 / 6 |
| Security | 65% | 6.5 / 10 |
| Testing / CI | 56% | 4.5 / 8 |
| Infrastructure / staging | 25% | 1.5 / 6 |
| Business operations | 15% | 1.5 / 10 |

| Overall | % | Basis |
|---|---|---|
| Development (features coded) | **~90%** | 41 of 45 software feature items in the customer, worker, admin and backend checklists have code (partials count half; release builds and operator run-throughs excluded) |
| Technical readiness | **~62%** | Mean of the nine technical rows above |
| Gwalior pilot readiness | **~30%** | 4 of 14 pilot gates (section 5) |
| Public launch readiness | **~19%** | 4.5 of 24 gates: the 14 pilot gates plus 10 public ones (section 5) |

**Done:** core booking, dispatch, cash, refund, payout, KYC review and admin flows, with automated tests.
**Remaining:** almost everything that needs a real server, real phones, real providers and real people, plus the defects in section 3.

## 2. Components

### Customer app / web: 75%
- **Completed (code + tests):** OTP login, catalog/cart/address, pincode serviceability, booking with express and coupon, cancel/reschedule, cash, reviews, support/disputes/SOS, chat.
- **Partial (0.5):** Razorpay (mobile SDK and web checkout; mock gateway in tests only), push (FCM code, never on a device), privacy/terms text (in app and `web/privacy-policy.html`, legal review UNVERIFIED), account deletion (see 3), web build (`deploy/staging/build-web.ps1`, never verified deployed).
- **Missing (0):** a signed release build on a real phone.
- **Blockers:** real OTP SMS; deployed API; signed build. iOS: UNVERIFIED (project exists, not assessed).

### Worker app: 71%
- **Completed:** login/onboarding, online/offline, job offer and accept, arrive-radius and start/complete codes, extra-work quote, cash collection, SOS.
- **Partial:** KYC upload (needs Firebase Storage, never live), earnings/payout details (plaintext bank numbers, memory fallback), live location (foreground service; never on a device), job push alerts, Hindi wording quality (UNVERIFIED).
- **Missing:** release build on real workers' phones.
- **Blockers:** KYC storage, push, location behaviour on cheap Android phones (all UNVERIFIED).

### Admin panel: 83%
- **Completed:** password + 2FA with lockout, dashboard, live bookings, manual assign, KYC approvals, cash settlement, payout batch/bank file/bank refused, refunds, support/disputes/SOS, catalog/pincodes/coupons, kill switches (enforced in `booking.controller.ts` and `payment.controller.ts`), phone-width layouts.
- **Broken/incomplete:** Money Hub has a cash-limit setting the job block does not read; `admin_money_hub_view.dart:1365` shows **85** bookings when the API returns none; `admin_trust_verification_view.dart:260` defaults a trust score to 85.
- **Never done:** an operator working a full day on a deployed server.
- **Note:** 169 admin views exist, far beyond pilot scope; non-pilot modules are OFF by flag and several of their test suites are skipped. 10 views have no repository/API call (mostly hub or not-found pages; not individually checked).

### Backend: 75%
- **Completed:** booking lifecycle, sessions with rotation, dispatch, ledger/refunds/payouts, race and load-test fixes (8 real-DB test files).
- **Partial:** SMS (`ProductionSmsProvider` POSTs a **generic** JSON body to `SMS_GATEWAY_URL`; it does not match any named vendor's API), file storage, push, state held in memory, account deletion.
- **Blockers:** SMS adapter for the chosen vendor, tested live.

### Database / migrations: 50%
- **Completed:** 36 migrations apply on a fresh PostgreSQL 15 (CI); pilot seed reads one validated config file.
- **Partial:** local backup/restore check (on `launch-prep` only); field encryption (job codes and 2FA secrets encrypted, bank account numbers not).
- **Missing:** restore drill on a server; any production migration or rollback rehearsal.
- **Note:** `backend/deployment/entrypoint.sh` runs `prisma migrate deploy` automatically on start.

### Payments: 58%
- **Cash:** collect, limit, settlement: coded and tested.
- **Razorpay:** order, signature verify, webhook, refund calls exist; tests use a mock gateway. **Never called with real or Razorpay test keys (UNVERIFIED).** Live settlement reconciliation: not done.
- **Payouts:** manual bank file; never uploaded to a real bank.
- **YouPI:** sandbox only, refused in production, not part of the pilot (not scored).
- **GST invoices:** code exists; legal correctness UNVERIFIED.

### Security: 65%
- **Good:** hashed passwords (scrypt), 2FA and lockout, phone OTP cannot grant admin, rate limits, security headers and CORS, authenticated type-checked uploads, `DEV_SKIP_OTP` and test overrides refused in production.
- **Gaps:** bank numbers in plaintext; secret scan on main covers only the latest commit; no dependency audit; no external review or penetration test; account erasure incomplete.

### Testing / CI: 56%
- **Has:** backend and Flutter suites on every push, fresh-DB migrations, typecheck, analyze, gitleaks.
- **Missing:** APK or web build in CI; any `integration_test` or real-device test; 22 backend suites skipped (`describe.skip`, "postponed module"); load testing is local only.

### Infrastructure / staging: 25%
- **Exists (never run here):** Dockerfile, compose, Caddyfile, backup/restore-test and smoke scripts under `deploy/staging`.
- **Not done / UNVERIFIED:** server, domain, TLS, object storage, server backups, monitoring and alerting for the API (Crashlytics covers app crashes only, unverified).

### Business operations: 15%
- **Partial:** prices and fees exist in config (not confirmed by the founder), policy text, Firebase Android config files present locally for all three package names.
- **UNVERIFIED / not evident:** legal entity, GST registration, grievance officer, `privacy@fixkaro.in` mailbox, Razorpay account, SMS DLT registration, Play Console, restricted Maps key, approved workers, support number, insurance and police verification of workers.

## 3. Defects found by reading code, and their status

Status on branch `launch-blockers` (14 Dec 2026). "Fixed" means fixed in code with tests that fail on the
old code, not verified on a server.

| # | Finding | Status |
|---|---|---|
| D1 | Bank account numbers stored unencrypted | **Fixed**: AES-256-GCM, masked everywhere but the bank file; backfill script (`DATA_ENCRYPTION.md`) |
| D2 | Account deletion kept phone and addresses while saying data would be deleted | **Fixed**: immediate erasure for customers and workers, refused while money or jobs are open; a test searches every text column |
| D3 | Writes fell back to process memory when the database failed | **Fixed for database failures**: 503, never success. Money and job paths are database only |
| D4 | SMS sender matched no vendor | **Code done** (MSG91 adapter, mocked tests). Live SMS never sent |
| D5 | Fake fallback numbers in admin UI; dead Money Hub cash-limit setting | Open |
| D6 | Admin SOS screen called a route that did not exist, so real alerts were never shown | **Fixed** |
| D7 | Queries on a column that does not exist (`assignedWorkerId`) made worker performance, incentive progress and account checks silently empty; admin reassign wrote the same column; admin force-status `IN_PROGRESS` never saved | **Fixed** |
| D8 | Uploaded files had permanent "anyone with the link" URLs | **Fixed**: private objects, 15-minute signed URLs. Tested against a local stand-in only |

### Still open after this work

- **Memory-only features** (lost on restart):
  - *Admin writes* (`backend/src/config/memory-only-routes.ts`: tasks, governance approvals and sessions,
    compensation policies, communications test-send, campaigns, ops alerts, B2B, memberships, contracts,
    developer apps, releases, partners, training, incentives and other non-pilot modules): **off by default**
    (403) behind `admin_module_unsaved_tools`, and the screens that reach them are hidden. Their reads show
    sample data.
  - *Customer:* "report suspicious professional" is now saved as a support ticket. Preferences, saved bundles
    and maintenance reminders are still memory only, but no screen in the apps calls them.
  - *Worker:* sample warranty, AMC, portfolio and quality-report data, and the admin peak-pay rules, are
    memory only; no pilot worker screen depends on saving them.
  - The older admin feature-flag create/toggle routes are memory only and off; the real kill switches in
    App Control Panel are saved.
- **Worker tax documents** showed invented figures and said TDS was deducted: now off in production and not
  offered in the app (`CA_QUESTIONS.md` §C).
- The database-failure guard watches Prisma's internal request method; a Prisma upgrade must keep
  `tests/db_outage_real_db.test.ts` passing.
- The admin "retry delivery log" action only resets the record; it does not resend anything.
- `OPS_EMERGENCY_PHONE` has a built-in default number: set your own before the pilot.
- UPI IDs are stored in plain text.

## 4. What has actually been verified

**By code and local tests** (run earlier on the same content as main, `b4ff8a8`; not re-run for this audit): backend 1,844 passed twice on a fresh local DB (199 skipped), Flutter 769 passed, analyze 0 errors/warnings.

**By CI only:** migrations on a fresh Linux PostgreSQL 15, the suites above on Linux, secret scan of the merge commit.

**Documented only:** runbooks, launch plan, staging setup, backup procedure on a server, Play Store checklist, key restrictions, prices "confirmed".

**Never verified:** real phones; live SMS/OTP; live or test-mode Razorpay; push delivery; live location in background; KYC upload to real storage; backup restore on staging; production migrations; deployed web/PWA; load on a real server; bank file accepted by a bank; iOS.

## 5. Gwalior pilot gates (cash-first)

| Gate | State |
|---|---|
| Core booking/cash flows tested | ✅ |
| Admin operations tested | ✅ |
| Seed and config tooling | ✅ |
| Privacy/terms in place | half |
| Runbooks and stop triggers | half (documents) |
| Server deployed with TLS | ❌ |
| Real OTP SMS | ❌ |
| KYC upload storage live | ❌ |
| Signed builds on real phones | ❌ |
| Full booking run on real phones | ❌ |
| Server backup and restore drill | ❌ |
| Prices confirmed | ❌ |
| Workers approved (2+ per trade) | ❌ UNVERIFIED |
| Support and on-call numbers | ❌ |

**Extra public-launch gates:** Razorpay live ❌, Play Store listing ❌, GST/legal review half (invoice code exists), real account erasure ❌, bank numbers encrypted ❌, external security review ❌, API monitoring ❌, load test on the server ❌, pilot results ❌, push verified on phones ❌.

## 6. What only you can do, in this order

Code for items that were "Code" tasks above (encryption, deletion, memory fallback, SMS adapter, startup
guard, private storage) is done on `launch-blockers`.

| # | Step | Why it is in this place | Needs |
|---|---|---|---|
| 1 | Decide the business entity; engage a **CA** (GST registration, invoicing, TDS on worker payouts) | DLT, Razorpay and Play all ask for it | PAN, address proof |
| 2 | **DLT registration**: entity, sender ID, OTP template (`SMS_SETUP.md`) | Longest wait; start on day 1 | From step 1 |
| 3 | **Accounts**: MSG91, Firebase (Storage + Messaging), Razorpay, Google Maps, Play Console | Keys are needed by the server and builds | Step 1 |
| 4 | **Domain and server**; TLS | Everything below runs on it | Step 3 |
| 5 | Server env: database with TLS, JWT secret, `DATA_ENCRYPTION_KEY` (**back it up**), Firebase, MSG91, `OPS_EMERGENCY_PHONE`, `CORS_ORIGINS` | The server refuses to start without them | Steps 2-4 |
| 6 | Approve the deploy (migration `20261214090000` adds columns only), then deploy `storage.rules`, run a backup and one restore | Before any real data | Step 5 |
| 7 | Backfill dry run, then apply, if any bank rows exist | Encrypts old rows | Step 6 |
| 8 | Live OTP test on Jio, Airtel and Vi; ₹1 Razorpay test if online payments will be on | Proves providers | Steps 2, 6 |
| 9 | Keystore, restricted Maps key, signed builds; full booking, SOS, KYC upload and account deletion on **real phones** | First real-device proof | Step 8 |
| 10 | **Prices** confirmed (`PILOT_CONFIRM_SHEET.md`), then **workers** recruited and approved, support and on-call numbers | Last, so nothing changes under them | Step 9 |

Also: privacy policy and terms reviewed by a lawyer (they must describe the deletion behaviour), and a
grievance contact published.

## 7. Time estimates

These are planning guesses, not measurements.

- **Gwalior pilot: 3 to 5 weeks.** Assumes: cash only at start; you open the server, SMS, Firebase and Maps accounts in week 1; SMS DLT approval takes 1 to 2 weeks; 8 to 12 workers can be recruited in parallel; real-phone testing finds only small fixes.
- **Public launch: 3 to 5 months.** Assumes: a 4-week pilot with its go criteria met, P1 items done, Razorpay live KYC approved, Play Store review passed, legal and GST review complete, and no schema redesign.
