# Test hygiene TODO: clock-based unique values

Several backend tests build "unique" phones, codes and tags from the last few digits of `Date.now()`.
Those digits repeat (5 digits every ~100 seconds, 6 every ~17 minutes, 7 every ~3 hours), so a row left
behind by an earlier run can collide with a new one and fail the setup of an otherwise correct test
(this happened to `admin_batch2_gap_fill` on the second serial run).

## Already fixed (branch `session-stepup`)
`admin_batch1_gap_fill`, `admin_batch2_gap_fill`, `batch2_customer_gap`, `batch3a_customer_gap`, `batch3b_customer_gap`,
`otp_send_failure`: phones and referral/coupon/booking codes now come from `tests/helpers/unique-values.ts`
(a random start per process, then a counter) and the files remove the users they create.

## To do in a later branch
Use `uniquePhone()` / `uniqueCode()` from the helper, keep each file's expectations unchanged, add cleanup.

### Phones built directly from clock digits (4 files)
- `tests/admin-catalog-resource-contract.test.ts`
- `tests/customer_golden_path_e2e.test.ts`
- `tests/item3_remaining_pilot_mutations_smoke.test.ts`
- `tests/worker_batch5_gap_fill.test.ts`

### Phones derived from a clock-based `tag` / `suffix` (29 files)
- `tests/account_erasure_real_db.test.ts`
- `tests/admin_unsaved_tools_real_db.test.ts`
- `tests/bank_encryption_real_db.test.ts`
- `tests/booking_clock_and_reference_real_db.test.ts`
- `tests/cross_app_lifecycle_e2e.test.ts`
- `tests/customer-zero-trust-idor.test.ts`
- `tests/db_outage_real_db.test.ts`
- `tests/e2e_pilot_money_assign_noshow.test.ts`
- `tests/e2e_pilot_payout_batch.test.ts`
- `tests/job_money_writes_real_db.test.ts`
- `tests/load_race_and_resilience_real_db.test.ts`
- `tests/load_takeover_real_db.test.ts`
- `tests/money_correctness.test.ts`
- `tests/payout_failed_final_real_db.test.ts`
- `tests/pilot_open_items.test.ts`
- `tests/pilot_polish_real_db.test.ts`
- `tests/race_safety_two_connections.test.ts`
- `tests/sos_admin_real_db.test.ts`
- `tests/step12_worker_concurrency_reliability.test.ts`
- `tests/step14_worker_idempotency_details.test.ts`
- `tests/step16_payments_razorpay.test.ts`
- `tests/step17_payment_receipts_methods_recon.test.ts`
- `tests/step22_arrival_noshow_refund.test.ts`
- `tests/step7_production_hardening.test.ts`
- `tests/storage_private_real_db.test.ts`
- `tests/worker-job-security-idor.test.ts`
- `tests/worker_eligible_query_count_real_db.test.ts`
- `tests/youpi_attack_real_db.test.ts`
- `tests/youpi_pilot_real_db.test.ts`

Note: the new files from this work (`session_stepup_real_db`, `truecaller_login_real_db`, `worker_login_role_safety_real_db`)
also use a 6-digit clock tag together with cleanup and tagged phone prefixes; switching them to the helper is optional.
