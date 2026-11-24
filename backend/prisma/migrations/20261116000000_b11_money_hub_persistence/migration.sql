-- B11 Money Hub Persistence Migration
-- Additive only: IF NOT EXISTS, ON CONFLICT DO NOTHING, never drops or alters existing data

-- =============================================
-- New table: money_idempotency_keys
-- =============================================
CREATE TABLE IF NOT EXISTS "money_idempotency_keys" (
    "id"              UUID        NOT NULL DEFAULT gen_random_uuid(),
    "idempotency_key" VARCHAR(200) NOT NULL,
    "entity_type"     VARCHAR(50) NOT NULL,
    "entity_id"       VARCHAR(100),
    "created_at"      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "money_idempotency_keys_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "money_idempotency_keys_key_unique" UNIQUE ("idempotency_key")
);

-- =============================================
-- New table: worker_adjustments (penalties & bonuses)
-- =============================================
CREATE TABLE IF NOT EXISTS "worker_adjustments" (
    "id"              UUID        NOT NULL DEFAULT gen_random_uuid(),
    "worker_id"       VARCHAR(100) NOT NULL,
    "worker_name"     VARCHAR(150) NOT NULL,
    "type"            VARCHAR(20)  NOT NULL,
    "amount_paise"    BIGINT       NOT NULL,
    "reason_code"     VARCHAR(100) NOT NULL,
    "reason"          TEXT         NOT NULL,
    "status"          VARCHAR(30)  NOT NULL DEFAULT 'APPROVED',
    "approved_by_id"  VARCHAR(100),
    "approved_by_name" VARCHAR(150),
    "requester_id"    VARCHAR(100),
    "requester_name"  VARCHAR(150),
    "idempotency_key" VARCHAR(200),
    "created_at"      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "worker_adjustments_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "worker_adjustments_idempotency_key_unique" UNIQUE ("idempotency_key")
);
CREATE INDEX IF NOT EXISTS "worker_adjustments_worker_id_idx" ON "worker_adjustments"("worker_id");
CREATE INDEX IF NOT EXISTS "worker_adjustments_type_idx" ON "worker_adjustments"("type");

-- =============================================
-- New table: invoice_credit_notes (immutable, sequential CN number)
-- =============================================
CREATE TABLE IF NOT EXISTS "invoice_credit_notes" (
    "id"                 UUID        NOT NULL DEFAULT gen_random_uuid(),
    "credit_note_number" VARCHAR(100) NOT NULL,
    "invoice_id"         VARCHAR(100) NOT NULL,
    "amount_paise"       BIGINT       NOT NULL,
    "reason"             TEXT         NOT NULL,
    "issued_by_id"       VARCHAR(100),
    "issued_by_name"     VARCHAR(150),
    "is_immutable"       BOOLEAN      NOT NULL DEFAULT true,
    "ca_note"            TEXT,
    "created_at"         TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "invoice_credit_notes_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "invoice_credit_notes_number_unique" UNIQUE ("credit_note_number")
);
CREATE INDEX IF NOT EXISTS "invoice_credit_notes_invoice_id_idx" ON "invoice_credit_notes"("invoice_id");

-- =============================================
-- New table: number_sequences (sequential invoice & CN numbers)
-- =============================================
CREATE TABLE IF NOT EXISTS "number_sequences" (
    "id"            UUID        NOT NULL DEFAULT gen_random_uuid(),
    "sequence_name" VARCHAR(100) NOT NULL,
    "current_value" BIGINT       NOT NULL DEFAULT 0,
    "prefix"        VARCHAR(50),
    "year"          INTEGER,
    "updated_at"    TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "number_sequences_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "number_sequences_name_year_unique" UNIQUE ("sequence_name", "year")
);

-- =============================================
-- New table: money_hub_settings (persistent approval limits)
-- =============================================
CREATE TABLE IF NOT EXISTS "money_hub_settings" (
    "id"              UUID        NOT NULL DEFAULT gen_random_uuid(),
    "setting_key"     VARCHAR(100) NOT NULL,
    "setting_value"   TEXT         NOT NULL,
    "updated_by_id"   VARCHAR(100),
    "updated_by_name" VARCHAR(150),
    "updated_at"      TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "money_hub_settings_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "money_hub_settings_key_unique" UNIQUE ("setting_key")
);

-- =============================================
-- New table: gateway_settlement_uploads
-- =============================================
CREATE TABLE IF NOT EXISTS "gateway_settlement_uploads" (
    "id"                  UUID        NOT NULL DEFAULT gen_random_uuid(),
    "filename"            VARCHAR(255) NOT NULL,
    "upload_date"         DATE         NOT NULL DEFAULT CURRENT_DATE,
    "total_amount_paise"  BIGINT       NOT NULL DEFAULT 0,
    "matched_count"       INTEGER      NOT NULL DEFAULT 0,
    "unmatched_count"     INTEGER      NOT NULL DEFAULT 0,
    "status"              VARCHAR(30)  NOT NULL DEFAULT 'PROCESSING',
    "uploaded_by_id"      VARCHAR(100),
    "uploaded_by_name"    VARCHAR(150),
    "created_at"          TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "gateway_settlement_uploads_pkey" PRIMARY KEY ("id")
);

-- =============================================
-- New table: reconciliation_manual_matches
-- =============================================
CREATE TABLE IF NOT EXISTS "reconciliation_manual_matches" (
    "id"              UUID        NOT NULL DEFAULT gen_random_uuid(),
    "payment_id"      VARCHAR(100),
    "gateway_order_id" VARCHAR(100),
    "match_reason"    TEXT         NOT NULL,
    "matched_by_id"   VARCHAR(100),
    "matched_by_name" VARCHAR(150),
    "created_at"      TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "reconciliation_manual_matches_pkey" PRIMARY KEY ("id")
);

-- =============================================
-- Add missing columns to existing tables (additive only)
-- =============================================
ALTER TABLE "payment_refunds"
    ADD COLUMN IF NOT EXISTS "requester_id"   VARCHAR(100),
    ADD COLUMN IF NOT EXISTS "requester_name" VARCHAR(150),
    ADD COLUMN IF NOT EXISTS "idempotency_key" VARCHAR(200),
    ADD COLUMN IF NOT EXISTS "refund_method"  VARCHAR(30) DEFAULT 'ORIGINAL';

ALTER TABLE "payout_batches"
    ADD COLUMN IF NOT EXISTS "requester_id"   VARCHAR(100),
    ADD COLUMN IF NOT EXISTS "requester_name" VARCHAR(150);

ALTER TABLE "payout_batch_items"
    ADD COLUMN IF NOT EXISTS "utr_number" VARCHAR(100);

-- financial_ledger_entries table created by corrective migration 20261124020000
ALTER TABLE "financial_ledger_entries"
    ADD COLUMN IF NOT EXISTS "idempotency_key"       VARCHAR(200),
    ADD COLUMN IF NOT EXISTS "transaction_group_id"  VARCHAR(100);

-- =============================================
-- Unique constraints on existing tables (idempotency + UTR)
-- =============================================
CREATE UNIQUE INDEX IF NOT EXISTS "payment_refunds_idempotency_key_uidx"
    ON "payment_refunds"("idempotency_key")
    WHERE "idempotency_key" IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS "payout_batch_items_utr_uidx"
    ON "payout_batch_items"("utr_number")
    WHERE "utr_number" IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS "financial_ledger_entries_idempotency_key_uidx"
    ON "financial_ledger_entries"("idempotency_key")
    WHERE "idempotency_key" IS NOT NULL;

CREATE INDEX IF NOT EXISTS "financial_ledger_entries_transaction_group_idx"
    ON "financial_ledger_entries"("transaction_group_id");

-- =============================================
-- Seed default money hub settings
-- =============================================
INSERT INTO "money_hub_settings" ("setting_key", "setting_value") VALUES
    ('refund_approval_limit_paise',       '200000'),
    ('payout_batch_approval_limit_paise', '5000000'),
    ('cash_in_hand_limit_paise',          '500000'),
    ('payout_schedule',                   'WEEKLY_TUESDAY'),
    ('bank_file_format',                  'HDFC_CMS_NEFT'),
    ('refund_sla_hours',                  '24')
ON CONFLICT ("setting_key") DO NOTHING;

-- =============================================
-- Seed number sequences for current year
-- =============================================
INSERT INTO "number_sequences" ("sequence_name", "current_value", "prefix", "year") VALUES
    ('INVOICE',     0, 'INV', EXTRACT(YEAR FROM NOW())::INTEGER),
    ('CREDIT_NOTE', 0, 'CN',  EXTRACT(YEAR FROM NOW())::INTEGER)
ON CONFLICT ("sequence_name", "year") DO NOTHING;
