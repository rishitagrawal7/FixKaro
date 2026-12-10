-- Migration: 20261124020000_security_fix_missing_tables
-- Purpose: Corrective migration — create tables that earlier hub migrations
--          ALTER but never CREATE, so fresh-deploy works from an empty DB.
--          All statements are fully idempotent (CREATE TABLE IF NOT EXISTS, etc.).
-- Rules: Additive only. No DROP, no destructive SQL.

-- ============================================================
-- 1. payment_refunds   (ALTERed by 20261028150000_b6_money_hub)
-- ============================================================
CREATE TABLE IF NOT EXISTS "payment_refunds" (
    "id"                UUID         NOT NULL DEFAULT gen_random_uuid(),
    "payment_id"        UUID         NOT NULL,
    "booking_id"        UUID         NOT NULL,
    "customer_id"       UUID         NOT NULL,
    "amount_paise"      BIGINT       NOT NULL,
    "reason"            TEXT,
    "gateway_refund_id" VARCHAR(100),
    "status"            VARCHAR(20)  NOT NULL DEFAULT 'PENDING',
    "failure_reason"    TEXT,
    "approved_by"       VARCHAR(100),
    "approved_by_name"  VARCHAR(150),
    "requester_id"      VARCHAR(100),
    "requester_name"    VARCHAR(150),
    "idempotency_key"   VARCHAR(200),
    "refund_method"     VARCHAR(30)           DEFAULT 'ORIGINAL',
    "created_at"        TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at"        TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "payment_refunds_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "payment_refunds_payment_id_idx"  ON "payment_refunds"("payment_id");
CREATE INDEX IF NOT EXISTS "payment_refunds_booking_id_idx"  ON "payment_refunds"("booking_id");
CREATE INDEX IF NOT EXISTS "payment_refunds_customer_id_idx" ON "payment_refunds"("customer_id");
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'payment_refunds_payment_id_fkey') THEN
        ALTER TABLE "payment_refunds"
            ADD CONSTRAINT "payment_refunds_payment_id_fkey"
            FOREIGN KEY ("payment_id") REFERENCES "payments"("id")
            ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;
END $$;

-- ============================================================
-- 2. customer_support_tickets  (ALTERed by 20261028160000_b7_support_safety)
-- ============================================================
CREATE TABLE IF NOT EXISTS "customer_support_tickets" (
    "id"               TEXT         NOT NULL,
    "customer_id"      UUID         NOT NULL,
    "booking_id"       UUID,
    "subject"          VARCHAR(200) NOT NULL,
    "description"      TEXT         NOT NULL,
    "category"         VARCHAR(100) NOT NULL,
    "status"           VARCHAR(50)  NOT NULL DEFAULT 'OPEN',
    "priority"         VARCHAR(50)  NOT NULL DEFAULT 'MEDIUM',
    "idempotency_key"  VARCHAR(255),
    "agent_notes"      TEXT,
    "assigned_to"      VARCHAR(100),
    "assigned_to_name" VARCHAR(150),
    "sla_deadline"     TIMESTAMPTZ,
    "is_escalated"     BOOLEAN      NOT NULL DEFAULT false,
    "resolved_at"      TIMESTAMPTZ,
    "created_at"       TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at"       TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "customer_support_tickets_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "customer_support_tickets_idempotency_key_key"
    ON "customer_support_tickets"("idempotency_key");
CREATE INDEX IF NOT EXISTS "customer_support_tickets_customer_id_idx" ON "customer_support_tickets"("customer_id");
CREATE INDEX IF NOT EXISTS "customer_support_tickets_booking_id_idx"  ON "customer_support_tickets"("booking_id");
CREATE INDEX IF NOT EXISTS "customer_support_tickets_status_idx"       ON "customer_support_tickets"("status");
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'customer_support_tickets_customer_id_fkey') THEN
        ALTER TABLE "customer_support_tickets"
            ADD CONSTRAINT "customer_support_tickets_customer_id_fkey"
            FOREIGN KEY ("customer_id") REFERENCES "users"("id")
            ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'customer_support_tickets_booking_id_fkey') THEN
        ALTER TABLE "customer_support_tickets"
            ADD CONSTRAINT "customer_support_tickets_booking_id_fkey"
            FOREIGN KEY ("booking_id") REFERENCES "bookings"("id")
            ON DELETE SET NULL ON UPDATE CASCADE;
    END IF;
END $$;

-- ============================================================
-- 3. booking_chat_messages  (ALTERed by 20261028160000_b7_support_safety)
-- ============================================================
CREATE TABLE IF NOT EXISTS "booking_chat_messages" (
    "id"             UUID         NOT NULL DEFAULT gen_random_uuid(),
    "booking_id"     VARCHAR(255) NOT NULL,
    "sender_id"      UUID         NOT NULL,
    "sender_role"    "UserRole"   NOT NULL,
    "message_text"   TEXT         NOT NULL,
    "attachment_url" VARCHAR(500),
    "is_read"        BOOLEAN      NOT NULL DEFAULT false,
    "read_at"        TIMESTAMPTZ,
    "is_flagged"     BOOLEAN      NOT NULL DEFAULT false,
    "flag_reason"    VARCHAR(255),
    "moderated_by"   VARCHAR(150),
    "created_at"     TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "booking_chat_messages_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "booking_chat_messages_booking_id_idx" ON "booking_chat_messages"("booking_id");
CREATE INDEX IF NOT EXISTS "booking_chat_messages_sender_id_idx"  ON "booking_chat_messages"("sender_id");
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'booking_chat_messages_sender_id_fkey') THEN
        ALTER TABLE "booking_chat_messages"
            ADD CONSTRAINT "booking_chat_messages_sender_id_fkey"
            FOREIGN KEY ("sender_id") REFERENCES "users"("id")
            ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;
END $$;

-- ============================================================
-- 4. financial_ledger_entries  (ALTERed by 20261116000000_b11_money_hub_persistence)
-- ============================================================
CREATE TABLE IF NOT EXISTS "financial_ledger_entries" (
    "id"                   UUID         NOT NULL DEFAULT gen_random_uuid(),
    "entry_type"           VARCHAR(50)  NOT NULL,
    "entity_type"          VARCHAR(50)  NOT NULL,
    "entity_id"            VARCHAR(100) NOT NULL,
    "booking_id"           VARCHAR(100),
    "amount_paise"         INTEGER      NOT NULL,
    "direction"            VARCHAR(10)  NOT NULL,
    "settlement_id"        VARCHAR(100),
    "narrative"            TEXT         NOT NULL,
    "idempotency_key"      VARCHAR(200),
    "transaction_group_id" VARCHAR(100),
    "created_at"           TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "financial_ledger_entries_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "financial_ledger_entries_entity_id_idx"  ON "financial_ledger_entries"("entity_id");
CREATE INDEX IF NOT EXISTS "financial_ledger_entries_booking_id_idx" ON "financial_ledger_entries"("booking_id");

-- ============================================================
-- 5. warranty_claims  (ALTERed by 20261124010000_security_hardening_idempotency)
-- ============================================================
CREATE TABLE IF NOT EXISTS "warranty_claims" (
    "id"                    UUID         NOT NULL DEFAULT gen_random_uuid(),
    "booking_id"            UUID         NOT NULL,
    "customer_id"           UUID         NOT NULL,
    "worker_id"             UUID,
    "issue_category"        VARCHAR(100) NOT NULL,
    "description"           TEXT         NOT NULL,
    "evidence_urls"         TEXT,
    "status"                VARCHAR(30)  NOT NULL DEFAULT 'SUBMITTED',
    "resolution_notes"      TEXT,
    "original_completed_at" TIMESTAMPTZ  NOT NULL,
    "warranty_expires_at"   TIMESTAMPTZ  NOT NULL,
    "idempotency_key"       VARCHAR(255),
    "created_at"            TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at"            TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "warranty_claims_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "warranty_claims_booking_id_idx"  ON "warranty_claims"("booking_id");
CREATE INDEX IF NOT EXISTS "warranty_claims_customer_id_idx" ON "warranty_claims"("customer_id");
CREATE INDEX IF NOT EXISTS "warranty_claims_status_idx"       ON "warranty_claims"("status");
