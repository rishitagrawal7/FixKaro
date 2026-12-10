-- Migration: 20261028140000_b5_customers_360
-- Purpose: B5 Customers 360 (Profile, Wallet Balance, Block Status, Segments, Internal Notes, Wallet Adjustments)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter customer_profiles table
ALTER TABLE "customer_profiles" ADD COLUMN IF NOT EXISTS "wallet_balance_paise" BIGINT NOT NULL DEFAULT 0;
ALTER TABLE "customer_profiles" ADD COLUMN IF NOT EXISTS "is_blocked" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "customer_profiles" ADD COLUMN IF NOT EXISTS "block_reason" TEXT;
ALTER TABLE "customer_profiles" ADD COLUMN IF NOT EXISTS "tags" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];
ALTER TABLE "customer_profiles" ADD COLUMN IF NOT EXISTS "segment" VARCHAR(50) NOT NULL DEFAULT 'REGULAR';

-- 2. Create customer_internal_notes table
CREATE TABLE IF NOT EXISTS "customer_internal_notes" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "customer_id" UUID NOT NULL,
    "note" TEXT NOT NULL,
    "actor_id" UUID,
    "actor_name" VARCHAR(150) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "customer_internal_notes_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "customer_internal_notes_customer_id_idx" ON "customer_internal_notes"("customer_id");

-- 3. Create customer_wallet_adjustments table
CREATE TABLE IF NOT EXISTS "customer_wallet_adjustments" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "customer_id" UUID NOT NULL,
    "type" VARCHAR(20) NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "reason" VARCHAR(255) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'APPROVED',
    "requested_by" UUID,
    "requested_by_name" VARCHAR(150) NOT NULL,
    "approved_by" UUID,
    "approved_by_name" VARCHAR(150),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "customer_wallet_adjustments_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "customer_wallet_adjustments_customer_id_idx" ON "customer_wallet_adjustments"("customer_id");
CREATE INDEX IF NOT EXISTS "customer_wallet_adjustments_status_idx" ON "customer_wallet_adjustments"("status");

-- Customer favorites (from batch3b_customer_gap)
CREATE TABLE IF NOT EXISTS "customer_favorites" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "customer_id" UUID NOT NULL,
    "service_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "customer_favorites_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "customer_favorites_customer_id_idx" ON "customer_favorites"("customer_id");
CREATE UNIQUE INDEX IF NOT EXISTS "customer_favorites_customer_id_service_id_key" ON "customer_favorites"("customer_id", "service_id");
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'customer_favorites_customer_id_fkey') THEN
        ALTER TABLE "customer_favorites" ADD CONSTRAINT "customer_favorites_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;
END $$;