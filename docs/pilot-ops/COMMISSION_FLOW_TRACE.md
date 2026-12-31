# Commission on cash jobs, and the dispute reply break

2026-12-30, `origin/main` **3f342bf**. Read from code; nothing run. `B` = `backend/src`, `W` = `lib/features/worker`, `A` = `lib/features/admin/presentation`.

## How it works today

The worker keeps the customer's cash. FixKaro's share is never a separate figure: the system only tracks **all** the cash as "cash in hand". What the worker really owes is `cash held - what FixKaro still owes the worker`.

| # | Step | State | Evidence | Fix owner |
|---|---|---|---|---|
| 1 | Worker share per job = subtotal × (1 - rate) + travel credit; rate 20% by default, admin-editable | WORKS | `B/services/worker-earnings.service.ts:15-21` | none |
| 2 | Commission saved per job | **MISSING** | completion writes only `WORKER_EARNING`; no `PLATFORM_COMMISSION` entry | Agent 2 |
| 3 | Money Hub commission / margin | **BREAKS** (₹0 on cash jobs) | reads that missing entry, `B/controllers/money-hub.controller.ts:1021, 1172, 1196`; manual "mark paid" books the **whole** payment as commission, `:1340` | Agent 2 |
| 4 | Worker sees FixKaro's cut for one job | WORKS | job receipt, `W/presentation/worker_job_receipt_screen.dart:205`; the figure includes platform fee, not tax (shown separately) | none |
| 5 | Worker sees what he owes in total | **MISSING** | dashboard shows all cash held against the limit, `W/presentation/worker_dashboard_view.dart:134-161` | Agent 2, then Codex |
| 6 | Worker "cash vs UPI" dues screen | **BREAKS** (unreachable) | `W/presentation/cash_upi_earnings_screen.dart`: nothing opens it; it reads `cashTransactions` / `settlementHistory` that no endpoint sends; `:92` has a hard-coded UPI ID `fixkaro@upi` that must never ship | Codex |
| 7 | Netting against payouts | WORKS | cash held is subtracted from the payable balance, `B/services/worker-balance.service.ts:189-207` | none |
| 8 | Worker pays in the app | **MISSING** | cash or UPI happens outside the app | founder decision |
| 9 | Admin records money received | **BREAKS** for commission only | `A/admin_cash_collection_view.dart:63-160` pre-fills **all** cash held and shows no amount due. Recording only the commission leaves the worker's own share as "cash in hand" for ever, which later blocks new jobs | Agent 2, Agent 1 |
| 10 | Undo a wrong entry | **MISSING** in the app | API exists (`B/controllers/cash-collection.controller.ts:329`); no button | Agent 1 |
| 11 | Stop a worker holding too much | WORKS | ₹5,000 limit: accept refused (`B/controllers/worker.controller.ts:1139`), no auto-offer (`worker-dispatch.service.ts:383`), banner at 70% | none |
| 12 | Overdue by date, reminder | **MISSING** | no due date anywhere; `workerUnsettledOver24hPaise` (`B/services/cash-reconciliation.service.ts:114`) is only in the report | founder, then Agent 2 |
| 13 | Daily cash report | WORKS as an API (CSV), **MISSING** on screen | `B/routes/admin.routes.ts:587`; the app calls no such route. It reconciles cash collected, not commission | Agent 1 |

## Do this until the fixes land (no code)

For each worker, using the job receipts:
1. Take the commission money (cash or company UPI). Admin → Cash Collection → Settle, **that amount only**, method Cash Deposit or UPI, UPI reference in the note.
2. Settle again for the **worker's own share** of the same jobs, method **Payout Offset**. No money moves.

Cash held then returns to 0 and the worker's payable balance stays correct. In the day's cash count, leave **Payout Offset** entries out of "money received" (`DAY1_FOUNDER_SHEET.md:99`).

## Founder decisions (not in code or PILOT_POLICIES)

| Decision | Safe default until you decide |
|---|---|
| Rate and what it covers | keep the code: 20% of subtotal, plus platform fee; show it to workers in writing (D25) |
| Tax inside the amount collected (GST/TDS) | ask the CA; no default |
| Due date | every Monday, for jobs up to Sunday night |
| How to pay | company UPI (verified account you publish) or cash to you with a receipt; reference in the note |
| Penalty for late payment | none; the ₹5,000 limit already stops new jobs |
| Should the limit count all cash or only what is owed | keep all cash (current code) |
| Reminder | founder phones the worker on the due day |

## Fix prompts: commission (in this order)

### Agent 2 (backend)

```
Branch: new from origin/main. No schema change or migration.
Source: docs/pilot-ops/COMMISSION_FLOW_TRACE.md steps 2, 3, 5, 9.
a) One server figure: dueToFixKaroPaise = max(0, cashHeld + paid + pendingPayout + adjusted - earned)
   (B/services/worker-balance.service.ts:151-207). Return it on the worker profile/earnings and on
   GET /admin/cash-collection/workers and /workers/:id.
b) POST /admin/cash-collection/settle: optional offsetPaise. In ONE transaction record the money
   received and an ADJUSTED_AGAINST_PAYOUT row for the worker's share, under one idempotency key.
   offsetPaise may not exceed unpaid earnings.
c) On completion write one PLATFORM_COMMISSION ledger row per booking (never twice); Money Hub
   reads it. money-hub.controller.ts:1340 must not book the whole payment as commission.
Tests (fail before): cash job gives due = total - share; one settle call leaves cash held 0 and
balance unchanged; replay creates nothing; Money Hub commission non-zero for a cash job.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state SHA); gitleaks; scope check; push ONCE; CI NOT
run; no merge; no deploy.
```

### Agent 1 (admin app), after Agent 2

```
Branch: new from origin/main.
A/admin_cash_collection_view.dart: show "Due to FixKaro" per worker from the server; pre-fill that,
not all cash held. One action "Record commission received" sends amount + offsetPaise (the worker's
share) with one retry key. UPI needs a reference. Add Void with a reason (route exists).
Add a daily cash report screen: GET /api/v1/admin/cash-collection/reconciliation?date=, with CSV.
Never compute money in the app: show server figures, "-" when missing.
Tests (fail before): pre-fill is the due amount; double tap sends one key; void asks a reason;
report failure shows an error, not an empty day.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test` (compare with
main's known failures); flutter analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### Codex (worker app), after Agent 2

```
Branch: new from origin/main.
a) Dashboard and earnings: "You owe FixKaro ₹X" from the server field, with the due day text and
   how to pay from server config. Hidden when the server sends nothing. Hindi and English.
b) W/presentation/cash_upi_earnings_screen.dart is unreachable and reads fields no endpoint sends.
   Do not wire it. Remove it, or at least remove the hard-coded UPI ID at :92 and its QR.
   Ask the founder before deleting the file.
No in-app payment. No app-side money arithmetic.
Tests (fail before): owed amount shown from a fake server; missing field shows nothing; no
"upi://" string left in lib/.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

## Dispute path breaks

| Step | State | Evidence |
|---|---|---|
| Customer files a dispute | WORKS | `lib/features/booking/data/booking_repository.dart:1159`; `B/controllers/booking.controller.ts` |
| Admin adds a note | **BREAKS**: 404 | `A/admin_disputes_incidents_view.dart:577`; `B/controllers/admin.controller.ts` `adminDisputeActionHandler` looks only in `seedDisputes` (demo data) |
| Office replies to the customer | **MISSING** | button says nothing can be sent, `A/...:582` |
| "Issue Refund" button | **BREAKS**: only marks resolved, sends no money | `A/...:596-598` |
| Resolution summary | audit log only | `admin.controller.ts:854` |

Workaround: phone the customer and write the outcome down outside the app.

### Agent 2 (backend)

```
This is row Q04 of docs/pilot-ops/BACKEND_QUEUE.md: do it once, not twice. New branch from main.
a) POST /admin/disputes/:id/action: notes work on real tickets (workerSupportTicket), not
   seedDisputes. Notes stay internal.
b) New POST /api/v1/admin/disputes/:id/reply {message} (ADMIN, STAFF): 201, saved as a message the
   customer sees in GET /bookings/:id/disputes, one push. Workers must not see it (keep #147 rules).
Tests (fail before): note on a real ticket is 200 and hidden from customer and worker; reply shows
in the customer list; replay with the same key adds one message.
Finish: confirm DATABASE_URL is local without printing it; changed tests, then full backend suite;
typecheck; independent QA of the final head (state SHA); gitleaks; scope check; push ONCE; CI NOT
run; no merge.
```

### Agent 1 (admin app), after Agent 2

```
Branch: new from origin/main. A/admin_disputes_incidents_view.dart.
a) "Reply to Customer" sends POST /admin/disputes/:id/reply with a retry key; show sent / not sent.
b) "Issue Refund" (:596): rename to "Mark resolved", or open the real refund request. Never suggest
   money was sent.
c) A failed note or reply keeps the typed text.
Tests (fail before): reply calls the route once; button text does not claim a refund.
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```

### Agent 5 (customer app), after Agent 2

```
Branch: new from origin/main.
Check that the customer's dispute view shows office replies from GET /bookings/:id/disputes. If it
does, add only a test. If not, show them with time, and open it from the push.
Tests (fail before if missing): a fake reply is visible; a load failure shows retry, not "no replies".
Finish: independent QA of the final head (state SHA); changed tests and `flutter test`; flutter
analyze; gitleaks; scope check; push ONCE; CI NOT run; no merge.
```
