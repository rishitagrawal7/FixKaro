-- Migration: 20261028120000_b3_bookings_command_center
-- Purpose: B3 Bookings Command Center (Timeline, Internal Notes, Price Adjustments, Worker Assignment, Coupon Code)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter Bookings table: add worker_id and coupon_code
ALTER TABLE "bookings" ADD COLUMN IF NOT EXISTS "worker_id" UUID;
ALTER TABLE "bookings" ADD COLUMN IF NOT EXISTS "coupon_code" VARCHAR(50);

-- Foreign key for worker_id
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'bookings_worker_id_fkey'
    ) THEN
        ALTER TABLE "bookings" ADD CONSTRAINT "bookings_worker_id_fkey"
            FOREIGN KEY ("worker_id") REFERENCES "worker_profiles"("id") ON DELETE SET NULL ON UPDATE CASCADE;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS "bookings_worker_id_idx" ON "bookings"("worker_id");
CREATE INDEX IF NOT EXISTS "bookings_coupon_code_idx" ON "bookings"("coupon_code");

-- 2. Create booking_timelines table
CREATE TABLE IF NOT EXISTS "booking_timelines" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "booking_id" UUID NOT NULL,
    "status" VARCHAR(50) NOT NULL,
    "actor_id" UUID,
    "actor_name" VARCHAR(150) NOT NULL,
    "action" VARCHAR(100) NOT NULL,
    "notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "booking_timelines_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "booking_timelines_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "bookings"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "booking_timelines_booking_id_idx" ON "booking_timelines"("booking_id");

-- 3. Create booking_internal_notes table
CREATE TABLE IF NOT EXISTS "booking_internal_notes" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "booking_id" UUID NOT NULL,
    "author_id" UUID,
    "author_name" VARCHAR(150) NOT NULL,
    "note" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "booking_internal_notes_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "booking_internal_notes_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "bookings"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "booking_internal_notes_booking_id_idx" ON "booking_internal_notes"("booking_id");

-- 4. Create booking_price_adjustments table
CREATE TABLE IF NOT EXISTS "booking_price_adjustments" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "booking_id" UUID NOT NULL,
    "original_total_paise" BIGINT NOT NULL,
    "adjusted_total_paise" BIGINT NOT NULL,
    "difference_paise" BIGINT NOT NULL,
    "reason" VARCHAR(255) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    "requested_by_id" UUID,
    "requested_by_name" VARCHAR(150) NOT NULL,
    "approved_by_id" UUID,
    "approved_by_name" VARCHAR(150),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "booking_price_adjustments_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "booking_price_adjustments_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "bookings"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "booking_price_adjustments_booking_id_idx" ON "booking_price_adjustments"("booking_id");
CREATE INDEX IF NOT EXISTS "booking_price_adjustments_status_idx" ON "booking_price_adjustments"("status");
