-- Migration: 20261028110000_b2_catalog_pricing
-- Purpose: B2 Catalog & Pricing (Categories, Services, Add-ons, Area Prices, Surge Rules, Price History)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Alter ServiceCategory to add sort_order
ALTER TABLE "service_categories" ADD COLUMN IF NOT EXISTS "sort_order" INTEGER NOT NULL DEFAULT 0;

-- 2. Alter Service to add sort_order and image_url
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "sort_order" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "image_url" VARCHAR(255);

-- 3. Create ServiceAddon table
CREATE TABLE IF NOT EXISTS "service_addons" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "service_id" UUID,
    "name" VARCHAR(150) NOT NULL,
    "description" TEXT,
    "price_paise" BIGINT NOT NULL,
    "duration_minutes" INTEGER NOT NULL DEFAULT 30,
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "image_url" VARCHAR(255),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "service_addons_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "service_addons_service_id_fkey" FOREIGN KEY ("service_id") REFERENCES "services"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "service_addons_service_id_idx" ON "service_addons"("service_id");
CREATE INDEX IF NOT EXISTS "service_addons_is_active_idx" ON "service_addons"("is_active");

-- 4. Create AreaServicePrice table (per-area availability and price override)
CREATE TABLE IF NOT EXISTS "area_service_prices" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "service_id" UUID NOT NULL,
    "pincode" VARCHAR(10) NOT NULL,
    "custom_price_paise" BIGINT,
    "is_available" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "area_service_prices_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "area_service_prices_service_id_fkey" FOREIGN KEY ("service_id") REFERENCES "services"("id") ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT "area_service_prices_service_id_pincode_key" UNIQUE ("service_id", "pincode")
);

CREATE INDEX IF NOT EXISTS "area_service_prices_pincode_idx" ON "area_service_prices"("pincode");

-- 5. Create PricingSurgeRule table (peak, night, weekend price rules)
CREATE TABLE IF NOT EXISTS "pricing_surge_rules" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "name" VARCHAR(100) NOT NULL,
    "rule_type" VARCHAR(30) NOT NULL,
    "multiplier_basis_points" INTEGER NOT NULL DEFAULT 10000,
    "flat_surge_paise" BIGINT NOT NULL DEFAULT 0,
    "start_time" VARCHAR(10),
    "end_time" VARCHAR(10),
    "days_of_week" VARCHAR(50),
    "city" VARCHAR(100),
    "effective_from" TIMESTAMPTZ,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "pricing_surge_rules_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "pricing_surge_rules_rule_type_idx" ON "pricing_surge_rules"("rule_type");
CREATE INDEX IF NOT EXISTS "pricing_surge_rules_is_active_idx" ON "pricing_surge_rules"("is_active");

-- 6. Create ServicePriceHistory table (price history with effective-from)
CREATE TABLE IF NOT EXISTS "service_price_histories" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "service_id" UUID NOT NULL,
    "old_price_paise" BIGINT NOT NULL,
    "new_price_paise" BIGINT NOT NULL,
    "effective_from" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reason" VARCHAR(255) NOT NULL,
    "changed_by" VARCHAR(100) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "service_price_histories_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "service_price_histories_service_id_fkey" FOREIGN KEY ("service_id") REFERENCES "services"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "service_price_histories_service_id_idx" ON "service_price_histories"("service_id");

-- 7. Plain ASCII Seeds for Default Surge Rules (Night & Weekend)
INSERT INTO "pricing_surge_rules" ("id", "name", "rule_type", "multiplier_basis_points", "flat_surge_paise", "start_time", "end_time", "days_of_week", "is_active")
SELECT gen_random_uuid(), 'Night Service Surge (20:00 - 06:00)', 'NIGHT', 11500, 5000, '20:00', '06:00', NULL, true
WHERE NOT EXISTS (SELECT 1 FROM "pricing_surge_rules" WHERE "name" = 'Night Service Surge (20:00 - 06:00)');

INSERT INTO "pricing_surge_rules" ("id", "name", "rule_type", "multiplier_basis_points", "flat_surge_paise", "start_time", "end_time", "days_of_week", "is_active")
SELECT gen_random_uuid(), 'Weekend Prime Time Surge', 'WEEKEND', 11000, 0, NULL, NULL, '0,6', true
WHERE NOT EXISTS (SELECT 1 FROM "pricing_surge_rules" WHERE "name" = 'Weekend Prime Time Surge');


-- Service catalog content enrichment (from batch3b_customer_gap)
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "inclusions" TEXT, ADD COLUMN IF NOT EXISTS "exclusions" TEXT, ADD COLUMN IF NOT EXISTS "visiting_policy" TEXT, ADD COLUMN IF NOT EXISTS "faqs_json" TEXT;
