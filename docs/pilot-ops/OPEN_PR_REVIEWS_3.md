# PR reviews, round 3

| | |
|---|---|
| Date | 2026-12-24 |
| Base | `origin/main` @ `0e825e1` |
| Method | Read-only. No tests, builds, Docker, cloud calls or device runs |
| CI | Billing-blocked: none of these PRs has had a CI run |
| Data | `OPEN_PR_REVIEWS_3.csv` |

## Verdicts

| PR | State | Verdict |
|---|---|---|
| #49 `backend-security-1` | open (`21fb0b9` on origin; **newer fixes `7c602ce` are local, not pushed**) | **MERGE-AFTER-FIX** (4 fixes, on the local commits) |
| #64 `fix-forward-51` (`abd1d23`) | open | **MERGE-AFTER-FIX** (3 fixes) |
| #56 `pilot-business-docs` | open | **MERGE-AFTER-FIX** (2 doc fixes before workers see it) |
| #57 `public-launch-docs-2` | open | **MERGE-AFTER-FIX** (1 wording fix; light check only) |
| #63 `flutter-release-readiness` | **already merged** | **Keep, fix forward** (4 fixes) |
| #60 `launch-automation-5` (Lightsail) | **already merged** | **Keep, fix forward** (3 fixes) |
| #33 | open | unchanged: DO-NOT-MERGE, close it |
| #65 `device-test-playbook` | open | written by this reviewer: **not self-reviewed** |

No PR earned a plain MERGE (#56 was first judged MERGE; the second pass overturned it). `fix-forward-63` and `backend-journey-1` do not exist on origin; a local `fix-sos` branch has no commits yet.

## #49 backend-security-1: MERGE-AFTER-FIX

Reviewed the **local** `7c602ce`. R1 (double-refund advice) and R2 (staff 2-step lockout) are **fixed**. No merge conflict; `tsc --noEmit` and gitleaks clean; no tests run. No double-refund path was found; Razorpay's own duplicate protection is **UNVERIFIED**.

| # | Severity | Required fix |
|---|---|---|
| 1 | High | **Refund ledger row can be lost** (`payment.controller.ts:1204-1216`, `refund-outcome.ts:16-21`): if the webhook lands before the timeout is recorded, nothing books the debit. Present on `main` too; the branch claims to close it |
| 2 | High | **A refund can stay PENDING forever** (`money-hub.controller.ts:491-517`): if the gateway refuses on re-check there is no exit, the amount stays reserved, and no screen calls re-check |
| 3 | Medium | **Line endings:** `booking.controller.ts` was rewritten to CRLF (5,838 diff lines, 12 real) and will conflict with other branches |
| 4 | Medium | Money Hub approve answers success when the outcome is unknown (`money-hub.controller.ts:480`) |

A claim that webhook plus re-check can book a refund twice was **rejected** on the second pass (row lock and foreign key).

**Fix prompt (Agent 2):**

> On local `backend-security-1`, fix only these, then push once. No schema change. (1) One helper that, in a transaction with the refund row locked, writes the refund DEBIT only if no ledger row for the booking already names that gateway refund id; use it in the webhook and when an unknown-outcome update matches 0 rows but the refund is PROCESSED. (2) Add a founder-only, audited "mark not sent" for a pending-reconcile refund older than 1 hour that sets FAILED so Retry (same key) works; say Razorpay must first show no refund. (3) Restore LF in `booking.controller.ts`. (4) Approve must answer 409 when the final status is PENDING. Add tests for each.

**Owner commands (local test database only):**

```powershell
git diff --stat origin/main...backend-security-1
cd backend
npm ci
npx prisma generate
npx prisma migrate deploy
npm run typecheck
npx vitest run --fileParallelism=false tests/security1_real_db.test.ts tests/security_timeout_retry.test.ts tests/b6_money_hub.test.ts tests/item5_failed_refunds_alert_retry.test.ts tests/booking_payment_critical_fixes.test.ts tests/step16_payments_razorpay.test.ts tests/security_refund_lock.test.ts tests/founder_control_layer.test.ts tests/b9_governance.test.ts
npx vitest run --fileParallelism=false
cd ..
gitleaks git --redact --log-opts="origin/main..HEAD" .
```

Follow-ups (Agent 1): a Re-check button; the app says "could not cancel" on a 409 although the booking is cancelled (`booking_repository.dart:458`).

## #64 fix-forward-51: MERGE-AFTER-FIX

P51-2 to 4 and P54-1 to 5 are **fixed**; P51-1 is **partial**. No new path was found where a failed or skipped check ends PASS or GO. Merge-tree, syntax parses and gitleaks are clean.

| # | Severity | Required fix |
|---|---|---|
| 1 | Medium | `image_checks.sh:56`: `ss` does not exist in Git Bash or macOS, so a healthy run now always FAILS there |
| 2 | Medium | `cloud_common.ps1:66`: an empty `describe-budgets` reply stops the first budget ever being created (AWS empty-output behaviour **UNVERIFIED**) |
| 3 | Medium | Documented commands no longer succeed: `NEXT_STEPS_FOR_ME.md:82`, `TODAY_FOUNDER_CHECKLIST.md:138`, `LIGHTSAIL_FIRST_RUN_GUIDE.md:87`, the command `bootstrap_server.sh:469` prints |

**Fix prompt (Agent 3):**

> On `fix-forward-51` only: (1) `image_checks.sh`: if `ss` is missing on a non-Linux host, print SKIP and finish INCOMPLETE, never "IMAGE CHECKS OK"; keep FAIL on Linux. (2) `cloud_common.ps1`: treat an empty, exit-0 `describe-budgets` reply as no budgets; make the fake return that and add a first-budget test. (3) Update the three docs and the printed command to use `-ServerEnvChecked` (with `-WebUrl` and `-ServerRestoreTested` for go_nogo).

**Owner commands (Windows, Git Bash, on the branch, clean tree):**

```powershell
git merge-tree --write-tree origin/main origin/fix-forward-51
bash -n deploy/staging/bootstrap_server.sh
bash -n deploy/staging/image_checks.sh
bash scripts/tests/failclosed_tests.sh
bash deploy/staging/local_check.sh --image-checks
```

The last needs Docker, and fails on Windows until fix 1. The fake-failure tests run only on Windows Git Bash.

## #56 pilot-business-docs: MERGE-AFTER-FIX

The money amounts in the worker pack match `PILOT_POLICIES.md`. Do not hand it to workers yet.

| # | Severity | Required fix |
|---|---|---|
| 1 | High | `WORKER_PACK.md:11` tells workers to show the app's "Digital ID Card" before starting. There is no such screen |
| 2 | High | No safety instruction at all. Add: **the SOS button does not call anyone yet; dial 112**, and the helpline `[[FILL]]` |

Also fix in the same edit: discipline rules not in the policies (`:33, :35`), a "live selfie" step that does not exist (`:58`), wrong coupon arithmetic (`RATE_CARD_GWALIOR.md:39`: GWALIOR50 cannot apply below ₹299), and a search summary marked VERIFIED (`:17`). External market prices were **not checked**.

**Fix prompt (Anti):** "In `WORKER_PACK.md` delete the Digital ID Card and live-selfie steps; add SOS-does-not-call-anyone, dial 112 and the helpline; remove or mark `[[FILL: founder approval]]` the rules at :33 and :35; say the credits are unapproved and paid by hand. In `RATE_CARD_GWALIOR.md` correct the coupon arithmetic and mark unopened sources UNVERIFIED."

**Before merge:** `git diff --stat origin/main...origin/pilot-business-docs`, then gitleaks on the branch.

## #57 public-launch-docs-2: MERGE-AFTER-FIX (light check)

Only the roadmap table and safety wording were checked; the eight documents were **not** verified line by line.

- **Fix:** `PUBLIC_LAUNCH_ROADMAP.md:22-30` scores "Core App & Backend Code" 90% and names only payout, GST and SMS-cap items. `LAUNCH_BLOCKERS_TRACKER.md` has open launch blockers (SOS sends nothing, account deletion, first admin). Say so next to the score.
- Follow-up: `SUPPLY_AND_OPS_PLAN.md:30` plans founder cover for SOS; note that SOS alerts nobody today.

**Fix prompt (Anti):** "In the roadmap readiness table add a line: open launch blockers per `LAUNCH_BLOCKERS_TRACKER.md` (SOS-01/02, PV-01, LA-02) and do not present the core code as launch-ready."

## #63 flutter-release-readiness (merged): keep, fix forward

PJ-01, 05, 16, 22, 43, SR-35 and PV-04, 10, 21 are fixed on the app side (static). PJ-03, 09, 12, 17, 23, PV-03, 08, 20 and SR-31, 32 are **partial**. R8 rules are **UNVERIFIED** (no release APK built). All four risks raised before the merge went in unfixed:

| # | Severity | Required fix |
|---|---|---|
| 1 | P1 | A reused checkout key returns a **cancelled** booking; on the cash path it can read as confirmed (`cart_repository.dart:190-200`; `booking.controller.ts:341-377`) |
| 2 | P1 | After one "I paid cash" tap, mobile tracking hides Pay online even if the worker never confirms (`active_booking_tracking_screen.dart:814`; the extra-work card still offers it) |
| 3 | P1 | Worker ID consent and location disclosure survive logout: the next worker on the phone gets consent pre-ticked (`worker_repository.dart:58-66`) |
| 4 | P2 | Customer web still asks cash payers to pay (`customer_web_my_bookings_view.dart:807, 847`; `customer_web_booking_details_modal.dart:1273`; `customer_web_shell.dart:388`) |

**Fix prompts:**

> **Agent 2:** in booking creation, before either replay, if the booking with that idempotency key is CANCELLED answer 409 `BOOKING_CANCELLED`; add a test.
> **Agent 1:** (a) on that code clear the checkout key and retry once; (b) keep Pay online inside the cash-waiting card; (c) remove the consent, location-disclosure, confirmed-job and read-notification keys in `purgeOfflineData`; (d) in `lib/features/customer_web` use `isPaymentSettled` for every due/pay decision. Add widget tests.

Follow-ups: the release network config does not stop Dart's own sockets using plain HTTP (safety rests on the API URL guard); that guard accepts some IP-literal forms of a private address when a build flag is wrong.

**Owner commands on `main`:**

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --flavor customer -t lib/main.dart --dart-define=API_BASE_URL=https://<staging>
flutter build apk --release --flavor worker -t lib/worker_main.dart --dart-define=API_BASE_URL=https://<staging>
```

Then on a phone: Truecaller login, push, map, worker location with the screen off.

## #60 Lightsail scripts (merged): keep, fix forward

No critical or high issue. Dry run is the default, changes need typed confirmation, the firewall is replaced and read back, and destroy is limited to the exact tagged name. No action wildcard in the IAM policy.

| # | Severity | Required fix |
|---|---|---|
| 1 | Medium | `budget_alert.ps1:52`: credits are counted by default (AWS API docs, not tested), so no alert while credits last |
| 2 | Medium | Success is not verified after create or destroy. **#64 fixes this: merge it** |
| 3 | Medium | The founder checklist's rollback command omits `-KeepStaticIp`, so the IP is released and DNS points nowhere after a restore |

**Fix prompt (Agent 3, after #64):** "Set `IncludeCredit=$false` and `IncludeRefund=$false` on the budget, and tell the user to check an existing budget in the console; add `-KeepStaticIp` to the rollback command for a server that will be restored."

Follow-ups: the pilot server name is not protected from destroy (only names containing "prod" are); some IAM permissions are unused or broad.

**Before any `-Apply` (read-only dry runs):**

```powershell
powershell -ExecutionPolicy Bypass -File scripts\cloud\budget_alert.ps1 -Email <email>
powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_create.ps1 -SshCidr <your-ip>/32
powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_destroy.ps1 -InstanceName fixkaro-staging
```

## Suggested order

1. Merge #64 after its 3 fixes (it also fixes #60 item 2).
2. Fix and push #49, then merge.
3. Land the #63 fixes before any phone testing with real users.
4. Fix #56 before workers see it; #57 any time.
