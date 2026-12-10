-- Migration: 20261028150000_b6_money_hub
-- Purpose: B6 Money Hub (Commission Rules, Payout Batches, Payout Batch Items, Refund Approval Columns)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter payment_refunds table (table created by corrective migration 20261124020000)
ALTER TABLE "payment_refunds" ADD COLUMN IF NOT EXISTS "approved_by" VARCHAR(100);
ALTER TABLE "payment_refunds" ADD COLUMN IF NOT EXISTS "approved_by_name" VARCHAR(150);

-- 2. Create commission_rules table
CREATE TABLE IF NOT EXISTS "commission_rules" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "scope" VARCHAR(20) NOT NULL,
    "service_id" UUID,
    "worker_tier" VARCHAR(20),
    "rate_percent" DOUBLE PRECISION NOT NULL,
    "effective_from" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "notes" VARCHAR(255),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "commission_rules_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "commission_rules_scope_idx" ON "commission_rules"("scope");
CREATE INDEX IF NOT EXISTS "commission_rules_is_active_idx" ON "commission_rules"("is_active");

-- 3. Create payout_batches table
CREATE TABLE IF NOT EXISTS "payout_batches" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "batch_number" VARCHAR(50) NOT NULL,
    "total_amount_paise" BIGINT NOT NULL,
    "worker_count" INTEGER NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'DRAFT',
    "approved_by" UUID,
    "approved_by_name" VARCHAR(150),
    "utr_number" VARCHAR(100),
    "disbursed_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "payout_batches_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "payout_batches_batch_number_key" ON "payout_batches"("batch_number");
CREATE INDEX IF NOT EXISTS "payout_batches_status_idx" ON "payout_batches"("status");

-- 4. Create payout_batch_items table
CREATE TABLE IF NOT EXISTS "payout_batch_items" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "batch_id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "worker_name" VARCHAR(150) NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "bank_account" VARCHAR(50),
    "ifsc_code" VARCHAR(20),
    "status" VARCHAR(30) NOT NULL DEFAULT 'PENDING',

    CONSTRAINT "payout_batch_items_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "payout_batch_items_batch_id_fkey" FOREIGN KEY ("batch_id") REFERENCES "payout_batches"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "payout_batch_items_batch_id_idx" ON "payout_batch_items"("batch_id");
CREATE INDEX IF NOT EXISTS "payout_batch_items_worker_id_idx" ON "payout_batch_items"("worker_id");
