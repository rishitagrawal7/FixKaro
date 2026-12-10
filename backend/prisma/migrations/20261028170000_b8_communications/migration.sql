-- Migration: 20261028170000_b8_communications
-- Purpose: B8 Communications (Broadcast Campaigns, Delivery Logs, Provider Configs with Masked Secrets)
-- Rules: Additive only, no destructive SQL, plain ASCII seeds (use Rs).

-- 1. Create or Alter notification_delivery_attempts table
CREATE TABLE IF NOT EXISTS "notification_delivery_attempts" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "notification_id" VARCHAR(100) NOT NULL,
    "campaign_id" VARCHAR(100),
    "channel" VARCHAR(30) NOT NULL,
    "recipient" VARCHAR(200) NOT NULL,
    "provider" VARCHAR(50) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'DELIVERED',
    "latency_ms" INTEGER NOT NULL DEFAULT 150,
    "attempt_count" INTEGER NOT NULL DEFAULT 1,
    "error_reason" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "notification_delivery_attempts_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "notification_delivery_attempts_status_idx" ON "notification_delivery_attempts"("status");
CREATE INDEX IF NOT EXISTS "notification_delivery_attempts_channel_idx" ON "notification_delivery_attempts"("channel");
ALTER TABLE "notification_delivery_attempts" ADD COLUMN IF NOT EXISTS "campaign_id" VARCHAR(100);

-- 2. Create or Alter communication_provider_configs table
CREATE TABLE IF NOT EXISTS "communication_provider_configs" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "provider_name" VARCHAR(50) NOT NULL,
    "channel" VARCHAR(30) NOT NULL,
    "health_status" VARCHAR(30) NOT NULL DEFAULT 'HEALTHY',
    "priority_rank" INTEGER NOT NULL DEFAULT 1,
    "is_primary" BOOLEAN NOT NULL DEFAULT true,
    "api_key_masked" VARCHAR(100),
    "api_secret_masked" VARCHAR(100),
    "sender_id" VARCHAR(50),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "communication_provider_configs_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "communication_provider_configs_provider_name_key" ON "communication_provider_configs"("provider_name");
ALTER TABLE "communication_provider_configs" ADD COLUMN IF NOT EXISTS "api_key_masked" VARCHAR(100);
ALTER TABLE "communication_provider_configs" ADD COLUMN IF NOT EXISTS "api_secret_masked" VARCHAR(100);
ALTER TABLE "communication_provider_configs" ADD COLUMN IF NOT EXISTS "sender_id" VARCHAR(50);
ALTER TABLE "communication_provider_configs" ADD COLUMN IF NOT EXISTS "is_active" BOOLEAN NOT NULL DEFAULT true;

-- 3. Create broadcast_campaigns table
CREATE TABLE IF NOT EXISTS "broadcast_campaigns" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "name" VARCHAR(150) NOT NULL,
    "target_audience" VARCHAR(30) NOT NULL,
    "channels" TEXT[] NOT NULL DEFAULT ARRAY['SMS'::TEXT],
    "segment_filter" JSONB,
    "title" VARCHAR(200) NOT NULL,
    "message_body" TEXT NOT NULL,
    "scheduled_at" TIMESTAMPTZ,
    "rate_limit_per_sec" INTEGER NOT NULL DEFAULT 50,
    "status" VARCHAR(30) NOT NULL DEFAULT 'DRAFT',
    "target_count" INTEGER NOT NULL DEFAULT 0,
    "sent_count" INTEGER NOT NULL DEFAULT 0,
    "delivered_count" INTEGER NOT NULL DEFAULT 0,
    "failed_count" INTEGER NOT NULL DEFAULT 0,
    "opt_out_count" INTEGER NOT NULL DEFAULT 0,
    "created_by_id" UUID,
    "created_by_name" VARCHAR(150) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "broadcast_campaigns_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "broadcast_campaigns_status_idx" ON "broadcast_campaigns"("status");
CREATE INDEX IF NOT EXISTS "broadcast_campaigns_target_audience_idx" ON "broadcast_campaigns"("target_audience");
