-- Migration: 20261028130000_b4_workers_360
-- Purpose: B4 Workers 360 (Profile, Tier, Account Status, Cash-in-hand, Penalties & Bonuses, Payout Verification)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter worker_profiles table
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "tier" VARCHAR(20) NOT NULL DEFAULT 'BRONZE';
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "account_status" VARCHAR(20) NOT NULL DEFAULT 'ACTIVE';
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "status_reason" TEXT;
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "cash_in_hand_paise" BIGINT NOT NULL DEFAULT 0;
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "max_concurrent_jobs" INTEGER NOT NULL DEFAULT 1;
ALTER TABLE "worker_profiles" ADD COLUMN IF NOT EXISTS "dispatch_radius_km" DOUBLE PRECISION NOT NULL DEFAULT 10.0;

-- 2. Alter worker_payment_methods table
CREATE TABLE IF NOT EXISTS "worker_payment_methods" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "worker_id" VARCHAR(255) NOT NULL,
    "type" VARCHAR(50) NOT NULL DEFAULT 'BANK_ACCOUNT',
    "details" VARCHAR(255) NOT NULL DEFAULT '',
    "masked_details" VARCHAR(255) NOT NULL DEFAULT '',
    "account_holder_name" VARCHAR(255),
    "ifsc" VARCHAR(50),
    "is_default" BOOLEAN NOT NULL DEFAULT false,
    "is_verified" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "worker_payment_methods_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "worker_payment_methods_worker_id_idx" ON "worker_payment_methods"("worker_id");
ALTER TABLE "worker_payment_methods" ADD COLUMN IF NOT EXISTS "is_verified" BOOLEAN NOT NULL DEFAULT false;

-- 3. Create worker_penalties_bonuses table
CREATE TABLE IF NOT EXISTS "worker_penalties_bonuses" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "worker_id" UUID NOT NULL,
    "type" VARCHAR(20) NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "reason" VARCHAR(255) NOT NULL,
    "actor_id" UUID,
    "actor_name" VARCHAR(150) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_penalties_bonuses_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "worker_penalties_bonuses_worker_id_idx" ON "worker_penalties_bonuses"("worker_id");
CREATE INDEX IF NOT EXISTS "worker_penalties_bonuses_type_idx" ON "worker_penalties_bonuses"("type");
