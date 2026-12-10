-- Migration: 20261028160000_b7_support_safety
-- Purpose: B7 Support & Safety (Tickets Assignment & SLA, Chat Moderation, Canned Replies, Disputes & Compensation)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter customer_support_tickets table (table created by corrective migration 20261124020000)
ALTER TABLE "customer_support_tickets" ADD COLUMN IF NOT EXISTS "assigned_to" VARCHAR(100);
ALTER TABLE "customer_support_tickets" ADD COLUMN IF NOT EXISTS "assigned_to_name" VARCHAR(150);
ALTER TABLE "customer_support_tickets" ADD COLUMN IF NOT EXISTS "sla_deadline" TIMESTAMPTZ;
ALTER TABLE "customer_support_tickets" ADD COLUMN IF NOT EXISTS "is_escalated" BOOLEAN NOT NULL DEFAULT false;

-- 2. Alter booking_chat_messages table (table created by corrective migration 20261124020000)
ALTER TABLE "booking_chat_messages" ADD COLUMN IF NOT EXISTS "is_flagged" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "booking_chat_messages" ADD COLUMN IF NOT EXISTS "flag_reason" VARCHAR(255);
ALTER TABLE "booking_chat_messages" ADD COLUMN IF NOT EXISTS "moderated_by" VARCHAR(150);

-- 3. Create canned_replies table
CREATE TABLE IF NOT EXISTS "canned_replies" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "title" VARCHAR(150) NOT NULL,
    "category" VARCHAR(50) NOT NULL,
    "content" TEXT NOT NULL,
    "shortcut" VARCHAR(50),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "canned_replies_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "canned_replies_category_idx" ON "canned_replies"("category");
CREATE INDEX IF NOT EXISTS "canned_replies_is_active_idx" ON "canned_replies"("is_active");

-- 4. Create support_disputes table
CREATE TABLE IF NOT EXISTS "support_disputes" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "dispute_number" VARCHAR(50) NOT NULL,
    "booking_id" VARCHAR(100) NOT NULL,
    "customer_id" UUID,
    "worker_id" UUID,
    "reason" VARCHAR(255) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'OPEN',
    "resolution_notes" TEXT,
    "compensation_paise" BIGINT NOT NULL DEFAULT 0,
    "resolved_by" UUID,
    "resolved_by_name" VARCHAR(150),
    "resolved_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "support_disputes_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "support_disputes_dispute_number_key" ON "support_disputes"("dispute_number");
CREATE INDEX IF NOT EXISTS "support_disputes_booking_id_idx" ON "support_disputes"("booking_id");
CREATE INDEX IF NOT EXISTS "support_disputes_status_idx" ON "support_disputes"("status");

-- 5. Create review_moderation_records table
CREATE TABLE IF NOT EXISTS "review_moderation_records" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "review_id" VARCHAR(100) NOT NULL,
    "customer_name" VARCHAR(200) NOT NULL,
    "rating" INTEGER NOT NULL DEFAULT 5,
    "review_content" TEXT NOT NULL,
    "report_reason" VARCHAR(255),
    "moderation_status" VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    "moderated_by" VARCHAR(100),
    "admin_notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "review_moderation_records_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "review_moderation_records_review_id_key" ON "review_moderation_records"("review_id");
CREATE INDEX IF NOT EXISTS "review_moderation_records_moderation_status_idx" ON "review_moderation_records"("moderation_status");
