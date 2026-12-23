# Independent review of open and recently merged PRs

| | |
|---|---|
| Date | 2026-12-23 |
| Base | `origin/main` @ `4b83921` (PR #53 merged) |
| Method | Read-only: `git show`, `git diff`, `git merge-tree`. No tests, Docker, database or device runs |
| CI | **None of these PRs has had a CI run.** GitHub refused the jobs for billing. This review is the only check so far |
| Data | `OPEN_PR_REVIEWS.csv` (claims and required fixes) |

## Verdicts

| PR | State | Verdict |
|---|---|---|
| #49 `backend-security-1` (`21fb0b9`) | open | **MERGE-AFTER-FIX** (2 fixes) |
| #51 `launch-automation-3` | already merged (`1dc580d`) | **Keep, fix forward** (4 fixes). No revert |
| #52 `ux-pilot-fixes-4` | already merged (`ef74711`) | **Keep, fix forward** (3 fixes). No revert |
| #33 `launch-day-runbook` (`cb0794c`) | open | **DO-NOT-MERGE**: close it |
| #54 `launch-automation-4` (added below) | merged (`363869c`) | **Keep, fix forward** (5 fixes). No revert |
| `backend-journey-1`, `flutter-release-readiness` | not on origin when checked | not reviewed |

**Update at `main` @ `d264ae8`:** #54 reviewed; #49 is still open at `21fb0b9`; #33 was not re-checked; all four #51 fix-forwards are **still open**.

No PR earned a plain MERGE. A second reviewer tried to overturn every verdict and required fix: all held, with one correction to #49's first fix (included below).

## PR #49 backend-security-1: MERGE-AFTER-FIX

The merged tree has no conflicts. A type check (`tsc --noEmit`) on a scratch copy of the merged tree passed. No migrations, no new dependencies, no `lib/` changes. The one new flag (`admin_totp_required`) is OFF by default. `main` has changed no backend file since the branch base.

### Claims

| ID | Status | Proof (merged-tree lines) |
|---|---|---|
| SR-01 idempotency scope | FIXED (server) | `idempotency.service.ts:28` keys are `userId:sha(route):key`; all callers use it; longest key fits the 255 columns |
| SR-02 `/payments/refund` limit | FIXED on that route; **PARTIAL** as a control | `payment.controller.ts:733` applies the limit cumulatively; other routes bypass it (SR-07) |
| SR-03 approval pays and runs once | FIXED for refunds; **PARTIAL** | atomic claim `admin.routes.ts:1530`; real gateway call `refund-approval.service.ts:100`. Payout and price approvals still report `executed: true` on failure (`admin.routes.ts:1605, 1616`) |
| SR-04 OPS mark-paid / price approval | FIXED for OPS and STAFF | `bookings-command-center.controller.ts:1052, 1490`. An ADMIN can still turn a FAILED or REFUNDED payment into CAPTURED via `/override` (`admin.routes.ts:4648`) |
| SR-05 admin 2-step | **PARTIAL** | login refusal works (`admin.controller.ts:5845`); non-ADMIN staff cannot enrol (R2) |
| SR-06 verify-worker | FIXED | returns 501 (`customer-profile.controller.ts:591`); no other route returns the badge |
| SR-07 founder approval | **PARTIAL** | approval processing needs the founder over the limit; Money Hub request + approve has no limit (`money-hub.controller.ts:331, 426`) |
| SR-09 cached cancel/reschedule | FIXED | only reachable with the caller's own key |
| PR-4 whole-paise refunds | FIXED | `.int()` at `payment.controller.ts:666` |

### Required before merge

**R1 (High): the instructions can cause a double refund.**
- Where: `backend/src/routes/admin.routes.ts:1578, 1588`; `backend/src/services/refund-approval.service.ts:105`; `docs/PILOT_REMAINING.md` (backend-security-1 section).
- Problem: a gateway timeout is saved as FAILED although the money may have gone, and the reply says "retry or by bank transfer". The same text covers "a refund is already pending" and a read error after the gateway call. The doc tells ops to pay every `APPROVED_PENDING` by hand.
- Fix:
  - FAILED: "Use Money Hub Retry only. No bank transfer until Razorpay shows no refund".
  - REFUND_ALREADY_PENDING: "Wait for the refund in progress".
  - Wrap the read at line 105 so a read error returns `SENDING`.
  - Suggest a bank transfer **only** when the payment is still CAPTURED and is UPI or has no gateway id. `NOT_A_CAPTURED_GATEWAY_PAYMENT` also covers already-REFUNDED payments, so that reason alone is not enough (second-pass correction).
  - Make the doc match.

**R2 (High once the flag is on): the documented 2-step rollout locks out all non-ADMIN staff.**
- Where: `backend/src/controllers/governance.controller.ts:69, 519, 537, 581`; `backend/src/controllers/admin.controller.ts:3518`; `docs/PILOT_REMAINING.md`.
- Problem: the doc says every staff member enrols first, but OPS, FINANCE, SUPPORT, CONTENT and STAFF get 403 on 2-step setup.
- Fix:
  - Let any signed-in staff role call its own TOTP status, setup and verify, and exempt those three paths in the admin hook.
  - Refuse to turn the flag on while any active admin or staff account is not enrolled (409 with the count).
  - Document that a founder who loses their phone while the flag is on has no in-app recovery.
  - Add tests for OPS enrolment and for the refusal.
- Minimum to merge: correct the doc and flag text ("do not turn on while any non-ADMIN staff exist") and keep the flag OFF.

**Fix prompt for Agent 2 (paste as is):**

> On branch `backend-security-1`, fix only these two things. No schema change.
> (R1) In `admin.routes.ts` around lines 1578-1590 and `refund-approval.service.ts:105`: a FAILED gateway refund must say "use Money Hub Retry only, no bank transfer until Razorpay shows no refund"; REFUND_ALREADY_PENDING must say "wait for the refund in progress"; a read error after `sendRefunds` must return SENDING; suggest bank transfer only when the payment is still CAPTURED and is UPI or has no gateway payment id. Make `docs/PILOT_REMAINING.md` match.
> (R2) Let every signed-in admin/staff role use its own TOTP status/setup/verify (`governance.controller.ts:519,537,581` and the admin RBAC hook); refuse to enable `admin_totp_required` while any active admin/staff account is not enrolled (409 with the count); document the lost-phone case.
> Add tests to `tests/security1_real_db.test.ts`: gateway failure and already-pending never suggest a bank transfer; a read failure after the gateway call reports SENDING; an OPS user can enrol; the flag refuses to turn on while an active staff account is not enrolled.

### Follow-ups (not merge blockers; mostly already on `main`)

1. **P1, other ways around the founder limit:** Money Hub request + approve; splitting a refund on `/admin/payments/:id/refund` (`admin.controller.ts:2340`) or `/financial-adjustments` (`:4909`); cancel-with-refund by OPS (`bookings-command-center.controller.ts:722`).
2. **P1, the founder's approval inbox is empty:** `lib/features/admin/presentation/admin_approval_engine_view.dart:144` filters `PENDING`; the server sends `PENDING_APPROVAL`. Amounts also show Rs 0. Fix with the merge, or refund directly until then.
3. **P1, fake success:** `admin_payments_payouts_view.dart:141` says "Refund processed successfully" on a 202; approving shows success on `APPROVED_PENDING`.
4. P2: a crash after the claim leaves APPROVED with nothing paid.
5. P2: `admin:reset-2fa` leaves the founder refused while the flag is on; recovery codes are shown but never accepted.
6. P2: `feature-flag.service.ts:21` swallows a database error, so the 2-step flag reads as OFF.
7. P2: generic approvals store no amount or requester (`admin.routes.ts:1425`).
8. P2: reusing one key on another booking replays the first answer.

### Owner commands before merging #49

Run on the merged tree. `DATABASE_URL` for tests must point to a local `fixkaro_test_b`, `fixkaro_test_admin` or `fixkaro_test_load` database. Coordinate first: that database is shared.

```powershell
git fetch origin
git switch -c merge-check origin/main
git merge --no-ff origin/backend-security-1
cd backend
npm ci
npx prisma generate
npx prisma migrate deploy
npm run typecheck
npx vitest run --fileParallelism=false tests/security1_real_db.test.ts tests/founder_control_layer.test.ts tests/b12_ops_people_console.test.ts tests/b6_money_hub.test.ts tests/security_group2_duplicates_races.test.ts tests/step49_customer_five_features.test.ts tests/load_race_and_resilience_real_db.test.ts tests/security/item1_global_error_id_sweep.test.ts tests/security_refund_lock.test.ts tests/step16_payments_razorpay.test.ts tests/youpi_attack_real_db.test.ts tests/item1_pilot_critical_mutations_smoke.test.ts
npx vitest run --fileParallelism=false
cd ..
gitleaks git --redact --log-opts="origin/main..HEAD" .
```

## PR #51 launch-automation-3 (already merged): keep, fix forward

LA-13, LA-14 and the QA fixes are fixed by reading; D-10 is **partial**. No Docker run or real build was done.

| Claim | Status | Proof |
|---|---|---|
| LA-13 admin web for non-staging builds | FIXED (real build UNVERIFIED) | `build_all.ps1:184-204` |
| LA-14 redacted server env only | FIXED | `build_all.ps1:133-160` |
| D-10 no full env off the server | PARTIAL | `server_env_check.sh` exists; `go_nogo`/`preflight` still need the full file (fix 1) |
| docker-smoke workflow | FIXED, with false-PASS gaps (fixes 2, 3); run UNVERIFIED | manual trigger only, read-only permissions, no secrets |
| Smoke filter, secret-file scans, duplicate keys | FIXED | `local_check.sh:127`; `image_checks.sh:19-26`; `server_env_check.sh:17-21` |

### Required fix-forward (Agent 3)

1. `scripts/release/go_nogo.ps1:93`, `preflight_release.ps1:155-157, 192, 202`: GO is only possible with a full `staging.env` copy on the laptop. Add `-ServerEnvChecked`, refuse full env files, update `LAUNCH_DAY_RUNBOOK.md` and `docs/NEXT_STEPS_FOR_ME.md`.
2. `deploy/staging/image_checks.sh:16, 20-36`: if every `docker run` fails, it still prints "IMAGE CHECKS OK". Fail on a non-zero exit; require a numeric uid.
3. `deploy/staging/local_check.sh:120, 127`: a smoke script that aborts is reported as PASS. Require its `Summary:` line.
4. `deploy/staging/server_env_check.sh:34-42`: an unreadable or missing mode file passes a pilot server as "staging mode". Fail on an unknown mode.

**Fix prompt for Agent 3:**

> New branch from `main`. Fix only: (1) `go_nogo.ps1`/`preflight_release.ps1`: add `-ServerEnvChecked`, refuse a full env file, update the two docs; (2) `image_checks.sh`: fail when a `docker run` fails, require numeric uid; (3) `local_check.sh`: fail if smoke output has no `Summary:` line; (4) `server_env_check.sh`: fail when the deploy mode is neither `pilot` nor `staging`. Check with `bash -n`.

Follow-ups: `image_checks.sh:45` prints PASS when `ss` is missing; `local_check.sh:38` may abort on macOS bash 3.2; `server_env_check.sh:27` misses `export YOUPI_...`; the admin web build does not check the compiled API host.

### Owner commands (on `main`)

```powershell
bash -n deploy/staging/local_check.sh
bash -n deploy/staging/image_checks.sh
bash -n deploy/staging/server_env_check.sh
bash deploy/staging/local_check.sh --image-checks
```

The last one needs a PC with Docker. On the server, as the deploy user: `bash ~/fixkaro/deploy/staging/server_env_check.sh`.

## PR #52 ux-pilot-fixes-4 (already merged): keep, fix forward

No `pubspec`, backend or dependency changes. Every new `tr()` key exists in English and Hindi. No old test was found that the change breaks. Whether `test/ux4_fixes_test.dart` compiles is **UNVERIFIED** (not run).

| Claim | Status |
|---|---|
| Schedule uses the real server shape (UX2-29) | FIXED |
| No Rs 0 wallet offline (UX2-15) | FIXED |
| Report-issue retry, mobile (UX2-12) | FIXED (web complaint dialog not touched) |
| Map retry (UX2-18) | FIXED |
| No signed-out fake registration | FIXED |
| Profile photo upload (UX2-26) | FIXED |
| SOS never silent (UX2-14) | PARTIAL: the dialer-failure message is hidden behind the sheet |
| Warranty retry (UX2-13) | PARTIAL: "not eligible" shows as "could not check" with a useless Retry |
| Never shows defaults as saved | PARTIAL: after a partial save, missing days show defaults unmarked |
| Worker load-failed states (UX2-33, UX1-20) | PARTIAL: certificates and earnings transactions still swallow errors |
| Translated labels (UX2-34), chat (UX2-11), address load errors (UX2-7) | PARTIAL: other English remains; worker chat and checkout unchanged |

No double submit or pop-before-await defect was found in the changed flows.

### Required fix-forward (Agent 1)

1. `lib/features/booking/presentation/warranty_claim_sheet.dart:99-106`: the server answers "not eligible" with HTTP 400, which the app shows as a check failure. Treat 400 as not covered, with a **neutral** message ("claim already open" is also a 400), and no Retry.
2. `lib/core/l10n/strings_common.dart:446, 924` (`sos.sent`): "We will call you now" is not enforced by any code. Remove the promise, unless the founder staffs and watches the SOS queue.
3. `lib/features/booking/presentation/safety_sheet.dart:79-83`: show the dialer failure inside the sheet, not in a SnackBar behind it.

**Fix prompt for Agent 1:**

> New branch from `main`. (1) `warranty_claim_sheet.dart`: treat HTTP 400 from warranty eligibility as "not covered" with a neutral message and no Retry; (2) remove "We will call you now" from `sos.sent` in English and Hindi; (3) show `sos.dialer_failed` inline in `SafetySheet`. Add widget tests. Run `flutter analyze` and `flutter test`.

Follow-ups: a second tap on the photo button while the picker is open shows "Photo not saved"; `updateProfile` keeps the avatar locally even if the server call failed; a schedule with end before start gets only a generic message; the SOS message shows the raw booking id.

### Owner commands (on `main`, repo root)

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test test/ux4_fixes_test.dart test/ux3_fixes_test.dart test/l10n_test.dart test/customer_safety_test.dart test/worker_app_test.dart test/flutter_contracts_test.dart
flutter test
```

## PR #54 launch-automation-4 (merged, `363869c`): keep, fix forward

Read-only. The three `.ps1` files parse cleanly; no script, test or Docker run. This section had one reviewer and no second pass.

| Question | Answer |
|---|---|
| Can `local_evidence.ps1` print PASS when a step failed? | No failed or crashed command gives a PASS step. There is **no timeout**, so a hang produces no report. Overall PASS is still possible when gitleaks is missing (weaker fallback scores PASS, `:109-113`) or `backend/prisma` changed (migrations never applied, `:217`) |
| Can it run against a non-allowlisted database? | No direct route found: only local `fixkaro_test_b`, redirecting URL keys refused (`:198-206`). Limits: an SSH tunnel on localhost looks local; one test creates sibling `fixkaro_test_b_*` databases |
| Does the report always say CI did not run? | Yes, in every report it produces (`:227, 244`). Crash paths produce no report and no overall PASS |
| Flutter version and restore steps | 3.50.4 fits `pubspec.lock` and the steps match `ci.yml`; CI itself is unpinned. Restore needs a clean tree and saves a patch first |
| Does `ci.yml.proposed` variant B skip the price-card test? | No: `docs/ops/` is excluded from skipping (`:44`). It does drop the tracked-`.env` name check on docs-only PRs (`:136-154`) |

### Required fix-forward (Agent 3)

1. `scripts/ci/local_evidence.ps1:112`: gitleaks missing must give INCOMPLETE, not PASS.
2. `:189-219`: if `backend/prisma/**` changed, add an INCOMPLETE row "migrations on a fresh database"; correct the note at `:217`.
3. `:222`: fail if the working tree is dirty at the end, not only if HEAD moved.
4. Validate `-ReportDir` (`:250`) before any check.
5. `docs/pilot-ops/ci.yml.proposed:141-150`: fail on tracked `.env*` except `*.example`.

**Fix prompt for Agent 3:**

> New branch from `main`. In `scripts/ci/local_evidence.ps1`: (1) gitleaks missing gives INCOMPLETE; (2) `backend/prisma` changes give INCOMPLETE "migrate deploy not run", and fix the migrations note; (3) FAIL if the tree is dirty at the end; (4) validate `-ReportDir` before any check. In `docs/pilot-ops/ci.yml.proposed` add the tracked-`.env` name check. Do not edit `ci.yml`. Parse-check the script. Then land #51 items 1-4 from `OPEN_PR_REVIEWS.md`.

### #51 fix-forwards on current `main`

| Item | Status | Where |
|---|---|---|
| 1 full env needed for GO | STILL-OPEN | `go_nogo.ps1:93`; `preflight_release.ps1:155-157, 202` |
| 2 false "IMAGE CHECKS OK" | STILL-OPEN | `image_checks.sh:16-36` |
| 3 aborted smoke counted as PASS | STILL-OPEN | `local_check.sh:120, 127-129` |
| 4 unknown mode treated as staging | STILL-OPEN | `server_env_check.sh:34-42` |

### Owner commands (on the fix branch)

```powershell
git fetch origin
gitleaks version
powershell -ExecutionPolicy Bypass -File scripts\ci\local_evidence.ps1 -AllowedPaths 'scripts/**','docs/pilot-ops/**'
```

The report must show the gitleaks scan, not `FALLBACK`. For a Prisma change, also run `npx prisma migrate deploy` on an empty local throwaway database.

## PR #33 launch-day-runbook: DO-NOT-MERGE

- It conflicts (add/add) with `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md`, which `main` already has in a newer form.
- Its go/no-go command passes a full `staging.env` to the laptop, which later reviews removed or flagged.
- Action: close the PR. Nothing to run.

## Suggested order

1. Agent 2 fixes R1 and R2 on #49; run the commands above; merge.
2. With it, Agent 1 fixes the approval inbox filter, or the founder will not see refunds waiting for approval.
3. Agent 3 and Agent 1 land the #51 and #52 fix-forwards on separate branches (no shared files).
4. Close #33.
5. Review `backend-journey-1` and `flutter-release-readiness` when they are pushed. If `backend-journey-1` touches `admin.routes.ts`, merge #49 first.
