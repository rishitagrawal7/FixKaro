# Backend queue (one list)

`origin/main` **3fa214b**, 2026-12-30. Read from code; nothing run, no backend branch touched. Items marked **V** were checked by the author; the rest by a read-only review agent. Contracts and tests are proposals.

`B` = `backend/src`, `C` = `B/controllers`, `R` = `B/routes`. Severity: **DB** deploy blocker, **PM** pilot must-have, **L** later.

## Already queued or open (do not start again)

| What | Where | Covers | Sev |
|---|---|---|---|
| Open PR #147 `backend-complaint-privacy` | authz | G01: assigned worker can read a customer's complaint (`C/booking.controller.ts:2588`, `C/worker.controller.ts:4303-4445`) | DB |
| Open PR #150 `backend-serviceability` | serviceability | G04, G23: a PIN with no online worker is refused (`B/services/location-distance.service.ts:596-630`) | DB |
| Open PR #137 `backend-config-lifecycle` | config | runtime `CREATE TABLE` (`C/b17-app-control-extended.controller.ts:604`) | DB before #129 |
| Open PR #140 `backend-alerts-sources` | failedSources | `GET /admin/alerts` returns `{alerts, failedSources}` | PM |
| Open PR #129 `deploy-hardening-2` | deploy owner | encrypt script, ops image check, DB role proof; findings 2-4 of batch 11 still open on its head | DB for deploy |
| Agent 2, money idempotency (FIX_PROMPTS_12 1B) | queued | compensation credit twice; refund-request dedupe; retry keys on cash refund owed, credit note (plus cap), job expense; cancel returns `refundStatus` | PM |

#113 and #131 are merged. The authz specs M1-M8, E1, O1-O4 have matching tests in `backend/tests/authz_p0p1_real_db.test.ts`.

## Open and unclaimed

Order of work: merge #147, #150, #140, #137 first (they touch `booking.controller.ts`, `worker.controller.ts`, `admin.routes.ts`), then prompt 1, 2, 3.

| Id | Sev | Where | Contract | Test that must fail before | After |
|---|---|---|---|---|---|
| Q01 V | DB | `C/payment.controller.ts:553-630` | `POST /payments/retry` runs the `PAYMENTS` gate (as `:214`): 503 `PAYMENTS_SUSPENDED` | flag off: retry is 503, no gateway order | #150 |
| Q02 | PM | `C/booking.controller.ts:279-310` | non-cash `POST /bookings` while payments gated: 503, no booking | flag off + UPI: count unchanged | Q01 |
| Q03 V | PM (DB if online pay on) | `R/admin.routes.ts:4680-4697` | override CANCEL goes through `cancelBookingWithRefund`, founder limit, tells the worker | captured gateway booking gets a refund row | 1B |
| Q04 V | PM, breaks scenario 9 | `C/admin.controller.ts:4794-4811`, `:830-860` | admin dispute note works on real tickets (today only `seedDisputes`, so 404). New `POST /admin/disputes/:id/reply {message}` (ADMIN, STAFF): 201, stored as a ticket message the customer sees in `GET /bookings/:id/disputes`, one push; notes and nothing else stay internal | note on a real ticket is 200; reply appears in the customer list | #147 |
| Q05 V | PM | `C/bookings-command-center.controller.ts:1087, 1143, 1203` | put `reason` inside `newState` (no `reason` column, writes are swallowed) | price adjust leaves an audit row | none |
| Q06 | PM | same `:989-1135`; `R/admin.routes.ts:4816` | lowering a card- or UPI-paid bill records money owed in the same transaction, before the adjustment is marked APPROVED | lower a paid bill: refund-owed row exists | 1B |
| Q07 | PM | `C/admin.controller.ts:2595-2665` | single payout PAID: same checks as batch (hold, suspension, verification); UTR already used: 409 `DUPLICATE_UTR` | held worker refused; second use of a UTR 409 | 1B |
| Q08 | PM | `C/payment.controller.ts:129-132` | create-order and retry: 409 `CASH_PENDING` while a cash claim is pending | pending claim: 409, no order | Q01 |
| Q09 | PM | `C/worker.controller.ts:1250-1370`; `B/services/worker-dispatch.service.ts:308-330`; `R/admin.routes.ts:4712-4730` | lock the worker row and re-check overlap inside accept, dispatch, reassign | two parallel claims: exactly one wins | none |
| Q10 | PM | `B/services/booking-cancellation.service.ts:165-177` | an arrival older than the latest assignment is ignored | arrive, release, reassign: no-show claim refused | none |
| Q11 | PM | `C/booking.controller.ts:1535-1549` | reschedule overlap uses `booking.workerId`, not the audit log | reassign then reschedule into a busy slot: 409 | #150 |
| Q12 | PM | `B/jobs/scheduler.ts:112-160`; `R/admin.routes.ts:5016`; `B/services/worker-dispatch.service.ts:248-270` | an unclaimed booking stays alerted past its slot; after N minutes one customer delay push and one founder alert (N: [[DECIDE]]) | 25 h overdue booking still alerts; two job runs give one push | #140 |
| Q13 | PM | job chat (`C/worker.controller.ts:~5815`), arrive (`B/services/booking-state.service.ts:124-133`), cash confirm (`C/cash-collection.controller.ts:700-735`) | one push each: chat to the other party, "arrived", "cash received" | repeat the action: one push | none |
| Q14 | PM | `C/bookings-command-center.controller.ts:702-722, 1245-1248`; `C/admin.controller.ts:5494` | admin/bulk cancel notifies the worker; reassign notifies the customer | spy on both notifications | none |
| Q15 V | PM | worker job view `GET /worker/jobs/:id` (`R/worker.routes.ts:218`) | add `address.landmark: string\\|null`, assigned worker only | assigned sees it; others 403 | #147 |
| Q16 V | PM | `B/services/pricing.service.ts:71-78` | `POST /bookings` and quote: archived `addressId` gives 404 `ADDRESS_NOT_FOUND` | archived address refused | #150 |
| Q17 | PM | `R/admin.routes.ts:4915-4919` | SOS alert text is a fixed short line: no description or GPS | alert lacks the ticket text | #140 |
| Q18 | PM | `B/utils/storage-urls.ts:110-113`; `B/app.ts:135, 468-475` | sign URLs only for an authenticated, non-error response; 404 does not echo the URL | anonymous 404 returns no signature | none |
| Q19 | PM | `C/workers-360.controller.ts:193-199` | drop `documentUrl` without `workers:kyc`; audit reads that include it | STAFF gets no URL | none |
| Q20 | PM | `B/services/account-erasure.service.ts:116-148` | erasure removes every `<folder>/<userId>/` file; replace removes the old one | two uploads, erase: both gone | none |
| Q21 | PM | `C/admin.controller.ts:1054-1072`; `C/worker.controller.ts:559, 827` | `VERIFIED` needs a date of birth, 18+ | no DOB: 400 | none |
| Q22 | PM | `B/services/service-otp.service.ts:196-226` | only the start OTP before start, only the completion PIN after | `ASSIGNED` response has no `completionPin` | app must accept it |
| Q23 | PM | `C/customer-support.controller.ts:102-130` | list also returns the caller's disputes and warranty claims with latest reply | opened dispute appears | Q04 |
| Q24 | PM [[DECIDE]] provider | `C/worker.controller.ts` | `POST /worker/jobs/:id/call-customer` -> `{dialNumber, expiresAt}` proxy number; 403 unless assigned and active | other worker 403; real number never returned | provider |
| Q25 | PM | `R/admin.routes.ts:1419, 252` | manual approval request stores `amountPaise`; row has `founderOnly` for the caller | money request can be approved | #140 |
| Q26 | L [[DECIDE]] | `B/services/booking-cancellation.service.ts:158-160, 215-260`; `B/services/late-fee.service.ts:23` | customer no-show: cash fee is recorded only when the cash late-fee flag is on (₹99 fee, ₹150 to worker) | decided policy asserted | founder |
| Q27 | L | admin workers | re-onboard route (proposed `POST /admin/workers/:id/re-onboard {reason}` -> pending verification; confirm the need) | rejected worker can be re-verified | founder |
| Q28 | L | `C/app-control-plane.controller.ts:25-130` | app config keys `minAppVersion, forceUpdate, storeUrl, latestAppVersion`: draft accepts any JSON; add defaults and validate types, `forceUpdate` needs a URL | bad type: 400 | none |
| Q29 | L (flag off) | `C/auth.controller.ts`, `C/worker.controller.ts` | Truecaller fallback, contract below | replayed proof: 409 | provider check |
| Q30 | L | see note | no-`gatewayPaymentId` refund shows in the list (`booking-cancellation.service.ts:63-66`); big price change needs founder; reschedule re-check inside lock (`booking.controller.ts:1598-1609`); held or same en-route reassign (`scheduler.ts:140-160`); scheduler cap (`:146-158`); erasure retry order (`account-erasure.service.ts:171`); server strips photo EXIF (`R/upload.routes.ts:64-85`); stale arrived replay (`worker.controller.ts:6120-6139`); PAID on ledger id without UTR returns 200 and retry of FAILED payout 409; STAFF promotion and `Retry-After` (`first-admin.service.ts:62`, `app.ts:236`); refresh grace (`auth.controller.ts:561-566`); change-password 401; reschedule key replay; `/payments/refund` own key; membership text "technician" | one per item | none |

**Truecaller contract (from #143):** under `/api/v1/auth/truecaller/fallback/` and `/api/v1/worker/auth/truecaller/fallback/`. `state {phoneE164}` -> `{state, expiresAt}` (single use, bound to phone, role, device). `verify {state, requestNonce, accessToken}` -> `{user, tokens}`; confirm with Truecaller, check audience and phone, reject replay atomically. Errors: 401 `TRUECALLER_PROOF_INVALID`, 410 `..._CHALLENGE_EXPIRED`, 409 `..._PROOF_REPLAYED`, 429 `..._RATE_LIMITED`, 503 `..._FALLBACK_UNAVAILABLE`. Share normal OTP limits; log no personal data.

**Deploy owner, not backend:** docker timeouts in `deploy/staging/monitoring/monitor.sh:117-198`; SOS count from incident rows (`:202-212`); SOS query assert (`scripts/tests/failclosed_tests.sh:292`); CSP and web build key if web ships (`deploy/staging/Caddyfile:28`, `build-web.ps1:10-20`); pin Flutter in CI (`.github/workflows/ci.yml:21`).

## Prompts

### Prompt 1: blockers and the broken scenario

```
Start: fetch; confirm #147, #150, #140, #137 are merged (if not, finish those first, do not redo them).
Branch: new from origin/main. Source: docs/pilot-ops/BACKEND_QUEUE.md (ids Q01-Q06, B = backend/src).
Already queued, do not touch: money idempotency (1B), config lifecycle, failedSources, authz fixes.
Q01 controllers/payment.controller.ts:553-630: retry must run the PAYMENTS gate like create-order :214.
    503 PAYMENTS_SUSPENDED, no gateway order.
Q02 controllers/booking.controller.ts:279-310: non-cash booking while gated: 503, nothing created.
Q03 routes/admin.routes.ts:4680-4697: override CANCEL uses cancelBookingWithRefund (founder limit,
    worker notified).
Q04 controllers/admin.controller.ts:4794-4811: note works on real tickets, not seedDisputes. Add
    POST /api/v1/admin/disputes/:id/reply {message}: saved as a customer-visible message, one push.
Q05 controllers/bookings-command-center.controller.ts:1087,1143,1203: reason inside newState.
Q06 same file :989-1135: lowering a paid online bill records refund owed in the same transaction.
No schema change or migration without approval. Report if one is needed.
Each item: a test that fails before and passes after.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state its SHA); gitleaks; scope check; push ONCE;
CI NOT run; no merge; no deploy.
```

### Prompt 2: pilot must-have

```
Branch: new from origin/main after prompt 1 and money idempotency (1B) are merged.
Source: docs/pilot-ops/BACKEND_QUEUE.md rows Q07-Q23 and Q25 (exact file:line and test there).
Money: Q07 single payout checks + unique UTR; Q08 409 CASH_PENDING.
Jobs: Q09 lock worker on accept/dispatch/reassign; Q10 stale arrival; Q11 reschedule uses workerId;
  Q12 overdue unclaimed stays alerted, one delay push and one founder alert.
Pushes: Q13 chat, arrived, cash received; Q14 worker told of admin cancel, customer of reassign.
Contracts: Q15 landmark for assigned worker; Q16 archived address 404; Q22 one code per stage
  (check the app tolerates the missing field first); Q23 customer ticket list; Q25 approval amount.
Privacy: Q17 SOS alert text; Q18 URL signing; Q19 KYC documentUrl; Q20 erasure files; Q21 age 18+.
Skip Q24 (needs a call provider chosen by the founder).
Q12 needs N minutes from the founder: ask, do not invent.
No schema change or migration without approval. Commit per group; one test per item, failing before.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state its SHA); gitleaks; scope check; push ONCE;
CI NOT run; no merge; no deploy.
```

### Prompt 3: later

```
Only after the pilot blockers and must-haves are merged, and only items the founder picks.
Branch: new from origin/main. Source: docs/pilot-ops/BACKEND_QUEUE.md rows Q26-Q30.
Needs a founder decision first: Q26 no-show fee, Q27 re-onboard, Q29 Truecaller provider, Q24 calls.
Ready now: Q28 app-config defaults and type checks; Q30 list (one small commit per item).
Q29 follows the contract in that file exactly; keep the flag off.
No schema change or migration without approval. One test per item, failing before.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state its SHA); gitleaks; scope check; push ONCE;
CI NOT run; no merge; no deploy.
```

## Not verified

No tests were run. The server-side block on a second payout after an app restart, the photo upload path (may bypass the backend) and the live bucket rules were not checked.
