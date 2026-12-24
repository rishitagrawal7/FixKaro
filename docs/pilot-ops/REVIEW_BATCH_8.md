# Review batch 8: PR 109-113

2026-12-25. Static review of the stated heads; **no test, server or database was run, CI not run**. Each PR is diffed against the one below it. "Would fail without the fix" is by reading.

**SHAs reviewed** (all equal the branch tips): 109 `79e8c29` (base `50def94`), 110 `2b1c0a7`, 111 `fdb8296`, 112 `b69dd9b`, 113 `e5ab8db`.

## Verdicts

| PR | Branch | Verdict |
|---|---|---|
| 109 | `backend-journey-1` | **MERGE-OK**, not to be deployed without 110 |
| 110 | `backend-contracts-1` | **FIX FIRST** on its own head. Both fixes are already in 113 |
| 111 | `fix-v1` | **MERGE-OK**, follow-ups |
| 112 | `fix-v2` | **MERGE-OK**, follow-ups |
| 113 | `fix-v3` | **MERGE-OK**, follow-ups |

## Merge order

**109 → 110 → 111 → 112 → 113, in one sitting. Deploy nothing until 113 is in.** Each branch contains the ones below it. If a PR's base is the branch below, retarget it to `main` after that one merges. Each head merges into current `main` (c48fa61) without a text conflict; the combined result has not been built or tested.

The alternative to "no deploy before 113" is to copy 113's two mark-paid/mark-failed guards into 110.

## 110: why FIX FIRST

1. **Blocker.** `controllers/bookings-command-center.controller.ts:1488-1530` (2b1c0a7): `POST /api/v1/admin/bookings-center/:id/mark-paid` still marks a waiting Razorpay payment CAPTURED with no gateway check. A later real capture is then skipped by the webhook and gateway refunds are refused. Fixed in 113 (`USE_VERIFY_GATEWAY`).
2. `controllers/money-hub.controller.ts:1394-1422` (2b1c0a7): `mark-failed` turns a captured Razorpay payment into FAILED, so a later cancel refunds nothing. Fixed in 113 (`GATEWAY_PAYMENT_CAPTURED`).

The test `security1_real_db.test.ts` "SR-04" at this head expects the hole in item 1; 113 changes its fixture.

## Follow-ups (none blocks the merge), money and safety first

| # | PR | Where | Problem | Fix |
|---|---|---|---|---|
| F1 | 111 | `services/booking-cancellation.service.ts:162-174` | An old arrival still counts after the worker is released and given the job again: customer cannot cancel, and the worker can record a no-show and take the fee without returning | Treat arrivals older than the latest release or assignment as stale |
| F2 | 111 | `controllers/booking.controller.ts:1465-1594` (fdb8296) | Arrive and reschedule can race; the arrival is then stale and the cancel block is lost | Re-read status and arrival inside the locked transaction |
| F3 | 112 | `controllers/bookings-command-center.controller.ts:1235` | Bulk ASSIGN skips every reassign check, on any status (API only; audit M3) | Use the single-reassign function, or refuse ASSIGN in bulk |
| F4 | 112 | same file `:1233`; `controllers/admin.controller.ts:5450` | Bulk and admin cancel do not tell the worker | Notify after the cancel commits |
| F5 | 112 | same BCC file `:700-720` | Customer push on reassign never sends: `saved` has no `customer` | `include: { customer: true }`; assert the push in the test |
| F6 | 112 | `lib/features/worker/services/worker_fcm_service.dart:173-177` | App does not refresh on JOB_REMOVED or JOB_RESCHEDULED | Add both to the refresh list |
| F7 | 109 | `controllers/worker.controller.ts:89,101,555,817` | 18+ check is skipped when no date of birth is sent | Require it before verification |
| F8 | 109 | `services/account-erasure.service.ts:171` | 50 permanently failing file deletions would block all newer ones | Order by last attempt |
| F9 | 113 | `jobs/scheduler.ts:140-158` | Unclaimed bookings that match nobody can fill the 50 per run and delay later ones | Page or rotate; fine at pilot size |

113 also changes behaviour: every unclaimed pay-after-service booking within 24 hours is now offered automatically. Turn this over with the pilot operator before go-live.

The reschedule worker lookup (`booking.controller.ts:1535-1549`) and admin override CANCEL (`routes/admin.routes.ts:4667`) are older problems: the first can double-book after a reassign, the second cancels any status without a gateway refund.

## What held

- Founder refund limit is cumulative on admin refund, adjustments, Money Hub approve and retry, and approvals (110 closes the split refunds that 109 still allows).
- No new double refund or payout path. Verify with Gateway fails closed. Price approvals are founder only with a stale-price check.
- Cancel after arrival is re-checked under the lock; cash confirm has no double collect; 112 repairs unassign, which always returned 409.
- 113: only the assigned worker can decline; unclaimed alert now reaches a screen (`admin_operations_alerts_panel.dart` on `main`), which closes batch 7's blocker.
- No migration or schema change, no new dependency (one npm script), no secret found (`gitleaks` on `50def94..e5ab8db`), no PII in the new push texts.
- Tests that would fail without the fix include: Money Hub over-limit refund and retry (109); "stays unpaid when the gateway…", split refunds, price approval applied (110); no cancel or reschedule after arrival (111); unassign and reassign checks (112); the six `fix_v3_real_db` cases and the USE_VERIFY_GATEWAY case (113). Weak: the two-taps test (timing) and one `fix_v2` case that already passed before (111/112).

## Not closed by this stack (still open from the authz audit)

- **M1**: force-status still has no transition check, and staff cancel-refunds ignore the founder limit (D33).
- **M2**: admin payout status is still an unconditional update.
- **E1**: the admin hook still reads `request.url`, so `%66eature-flags` gets a non-founder ADMIN to emergency flags and `PATCH /%73ettings`. It does not bypass the refund limit.
- Also: bookings-center price change has no founder limit (`bookings-command-center.controller.ts:1050-1095`).
- Other audit items were not re-checked here.
