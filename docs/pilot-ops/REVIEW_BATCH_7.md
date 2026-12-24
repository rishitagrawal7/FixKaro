# Review batch 7

2026-12-24. Read-only. Base: `origin/main` 50def94. No CI, no backend tests (shared DB).

## Verdicts

| Branch | Head reviewed | State | Verdict |
|---|---|---|---|
| `flutter-contracts-2b` (#85) | c2ca568 | already on `main` | MERGE-OK; follow-ups A1, A2 |
| `flutter-contracts-2c` (#91) | 65ecd06 | already on `main` | MERGE-OK |
| `flutter-pilot-polish` (#96) | aee0e0e | already on `main` | MERGE-OK; follow-up A3 |
| `gradle-align` (#98) | 06066fd | open | MERGE-OK; build a release before shipping |
| `fix-v1` | e2e8810 | open | MERGE-OK |
| `fix-v2` | 1b47615 | open | MERGE-OK |
| `fix-v3` | 66ef006 | open | **FIX FIRST** |

## Fix first

**V3-1. The unclaimed-booking alert reaches nobody.**
`backend/src/routes/admin.routes.ts:4836-4863` adds `BOOKING_UNCLAIMED` to `/api/v1/admin/support/inbox-full` (:4282). No file under `lib/` calls that route. Show it on an admin screen or send it by a channel the founder watches.

**Merge rule for v3:** never without v2. On its own, v3 auto-offers more bookings (`backend/src/jobs/scheduler.ts:134-156`) while the offer timer does not know `BOOKING_WORKER_REASSIGNED`, so it can undo a founder's reassignment. v2 adds that action.

## Follow-ups (not blocking these branches)

Backend (Agent 2):

- **B1, money audit.** `AuditLog` has no `reason` column, so these writes fail silently: price adjust `backend/src/controllers/bookings-command-center.controller.ts:1034` and its approval :1090. v2 fixes only the on-behalf one (:410). On `main` today.
- **B2, money.** The server still accepts lowering a paid bill: `bookings-command-center.controller.ts:936` and approval :1050 check only confirmed cash. The override `backend/src/routes/admin.routes.ts:4659` records money owed for UPI only, not card (matters if online payment is on).
- **B3, double booking (v3).** Accept (`worker.controller.ts:1228-1310`) and dispatch (`worker-dispatch.service.ts:169-174`) check "busy" without locking the worker, so two simultaneous claims can both pass.
- **B4 (v3).** A booking more than 2 hours past its slot is never offered again and stays `ASSIGNING_WORKER`; its alert disappears after 24 hours.
- **B5 (v2).** An unassigned booking is auto-offered to someone else after about 5 minutes, so the founder cannot hold it. The removed worker is skipped when an earlier assign record names them.
- **B6 (v2).** Reassigning to the same worker while en route sets the job back to `ASSIGNED` and sends "New job assigned".
- **B7 (v1).** The arrival check on reschedule runs outside a lock (`booking.controller.ts:1467`). The customer's cash handover is recorded once per booking, so a second attempt leaves no new record (`cash-collection.controller.ts:467-476`).

Flutter (Agent 1):

- **A1.** The bill guard is check-then-send in one screen (`admin_bookings_center_view.dart:560-575`). A payment arriving in between, or a staff request approved later, is not covered. The real fix is B2.
- **A2.** `admin_bookings_view.dart:741-746` lowers prices through the override route without that guard.
- **A3.** Crash redaction is unchanged (`lib/core/utils/redact_pii.dart:12-42`). Run today, these pass through: `(987) 654-3210`, `phone=98765.43210`, `code: 4821`, `password was hunter2`, bare coordinates, unlabelled name and address. Publish `storeUrl` before turning on forced update.

## What was tried

- **2b:** new commits refuse to lower unless every payment is unpaid cash, re-read the bill first, and block Cancel while saving. With that change reverted, 6 price tests fail.
- **2c:** the only new commits are the 2b fix merged in; its own two commits were cleared in batch 5.
- **Polish:** forced block now needs the switch, a link and an older version (`app_config_service.dart:132`). With it reverted, the no-link test fails. If the config fetch fails, the block lifts (safe side).
- **v1:** customer cancel and reschedule are refused after arrival, including inside the cancel transaction.
- **v2:** unassign and reassign lock rows, check state and eligibility, notify both workers, and drop a removed worker's access. No money or payment record is touched.
- **Gradle:** two version lines only; no key, signing or ProGuard files. Kotlin stays 2.3.20; Flutter 3.50 lists 2.4.10 but upgrades a lower one with a warning ([source](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions), read through a summary). This **corrects batch 6 H1**, which said such a build should fail.

## Merge order and dependencies

1. `fix-v1` (independent).
2. `fix-v2`.
3. `fix-v3`, after V3-1, and only with or after v2.
4. `gradle-align` (independent); then build and smoke a signed release, because the new Android Gradle plugin changes R8.

Flutter 2b, 2c and polish are merged already. `git merge-tree` shows no conflicts between the open branches or with `main`.

## Checks run

- `flutter test` on 50def94: 1154 pass, 1 fails (`test/release_readiness_test.dart`, known on `main`).
- Fix reverted: 7 new tests fail (6 price, 1 update).
- v1 + v2 + v3 merged in a scratch clone: `tsc --noEmit` clean.
- gitleaks on all seven ranges: no leaks.
- **Not run:** backend tests (so "v1-v3 tests fail without the fix" is unproven), APK build, CI. "Flutter 3.50.4" is unverified; this PC has 3.44.9.
