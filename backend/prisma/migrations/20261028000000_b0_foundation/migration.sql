-- B0 Foundation: Versioned Settings Store
-- Migration: 20261028000000_b0_foundation
-- Apply with: npx prisma migrate deploy

CREATE TABLE IF NOT EXISTS "admin_settings" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "namespace" VARCHAR(50) NOT NULL,
    "key" VARCHAR(100) NOT NULL,
    "draft_value" JSONB,
    "published_value" JSONB,
    "version" INTEGER NOT NULL DEFAULT 1,
    "description" TEXT,
    "updated_by_id" UUID,
    "published_by_id" UUID,
    "published_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "admin_settings_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "admin_settings_namespace_key_key" ON "admin_settings"("namespace", "key");
CREATE INDEX IF NOT EXISTS "admin_settings_namespace_idx" ON "admin_settings"("namespace");

CREATE TABLE IF NOT EXISTS "admin_setting_histories" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "setting_id" UUID NOT NULL,
    "action" VARCHAR(50) NOT NULL,
    "value" JSONB NOT NULL,
    "version" INTEGER NOT NULL,
    "reason" TEXT,
    "actor_id" UUID,
    "actor_name" VARCHAR(150),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "admin_setting_histories_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "admin_setting_histories_setting_id_fkey" FOREIGN KEY ("setting_id") REFERENCES "admin_settings"("id") ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS "admin_setting_histories_setting_id_idx" ON "admin_setting_histories"("setting_id");
