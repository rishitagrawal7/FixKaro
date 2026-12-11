# Founder/Ops Daily Runbook

Use the admin panel on the `admin-polish` branch and verify each high-impact change in its detail view and audit history. Do not enable modules listed as OFF in `ITEM7_ADMIN_MODULE_FLAGS.md`. Production use still requires the live provider and device checks listed in `READINESS_AUDIT.md`.

## 1. Morning check

1. Open the Operations Dashboard and review booking, worker, KYC and alert totals. In Money Hub, select the appropriate `today`, `7d`, or `30d` range and review database-backed booking value, captured payments, refunds, commissions, cash-in-hand, payout due, and payment/refund alerts.
2. Open Bookings and filter for today's work; identify unassigned and late jobs. Check worker availability before assigning.
3. Review failed-refund/payment alerts, cash-collection balances, open support/dispute queues and SOS incidents. The dashboard does not yet consolidate every W1 signal or SLA age, so check the separate queues.
4. Open Workers/KYC and review documents awaiting a decision.

## 2. Dispatch or reassign a booking

1. Open the booking and confirm its customer, address, service, schedule and current status.
2. Use the worker picker to select an eligible worker. Confirm availability and service eligibility; current tooling does not prove a ranked distance/rating/load recommendation.
3. Assign or reassign with a clear operational reason. Reopen the booking and verify the assigned worker and audit entry persisted.
4. Contact the customer/worker through approved channels. If there is a no-show, delay or unreachable customer, record the exception in the supported notes/ticket workflow; do not claim a status change that was not saved.

## 3. Review worker KYC

1. Open the pending KYC item and compare submitted documents with the worker profile.
2. Approve only when identity and required documents are legible and consistent. Otherwise reject with a specific reason and request a corrected submission.
3. Reopen the KYC item and verify the durable decision and audit entry. Activation, training and performance decisions may require separate worker-management screens.

## 4. Handle a support case or dispute

1. Open the support ticket/dispute and verify its booking, customer, worker, timeline and payment context.
2. Record investigation notes and the resolution reason. For a refund, use the payment/refund action and confirm the resulting refund row/status before resolving the case.
3. Resolve the dispute with accurate notes and compensation in paise. Verify the persisted dispute status, refund/payment state and audit entry.
4. If the case is an SOS, acknowledge it immediately, assign a responder, contact emergency services where appropriate, and record each response update. Do not wait for a routine ticket SLA.

## 5. Close the day

1. Review captured online payments, refunds, payout statuses and workers' cash-in-hand balances.
2. Match cash deposits/settlements to the amount due. Enter the settlement method, amount and reason; confirm the settlement and ledger entry persisted. Investigate any variance before settling the remainder.
3. A payout marked `PAID` records an administrative status; it does not itself prove a bank transfer. Confirm payment through the configured payout provider before representing funds as delivered.
4. After downloading a payout batch bank file, do not reject the whole batch: the bank may already be processing its rows. If the bank refuses a transfer, use that specific worker's **Bank refused** action and record the bank's reason. Verify that only that worker's payout is marked failed and their balance is restored; leave the other batch payouts unchanged.
5. Review the audit log for assignment, KYC, refund, payout, cash and pricing actions. Export only the needed dataset and verify the downloaded file.
6. Escalate unresolved late jobs, failed refunds, cash mismatches, open disputes and unhandled SOS incidents to the next on-call owner.

## 6. Change catalog pricing

Open the service, confirm the current price and effective change, enter a reason, then verify the new price and price-history/audit record. Recheck a customer quote before announcing the change. Coupon validation and quote totals must be confirmed from the server; do not calculate a final price manually.
