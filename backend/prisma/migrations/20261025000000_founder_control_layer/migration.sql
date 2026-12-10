-- CreateTable
CREATE TABLE "platform_control_configs" (
    "id" UUID NOT NULL,
    "version" INTEGER NOT NULL DEFAULT 1,
    "bookings_enabled" BOOLEAN NOT NULL DEFAULT true,
    "cod_enabled" BOOLEAN NOT NULL DEFAULT true,
    "coupons_enabled" BOOLEAN NOT NULL DEFAULT true,
    "express_fee_enabled" BOOLEAN NOT NULL DEFAULT true,
    "worker_signup_enabled" BOOLEAN NOT NULL DEFAULT true,
    "maintenance_mode" BOOLEAN NOT NULL DEFAULT false,
    "maintenance_message" TEXT,
    "commission_percent" DOUBLE PRECISION NOT NULL DEFAULT 20.0,
    "express_fee_paise" BIGINT NOT NULL DEFAULT 10000,
    "platform_fee_paise" BIGINT NOT NULL DEFAULT 4900,
    "cancellation_fee_paise" BIGINT NOT NULL DEFAULT 9900,
    "cash_in_hand_risk_limit_paise" BIGINT NOT NULL DEFAULT 500000,
    "refund_approval_limit_paise" BIGINT NOT NULL DEFAULT 200000,
    "payout_adjustment_limit_paise" BIGINT NOT NULL DEFAULT 500000,
    "coupon_discount_limit_paise" BIGINT NOT NULL DEFAULT 100000,
    "updated_at" TIMESTAMPTZ NOT NULL,
    "updated_by" VARCHAR(100),

    CONSTRAINT "platform_control_configs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_control_histories" (
    "id" UUID NOT NULL,
    "actor_id" VARCHAR(100),
    "actor_name" VARCHAR(150),
    "action" VARCHAR(100) NOT NULL,
    "old_config" JSONB NOT NULL,
    "new_config" JSONB NOT NULL,
    "reason" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "platform_control_histories_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "platform_control_histories_created_at_idx" ON "platform_control_histories"("created_at");

-- AlterTable
ALTER TABLE "bookings" ADD COLUMN "platform_fee_paise" BIGINT NOT NULL DEFAULT 4900;
ALTER TABLE "bookings" ADD COLUMN "cancellation_fee_paise" BIGINT NOT NULL DEFAULT 9900;
