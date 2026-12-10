-- Phase 3: Coupons + Cash Collection
-- Migration: 20261027000000_coupons_cash_collection
-- Apply with: npx prisma migrate deploy (backup DB first)

-- ENUMS
CREATE TYPE "CouponType" AS ENUM ('FLAT', 'PERCENTAGE');
CREATE TYPE "CouponStatus" AS ENUM ('ACTIVE', 'INACTIVE', 'EXPIRED');
CREATE TYPE "CashSettlementMethod" AS ENUM ('CASH_DEPOSIT', 'UPI', 'ADJUSTED_AGAINST_PAYOUT');

-- COUPONS
CREATE TABLE "coupons" (
    "id"                  UUID NOT NULL DEFAULT gen_random_uuid(),
    "code"                VARCHAR(50) NOT NULL,
    "title"               VARCHAR(150) NOT NULL,
    "description"         TEXT NOT NULL,
    "type"                "CouponType" NOT NULL,
    "value_paise"         INTEGER NOT NULL,
    "max_discount_paise"  INTEGER,
    "min_order_paise"     INTEGER NOT NULL DEFAULT 0,
    "total_limit"         INTEGER,
    "per_user_limit"      INTEGER NOT NULL DEFAULT 1,
    "first_order_only"    BOOLEAN NOT NULL DEFAULT FALSE,
    "valid_from"          TIMESTAMPTZ,
    "valid_until"         TIMESTAMPTZ,
    "service_ids"         TEXT[] NOT NULL DEFAULT '{}',
    "area_pincodes"       TEXT[] NOT NULL DEFAULT '{}',
    "status"              "CouponStatus" NOT NULL DEFAULT 'ACTIVE',
    "redemption_count"    INTEGER NOT NULL DEFAULT 0,
    "created_by_id"       UUID,
    "created_at"          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "updated_at"          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "coupons_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "coupons_code_key" ON "coupons"("code");
CREATE INDEX "coupons_code_idx" ON "coupons"("code");
CREATE INDEX "coupons_status_idx" ON "coupons"("status");

-- SEED existing in-memory coupons with clean ASCII / Rs representations to avoid mojibake
INSERT INTO "coupons" ("code","title","description","type","value_paise","min_order_paise","per_user_limit","first_order_only","status")
VALUES
  ('FIXKARO150','Rs 150 Flat Discount','Get flat Rs 150 off on home service bookings above Rs 500.','FLAT',15000,50000,5,FALSE,'ACTIVE'),
  ('FIXKARO50','Rs 50 Flat Discount','Get Rs 50 off on all home service bookings above Rs 299.','FLAT',5000,29900,5,FALSE,'ACTIVE'),
  ('WELCOME10','10% Welcome Offer','Get 10% instant discount up to Rs 100 on your first booking.','PERCENTAGE',10,19900,1,TRUE,'ACTIVE'),
  ('MONSOON20','20% Monsoon Special','Get 20% off on plumbing & electrical maintenance above Rs 499.','PERCENTAGE',20,49900,3,FALSE,'ACTIVE'),
  ('FESTIVE100','Rs 100 Festive Saver','Save Rs 100 on deep cleaning & home repair orders above Rs 699.','FLAT',10000,69900,5,FALSE,'ACTIVE')
ON CONFLICT ("code") DO NOTHING;

-- Update max_discount_paise
UPDATE "coupons" SET "max_discount_paise" = 10000 WHERE "code" = 'WELCOME10';
UPDATE "coupons" SET "max_discount_paise" = 15000 WHERE "code" = 'MONSOON20';

-- COUPON REDEMPTIONS
CREATE TABLE "coupon_redemptions" (
    "id"              UUID NOT NULL DEFAULT gen_random_uuid(),
    "coupon_id"       UUID NOT NULL,
    "booking_id"      VARCHAR(255) NOT NULL,
    "user_id"         UUID NOT NULL,
    "discount_paise"  INTEGER NOT NULL,
    "reversed_at"     TIMESTAMPTZ,
    "created_at"      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "coupon_redemptions_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "coupon_redemptions_coupon_fkey" FOREIGN KEY ("coupon_id") REFERENCES "coupons"("id")
);
CREATE INDEX "coupon_redemptions_coupon_id_idx" ON "coupon_redemptions"("coupon_id");
CREATE INDEX "coupon_redemptions_user_id_idx" ON "coupon_redemptions"("user_id");
CREATE INDEX "coupon_redemptions_booking_id_idx" ON "coupon_redemptions"("booking_id");

-- CASH COLLECTIONS
CREATE TABLE "cash_collections" (
    "id"            UUID NOT NULL DEFAULT gen_random_uuid(),
    "booking_id"    VARCHAR(255) NOT NULL,
    "worker_id"     UUID NOT NULL,
    "amount_paise"  INTEGER NOT NULL,
    "collected_at"  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "created_at"    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "cash_collections_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "cash_collections_booking_id_key" ON "cash_collections"("booking_id");
CREATE INDEX "cash_collections_worker_id_idx" ON "cash_collections"("worker_id");

-- CASH SETTLEMENTS
CREATE TABLE "cash_settlements" (
    "id"               UUID NOT NULL DEFAULT gen_random_uuid(),
    "worker_id"        UUID NOT NULL,
    "amount_paise"     INTEGER NOT NULL,
    "method"           "CashSettlementMethod" NOT NULL,
    "note"             TEXT,
    "settled_by_id"    UUID,
    "idempotency_key"  VARCHAR(100) NOT NULL,
    "voided_at"        TIMESTAMPTZ,
    "void_reason"      TEXT,
    "voided_by_id"     UUID,
    "created_at"       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "cash_settlements_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "cash_settlements_idempotency_key_key" ON "cash_settlements"("idempotency_key");
CREATE INDEX "cash_settlements_worker_id_idx" ON "cash_settlements"("worker_id");
