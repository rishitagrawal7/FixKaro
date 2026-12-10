-- B12 Operations & People Console Migration
-- Additive idempotent migration (IF NOT EXISTS, ON CONFLICT DO NOTHING, ASCII only)

ALTER TABLE "worker_profiles"
    ADD COLUMN IF NOT EXISTS "is_payout_hold" BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS "payout_hold_reason" TEXT,
    ADD COLUMN IF NOT EXISTS "is_test_account" BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE "customer_profiles"
    ADD COLUMN IF NOT EXISTS "is_test_account" BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS "anonymized_at" TIMESTAMPTZ;

ALTER TABLE "bookings"
    ADD COLUMN IF NOT EXISTS "source" VARCHAR(40) NOT NULL DEFAULT 'APP',
    ADD COLUMN IF NOT EXISTS "is_test_booking" BOOLEAN NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS "admin_saved_filter_presets" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "module" VARCHAR(50) NOT NULL,
    "name" VARCHAR(150) NOT NULL,
    "filters" JSONB NOT NULL DEFAULT '{}'::jsonb,
    "created_by_id" VARCHAR(255),
    "created_by_name" VARCHAR(150),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "admin_saved_filter_presets_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "admin_saved_filter_presets_module_idx"
    ON "admin_saved_filter_presets"("module");
