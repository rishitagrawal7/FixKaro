-- Additive only: stores the last four digits and the encrypted account number next to the masked one.
ALTER TABLE "worker_payment_methods" ADD COLUMN "account_last4" VARCHAR(4);
ALTER TABLE "payout_batch_items" ADD COLUMN "bank_account_enc" TEXT;
ALTER TABLE "payout_batch_items" ADD COLUMN "bank_last4" VARCHAR(4);

-- Review tags and photos were only held in process memory before.
ALTER TABLE "worker_ratings" ADD COLUMN "tags" JSONB;
ALTER TABLE "worker_ratings" ADD COLUMN "photo_urls" JSONB;
