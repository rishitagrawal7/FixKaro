CREATE UNIQUE INDEX IF NOT EXISTS "payment_refunds_one_pending_per_payment"
ON "payment_refunds" ("payment_id")
WHERE "status" = 'PENDING';
