# Launch blockers tracker (v2)

| | |
|---|---|
| Date | 2026-12-23 |
| Checked against | `origin/main` @ `199bc19` (PR #61 merged) |
| Full data | `LAUNCH_BLOCKERS_TRACKER.csv` |

**Open PRs, not merged:** #49 (backend security), #56 and #57 (business and public-launch docs), #58 and #59 (PR reviews update and test gap audit), #33 (close it).

**Work that exists only on the build machine (not on origin when checked):**

| Branch | Commit | State |
|---|---|---|
| `flutter-release-readiness` | `ef0043e` | committed, plus 5 uncommitted files (consent work, not reviewed) |
| `fix-forward-51` | `50e7ae6` | committed (5 uncommitted tool-generated files) |
| `pilot-comms` | `defe263` | committed |
| `backend-security-1` (local) | `cd3d824` | only merges of `main` on top of PR #49's `21fb0b9`; no new fix |

`backend-journey-1`, `fix-sos` and any privacy-fix branch **do not exist** yet.

**Method:** all 42 "fixed on main" rows were re-traced (39 held, 3 became partial: UX1-7, UX2-13, UX2-14). Branch claims were read in the branch's code, then challenged by a second reviewer. No tests, Docker, server or phone runs. `FIXED` on a branch is **not** fixed on `main`.

## Verdict

**NO-GO to invite real users.** Since v1 `main` gained only CI and cloud scripts and documents, so no app or server blocker has closed. Four things are new and serious:

- **SOS-01:** the worker SOS sends nothing, and says Operations were alerted.
- **SOS-02:** an offline SOS also says it was sent.
- **PV-01 / PV-02:** account deletion should fail for every OTP user after the first, after deleting their files.
- **TGA-03:** the release app can show a reschedule as done when it failed.

Until SOS-01 and SOS-02 are fixed, **tell workers and customers that SOS calls nobody: dial 112.**

## Burn-down

| Severity | fixed on main | partial | open | won't fix | unverified | branch-only | total |
|---|---|---|---|---|---|---|---|
| P0 | 17 | 5 | 4 | 0 | 0 | 0 | 26 |
| P1 | 7 | 24 | 59 | 0 | 0 | 2 | 92 |
| P2 | 13 | 11 | 89 | 0 | 2 | 0 | 115 |
| P3 | 2 | 3 | 29 | 5 | 1 | 0 | 40 |
| **All** | 39 | 43 | 181 | 5 | 3 | 2 | 273 |

## 1. P0/P1 launch gate (status at `199bc19`)

"Dup" rows are omitted. A branch status says what the branch would fix **if merged**.

### 1a. Code that must be on `main` before the first invite

| ID | Sev | What | Owner | On `main` | Branch that addresses it |
|---|---|---|---|---|---|
| LA-02 | P0 | No admin can ever sign in on a production database | Agent 2 | OPEN | none |
| SOS-01 | P0 | Worker SOS SMS/WhatsApp sender is a stub that reports success; nobody is alerted | Agent 2+Founder | OPEN | none |
| SOS-02 | P0 | Offline worker SOS is queued but the app says operations were notified | Agent 1 | OPEN | none |
| PJ-23 | P1 | Worker app has no privacy/terms link and records no consent for ID or location | Agent 1+Agent 2 | OPEN | `flutter-release-readiness`: PARTIAL |
| PV-01 | P1 | Account deletion should fail for every OTP user after the first, after their files are already deleted | Agent 2 | OPEN | none |
| TGA-03 | P1 | Release app treats reschedule status 0 or 404 as success | Agent 1 | OPEN | none |

### 1b. Founder actions that are gates

| ID | Sev | Action before the first invite | On `main` | Branch help |
|---|---|---|---|---|
| PJ-01 | P0 | Workers learn of new jobs only via FCM push; no job poll; missing FCM setup is silent | OPEN | `flutter-release-readiness`: PARTIAL |
| PJ-14 | P1 | Low-price jobs lose money (GST on top, flat travel credit, platform-funded coupons) | OPEN | none |
| PJ-24 | P1 | Legal documents are drafts with [[FILL]]; in-app text is draft and incomplete | OPEN | none |
| SOS-03 | P1 | Customer SOS sends no push or SMS and is not in admin alerts | OPEN | none |
| SR-05 | P1 | Admin 2FA is optional | PARTIAL | `backend-security-1`: PARTIAL |
| SR-11 | P1 | Payout destination change: no cooling period, alert or audit; step-up off by default | OPEN | none |

### 1c. Needed before a Play Store submission

| ID | Sev | What | Branch help |
|---|---|---|---|
| PV-04 | P1 | No in-app disclosure before the worker location prompt (tracking continues in a foreground service) or before notification prompts | `flutter-release-readiness`: PARTIAL |
| PV-10 | P1 | The privacy and terms links in customer login point to paths the repo's hosting config does not serve | none |

### 1d. Blocks merging PR #49

| ID | What |
|---|---|
| PR49-R1 | Reply text can lead staff to refund a customer twice |
| PR49-R2 | Non-admin staff cannot enrol 2-step; turning the flag on locks them out |

### 1e. Week 1

67 P0/P1 rows. They are in the CSV with gate `WEEK1`.

## 2. Merge order

| Order | Merge | Depends on | Why / risk | Can run in parallel with |
|---|---|---|---|---|
| M0 | Docs: #58, #59, tracker v2, device playbook, #56, #57, `pilot-comms`; close #33 | nothing | No code | everything |
| M1 | `fix-forward-51` | push and open a PR | Scripts only; touches `LAUNCH_DAY_RUNBOOK.md` and `REAL_PHONE_TEST_PLAN.md` | M2, M3 |
| M2 | #49 with R1 and R2 fixed | Agent 2 | Closes SR-01, 02, 04, 06, 09, PR-4 | M1, M3 |
| M2b | `flutter-49-companion` (approval inbox, 202 message) | after or with M2 | Without it the founder cannot see refunds waiting | M3 |
| M3 | `flutter-release-readiness` | finish uncommitted consent work; fix the 4 branch risks below | Largest change; 47 files | M1, M2, M4 |
| M4 | `first-admin` (LA-02) | nothing | Without it nobody can log in as admin | M1, M3 |
| M5 | `fix-sos-server` (SOS-01, 03, 04) | M2 (same backend files) | Safety | M6 |
| M6 | `fix-sos-app` (SOS-02, TGA-03, P52 items) | M3 (same Flutter files) | Safety | M5 |
| M7 | `privacy-erasure` (PV-01, 02, 06, 07, SR-25) | M5 (`worker.controller.ts`) | Deletion must work | M8 |
| M8 | `flutter-web-consent` (UX2-9, UX2-12, PV-10, rest of PJ-23) | M3; consent fields need M9 to be stored | Needed for web and Play | M7 |
| M9 | `backend-journey-1` (week-1 booking and cash rules) | M2, M5, M7 | Same files as all of them: merge last | M8 |

**Branch risks to fix before M3:**
- Customer **web** screens still ask for payment after cash is recorded: they check only 'Paid Online' (`customer_web_my_bookings_view.dart:807,847`, `customer_web_booking_details_modal.dart:1273`, `customer_web_shell.dart:388`). Use `isPaymentSettled` (PJ-12 is partial until then).
- A reused checkout key can return a **cancelled** booking (`cart_repository.dart:188` with `booking.controller.ts:342-374`).
- After "paid in cash" is tapped, "Pay online" stays hidden even if the worker never confirms.
- Worker consent, location disclosure and accepted-job ids are not cleared on logout (shared phones).

## 3. Work queues

**No two agents edit the same folder.** Agent 1: `lib/`, `test/`, `android/`, `ios/`, `web/`. Agent 2: `backend/`, `docs/PILOT_REMAINING.md`. Agent 3: `deploy/`, `scripts/`, `.github/`, `docs/STAGING_RUNBOOK.md`, `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`, `REAL_PHONE_TEST_PLAN.md`. Agent 4: review and audit files in `docs/pilot-ops/`. Anti: `docs/legal/`, `docs/playstore/`, `docs/pilot-business/`, `docs/public-launch/`. Copilot: `docs/pilot-comms/`.

Within one owner, branches run **top to bottom**: each starts from `main` after the one above merges.

### Agent 1 (Flutter)

| # | Branch | Finding IDs | Files | Depends on |
|---|---|---|---|---|
| 1 | `flutter-release-readiness` (finish) | PJ-01, 03, 05, 09, 12, 16, 17, 22, 23, 43; SR-31, 32, 35; PV-04, 20, 21; branch risks | as on the branch (47 files: `lib/core`, `lib/features/{booking,cart,worker,admin,home,profile,customer_web}`, `android/`) | none |
| 2 | `flutter-49-companion` | SR-03, PR49-F3 | `admin_approval_engine_view.dart`, `admin_payments_payouts_view.dart` (no overlap with 1) | #49 |
| 3 | `fix-sos-app` | SOS-02, TGA-03, P52-1, P52-2, P52-3 | `worker_repository.dart`, `worker_main_navigation.dart`, `worker_task_details_screen.dart`, `strings_common.dart`, `strings_worker.dart`, `booking_repository.dart`, `safety_sheet.dart`, `warranty_claim_sheet.dart` | 1 |
| 4 | `flutter-web-consent` | UX2-9, UX2-12, PV-10, PJ-23 rest, PV-16 | `customer_web/data/support_repository.dart`, `customer_web_booking_details_modal.dart`, `customer_login_screen.dart`, `web/_redirects`, worker login and registration | 3 |

### Agent 2 (backend)

| # | Branch | Finding IDs | Files | Depends on |
|---|---|---|---|---|
| 1 | `backend-security-1` (#49) | PR49-R1, R2 (then SR-01-07, 09, PR-4 merge) | `admin.routes.ts`, `refund-approval.service.ts`, `governance.controller.ts`, `admin.controller.ts`, `docs/PILOT_REMAINING.md` | none |
| 2 | `first-admin` | LA-02 | `backend/scripts/assign-super-admin.ts`, `set-admin-password.ts`, a new test | none (parallel with 1) |
| 3 | `fix-sos-server` | SOS-01, SOS-03, SOS-04 | `sos-alert.service.ts`, `worker.controller.ts`, `customer-sos.controller.ts`, `support-safety.controller.ts` | 1 |
| 4 | `privacy-erasure` | PV-01, 02, 06, 07; SR-25 / PV-05; PV-14 | `account-erasure.service.ts`, `auth.controller.ts`, `worker.controller.ts`, `app.ts`, `upload.routes.ts` | 3 |
| 5 | `backend-journey-1` | PJ-02, 03, 04, 05 (accepted flag), 06, 07, 17, TGA-01, TGA-02, SR-07 rest; consent fields for PJ-23 | `booking.controller.ts`, `worker.controller.ts`, `admin.controller.ts`, `bookings-command-center.controller.ts`, `money-hub.controller.ts`, scheduler | 1, 3, 4 |

### Agent 3 (scripts and deploy)

| # | Branch | Finding IDs | Files | Depends on |
|---|---|---|---|---|
| 1 | `fix-forward-51` (push, PR, finish) | P51-1..4, P54-1..5, D-10 (NEXT_STEPS doc) | as on the branch | none |
| 2 | `ops-backup-and-migrate` | D-02, LA-04, D-04, D-05, SR-26 (re-apply erasures) | `backup.sh`, `migrate.sh`, restore runbook | 1; PV-01 fix for re-apply |
| 3 | `ops-server-proof` | LA-01 proof, D-07 | whatever the first server run breaks | founder server |

### Agent 4 (docs and review)

| # | Task | Finding IDs | Files |
|---|---|---|---|
| 1 | Merge-ready: #58, #59, tracker v2, playbook | - | `docs/pilot-ops/` |
| 2 | Review each code PR before merge (M1-M9) | per PR | `OPEN_PR_REVIEWS.md` |
| 3 | Re-run this tracker after M3 and M7 | all | tracker files |

### Anti (docs and business)

| # | Branch | Finding IDs | Files | Depends on |
|---|---|---|---|---|
| 1 | #56, #57 | - | `docs/pilot-business/`, `docs/public-launch/` | none |
| 2 | `privacy-doc-corrections` | PV-08, 09, 15, 17 wording; PJ-24 drafts | `docs/legal/`, `docs/playstore/`, `PLAY_STORE_DATA_SAFETY.md` | founder's `[[FILL]]` values |

### Copilot (comms)

| # | Branch | What | Files |
|---|---|---|---|
| 1 | `pilot-comms` | Add "SOS does not call anyone yet: dial 112" to worker and customer messages | `docs/pilot-comms/` |

### Founder (in order)

1. Say "dial 112" to every worker until SOS is fixed (SOS-01, 02).
2. Start MSG91 / DLT registration (longest wait).
3. Server, domain, backup bucket, Firebase (PJ-01), Truecaller, Maps key.
4. Ask the CA about GST (PJ-14); fill and get the legal drafts reviewed (PJ-24).
5. After M4: create the first admin and enrol 2-step (SR-05).
6. Phone tests with `DEVICE_TEST_PLAYBOOK.md`.
7. Fix GitHub billing so CI runs again.

### Local evidence before any merge (CI is blocked)

From the repo root on the PR branch:

```powershell
git fetch origin
powershell -ExecutionPolicy Bypass -File scripts\ci\local_evidence.ps1 -AllowedPaths '<folders for that queue>'
```

| Queue | Also run |
|---|---|
| Agent 1 | `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`; merged-manifest check per flavor for M3 |
| Agent 2 | in `backend/`: `npm ci`, `npx prisma migrate deploy` (empty local database), `npm run typecheck`, `npx vitest run --fileParallelism=false` (add `-BackendOwner` only if you own the shared test database) |
| Agent 3 | `bash -n` on changed `.sh`; PowerShell parse of changed `.ps1`; `bash scripts/tests/failclosed_tests.sh` for `fix-forward-51`; `bash deploy/staging/local_check.sh --image-checks` |
| Docs | `gitleaks git --redact --log-opts="origin/main..HEAD" .`; `git diff --name-only origin/main...HEAD` |

Until `fix-forward-51` merges, check the evidence report does not say the secret scan used `FALLBACK`.

## 4. Founder actions (detail and proof)

Commands marked `PS>` run on the founder's laptop in the repo folder, `$` on the server. Full steps: `TODAY_FOUNDER_CHECKLIST.md`. Never paste a secret into chat or a doc.

| # | Action | Blocks | Proof that it is done |
|---|---|---|---|
| F1 | Lightsail instance (Mumbai, 2 GB+), static IP, firewall 22 (own IP), 80, 443; domain and three A records | D-01, LA-01 proof, every server gate | `PS> ssh -i <key.pem> ubuntu@<ip> "lsb_release -ds"`; `PS> Resolve-DnsName staging-api.<domain> -Type A`; screenshot of the firewall tab |
| F2 | Backup bucket and access key; turn on bucket versioning (or use an upload-only key) | SR-26, D-02, LA-04 | `$ ./backup.sh` then `./restore-test.sh` prints `RESTORE TEST PASSED`; screenshot of versioning |
| F3 | MSG91 account and DLT registration (start first: longest wait) | D-01 (pilot mode), real OTP for every user | An OTP SMS arrives on a Jio and an Airtel phone; `$ bash deploy/staging/server_env_check.sh` shows the pilot SMS lines PASS |
| F4 | Bootstrap the server with `--mode pilot` for real users | D-01, LA-03 | `$ cat ~/.fixkaro-deploy/mode` prints `pilot`; `PS> curl.exe -s https://staging-api.<domain>/ready` shows `"database":"connected"` |
| F5 | Store `DATA_ENCRYPTION_KEY` in a password manager and two offline copies | D-08 (bank details unreadable if the box dies) | The last 6 characters of each copy match the server's |
| F6 | Fill `alert.env` (Telegram or email) | D-09, LA-08 | A test alert arrives on the founder's phone (screenshot) |
| F7 | Truecaller console: Android credentials for both apps; client IDs on laptop and server | Truecaller login (T01, T02) | `PS> ...\setup_local_secrets.ps1 -CheckOnly` shows both IDs `KEPT`; T01 passes |
| F8 | Google Maps key: restrict to the two apps and Maps SDK; billing alert | Maps in the release app | Screenshot of the restriction; map tiles show in the release app |
| F9 | Firebase: SHA-1 for both apps, `google-services.json`, service account into `staging.env` (mode 600) | PJ-01 (P0) | T25 passes on each worker phone; `$ docker compose --env-file staging.env logs backend \| grep -c "FIREBASE_\* is not fully set"` prints 0 for the latest start |
| F10 | Create the first admin, set password, enrol TOTP (**needs LA-02 merged first**) | LA-02, SR-05 | Screenshot of the authenticator prompt at admin login, then of the dashboard |
| F11 | Legal: fill every `[[FILL]]` in `docs/legal/`, lawyer review, publish the privacy URL; grievance contact | PJ-24, PJ-23 text, Play listing | `PS> Select-String -Path docs\legal\*.md -Pattern '\[\[FILL'` returns only the open-questions file; the privacy URL opens in a browser |
| F12 | CA: GST registration, rate and base; TDS on worker payouts (**UNVERIFIED** until answered) | PJ-14, PR-3 | CA's written answer filed; `gstPercent` updated to match |
| F13 | Sign the 12 policies in `PILOT_POLICIES.md`; confirm prices | PJ-02, PJ-14 behaviour, support answers | Every "Founder decision" box ticked and dated |
| F14 | Recruit and approve workers (2+ per trade), KYC in the app, with signed consent until PJ-23 ships (lawyer to confirm that is enough) | PJ-23, pilot supply | Screenshot of the Admin worker list showing `VERIFIED` per trade |
| F15 | Support and on-call numbers, company UPI ID | Stop triggers, refunds | The blanks in `DAY1_FOUNDER_SHEET.md` filled; a test call answered |
| F16 | Play Console account and internal testing; add the Play signing SHA-1 to Truecaller, Firebase, Maps | Public launch | Install from the Play link on a real phone |
| F17 | GitHub billing (or wait for the 1 January reset) | All CI gates | A new run on `main` shows 3 green checks |

## 5. Verified only on a real device or server

None of these has been run. In priority order:

| # | What | Why first | How |
|---|---|---|---|
| 1 | The image builds, migrates and starts on Linux (LA-01) | If it fails, there is no server | `bash deploy/staging/local_check.sh --image-checks` on a PC with Docker (the GitHub `docker-smoke` workflow needs billing), then the Ubuntu bootstrap with `umask 077` |
| 2 | Backup restores, including on a fresh box with the offline key (D-07) | Data loss is unrecoverable | `./restore-test.sh`; one restore on a new instance |
| 3 | Real OTP SMS on Jio, Airtel, Vi | Nobody can sign in without it | T03 / T04 |
| 4 | FCM job alert (T25), screen on and locked | PJ-01 | `FCM_SETUP_AND_T25.md` §4 |
| 5 | Truecaller 1-tap, customer and worker; phone without Truecaller | Main login path | T01, T02, T03 |
| 6 | Booking to cash, double taps, role isolation, flags (T04, T11, T12, T23, T24) | Core revenue path | `REAL_PHONE_TEST_PLAN.md` §3b, first table |
| 7 | Cash repair and Money Hub with the known workarounds (T31, T32, T26, T27) | Support will need them on day 1 | §3b, second table |
| 8 | Offline, slow network, duplicate booking, permissions, small screens (T13, T14, T16, T17, T19-T22, T34, T35); also the completion sheet on a small phone (UX1-38) | Low-end phones | §3b, third table |
| 9 | Founder tools and admin (T05-T07, T15, T28-T30, T33, T36, T37) | Operability | §3b |
| 10 | QR web login (T08-T10), Hindi (T18) | QR can stay off | §3b |
| 11 | Deployed web on the real domain: headers, TLS, `go_nogo.ps1` | Only if web is offered | `LAUNCH_DAY_RUNBOOK.md` T-1 |

## 6. Readiness model

Nothing merged since v1 closes a gate, so the scores are unchanged.

**Method:** the same as `docs/LAUNCH_READINESS_AUDIT.md` (13 December): soft launch = the 14 Gwalior pilot gates, public launch = those 14 plus 10 public gates, each gate equal, "half" = 0.5. Technical rows are the same checklists, unweighted mean of nine. These are judgement scores, not measurements, and they do **not** subtract for open defects: read them with the burn-down above.

### 5a. Launch gates by category

| Category | Soft launch (pilot) | Public launch | Gates still open | Each closes |
|---|---|---|---|---|
| Product and code | 3 of 3 = 100% | 5 of 5 = 100% (adds account erasure and encrypted bank numbers, fixed in code since the audit) | none | - |
| Legal and business | 1 of 5 = 20% | 1.5 of 6 = 25% | privacy/terms (half), runbooks (half), prices, workers, support numbers; GST/legal review (half) | ❌ gate: +7.1 pilot / +4.2 public. Half: +3.6 / +2.1 |
| Server and providers | 0 of 4 = 0% | 0 of 6 = 0% | server with TLS, real OTP, KYC storage, backup drill; API monitoring, server load test | same |
| Real devices | 0 of 2 = 0% | 0 of 3 = 0% | signed builds on phones, full booking run; push verified | same |
| Commercial and external | - | 0 of 4 = 0% | Razorpay live, Play listing, external security review, pilot results | +4.2 public each |
| **Total** | **4 of 14 = 29%** (was ~30%) | **6.5 of 24 = 27%** (was 19%) | | |

The pilot score has not moved: everything built since 13 December (scripts, runbooks, fixes) still waits for a real server, real phones and real people.

### 5b. What each founder or agent step adds (pilot / public)

| Step | Gates closed | Pilot | Public |
|---|---|---|---|
| F1 + F4 server with TLS | server | +7.1 | +4.2 |
| F3 MSG91 live | real OTP | +7.1 | +4.2 |
| F9 storage + KYC upload tried | KYC storage | +7.1 | +4.2 |
| Signed builds installed | signed builds | +7.1 | +4.2 |
| Full booking run on phones | booking run | +7.1 | +4.2 |
| F2 restore drill | backup drill | +7.1 | +4.2 |
| F13 prices | prices | +7.1 | +4.2 |
| F14 workers | workers approved | +7.1 | +4.2 |
| F15 numbers | support and on-call | +7.1 | +4.2 |
| F11 legal published | privacy/terms half to full | +3.6 | +2.1 |
| Runbooks used in a dry run | runbooks half to full | +3.6 | +2.1 |
| **All of the above** | | **29% → 100%** | **27% → 69%** |
| T25 push, F6 alerts, load test | push, monitoring, load | - | +4.2 each |
| Razorpay live, Play listing, external review, pilot results | commercial | - | +4.2 each |
| F12 CA answer | GST/legal half to full | - | +2.1 |

### 5c. Technical rows (estimates where the audit did not list each item)

| Component | 13 Dec | Now | Change and reason |
|---|---|---|---|
| Customer app / web | 75% | 75% | UX fixes do not move a checklist item; push and release build still unproven |
| Worker app | 71% | 71% | same |
| Admin panel | 83% | 83% | fake fallback number "85" still in `admin_money_hub_view.dart:1378` |
| Backend | 75% | 75% | SMS adapter still never sent live |
| Database / migrations | 50% | 58% | +0.5: bank numbers encrypted; no server restore or migration rehearsal |
| Payments | 58% | 58% | nothing tried with a real gateway |
| Security | 65% | 80% | +1.5: bank encryption (+1) and account erasure in code (+0.5); the CI secret scan now covers every commit a PR adds; no dependency audit or external review |
| Testing / CI | 56% | 56% | no APK/web build in CI, 22 files with skipped suites, CI billing-blocked |
| Infrastructure / staging | 25% | 33% | +0.5: monitoring and backup-retention scripts exist, never run on a server |
| **Technical readiness** | **~62%** | **~65%** | |

## Appendix: every finding

Branch column: what an unmerged branch would fix.


### P0

| ID | On main | Branch | Owner | Finding |
|---|---|---|---|---|
| LA-02 | OPEN |  | Agent 2 | No admin can ever sign in on a production database |
| PJ-01 | OPEN | `flutter-release-readiness`: PARTIAL | Founder+Agent 1+Agent 2 | Workers learn of new jobs only via FCM push; no job poll; missing FCM setup is silent |
| SOS-01 | OPEN |  | Agent 2+Founder | Worker SOS SMS/WhatsApp sender is a stub that reports success; nobody is alerted |
| SOS-02 | OPEN |  | Agent 1 | Offline worker SOS is queued but the app says operations were notified |
| UX1-11 | PARTIAL |  | Agent 1 | Customer MaterialApp lacks locale delegates; banner strings English |
| UX1-12 | PARTIAL |  | Agent 1 | Worker network errors and raw backend messages shown in English |
| UX1-7 | PARTIAL |  | Agent 1 | Worker repo returns fake success or hardcoded figures on network failure |
| UX2-7 | PARTIAL |  | Agent 1 | Address tap skips serviceability check; errors hidden; offline says no addresses |
| UX2-9 | PARTIAL |  | Agent 1 | My Tickets swallows errors and shows false empty state |
| LA-01 | FIXED_MAIN |  | Agent 3 | umask 077 before git clone makes the backend image unreadable to its own user |
| UX1-10 | FIXED_MAIN |  | Agent 1 | Worker form validators hardcoded in English |
| UX1-13 | FIXED_MAIN |  | Agent 1 | Worker force-update screen is a dead end (no Update button, no retry) |
| UX1-15 | FIXED_MAIN |  | Agent 1 | Complete Service sheet cannot be closed |
| UX1-2 | FIXED_MAIN |  | Agent 1 | Rapid taps on Pay Online / Retry fire duplicate create-order calls |
| UX1-3 | FIXED_MAIN |  | Agent 1 | Worker uploads full-size images (compressForUpload never called) |
| UX1-4 | FIXED_MAIN |  | Agent 1 | Worker cold start blocks runApp on notification permission, token and HTTP |
| UX1-5 | FIXED_MAIN |  | Agent 1 | Location stream plus 15s polling run together and drain battery |
| UX1-9 | FIXED_MAIN |  | Agent 1 | Registration drops the worker profile photo (local path never uploaded) |
| UX2-10 | FIXED_MAIN |  | Agent 1 | Edit Profile sheet overflows with keyboard open |
| UX2-26 | FIXED_MAIN |  | Agent 1 | Worker profile photo picker options do nothing |
| UX2-27 | FIXED_MAIN |  | Agent 1 | Worker support ticket silently lost offline |
| UX2-28 | FIXED_MAIN |  | Agent 1 | Certificate submission silently lost offline |
| UX2-29 | FIXED_MAIN |  | Agent 1 | Schedule save shows false success; on main every save is refused by the server |
| UX2-30 | FIXED_MAIN |  | Agent 1 | Voice Assist fake mic button and fake action confirmation |
| UX2-31 | FIXED_MAIN |  | Agent 1 | Performance screen fabricates 100% / 5.0 when offline |
| UX2-8 | FIXED_MAIN |  | Agent 1 | Reschedule modal spinner hangs forever on weak network |

### P1

| ID | On main | Branch | Owner | Finding |
|---|---|---|---|---|
| D-02 | PARTIAL |  | Agent 3+Founder | Off-box backups never expire and can be deleted from the box (same as SR-26) |
| LA-04 | PARTIAL |  | Agent 3+Founder | Bucket copies never pruned; bootstrap writes a delete-capable key (same as D-02) |
| PJ-02 | OPEN |  | Agent 2+Founder | Customer can cancel after the worker has arrived |
| PJ-03 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 2 | Worker is not told of cancel, reschedule, removal from a job or KYC result |
| PJ-04 | OPEN |  | Agent 2+Founder | One future job blocks every other accept |
| PJ-05 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1+Agent 2 | Auto-offer shows as accepted with no Accept button, then is taken back after 5 minutes |
| PJ-06 | OPEN |  | Agent 2 | Admin assign can overwrite a worker who has just accepted |
| PJ-09 | PARTIAL | `backend-security-1 + flutter-release-readiness`: PARTIAL / PARTIAL | Agent 2+Agent 1 | Mark paid on a cash booking is a fake success and can leak money with a stale online attempt |
| PJ-10 | OPEN |  | Agent 2+Agent 1 | Founder cannot confirm cash for a worker or void a wrong cash confirmation |
| PJ-11 | OPEN |  | Agent 2 | Customer 'I paid in cash' after completion is never recorded |
| PJ-12 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | Customer still sees Payment due after the worker confirms cash |
| PJ-13 | OPEN |  | Agent 2 | Money Hub shows zero cash collected, commission and margin for cash jobs |
| PJ-14 | OPEN |  | Founder+Agent 2 | Low-price jobs lose money (GST on top, flat travel credit, platform-funded coupons) |
| PJ-15 | PARTIAL |  | Agent 2 | Worker who accepts and then goes silent is not flagged |
| PJ-16 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | Offline complete stays shown as completed and credited when the server later refuses it |
| PJ-17 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 2+Agent 1 | Duplicate booking after app kill or slow-network timeout |
| PJ-18 | OPEN |  | Agent 2 | Address edited after booking moves the worker's destination with no check |
| PJ-19 | OPEN |  | Agent 2+Agent 1 | Founder cannot find bookings by customer phone number |
| PJ-20 | OPEN |  | Agent 2 | Audit-log screen shows only the latest 100 rows, filtered in the app |
| PJ-22 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 2+Agent 1 | Worker notification feed shows raw codes, misses admin events, mark-read does nothing |
| PJ-23 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1+Agent 2 | Worker app has no privacy/terms link and records no consent for ID or location |
| PJ-24 | OPEN |  | Founder+Agent 1 | Legal documents are drafts with [[FILL]]; in-app text is draft and incomplete |
| PR-2 | OPEN |  | Agent 2 | Bonus/penalty adjustments do not change withdrawable balance; self-approved |
| PR-3 | OPEN |  | Agent 2+Founder | GST computed before coupon; express fee untaxed |
| PR49-F3 | OPEN |  | Agent 1 | Admin app shows refund success on a 202 pending approval |
| PR49-R1 | ON_BRANCH_ONLY | `backend-security-1`:  | Agent 2 | PR #49: reply text can lead staff to refund twice |
| PR49-R2 | ON_BRANCH_ONLY | `backend-security-1`:  | Agent 2 | PR #49: non-ADMIN staff cannot enrol 2-step; the flag would lock them out |
| PV-01 | OPEN |  | Agent 2 | Account deletion should fail for every OTP user after the first, after their files are already deleted |
| PV-02 | OPEN |  | Agent 2 | Files are deleted before the database transaction; a late blocker or error keeps the account but loses its files |
| PV-03 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 + Agent 2 | Worker app has no privacy-policy link and records no consent at login, registration or ID upload (same as PJ-23) |
| PV-04 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | No in-app disclosure before the worker location prompt (tracking continues in a foreground service) or before notification prompts |
| PV-05 | OPEN |  | Agent 2 | Full phone numbers are written to server logs (same as SR-25) |
| PV-06 | OPEN |  | Agent 2 + docs | Customer deletion keeps the worker's job-proof photos of the customer's home |
| PV-07 | OPEN |  | Agent 2 | Worker support-ticket photos are never deleted |
| PV-08 | OPEN |  | Agent 2 + Agent 1 | 18+ is promised; the server never checks age, customers are never asked, and Data Safety says '18+ check' |
| PV-09 | OPEN |  | Founder + Agent 2 | Uploaded Aadhaar images show the full number; only the typed number is masked |
| PV-10 | OPEN |  | Agent 1 / Agent 3 | The privacy and terms links in customer login point to paths the repo's hosting config does not serve |
| SOS-03 | OPEN |  | Agent 2 | Customer SOS sends no push or SMS and is not in admin alerts |
| SOS-04 | OPEN |  | Agent 2 | Admin SOS tab shows an invented active incident when there are none |
| SR-01 | OPEN | `backend-security-1`: FIXED | Agent 2 | Idempotency keys are global (booking, payment, warranty) |
| SR-02 | OPEN | `backend-security-1`: FIXED | Agent 2 | /payments/refund skips the founder refund-approval limit |
| SR-03 | PARTIAL | `backend-security-1`: PARTIAL | Agent 2 | Approved over-limit refund never pays the customer; approval can run twice |
| SR-04 | OPEN | `backend-security-1`: FIXED | Agent 2 | OPS can mark any booking paid and apply any price adjustment |
| SR-05 | PARTIAL | `backend-security-1`: PARTIAL | Agent 2+Founder | Admin 2FA is optional |
| SR-06 | OPEN | `backend-security-1`: FIXED | Agent 2 | Customer verify-worker returns fabricated trust data |
| SR-07 | PARTIAL | `backend-security-1`: PARTIAL | Agent 2 | Over-limit approvals and money actions are open to any ADMIN without the founder |
| SR-11 | OPEN |  | Agent 2+Founder | Payout destination change: no cooling period, alert or audit; step-up off by default |
| SR-26 | PARTIAL |  | Agent 3+Founder | Backups keep erased users' PII; no step to re-apply erasures after restore |
| TGA-01 | OPEN |  | Agent 2 | Price-change approve answers success after any failure, no transaction |
| TGA-02 | OPEN |  | Agent 2 | A failed OTP SMS deletes its row, so the OTP outage trigger cannot fire |
| TGA-03 | OPEN |  | Agent 1 | Release app treats reschedule status 0 or 404 as success |
| UX1-1 | PARTIAL |  | Agent 1 | "Paid in Cash" marks booking settled even when the server call fails |
| UX1-16 | OPEN |  | Agent 1 | Local notification event titles/bodies hardcoded in English |
| UX1-19 | PARTIAL | `flutter-release-readiness`: PARTIAL | Agent 1 | Cart checkout does not keep bookingId across payment retry (duplicate booking) (same as PJ-17) |
| UX1-20 | OPEN |  | Agent 1 | Offline errors shown as empty/default states (bookings, earnings payout, KYC) |
| UX1-21 | OPEN |  | Agent 1 | Home catalog silently falls back to hardcoded data offline |
| UX1-23 | OPEN |  | Agent 1 | Worker OTP resend ignores failure, restarts timer and says sent |
| UX1-24 | PARTIAL |  | Agent 1 | Extra work quote / material sheets lose input and allow duplicate submits |
| UX1-25 | PARTIAL |  | Agent 1 | Dashboard Accept/Reject/Refresh lack loading and error handling |
| UX1-26 | OPEN |  | Agent 1 | startTransit queues server refusals; expense/proof/checklist never queue offline |
| UX1-27 | PARTIAL |  | Agent 1 | uploadFile unchecked cast; arrival override call unguarded |
| UX1-29 | PARTIAL | `flutter-release-readiness`: PARTIAL | Agent 1 | Sequential storage/session awaits before runApp delay first frame |
| UX1-30 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | Images decoded at full size (no cacheWidth/cacheHeight) |
| UX1-31 | OPEN |  | Agent 1 | shrinkWrap grids/lists inside scroll views defeat virtualization |
| UX1-32 | OPEN |  | Agent 1 | 10s tracking pollers keep running in background |
| UX1-33 | OPEN |  | Agent 1 | Customer app asks notification permission at cold launch |
| UX1-36 | OPEN |  | Agent 1 | Tap targets under 48dp in cart and worker task details |
| UX1-37 | OPEN |  | Agent 1 | Low contrast white text on softFawn/amber |
| UX1-38 | OPEN |  | Agent 1 | Overflows on 320-360dp / large font (completion sheet, QR confirm, grids, rows) |
| UX1-43 | OPEN |  | Agent 1 | Signed-in but unregistered worker skips registration after app restart |
| UX1-6 | PARTIAL |  | Agent 1 | Offline sync drops mid-sync actions, no retry timer, dedup merges multi-item actions |
| UX2-1 | OPEN |  | Agent 1 | Hinglish text in English map (truecaller.not_available) |
| UX2-11 | PARTIAL |  | Agent 1 | Chat crashes on malformed createdAt and wipes draft on send failure |
| UX2-12 | PARTIAL |  | Agent 1 | Report Issue offers new dispute when load fails; ignores failed create |
| UX2-13 | PARTIAL |  | Agent 1 | Warranty sheet says Ineligible with no Retry on network error |
| UX2-14 | PARTIAL |  | Agent 1 | SOS sheet has no spinner and unguarded tel: launch |
| UX2-17 | PARTIAL |  | Agent 1 | Address delete/default lack confirmation and error handling |
| UX2-19 | OPEN |  | Agent 1 | Share button claims link copied but copies and shares nothing |
| UX2-20 | OPEN |  | Agent 1 | Hardcoded English in address, schedule and service details |
| UX2-21 | OPEN |  | Agent 1 | Overflows on small screens / large font in customer secondary screens |
| UX2-32 | PARTIAL |  | Agent 1 | Worker profile edit lacks validation, loading guard and error handling |
| UX2-33 | PARTIAL |  | Agent 1 | Silent offline failures across worker screens |
| UX2-34 | PARTIAL |  | Agent 1 | Hardcoded English across worker secondary screens |
| UX2-36 | PARTIAL |  | Agent 1 | Language setting not synced; accessibility screen low contrast |
| UX2-37 | OPEN |  | Agent 1 | Header overflows in notifications and security sessions |
| D-01 | FIXED_MAIN |  | Agent 3 | Pilot stack would send every OTP to the in-box SMS stub |
| LA-03 | FIXED_MAIN |  | Agent 3 | Bootstrap never asks staging or pilot and never sets SMS adapter |
| UX1-40 | FIXED_MAIN |  | Agent 1 | Empty cart Explore Services does nothing on the home tab |
| UX2-15 | FIXED_MAIN |  | Agent 1 | Rewards wallet shows Rs 0 balance when offline |
| UX2-16 | FIXED_MAIN |  | Agent 1 | Extra work Pay balance button stuck busy if payment throws |
| UX2-18 | FIXED_MAIN |  | Agent 1 | Map picker has no Retry on reverse geocode failure |
| UX2-35 | FIXED_MAIN |  | Agent 1 | Fabricated review comment, referral code and Delhi city fallbacks |

### P2

| ID | On main | Branch | Owner | Finding |
|---|---|---|---|---|
| D-03 | OPEN |  | Agent 3+Founder | Primary bucket dumps are not encrypted client-side |
| D-04 | PARTIAL |  | Agent 3 | migrate.sh accepts a local dump whose upload failed |
| D-05 | PARTIAL |  | Agent 3 | No extra gate for data-destructive migrations |
| D-06 | OPEN |  | Agent 2+Agent 3 | Runtime image ships dev dependencies, src/ and every script |
| D-07 | OPEN |  | Founder+Agent 3 | Restore test only restores on the same box; new-server recovery and decrypt unproven |
| D-10 | PARTIAL | `fix-forward-51`: PARTIAL | Agent 3 | Release tooling copies the whole server env to the founder PC |
| D-11 | OPEN |  | Agent 3 | -AllowWrites treats any staging-api.* host as staging, even if it is the live pilot |
| D-12 | OPEN |  | Agent 3 | Runbook known-gaps text says /ready does not check migrations |
| D-14 | OPEN |  | Agent 3 | Postgres does not require TLS; Redis has no password (internal network only) |
| D-15 | PARTIAL |  | Agent 3 | Caddy waits for a healthy backend and drops it on /ready 503 |
| LA-11 | PARTIAL |  | Agent 3 | Firewall guidance missing; custom SSH port could be locked out |
| P51-1 | OPEN | `fix-forward-51`: PARTIAL | Agent 3 | GO needs a full staging.env on the laptop |
| P51-2 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Failing docker runs still print IMAGE CHECKS OK |
| P51-3 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Aborted smoke script reported as PASS |
| P51-4 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Unknown deploy mode passes a pilot server as staging |
| P52-1 | OPEN |  | Agent 1 | Warranty not eligible shows as check failure with useless Retry |
| P52-2 | OPEN |  | Agent 1 | SOS text promises a call that nothing enforces |
| P52-3 | OPEN |  | Agent 1 | Dialer failure message hidden behind the SOS sheet |
| P54-1 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Evidence script PASSes with gitleaks missing |
| P54-2 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Prisma changes pass without migrations applied |
| P54-3 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Edits during the evidence run are not detected |
| P54-4 | OPEN | `fix-forward-51`: FIXED | Agent 3 | ReportDir validated after checks |
| P54-5 | OPEN | `fix-forward-51`: FIXED | Agent 3 | Proposed CI skips tracked .env check on docs PRs |
| PJ-07 | OPEN |  | Agent 2 | Unassign always fails from ASSIGNED or EN_ROUTE |
| PJ-08 | OPEN |  | Agent 2 | Admin override Reassign writes workerId with no checks, lock or push |
| PJ-21 | OPEN |  | Agent 2 | Force-status skips the state machine: no notifications, worker release or money rows |
| PJ-25 | OPEN |  | Agent 1 | Worker snackbars show the server's English error text |
| PJ-26 | OPEN |  | Agent 2 | Customer pushes are English only; cancel push includes the admin's raw reason |
| PJ-27 | OPEN |  | Agent 2+Founder | GST charged before coupon; extra work adds no GST; price change leaves taxPaise stale |
| PJ-28 | OPEN |  | Founder+Agent 2 | Bills end in odd paise while cash is checked to the paisa |
| PJ-29 | OPEN |  | Agent 2+Founder | Extra-work commission hard-coded 20% on labour; no upper limit on a quote |
| PJ-30 | OPEN |  | Agent 2 | Admin override CANCEL has no status guard |
| PJ-31 | OPEN |  | Agent 2+Agent 1 | Payout-offset settlement not capped at worker earnings; dialog pre-fills full cash |
| PJ-32 | OPEN |  | Agent 2+Founder | Worker is shown a 99 rupee penalty that is never charged |
| PJ-33 | OPEN |  | Agent 2+Founder | Customer can report a worker no-show the minute the slot starts |
| PJ-34 | OPEN |  | Agent 1 | Command Center IN_PROGRESS filter fails; missing statuses; ASSIGNING_WORKER shown as Confirmed |
| PJ-35 | OPEN |  | Agent 2 | Admin endpoints return hard-coded figures and a document-status route saves nothing |
| PJ-36 | OPEN |  | Agent 2 | Push goes to one device per user |
| PJ-37 | OPEN |  | Founder+Agent 2 | No change-phone-number flow |
| PJ-38 | UNVERIFIED |  | Agent 2 | No server check or message for a wrong device clock |
| PJ-39 | OPEN |  | Agent 1 | Notification settings offer Email and SMS alerts that are never sent |
| PJ-40 | OPEN |  | Agent 1 | Customer web start and complete buttons fake success when the server refuses |
| PJ-41 | OPEN |  | Founder | Terms do not match code on fees (no-show, compensation, cash late fee) |
| PJ-42 | OPEN |  | Agent 2 | Worker performance and incentive screens load every audit row |
| PJ-43 | OPEN | `flutter-release-readiness`: FIXED | Agent 1 | No in-app disclosure for worker precise location beyond the OS prompt |
| PJ-44 | PARTIAL |  | Agent 1 | Customer tracking screen has no offline/stale banner |
| PJ-45 | OPEN |  | Agent 2 | Admin assignment skips the worker cash-in-hand limit |
| PR-1 | OPEN |  | Agent 2 | Manual payout batch with items[] takes amount/bank from request and can double pay |
| PR-10 | OPEN |  | Agent 2 | Dead duplicate worker OTP handler without IP limit or cooldown |
| PR-11 | OPEN |  | Agent 2+Agent 1 | No self-service data download for customers or workers |
| PR-12 | OPEN |  | Agent 2 | Admin privacy requests kept only in memory |
| PR-13 | UNVERIFIED |  | Agent 2 | Erasure: audit rows from other writers may keep a professional name |
| PR-4 | OPEN | `backend-security-1`: FIXED | Agent 2 | Fractional amountPaise in a refund request gives 500 |
| PR-5 | OPEN |  | Agent 2 | Credit note amount not validated or capped |
| PR-6 | OPEN |  | Agent 2 | Receipt counts failed and pending refunds as refunded |
| PR-8 | OPEN |  | Founder+Agent 2 | SMS client retries after timeout/5xx, so one login can cost 2-3 SMS |
| PV-11 | OPEN |  | Agent 2 + Agent 1 | Consent choices are not saved: notification and email toggles do nothing; there is no withdraw function |
| PV-12 | OPEN |  | Agent 2 / Founder | No way to get a copy of your data in the app; the admin export is partial and no request is ever executed |
| PV-13 | OPEN |  | Founder + Agent 1 | No Grievance Officer anywhere in the apps; the support phone is a placeholder |
| PV-14 | OPEN |  | Agent 2 + docs | A worker with Rs 0.01 to Rs 499.99 unpaid earnings, or a deactivated account, can never delete |
| PV-15 | OPEN |  | Agent 3 + docs | A backup restore brings erased people back, and backup retention is not stated (same as SR-26) |
| PV-16 | OPEN |  | Agent 1 + Agent 2 | Consent record is missing for customer web and checkout sign-in; OTP consent is written before the number is proven |
| PV-17 | OPEN |  | docs | Policy says website deletion works; QR web sessions are always refused, OTP web sessions when step-up is on |
| PV-18 | OPEN |  | Agent 2 | Records that hold personal data are never purged (OTP, rate limits with IP and phone, audit, login history) |
| PV-19 | OPEN |  | Agent 2 | Unauthenticated events endpoint accepts any userId and properties; erasure never touches AppEvent |
| SR-10 | OPEN |  | Agent 2 | Concurrent cash-settlement voids write the DEBIT ledger row twice |
| SR-13 | OPEN |  | Agent 2 | Job timeline returns raw audit newState to workers, including open-pool viewers |
| SR-17 | OPEN |  | Agent 2 | Inventory admin routes sit outside the admin RBAC hook and postponed-module 404 |
| SR-19 | OPEN |  | Agent 2 | Hard-coded founder phone is SUPER_ADMIN; ADMIN with no role rows counts as super |
| SR-20 | OPEN |  | Agent 2 | Warranty claim status has no state machine |
| SR-21 | OPEN |  | Agent 2 | Admin access token has no sid; logout/revoke leaves it valid up to 15 minutes |
| SR-23 | OPEN |  | Agent 2 | Per-account admin lockout lets anyone keep an admin locked out |
| SR-25 | OPEN |  | Agent 2 | Full phone number logged at info level on OTP request |
| SR-33 | OPEN |  | Agent 1 | No FLAG_SECURE on OTP, KYC and payout screens |
| TGA-04 | OPEN |  | Agent 2 | Admin bell low-rating and cash-over-limit alerts can never fire |
| TGA-05 | OPEN |  | Agent 2 | Role matrix test skips nested admin routes |
| TGA-06 | OPEN |  | Agent 2 | Payment kill switches have no refusal test |
| UX1-14 | OPEN |  | Agent 1 | Profile completion "Select Services"/"Add Address" opens Earnings tab instead of Profile |
| UX1-17 | OPEN |  | Agent 1 | Profile/referral/coupon/review-photo data layer messages hardcoded English |
| UX1-18 | OPEN |  | Agent 1 | Other hardcoded English from inventory (verification summary, GPS errors, web checkout) |
| UX1-28 | OPEN |  | Agent 1 | Field issue report sheet has no double-tap guard |
| UX1-34 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | Customer flavor declares foreground-location and wake-lock permissions |
| UX1-39 | OPEN |  | Agent 1 | Small fonts, compact density and 4 fixed tabs truncate on small phones |
| UX1-41 | OPEN |  | Agent 1 | Step-up OTP dialog: no resend, empty submit, wrong fallback text, generic offline error |
| UX1-42 | OPEN |  | Agent 1 | Web QR login panel has no Retry when it fails |
| UX1-44 | OPEN |  | Agent 1 | Cancelling Start Job OTP leaves CTA on "Arrived at Location" |
| UX1-46 | OPEN |  | Agent 1 | QR confirm done state has no Done button |
| UX1-47 | OPEN |  | Agent 1 | Task details shows "Task not found" with no spinner or retry |
| UX1-8 | PARTIAL |  | Agent 1 | Duplicate cash confirm / payout without stable idempotency key |
| UX2-2 | OPEN |  | Agent 1 | l10n test never checks placeholder filling despite its name |
| UX2-22 | PARTIAL |  | Agent 1 | Low contrast text, Confirm tappable while geocoding, unwrapped referral code |
| UX2-23 | PARTIAL |  | Agent 1 | Missing double-tap guards; warranty dropdown not isExpanded |
| UX2-24 | OPEN |  | Agent 1 | Tight rows, missing login CTA when logged out, raw messages (customer) |
| UX2-25 | OPEN |  | Agent 1 | Receipt gate, English day names, no notifications refresh, empty SnackBar, legal sheet height |
| UX2-3 | OPEN |  | Agent 1 | Acronym strings identical in Hindi and English |
| UX2-38 | OPEN |  | Agent 1 | Worker secondary row overflows and unscrollable certificate sheet |
| UX2-39 | PARTIAL |  | Agent 1 | Undersized tap targets on worker profile |
| UX2-4 | PARTIAL |  | Agent 1 | l10n test one-way placeholder check, no ARB check, regex gaps |
| UX2-40 | OPEN |  | Agent 1 | Hardcoded English fallbacks, raw amounts/timestamps, payouts formatting |
| UX2-41 | OPEN |  | Agent 1 | No pull-to-refresh on notifications; modal controllers not disposed |
| UX2-5 | OPEN |  | Agent 1 | OTP and Truecaller buttons do not disable each other |
| UX2-6 | OPEN |  | Agent 1 | No widget test for Truecaller in-flight state |
| D-08 | FIXED_MAIN |  | Agent 3+Founder | DATA_ENCRYPTION_KEY exists only on the box; offline copy not enforced |
| D-09 | FIXED_MAIN |  | Agent 3 | Disk can fill from old images and build cache; no disk alert |
| D-13 | FIXED_MAIN |  | Agent 3 | backup.env and staging.env permissions never enforced |
| LA-05 | FIXED_MAIN |  | Agent 3 | Nothing stops bootstrap before the data key is backed up |
| LA-06 | FIXED_MAIN |  | Agent 3 | Pre-migration dump stays on the box; backup set up after migrating |
| LA-07 | FIXED_MAIN |  | Agent 3 | GitHub host key trusted on first use |
| LA-08 | FIXED_MAIN |  | Agent 3 | No disk alert and no image or build-cache prune |
| LA-09 | FIXED_MAIN |  | Agent 3 | Bucket name not validated although backup.env is run by bash |
| LA-10 | FIXED_MAIN |  | Agent 3 | Loose email validation feeds staging.env and Caddyfile |
| LA-12 | FIXED_MAIN |  | Agent 3 | local_check.sh reuses the live image tag |
| LA-13 | FIXED_MAIN |  | Agent 3 | Production build_all never builds the admin web |
| LA-14 | FIXED_MAIN |  | Agent 3 | build_all -ServerEnvFile copies the whole server env to the laptop |
| UX1-35 | FIXED_MAIN |  | Agent 1 | Nested MaterialApp for maintenance/force-update |

### P3

| ID | On main | Branch | Owner | Finding |
|---|---|---|---|---|
| P3-1 | OPEN |  | Agent 2 | Others can use up a phone number daily OTP cap |
| P3-3 | OPEN |  | Agent 2 | 2 MB avatar limit checked only after body is read |
| P4-1 | OPEN |  | Agent 2 | Reconciliation CSV download is checked as view, not export |
| P4-2 | OPEN |  | Agent 2 | No index on otp_verifications.created_at or bookings created_at/completed_at |
| P4-3 | OPEN |  | Agent 2 | OTP failure rate counts a replaced code as a failure |
| PR-Q1 | OPEN |  | Agent 2 | If storing a successful idempotent answer fails, a retry reruns the handler |
| PV-20 | OPEN | `flutter-release-readiness`: FIXED | Agent 1 | 'All data encrypted in transit': release builds also allow cleartext to development addresses (same as SR-31) |
| PV-21 | OPEN | `flutter-release-readiness`: PARTIAL | Agent 1 | Unused permissions: location and foreground service in admin, foreground service in customer; NFC and basic phone state merged from the payment SDK |
| PV-22 | OPEN |  | Agent 1 | Crashlytics collects by default with no opt-out; raw exception text is sent |
| PV-23 | OPEN |  | Agent 1 | Banner images fall back to images.unsplash.com, which receives the phone's IP |
| PV-24 | OPEN |  | Agent 1 | iOS has no camera or photo usage strings |
| SR-08 | OPEN |  | Agent 2 | OPS wallet adjust: no cap, self-approved, lost-update balance |
| SR-09 | OPEN | `backend-security-1`: FIXED | Agent 2 | Cancel/reschedule idempotency replay runs before ownership check |
| SR-12 | OPEN |  | Agent 2 | OPS can verify a bank method and release payout holds without maker-checker |
| SR-14 | PARTIAL |  | Agent 2 | KYC/proof/photo URLs are not restricted to our bucket |
| SR-15 | OPEN |  | Agent 2 | Unassigned worker keeps read access to job expenses |
| SR-16 | OPEN |  | Agent 2 | Coupon list and validate are unauthenticated |
| SR-18 | UNVERIFIED |  | Agent 2 | Storage-URL onSend hook signs any own-bucket path in a JSON reply |
| SR-22 | OPEN |  | Agent 2 | TOTP secret is encrypted with JWT_SECRET |
| SR-24 | OPEN |  | Agent 2 | QR login is open to social engineering (QRLjacking) |
| SR-27 | OPEN |  | Agent 2 | CORS accepts any http://localhost origin in production |
| SR-28 | OPEN |  | Agent 2 | JWT verify errors are echoed to the client |
| SR-29 | OPEN |  | Agent 2 | zod below fixed version can exhaust memory on oversized arrays |
| SR-30 | PARTIAL |  | Agent 1 | Release build falls back to debug signing without key.properties |
| SR-31 | OPEN | `flutter-release-readiness`: FIXED | Agent 1 | Cleartext allowlist (localhost/LAN) ships in release network config |
| SR-32 | PARTIAL | `flutter-release-readiness`: FIXED | Agent 1 | API_BASE_URL may be http:// in a release build |
| SR-35 | OPEN | `flutter-release-readiness`: FIXED | Agent 1 | debugPrint writes FCM token prefix and workerId in release builds |
| SR-36 | OPEN |  | Agent 3 | Release builds do not obfuscate or split debug info |
| SR-37 | OPEN |  | Agent 1 | Discontinued transitive package google_maps_flutter_ios |
| TH-1 | OPEN |  | Agent 2 | Test phones built directly from clock digits (4 files still match) |
| TH-2 | OPEN |  | Agent 2 | Phones derived from clock-based tag/suffix (29 files still match) |
| UX1-22 | OPEN |  | Agent 1 | Trust worker verification shows raw e.toString() |
| UX1-45 | OPEN |  | Agent 1 | RangeError crash in Payouts tab when account details are under 4 chars |
| P3-2 | WONT_FIX |  | Agent 2 | Claim from a crashed request answers 409 to a new body for 24 h |
| P3-4 | FIXED_MAIN |  | Agent 2 | /ready only detects stuck migrations if the migrations folder is missing |
| P3-5 | WONT_FIX |  | Agent 2 | Old dev/test database without rate_limit_records fails OTP routes |
| P4-4 | WONT_FIX |  | Agent 2 | Cash mismatch rupee total visible with dashboard:view |
| P4-5 | WONT_FIX |  | Agent 2 | Ready history keeps only the last 500 answers |
| PR-Q4 | FIXED_MAIN |  | Agent 2 | Late deletion refusal gave the step-up proof back |
| SR-34 | WONT_FIX |  | Agent 1 | Crashlytics log/recordError have no PII scrubbing |
