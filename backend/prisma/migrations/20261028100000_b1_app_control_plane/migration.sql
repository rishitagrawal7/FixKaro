-- B1 App Control Plane: App Configuration Store
-- Migration: 20261028100000_b1_app_control_plane
-- Apply with: npx prisma migrate deploy

DO $$ BEGIN
    CREATE TYPE "AppTarget" AS ENUM ('CUSTOMER_APP', 'CUSTOMER_WEB', 'WORKER_APP');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

CREATE TABLE IF NOT EXISTS "app_configs" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "app" "AppTarget" NOT NULL,
    "draft_config" JSONB NOT NULL,
    "published_config" JSONB NOT NULL,
    "version" INTEGER NOT NULL DEFAULT 1,
    "published_at" TIMESTAMPTZ,
    "published_by_id" UUID,
    "updated_by_id" UUID,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "app_configs_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "app_configs_app_key" ON "app_configs"("app");

CREATE TABLE IF NOT EXISTS "app_config_histories" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "app_config_id" UUID NOT NULL,
    "action" VARCHAR(50) NOT NULL,
    "config" JSONB NOT NULL,
    "version" INTEGER NOT NULL,
    "reason" TEXT,
    "actor_id" UUID,
    "actor_name" VARCHAR(150),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT "app_config_histories_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "app_config_histories_app_config_id_fkey" FOREIGN KEY ("app_config_id") REFERENCES "app_configs"("id") ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS "app_config_histories_app_config_id_idx" ON "app_config_histories"("app_config_id");

-- Seed default initial configurations for each app target
INSERT INTO "app_configs" ("app", "draft_config", "published_config", "version", "published_at")
VALUES
  (
    'CUSTOMER_APP',
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"support@fixkaro.in"},"homeSections":[{"key":"banners","title":"Promotions","visible":true,"order":1},{"key":"categories","title":"Top Categories","visible":true,"order":2},{"key":"trending","title":"Trending Services","visible":true,"order":3}],"featureToggles":{"expressDelivery":true,"cashOnDelivery":true,"instantRefunds":true},"referral":{"title":"Refer & Earn Rs 100","description":"Invite friends to FixKaro and earn Rs 100 on their first completed service."}}'::jsonb,
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"support@fixkaro.in"},"homeSections":[{"key":"banners","title":"Promotions","visible":true,"order":1},{"key":"categories","title":"Top Categories","visible":true,"order":2},{"key":"trending","title":"Trending Services","visible":true,"order":3}],"featureToggles":{"expressDelivery":true,"cashOnDelivery":true,"instantRefunds":true},"referral":{"title":"Refer & Earn Rs 100","description":"Invite friends to FixKaro and earn Rs 100 on their first completed service."}}'::jsonb,
    1,
    NOW()
  ),
  (
    'CUSTOMER_WEB',
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"support@fixkaro.in"},"homeSections":[{"key":"hero","title":"Hero Banner","visible":true,"order":1},{"key":"categories","title":"Services Directory","visible":true,"order":2},{"key":"testimonials","title":"Customer Reviews","visible":true,"order":3}],"featureToggles":{"expressDelivery":true,"cashOnDelivery":true},"referral":{"title":"Refer & Earn Rs 100","description":"Invite friends and earn rewards."}}'::jsonb,
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"support@fixkaro.in"},"homeSections":[{"key":"hero","title":"Hero Banner","visible":true,"order":1},{"key":"categories","title":"Services Directory","visible":true,"order":2},{"key":"testimonials","title":"Customer Reviews","visible":true,"order":3}],"featureToggles":{"expressDelivery":true,"cashOnDelivery":true},"referral":{"title":"Refer & Earn Rs 100","description":"Invite friends and earn rewards."}}'::jsonb,
    1,
    NOW()
  ),
  (
    'WORKER_APP',
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"workers@fixkaro.in"},"dispatchRules":{"radiusKm":15,"acceptTimeoutSeconds":45,"maxConcurrentJobs":2},"cashLimitPaise":500000,"featureToggles":{"instantPayouts":true,"proofUpload":true}}'::jsonb,
    '{"minAppVersion":"1.0.0","forceUpdate":false,"maintenanceMode":false,"maintenanceMessage":"","support":{"phone":"+919109048346","whatsapp":"+919109048346","email":"workers@fixkaro.in"},"dispatchRules":{"radiusKm":15,"acceptTimeoutSeconds":45,"maxConcurrentJobs":2},"cashLimitPaise":500000,"featureToggles":{"instantPayouts":true,"proofUpload":true}}'::jsonb,
    1,
    NOW()
  )
ON CONFLICT ("app") DO NOTHING;


-- Zone-level express delivery support (from batch1_gap_fill)
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "is_express_supported" BOOLEAN NOT NULL DEFAULT FALSE;
