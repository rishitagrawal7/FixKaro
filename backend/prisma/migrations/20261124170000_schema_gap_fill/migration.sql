-- CreateEnum
CREATE TYPE "ReferralStatus" AS ENUM ('PENDING', 'COMPLETED', 'REJECTED');

-- CreateEnum
CREATE TYPE "ExpenseStatus" AS ENUM ('PENDING', 'APPROVED', 'REJECTED');

-- CreateEnum
CREATE TYPE "ProofType" AS ENUM ('BEFORE_PHOTO', 'AFTER_PHOTO', 'RECEIPT', 'SIGNATURE', 'OTHER');

-- CreateEnum
CREATE TYPE "KycDocumentType" AS ENUM ('AADHAAR', 'PAN', 'DRIVING_LICENSE', 'PASSPORT', 'VOTER_ID', 'ADDRESS_PROOF', 'GST_REGISTRATION', 'BUSINESS_REGISTRATION', 'INSURANCE_PROOF', 'EQUIPMENT_LICENSE');

-- CreateEnum
CREATE TYPE "KycStatus" AS ENUM ('PENDING', 'APPROVED', 'REJECTED');

-- CreateEnum
CREATE TYPE "SupportTicketStatus" AS ENUM ('OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED');

-- CreateEnum
CREATE TYPE "SupportTicketPriority" AS ENUM ('LOW', 'MEDIUM', 'HIGH', 'URGENT');

-- CreateEnum
CREATE TYPE "AppEnvironment" AS ENUM ('TEST', 'PRODUCTION');

-- CreateEnum
CREATE TYPE "AppStatus" AS ENUM ('ACTIVE', 'SUSPENDED', 'REVOKED');

-- CreateEnum
CREATE TYPE "WebhookStatus" AS ENUM ('ACTIVE', 'PAUSED', 'FAILING');

-- CreateEnum
CREATE TYPE "TranslationStatus" AS ENUM ('DRAFT', 'VERIFIED', 'NEEDS_TRANSLATION');

-- CreateEnum
CREATE TYPE "ContractStatus" AS ENUM ('DRAFT', 'ACTIVE', 'EXPIRING', 'EXPIRED', 'TERMINATED');

-- CreateEnum
CREATE TYPE "ContractType" AS ENUM ('VENDOR', 'PARTNER', 'BUSINESS_ACCOUNT', 'EMPLOYMENT', 'NDA', 'SERVICE_LEVEL_AGREEMENT', 'CUSTOM');

-- CreateEnum
CREATE TYPE "ContractApprovalStatus" AS ENUM ('DRAFT', 'PENDING_APPROVAL', 'APPROVED', 'REJECTED');

-- AlterEnum
ALTER TYPE "LedgerAccountType" ADD VALUE 'REFERRAL_REWARD';

-- DropForeignKey
ALTER TABLE "admin_setting_histories" DROP CONSTRAINT "admin_setting_histories_setting_id_fkey";

-- DropForeignKey
ALTER TABLE "app_config_histories" DROP CONSTRAINT "app_config_histories_app_config_id_fkey";

-- DropForeignKey
ALTER TABLE "coupon_redemptions" DROP CONSTRAINT "coupon_redemptions_coupon_fkey";

-- DropIndex
DROP INDEX "bookings_coupon_code_idx";

-- DropIndex
DROP INDEX "bookings_worker_id_idx";

-- DropIndex
DROP INDEX "services_is_archived_idx";

-- AlterTable
ALTER TABLE "addresses" ADD COLUMN     "is_archived" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "is_default" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "label" VARCHAR(20) NOT NULL DEFAULT 'HOME',
ADD COLUMN     "landmark" VARCHAR(255),
ADD COLUMN     "state" VARCHAR(100) NOT NULL DEFAULT 'Delhi';

-- AlterTable
ALTER TABLE "admin_ip_allowlist" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "admin_login_history" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "admin_sessions" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "admin_totp" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "admin_users" ADD COLUMN     "failed_login_attempts" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "locked_until" TIMESTAMPTZ,
ADD COLUMN     "password_hash" VARCHAR(255),
ADD COLUMN     "password_reset_required" BOOLEAN NOT NULL DEFAULT true;

-- AlterTable
ALTER TABLE "approval_requests" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "area_service_prices" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "booking_chat_messages" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "booking_internal_notes" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "booking_price_adjustments" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "booking_timelines" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "bookings" ADD COLUMN     "completion_pin_enc" VARCHAR(255),
ADD COLUMN     "completion_pin_hash" VARCHAR(64),
ADD COLUMN     "end_otp_attempts" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "end_otp_expires_at" TIMESTAMPTZ,
ADD COLUMN     "end_otp_verified" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "express_fee_paise" BIGINT NOT NULL DEFAULT 0,
ADD COLUMN     "is_express" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN     "start_job_otp_enc" VARCHAR(255),
ADD COLUMN     "start_job_otp_hash" VARCHAR(64),
ADD COLUMN     "start_otp_attempts" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "start_otp_expires_at" TIMESTAMPTZ,
ADD COLUMN     "start_otp_verified" BOOLEAN NOT NULL DEFAULT false;

-- AlterTable
ALTER TABLE "broadcast_campaigns" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "canned_replies" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "cash_collections" ADD COLUMN     "status" VARCHAR(50) NOT NULL DEFAULT 'PENDING_CONFIRMATION';

-- AlterTable
ALTER TABLE "commission_rules" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "communication_provider_configs" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "customer_favorites" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "customer_internal_notes" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "customer_profiles" ADD COLUMN     "referral_code" VARCHAR(20) NOT NULL;

-- AlterTable
ALTER TABLE "customer_support_tickets" ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "customer_wallet_adjustments" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "financial_ledger_entries" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "gateway_settlement_uploads" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "upload_date" SET DEFAULT CURRENT_TIMESTAMP;

-- AlterTable
ALTER TABLE "idempotency_records" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "invoice_credit_notes" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "money_hub_settings" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "money_idempotency_keys" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "notification_delivery_attempts" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "number_sequences" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "payment_refunds" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "payout_batch_items" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "payout_batches" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "pii_reveal_logs" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "pricing_surge_rules" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "rate_limit_records" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "reconciliation_manual_matches" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "review_moderation_records" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "saved_reports" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "service_addons" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "service_areas" ADD COLUMN     "area_name" VARCHAR(100) NOT NULL DEFAULT '',
ADD COLUMN     "city_id" UUID,
ADD COLUMN     "is_enabled" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN     "supported_category_ids" TEXT,
ALTER COLUMN "city_name" SET DEFAULT '';

-- AlterTable
ALTER TABLE "service_price_histories" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "services" ADD COLUMN     "idempotency_key" VARCHAR(255);

-- AlterTable
ALTER TABLE "support_disputes" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "warranty_claims" ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "updated_at" DROP DEFAULT;

-- AlterTable
ALTER TABLE "worker_adjustments" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "worker_payment_methods" DROP CONSTRAINT "worker_payment_methods_pkey",
ALTER COLUMN "id" DROP DEFAULT,
ALTER COLUMN "id" SET DATA TYPE TEXT,
ALTER COLUMN "worker_id" SET DATA TYPE TEXT,
ALTER COLUMN "type" DROP DEFAULT,
ALTER COLUMN "details" DROP DEFAULT,
ALTER COLUMN "masked_details" DROP DEFAULT,
ALTER COLUMN "created_at" SET DATA TYPE TIMESTAMP(3),
ALTER COLUMN "updated_at" DROP DEFAULT,
ALTER COLUMN "updated_at" SET DATA TYPE TIMESTAMP(3),
ADD CONSTRAINT "worker_payment_methods_pkey" PRIMARY KEY ("id");

-- AlterTable
ALTER TABLE "worker_penalties_bonuses" ALTER COLUMN "id" DROP DEFAULT;

-- AlterTable
ALTER TABLE "worker_profiles" ADD COLUMN     "bio" TEXT,
ADD COLUMN     "headline" VARCHAR(150),
ADD COLUMN     "languages" TEXT[] DEFAULT ARRAY[]::TEXT[],
ADD COLUMN     "service_description" TEXT,
ADD COLUMN     "skill_tags" TEXT[] DEFAULT ARRAY[]::TEXT[],
ADD COLUMN     "years_experience" INTEGER;

-- CreateTable
CREATE TABLE "referrals" (
    "id" UUID NOT NULL,
    "referrer_profile_id" UUID NOT NULL,
    "referred_profile_id" UUID NOT NULL,
    "status" "ReferralStatus" NOT NULL DEFAULT 'PENDING',
    "reward_paise" INTEGER NOT NULL DEFAULT 0,
    "applied_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "completed_at" TIMESTAMPTZ,

    CONSTRAINT "referrals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_job_expenses" (
    "id" UUID NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_id" UUID NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "description" TEXT NOT NULL,
    "category" VARCHAR(50) NOT NULL DEFAULT 'MATERIAL',
    "status" "ExpenseStatus" NOT NULL DEFAULT 'PENDING',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_job_expenses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_job_checklist_items" (
    "id" UUID NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_id" UUID NOT NULL,
    "item_key" VARCHAR(50) NOT NULL,
    "title" VARCHAR(255) NOT NULL,
    "required" BOOLEAN NOT NULL DEFAULT true,
    "completed" BOOLEAN NOT NULL DEFAULT false,
    "completed_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_job_checklist_items_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_job_proofs" (
    "id" UUID NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_id" UUID NOT NULL,
    "file_url" VARCHAR(2000) NOT NULL,
    "proof_type" "ProofType" NOT NULL DEFAULT 'AFTER_PHOTO',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_job_proofs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_kyc_documents" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "document_type" "KycDocumentType" NOT NULL,
    "document_number" VARCHAR(100) NOT NULL,
    "document_url" VARCHAR(2000),
    "status" "KycStatus" NOT NULL DEFAULT 'PENDING',
    "rejection_reason" TEXT,
    "submitted_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewed_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_kyc_documents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_service_area_records" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "city" VARCHAR(100) NOT NULL,
    "area_name" VARCHAR(150),
    "pincode" VARCHAR(10) NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_service_area_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_ratings" (
    "id" UUID NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "score" INTEGER NOT NULL,
    "review_text" TEXT,
    "status" VARCHAR(20) NOT NULL DEFAULT 'APPROVED',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_ratings_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_support_tickets" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "category" VARCHAR(100) NOT NULL,
    "subject" VARCHAR(200) NOT NULL,
    "description" TEXT NOT NULL,
    "booking_id" VARCHAR(255),
    "status" "SupportTicketStatus" NOT NULL DEFAULT 'OPEN',
    "priority" "SupportTicketPriority" NOT NULL DEFAULT 'MEDIUM',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,
    "closed_at" TIMESTAMPTZ,

    CONSTRAINT "worker_support_tickets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_support_messages" (
    "id" UUID NOT NULL,
    "ticket_id" UUID NOT NULL,
    "sender_id" UUID NOT NULL,
    "sender_role" "UserRole" NOT NULL,
    "message_text" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_support_messages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_referral_codes" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "code" VARCHAR(30) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_referral_codes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_referrals" (
    "id" UUID NOT NULL,
    "referrer_worker_id" UUID NOT NULL,
    "referred_worker_id" UUID NOT NULL,
    "referral_code" VARCHAR(30) NOT NULL,
    "status" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    "reward_amount_paise" INTEGER NOT NULL DEFAULT 50000,
    "eligibility_at" TIMESTAMPTZ,
    "rewarded_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_referrals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_incentive_campaigns" (
    "id" UUID NOT NULL,
    "title" VARCHAR(150) NOT NULL,
    "description" TEXT NOT NULL,
    "incentive_type" VARCHAR(50) NOT NULL,
    "target_count" INTEGER NOT NULL DEFAULT 5,
    "reward_amount_paise" INTEGER NOT NULL,
    "start_at" TIMESTAMPTZ NOT NULL,
    "end_at" TIMESTAMPTZ NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_incentive_campaigns_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_incentive_records" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "campaign_id" UUID NOT NULL,
    "progress" INTEGER NOT NULL DEFAULT 0,
    "is_eligible" BOOLEAN NOT NULL DEFAULT false,
    "is_rewarded" BOOLEAN NOT NULL DEFAULT false,
    "earned_amount_paise" INTEGER NOT NULL DEFAULT 0,
    "rewarded_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_incentive_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_deletion_requests" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "status" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    "reason" TEXT,
    "requested_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_deletion_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_certificates" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "service_id" VARCHAR(100),
    "certificate_type" VARCHAR(100) NOT NULL,
    "certificate_number" VARCHAR(100),
    "issuing_authority" VARCHAR(150) NOT NULL,
    "issue_date" TIMESTAMPTZ NOT NULL,
    "expiry_date" TIMESTAMPTZ,
    "document_url" VARCHAR(500),
    "status" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    "rejection_reason" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_certificates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_weekly_schedules" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "day_of_week" INTEGER NOT NULL,
    "start_time" VARCHAR(10) NOT NULL DEFAULT '09:00',
    "end_time" VARCHAR(10) NOT NULL DEFAULT '18:00',
    "is_working_day" BOOLEAN NOT NULL DEFAULT true,
    "timezone" VARCHAR(50) NOT NULL DEFAULT 'Asia/Kolkata',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_weekly_schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_schedule_breaks" (
    "id" UUID NOT NULL,
    "schedule_id" UUID NOT NULL,
    "start_time" VARCHAR(10) NOT NULL,
    "end_time" VARCHAR(10) NOT NULL,

    CONSTRAINT "worker_schedule_breaks_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_blocked_dates" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "blocked_date" DATE NOT NULL,
    "reason" VARCHAR(255),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_blocked_dates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_custom_availabilities" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "date" DATE NOT NULL,
    "start_time" VARCHAR(10) NOT NULL,
    "end_time" VARCHAR(10) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "worker_custom_availabilities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "payment_receipts" (
    "id" UUID NOT NULL,
    "receipt_number" VARCHAR(50) NOT NULL,
    "payment_id" UUID NOT NULL,
    "booking_id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "currency" VARCHAR(10) NOT NULL DEFAULT 'INR',
    "payment_status" VARCHAR(20) NOT NULL,
    "payment_date" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "refund_summary" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "payment_receipts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_payment_methods" (
    "id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "provider" VARCHAR(50) NOT NULL DEFAULT 'RAZORPAY',
    "method_type" VARCHAR(50) NOT NULL,
    "masked_details" VARCHAR(100) NOT NULL,
    "provider_token" VARCHAR(255),
    "is_default" BOOLEAN NOT NULL DEFAULT false,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_payment_methods_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "payment_reconciliations" (
    "id" UUID NOT NULL,
    "payment_id" UUID NOT NULL,
    "gateway_order_id" VARCHAR(100) NOT NULL,
    "gateway_payment_id" VARCHAR(100),
    "expected_amount_paise" BIGINT NOT NULL,
    "captured_amount_paise" BIGINT NOT NULL,
    "refunded_amount_paise" BIGINT NOT NULL DEFAULT 0,
    "net_amount_paise" BIGINT NOT NULL,
    "status" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    "discrepancy_reason" TEXT,
    "last_checked_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "payment_reconciliations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "inventory_parts" (
    "id" UUID NOT NULL,
    "sku" VARCHAR(50) NOT NULL,
    "name" VARCHAR(150) NOT NULL,
    "category" VARCHAR(100) NOT NULL,
    "brand" VARCHAR(100) NOT NULL,
    "unit" VARCHAR(20) NOT NULL DEFAULT 'pcs',
    "cost_price_paise" BIGINT NOT NULL,
    "selling_price_paise" BIGINT NOT NULL,
    "min_stock_threshold" INTEGER NOT NULL DEFAULT 5,
    "current_stock" INTEGER NOT NULL DEFAULT 0,
    "reserved_stock" INTEGER NOT NULL DEFAULT 0,
    "supplier_info" TEXT,
    "is_enabled" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "inventory_parts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "inventory_ledgers" (
    "id" UUID NOT NULL,
    "part_id" UUID NOT NULL,
    "quantity_change" INTEGER NOT NULL,
    "before_qty" INTEGER NOT NULL,
    "after_qty" INTEGER NOT NULL,
    "movement_type" VARCHAR(30) NOT NULL,
    "booking_id" UUID,
    "actor_id" UUID,
    "reason" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "inventory_ledgers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "job_materials" (
    "id" UUID NOT NULL,
    "booking_id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "part_id" UUID NOT NULL,
    "quantity" INTEGER NOT NULL DEFAULT 1,
    "unit_cost_paise" BIGINT NOT NULL,
    "unit_price_paise" BIGINT NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'DEDUCTED',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "job_materials_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "shift_definitions" (
    "id" UUID NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "start_time" VARCHAR(10) NOT NULL,
    "end_time" VARCHAR(10) NOT NULL,
    "operating_days" VARCHAR(100) NOT NULL DEFAULT 'MON,TUE,WED,THU,FRI,SAT',
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "shift_definitions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_attendances" (
    "id" UUID NOT NULL,
    "worker_id" UUID NOT NULL,
    "shift_id" UUID,
    "date" VARCHAR(10) NOT NULL,
    "status" VARCHAR(20) NOT NULL DEFAULT 'PRESENT',
    "check_in_time" TIMESTAMPTZ,
    "check_out_time" TIMESTAMPTZ,
    "notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_attendances_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "service_cities" (
    "id" UUID NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "state" VARCHAR(100) NOT NULL,
    "is_enabled" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "service_cities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "api_applications" (
    "id" UUID NOT NULL,
    "client_name" VARCHAR(150) NOT NULL,
    "owner_email" VARCHAR(255) NOT NULL,
    "environment" "AppEnvironment" NOT NULL DEFAULT 'TEST',
    "api_key_prefix" VARCHAR(50) NOT NULL,
    "hashed_secret" VARCHAR(255) NOT NULL,
    "scopes" TEXT[] DEFAULT ARRAY['read:bookings']::TEXT[],
    "rate_limit_rpm" INTEGER NOT NULL DEFAULT 60,
    "status" "AppStatus" NOT NULL DEFAULT 'ACTIVE',
    "total_requests" INTEGER NOT NULL DEFAULT 0,
    "total_errors" INTEGER NOT NULL DEFAULT 0,
    "webhook_endpoint" VARCHAR(1000),
    "webhook_secret" VARCHAR(255),
    "webhook_events" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "webhook_status" "WebhookStatus" NOT NULL DEFAULT 'ACTIVE',
    "last_ping_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "api_applications_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "locale_records" (
    "id" UUID NOT NULL,
    "code" VARCHAR(10) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "native_name" VARCHAR(100) NOT NULL,
    "is_default" BOOLEAN NOT NULL DEFAULT false,
    "is_rtl" BOOLEAN NOT NULL DEFAULT false,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "completion_percentage" INTEGER NOT NULL DEFAULT 100,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "locale_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "translation_keys" (
    "id" UUID NOT NULL,
    "key" VARCHAR(255) NOT NULL,
    "language" VARCHAR(10) NOT NULL,
    "category" VARCHAR(50) NOT NULL DEFAULT 'app',
    "value" TEXT NOT NULL,
    "status" "TranslationStatus" NOT NULL DEFAULT 'VERIFIED',
    "version" INTEGER NOT NULL DEFAULT 1,
    "updated_by" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "translation_keys_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "accessibility_configs" (
    "id" VARCHAR(50) NOT NULL DEFAULT 'default',
    "max_text_scale_ratio" DOUBLE PRECISION NOT NULL DEFAULT 2.0,
    "default_high_contrast" BOOLEAN NOT NULL DEFAULT false,
    "screen_reader_aria_tags_enabled" BOOLEAN NOT NULL DEFAULT true,
    "voice_guidance_enabled" BOOLEAN NOT NULL DEFAULT false,
    "haptic_feedback_enabled" BOOLEAN NOT NULL DEFAULT true,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "accessibility_configs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "contracts" (
    "id" UUID NOT NULL,
    "contract_number" VARCHAR(50) NOT NULL,
    "title" VARCHAR(200) NOT NULL,
    "contract_type" "ContractType" NOT NULL,
    "entity_name" VARCHAR(200) NOT NULL,
    "party_registration_no" VARCHAR(100),
    "party_contact_email" VARCHAR(255),
    "party_contact_phone" VARCHAR(20),
    "start_date" DATE NOT NULL,
    "end_date" DATE NOT NULL,
    "renewal_date" DATE,
    "status" "ContractStatus" NOT NULL DEFAULT 'DRAFT',
    "owner" VARCHAR(100) NOT NULL,
    "terms_summary" TEXT NOT NULL,
    "document_ref" VARCHAR(1000),
    "linked_entity_type" VARCHAR(50),
    "linked_entity_id" VARCHAR(100),
    "current_version" INTEGER NOT NULL DEFAULT 1,
    "approval_status" "ContractApprovalStatus" NOT NULL DEFAULT 'DRAFT',
    "approved_by" VARCHAR(100),
    "approved_at" TIMESTAMPTZ,
    "approval_notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "contracts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "contract_versions" (
    "id" UUID NOT NULL,
    "contract_id" UUID NOT NULL,
    "version" INTEGER NOT NULL,
    "terms_summary" TEXT NOT NULL,
    "document_ref" VARCHAR(1000),
    "change_reason" TEXT,
    "created_by" VARCHAR(100) NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "contract_versions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_referral_configs" (
    "id" VARCHAR(50) NOT NULL DEFAULT 'default',
    "referrer_reward_paise" BIGINT NOT NULL DEFAULT 25000,
    "invitee_reward_paise" BIGINT NOT NULL DEFAULT 25000,
    "min_qualifying_amount_paise" BIGINT NOT NULL DEFAULT 50000,
    "max_referrals_per_user" INTEGER NOT NULL DEFAULT 10,
    "abuse_fraud_check_enabled" BOOLEAN NOT NULL DEFAULT true,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_referral_configs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_referral_records" (
    "id" UUID NOT NULL,
    "inviter_id" UUID NOT NULL,
    "inviter_name" VARCHAR(150) NOT NULL,
    "invitee_id" UUID NOT NULL,
    "invitee_name" VARCHAR(150) NOT NULL,
    "referral_code" VARCHAR(50) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    "rewardStatus" VARCHAR(30) NOT NULL DEFAULT 'UNCLAIMED',
    "reward_paise" BIGINT NOT NULL DEFAULT 25000,
    "fraud_flag_reason" TEXT,
    "qualifying_booking_id" VARCHAR(255),
    "rewarded_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_referral_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "amc_service_plans" (
    "id" UUID NOT NULL,
    "name" VARCHAR(150) NOT NULL,
    "description" TEXT NOT NULL,
    "price_paise" BIGINT NOT NULL,
    "duration_months" INTEGER NOT NULL DEFAULT 12,
    "included_visits" INTEGER NOT NULL DEFAULT 4,
    "eligible_services" TEXT[] DEFAULT ARRAY[]::TEXT[],
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "amc_service_plans_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_amc_subscriptions" (
    "id" UUID NOT NULL,
    "customer_id" UUID NOT NULL,
    "customer_name" VARCHAR(150) NOT NULL,
    "plan_id" UUID NOT NULL,
    "plan_name" VARCHAR(150) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
    "total_visits" INTEGER NOT NULL,
    "used_visits" INTEGER NOT NULL DEFAULT 0,
    "remaining_visits" INTEGER NOT NULL,
    "start_date" TIMESTAMPTZ NOT NULL,
    "expiry_date" TIMESTAMPTZ NOT NULL,
    "cancelled_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_amc_subscriptions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "demand_supply_insights" (
    "id" UUID NOT NULL,
    "city" VARCHAR(100) NOT NULL,
    "pincode" VARCHAR(20),
    "service_category" VARCHAR(100) NOT NULL,
    "demand_count" INTEGER NOT NULL DEFAULT 0,
    "available_workers" INTEGER NOT NULL DEFAULT 0,
    "demand_supply_ratio" DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    "capacity_gap" INTEGER NOT NULL DEFAULT 0,
    "peak_period_label" VARCHAR(100),
    "unmet_demand_count" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "demand_supply_insights_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_trust_profiles" (
    "id" UUID NOT NULL,
    "entity_type" VARCHAR(50) NOT NULL,
    "entity_id" VARCHAR(100) NOT NULL,
    "entity_name" VARCHAR(200) NOT NULL,
    "overall_trust_score" INTEGER NOT NULL DEFAULT 85,
    "verification_status" VARCHAR(30) NOT NULL DEFAULT 'VERIFIED',
    "last_verified_at" TIMESTAMPTZ,
    "next_review_date" TIMESTAMPTZ,
    "risk_flags_count" INTEGER NOT NULL DEFAULT 0,
    "reviewed_by" VARCHAR(100),
    "verification_notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "platform_trust_profiles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "release_records" (
    "id" UUID NOT NULL,
    "app_component" VARCHAR(100) NOT NULL,
    "version" VARCHAR(50) NOT NULL,
    "environment" VARCHAR(30) NOT NULL DEFAULT 'STAGING',
    "status" VARCHAR(30) NOT NULL DEFAULT 'DRAFT',
    "owner" VARCHAR(100) NOT NULL,
    "change_reference" VARCHAR(100),
    "rollback_reference" VARCHAR(100),
    "release_notes" TEXT NOT NULL,
    "checklist_json" TEXT,
    "approved_by" VARCHAR(100),
    "deployed_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "release_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "invoice_tax_documents" (
    "id" UUID NOT NULL,
    "invoice_number" VARCHAR(100) NOT NULL,
    "booking_id" VARCHAR(100) NOT NULL,
    "payment_id" VARCHAR(100),
    "customer_id" VARCHAR(100) NOT NULL,
    "customer_name" VARCHAR(200) NOT NULL,
    "customer_gstin" VARCHAR(50),
    "hsn_sac_code" VARCHAR(50) NOT NULL DEFAULT '998719',
    "taxable_amount_paise" INTEGER NOT NULL,
    "cgst_amount_paise" INTEGER NOT NULL DEFAULT 0,
    "sgst_amount_paise" INTEGER NOT NULL DEFAULT 0,
    "igst_amount_paise" INTEGER NOT NULL DEFAULT 0,
    "total_amount_paise" INTEGER NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'GENERATED',
    "document_url" VARCHAR(500),
    "version" INTEGER NOT NULL DEFAULT 1,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "invoice_tax_documents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "fraud_abuse_cases" (
    "id" UUID NOT NULL,
    "case_id" VARCHAR(100) NOT NULL,
    "source_event" VARCHAR(100) NOT NULL,
    "entity_type" VARCHAR(50) NOT NULL,
    "entity_id" VARCHAR(100) NOT NULL,
    "entity_name" VARCHAR(200) NOT NULL,
    "risk_severity" VARCHAR(30) NOT NULL DEFAULT 'HIGH',
    "evidence_summary" TEXT NOT NULL,
    "detection_reason" TEXT NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'OPEN',
    "assigned_investigator" VARCHAR(100),
    "internal_notes" TEXT,
    "related_booking_id" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "fraud_abuse_cases_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_feedback_intelligences" (
    "id" UUID NOT NULL,
    "feedback_id" VARCHAR(100) NOT NULL,
    "booking_id" VARCHAR(100) NOT NULL,
    "service_category" VARCHAR(100) NOT NULL,
    "worker_id" VARCHAR(100),
    "worker_name" VARCHAR(200),
    "city" VARCHAR(100) NOT NULL,
    "rating" INTEGER NOT NULL DEFAULT 5,
    "category" VARCHAR(50) NOT NULL DEFAULT 'SERVICE_QUALITY',
    "sentiment" VARCHAR(30) NOT NULL DEFAULT 'NEUTRAL',
    "status" VARCHAR(30) NOT NULL DEFAULT 'NEW',
    "complaint_theme" VARCHAR(100),
    "comment" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "customer_feedback_intelligences_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_rule_definitions" (
    "id" UUID NOT NULL,
    "rule_id" VARCHAR(100) NOT NULL,
    "rule_name" VARCHAR(200) NOT NULL,
    "category" VARCHAR(50) NOT NULL,
    "condition_json" TEXT NOT NULL,
    "value_json" TEXT NOT NULL,
    "priority" INTEGER NOT NULL DEFAULT 1,
    "effective_from" TIMESTAMPTZ,
    "effective_to" TIMESTAMPTZ,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "version" INTEGER NOT NULL DEFAULT 1,
    "approval_status" VARCHAR(30) NOT NULL DEFAULT 'APPROVED',
    "approved_by" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "platform_rule_definitions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_service_availabilities" (
    "id" UUID NOT NULL,
    "component_name" VARCHAR(100) NOT NULL,
    "service_category" VARCHAR(100),
    "city" VARCHAR(100),
    "pincode" VARCHAR(20),
    "status" VARCHAR(30) NOT NULL DEFAULT 'OPERATIONAL',
    "availability_reason" TEXT,
    "maintenance_start" TIMESTAMPTZ,
    "maintenance_end" TIMESTAMPTZ,
    "override_by" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "platform_service_availabilities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_consent_preferences" (
    "id" UUID NOT NULL,
    "customer_id" VARCHAR(100) NOT NULL,
    "channel_sms" BOOLEAN NOT NULL DEFAULT true,
    "channel_whatsapp" BOOLEAN NOT NULL DEFAULT true,
    "channel_email" BOOLEAN NOT NULL DEFAULT true,
    "channel_push" BOOLEAN NOT NULL DEFAULT true,
    "marketing_opt_in" BOOLEAN NOT NULL DEFAULT false,
    "transactional_consent" BOOLEAN NOT NULL DEFAULT true,
    "suppression_status" VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_consent_preferences_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "data_subject_privacy_requests" (
    "id" UUID NOT NULL,
    "request_id" VARCHAR(100) NOT NULL,
    "customer_id" VARCHAR(100) NOT NULL,
    "customer_name" VARCHAR(200) NOT NULL,
    "request_type" VARCHAR(50) NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'RECEIVED',
    "legal_hold" BOOLEAN NOT NULL DEFAULT false,
    "deadline_date" TIMESTAMPTZ,
    "audit_notes" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "data_subject_privacy_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "search_query_logs" (
    "id" UUID NOT NULL,
    "query_text" VARCHAR(255) NOT NULL,
    "results_count" INTEGER NOT NULL DEFAULT 0,
    "hit_count" INTEGER NOT NULL DEFAULT 1,
    "zero_result_flag" BOOLEAN NOT NULL DEFAULT false,
    "city" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "search_query_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "search_synonym_configs" (
    "id" UUID NOT NULL,
    "primary_term" VARCHAR(100) NOT NULL,
    "synonyms_list" TEXT NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "search_synonym_configs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "slot_calendar_capacities" (
    "id" UUID NOT NULL,
    "slot_name" VARCHAR(100) NOT NULL,
    "service_category" VARCHAR(100) NOT NULL,
    "city" VARCHAR(100) NOT NULL,
    "start_time" VARCHAR(10) NOT NULL,
    "end_time" VARCHAR(10) NOT NULL,
    "max_capacity" INTEGER NOT NULL DEFAULT 10,
    "booked_count" INTEGER NOT NULL DEFAULT 0,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "slot_calendar_capacities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "blackout_dates" (
    "id" UUID NOT NULL,
    "blackout_date" TIMESTAMPTZ NOT NULL,
    "city" VARCHAR(100),
    "reason" VARCHAR(255) NOT NULL,
    "is_full_day" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "blackout_dates_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "service_bundle_packages" (
    "id" UUID NOT NULL,
    "package_code" VARCHAR(100) NOT NULL,
    "package_name" VARCHAR(200) NOT NULL,
    "description" TEXT NOT NULL,
    "price_paise" INTEGER NOT NULL,
    "original_total_paise" INTEGER NOT NULL,
    "duration_minutes" INTEGER NOT NULL DEFAULT 120,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "service_bundle_packages_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "gift_card_vouchers" (
    "id" UUID NOT NULL,
    "card_code" VARCHAR(100) NOT NULL,
    "initial_balance_paise" INTEGER NOT NULL,
    "current_balance_paise" INTEGER NOT NULL,
    "expiry_date" TIMESTAMPTZ NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
    "buyer_customer_id" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "gift_card_vouchers_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "service_waitlist_records" (
    "id" UUID NOT NULL,
    "customer_id" VARCHAR(100) NOT NULL,
    "customer_name" VARCHAR(200) NOT NULL,
    "service_category" VARCHAR(100) NOT NULL,
    "preferred_date" TIMESTAMPTZ NOT NULL,
    "preferred_slot" VARCHAR(50) NOT NULL,
    "city" VARCHAR(100) NOT NULL,
    "pincode" VARCHAR(20) NOT NULL,
    "priority" INTEGER NOT NULL DEFAULT 1,
    "status" VARCHAR(30) NOT NULL DEFAULT 'WAITING',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "service_waitlist_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "intelligent_dispatch_recommendations" (
    "id" UUID NOT NULL,
    "booking_id" VARCHAR(100) NOT NULL,
    "recommended_worker_id" VARCHAR(100) NOT NULL,
    "worker_name" VARCHAR(200) NOT NULL,
    "match_score" DOUBLE PRECISION NOT NULL,
    "travel_distance_km" DOUBLE PRECISION NOT NULL,
    "estimated_eta_mins" INTEGER NOT NULL,
    "workload_score" DOUBLE PRECISION NOT NULL,
    "reason_explanation" TEXT NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "intelligent_dispatch_recommendations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "customer_sos_incidents" (
    "id" UUID NOT NULL,
    "incident_id" VARCHAR(100) NOT NULL,
    "booking_id" VARCHAR(100),
    "customer_id" VARCHAR(100) NOT NULL,
    "customer_name" VARCHAR(200) NOT NULL,
    "worker_id" VARCHAR(100),
    "escalation_level" VARCHAR(30) NOT NULL DEFAULT 'HIGH',
    "latitude" DOUBLE PRECISION,
    "longitude" DOUBLE PRECISION,
    "status" VARCHAR(30) NOT NULL DEFAULT 'ACTIVE',
    "assigned_responder" VARCHAR(100),
    "timeline_notes" TEXT,
    "resolved_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "customer_sos_incidents_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "omnichannel_message_records" (
    "id" UUID NOT NULL,
    "message_id" VARCHAR(100) NOT NULL,
    "recipient" VARCHAR(200) NOT NULL,
    "channel" VARCHAR(30) NOT NULL,
    "provider" VARCHAR(50) NOT NULL,
    "template_name" VARCHAR(100),
    "status" VARCHAR(30) NOT NULL DEFAULT 'SENT',
    "consent_verified" BOOLEAN NOT NULL DEFAULT true,
    "fallback_channel" VARCHAR(30),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "omnichannel_message_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "settlement_cycle_records" (
    "id" UUID NOT NULL,
    "cycle_number" VARCHAR(100) NOT NULL,
    "period_start" TIMESTAMPTZ NOT NULL,
    "period_end" TIMESTAMPTZ NOT NULL,
    "total_payout_paise" INTEGER NOT NULL,
    "total_worker_count" INTEGER NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PENDING_APPROVAL',
    "approved_by" VARCHAR(100),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "settlement_cycle_records_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "enterprise_organizations" (
    "id" UUID NOT NULL,
    "org_name" VARCHAR(200) NOT NULL,
    "registration_number" VARCHAR(100) NOT NULL,
    "account_tier" VARCHAR(50) NOT NULL DEFAULT 'ENTERPRISE',
    "billing_cycle" VARCHAR(50) NOT NULL DEFAULT 'MONTHLY_INVOICE',
    "spending_limit_paise" INTEGER NOT NULL,
    "active_employees_count" INTEGER NOT NULL DEFAULT 0,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "enterprise_organizations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "enterprise_branches" (
    "id" UUID NOT NULL,
    "org_id" UUID NOT NULL,
    "branch_name" VARCHAR(150) NOT NULL,
    "city" VARCHAR(100) NOT NULL,
    "contact_person" VARCHAR(150) NOT NULL,
    "contact_email" VARCHAR(255) NOT NULL,
    "monthly_budget" INTEGER NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "enterprise_branches_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "platform_operational_signals" (
    "id" UUID NOT NULL,
    "signal_category" VARCHAR(100) NOT NULL,
    "severity" VARCHAR(30) NOT NULL DEFAULT 'HIGH',
    "description" TEXT NOT NULL,
    "impacted_city" VARCHAR(100),
    "detected_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "platform_operational_signals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "decision_recommendations" (
    "id" UUID NOT NULL,
    "recommendation_type" VARCHAR(100) NOT NULL,
    "target_context" VARCHAR(200) NOT NULL,
    "suggested_action" TEXT NOT NULL,
    "explanation_text" TEXT NOT NULL,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PROPOSED',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "decision_recommendations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_asset_equipments" (
    "id" UUID NOT NULL,
    "asset_tag" VARCHAR(100) NOT NULL,
    "equipment_name" VARCHAR(200) NOT NULL,
    "serial_number" VARCHAR(100) NOT NULL,
    "condition" VARCHAR(30) NOT NULL DEFAULT 'GOOD',
    "assigned_worker" VARCHAR(100),
    "status" VARCHAR(30) NOT NULL DEFAULT 'IN_USE',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_asset_equipments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "feature_flags" (
    "id" UUID NOT NULL,
    "key" VARCHAR(100) NOT NULL,
    "enabled" BOOLEAN NOT NULL DEFAULT true,
    "label" VARCHAR(200) NOT NULL,
    "description" TEXT,
    "category" VARCHAR(50) NOT NULL DEFAULT 'FEATURE',
    "metadata" JSONB,
    "updated_at" TIMESTAMPTZ NOT NULL,
    "updated_by" UUID,

    CONSTRAINT "feature_flags_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "admin_view_as_sessions" (
    "id" UUID NOT NULL,
    "admin_user_id" UUID NOT NULL,
    "target_role" VARCHAR(30) NOT NULL,
    "target_id" UUID,
    "started_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "ended_at" TIMESTAMPTZ,
    "ip_address" VARCHAR(45),

    CONSTRAINT "admin_view_as_sessions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "device_fcm_tokens" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "user_type" VARCHAR(20) NOT NULL,
    "token" TEXT NOT NULL,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "device_fcm_tokens_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "webhook_event_logs" (
    "id" UUID NOT NULL,
    "gateway" VARCHAR(50) NOT NULL,
    "event_id" VARCHAR(100) NOT NULL,
    "event_type" VARCHAR(100) NOT NULL,
    "payload" JSONB,
    "status" VARCHAR(30) NOT NULL DEFAULT 'PROCESSED',
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "webhook_event_logs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_payouts" (
    "id" TEXT NOT NULL,
    "worker_id" TEXT NOT NULL,
    "amount_paise" BIGINT NOT NULL,
    "payout_method_id" TEXT,
    "status" TEXT NOT NULL DEFAULT 'REQUESTED',
    "provider_reference" TEXT,
    "failure_reason" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "worker_payouts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_extra_work_quotes" (
    "id" VARCHAR(100) NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_user_id" VARCHAR(255) NOT NULL,
    "title" VARCHAR(255) NOT NULL,
    "description" TEXT NOT NULL,
    "parts_cost_paise" BIGINT NOT NULL,
    "labor_cost_paise" BIGINT NOT NULL,
    "total_amount_paise" BIGINT NOT NULL,
    "status" VARCHAR(50) NOT NULL DEFAULT 'PENDING_CUSTOMER_APPROVAL',
    "customer_approved_at" TIMESTAMPTZ,
    "executed_at" TIMESTAMPTZ,
    "ledger_transaction_id" VARCHAR(255),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_extra_work_quotes_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "worker_material_requests" (
    "id" VARCHAR(100) NOT NULL,
    "booking_id" VARCHAR(255) NOT NULL,
    "worker_user_id" VARCHAR(255) NOT NULL,
    "item_name" VARCHAR(255) NOT NULL,
    "quantity" INTEGER NOT NULL DEFAULT 1,
    "unit" VARCHAR(50) NOT NULL DEFAULT 'units',
    "estimated_cost_paise" BIGINT NOT NULL,
    "justification" TEXT NOT NULL,
    "catalog_item_id" VARCHAR(100),
    "status" VARCHAR(50) NOT NULL DEFAULT 'REQUESTED',
    "receipt_url" VARCHAR(2000),
    "actual_cost_paise" BIGINT,
    "linked_expense_id" VARCHAR(255),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "worker_material_requests_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "referrals_referred_profile_id_key" ON "referrals"("referred_profile_id");

-- CreateIndex
CREATE INDEX "referrals_referrer_profile_id_idx" ON "referrals"("referrer_profile_id");

-- CreateIndex
CREATE INDEX "referrals_status_idx" ON "referrals"("status");

-- CreateIndex
CREATE UNIQUE INDEX "referrals_referrer_profile_id_referred_profile_id_key" ON "referrals"("referrer_profile_id", "referred_profile_id");

-- CreateIndex
CREATE INDEX "worker_job_expenses_booking_id_idx" ON "worker_job_expenses"("booking_id");

-- CreateIndex
CREATE INDEX "worker_job_expenses_worker_id_idx" ON "worker_job_expenses"("worker_id");

-- CreateIndex
CREATE INDEX "worker_job_checklist_items_booking_id_idx" ON "worker_job_checklist_items"("booking_id");

-- CreateIndex
CREATE INDEX "worker_job_checklist_items_worker_id_idx" ON "worker_job_checklist_items"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_job_checklist_items_booking_id_item_key_key" ON "worker_job_checklist_items"("booking_id", "item_key");

-- CreateIndex
CREATE INDEX "worker_job_proofs_booking_id_idx" ON "worker_job_proofs"("booking_id");

-- CreateIndex
CREATE INDEX "worker_job_proofs_worker_id_idx" ON "worker_job_proofs"("worker_id");

-- CreateIndex
CREATE INDEX "worker_kyc_documents_worker_id_idx" ON "worker_kyc_documents"("worker_id");

-- CreateIndex
CREATE INDEX "worker_kyc_documents_status_idx" ON "worker_kyc_documents"("status");

-- CreateIndex
CREATE INDEX "worker_service_area_records_worker_id_idx" ON "worker_service_area_records"("worker_id");

-- CreateIndex
CREATE INDEX "worker_service_area_records_pincode_idx" ON "worker_service_area_records"("pincode");

-- CreateIndex
CREATE UNIQUE INDEX "worker_service_area_records_worker_id_pincode_key" ON "worker_service_area_records"("worker_id", "pincode");

-- CreateIndex
CREATE UNIQUE INDEX "worker_ratings_booking_id_key" ON "worker_ratings"("booking_id");

-- CreateIndex
CREATE INDEX "worker_ratings_worker_id_idx" ON "worker_ratings"("worker_id");

-- CreateIndex
CREATE INDEX "worker_ratings_customer_id_idx" ON "worker_ratings"("customer_id");

-- CreateIndex
CREATE INDEX "worker_support_tickets_worker_id_idx" ON "worker_support_tickets"("worker_id");

-- CreateIndex
CREATE INDEX "worker_support_tickets_status_idx" ON "worker_support_tickets"("status");

-- CreateIndex
CREATE INDEX "worker_support_messages_ticket_id_idx" ON "worker_support_messages"("ticket_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_referral_codes_worker_id_key" ON "worker_referral_codes"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_referral_codes_code_key" ON "worker_referral_codes"("code");

-- CreateIndex
CREATE INDEX "worker_referral_codes_code_idx" ON "worker_referral_codes"("code");

-- CreateIndex
CREATE UNIQUE INDEX "worker_referrals_referred_worker_id_key" ON "worker_referrals"("referred_worker_id");

-- CreateIndex
CREATE INDEX "worker_referrals_referrer_worker_id_idx" ON "worker_referrals"("referrer_worker_id");

-- CreateIndex
CREATE INDEX "worker_incentive_campaigns_is_active_idx" ON "worker_incentive_campaigns"("is_active");

-- CreateIndex
CREATE INDEX "worker_incentive_records_worker_id_idx" ON "worker_incentive_records"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_incentive_records_worker_id_campaign_id_key" ON "worker_incentive_records"("worker_id", "campaign_id");

-- CreateIndex
CREATE INDEX "worker_deletion_requests_worker_id_idx" ON "worker_deletion_requests"("worker_id");

-- CreateIndex
CREATE INDEX "worker_certificates_worker_id_idx" ON "worker_certificates"("worker_id");

-- CreateIndex
CREATE INDEX "worker_certificates_status_idx" ON "worker_certificates"("status");

-- CreateIndex
CREATE INDEX "worker_weekly_schedules_worker_id_idx" ON "worker_weekly_schedules"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_weekly_schedules_worker_id_day_of_week_key" ON "worker_weekly_schedules"("worker_id", "day_of_week");

-- CreateIndex
CREATE INDEX "worker_schedule_breaks_schedule_id_idx" ON "worker_schedule_breaks"("schedule_id");

-- CreateIndex
CREATE INDEX "worker_blocked_dates_worker_id_idx" ON "worker_blocked_dates"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "worker_blocked_dates_worker_id_blocked_date_key" ON "worker_blocked_dates"("worker_id", "blocked_date");

-- CreateIndex
CREATE INDEX "worker_custom_availabilities_worker_id_idx" ON "worker_custom_availabilities"("worker_id");

-- CreateIndex
CREATE UNIQUE INDEX "payment_receipts_receipt_number_key" ON "payment_receipts"("receipt_number");

-- CreateIndex
CREATE UNIQUE INDEX "payment_receipts_payment_id_key" ON "payment_receipts"("payment_id");

-- CreateIndex
CREATE INDEX "payment_receipts_booking_id_idx" ON "payment_receipts"("booking_id");

-- CreateIndex
CREATE INDEX "payment_receipts_customer_id_idx" ON "payment_receipts"("customer_id");

-- CreateIndex
CREATE INDEX "customer_payment_methods_customer_id_idx" ON "customer_payment_methods"("customer_id");

-- CreateIndex
CREATE UNIQUE INDEX "payment_reconciliations_payment_id_key" ON "payment_reconciliations"("payment_id");

-- CreateIndex
CREATE INDEX "payment_reconciliations_status_idx" ON "payment_reconciliations"("status");

-- CreateIndex
CREATE UNIQUE INDEX "inventory_parts_sku_key" ON "inventory_parts"("sku");

-- CreateIndex
CREATE INDEX "inventory_parts_category_idx" ON "inventory_parts"("category");

-- CreateIndex
CREATE INDEX "inventory_parts_sku_idx" ON "inventory_parts"("sku");

-- CreateIndex
CREATE INDEX "inventory_ledgers_part_id_idx" ON "inventory_ledgers"("part_id");

-- CreateIndex
CREATE INDEX "inventory_ledgers_booking_id_idx" ON "inventory_ledgers"("booking_id");

-- CreateIndex
CREATE INDEX "job_materials_booking_id_idx" ON "job_materials"("booking_id");

-- CreateIndex
CREATE INDEX "job_materials_worker_id_idx" ON "job_materials"("worker_id");

-- CreateIndex
CREATE INDEX "worker_attendances_worker_id_idx" ON "worker_attendances"("worker_id");

-- CreateIndex
CREATE INDEX "worker_attendances_date_idx" ON "worker_attendances"("date");

-- CreateIndex
CREATE UNIQUE INDEX "worker_attendances_worker_id_date_key" ON "worker_attendances"("worker_id", "date");

-- CreateIndex
CREATE UNIQUE INDEX "service_cities_name_key" ON "service_cities"("name");

-- CreateIndex
CREATE INDEX "api_applications_status_idx" ON "api_applications"("status");

-- CreateIndex
CREATE INDEX "api_applications_owner_email_idx" ON "api_applications"("owner_email");

-- CreateIndex
CREATE UNIQUE INDEX "locale_records_code_key" ON "locale_records"("code");

-- CreateIndex
CREATE INDEX "translation_keys_language_idx" ON "translation_keys"("language");

-- CreateIndex
CREATE INDEX "translation_keys_status_idx" ON "translation_keys"("status");

-- CreateIndex
CREATE UNIQUE INDEX "translation_keys_key_language_key" ON "translation_keys"("key", "language");

-- CreateIndex
CREATE UNIQUE INDEX "contracts_contract_number_key" ON "contracts"("contract_number");

-- CreateIndex
CREATE INDEX "contracts_status_idx" ON "contracts"("status");

-- CreateIndex
CREATE INDEX "contracts_contract_type_idx" ON "contracts"("contract_type");

-- CreateIndex
CREATE INDEX "contracts_linked_entity_type_linked_entity_id_idx" ON "contracts"("linked_entity_type", "linked_entity_id");

-- CreateIndex
CREATE INDEX "contract_versions_contract_id_idx" ON "contract_versions"("contract_id");

-- CreateIndex
CREATE UNIQUE INDEX "contract_versions_contract_id_version_key" ON "contract_versions"("contract_id", "version");

-- CreateIndex
CREATE INDEX "customer_referral_records_inviter_id_idx" ON "customer_referral_records"("inviter_id");

-- CreateIndex
CREATE INDEX "customer_referral_records_referral_code_idx" ON "customer_referral_records"("referral_code");

-- CreateIndex
CREATE INDEX "customer_referral_records_status_idx" ON "customer_referral_records"("status");

-- CreateIndex
CREATE INDEX "customer_amc_subscriptions_customer_id_idx" ON "customer_amc_subscriptions"("customer_id");

-- CreateIndex
CREATE INDEX "customer_amc_subscriptions_status_idx" ON "customer_amc_subscriptions"("status");

-- CreateIndex
CREATE INDEX "demand_supply_insights_city_idx" ON "demand_supply_insights"("city");

-- CreateIndex
CREATE INDEX "demand_supply_insights_service_category_idx" ON "demand_supply_insights"("service_category");

-- CreateIndex
CREATE INDEX "platform_trust_profiles_verification_status_idx" ON "platform_trust_profiles"("verification_status");

-- CreateIndex
CREATE UNIQUE INDEX "platform_trust_profiles_entity_type_entity_id_key" ON "platform_trust_profiles"("entity_type", "entity_id");

-- CreateIndex
CREATE INDEX "release_records_environment_idx" ON "release_records"("environment");

-- CreateIndex
CREATE INDEX "release_records_status_idx" ON "release_records"("status");

-- CreateIndex
CREATE UNIQUE INDEX "invoice_tax_documents_invoice_number_key" ON "invoice_tax_documents"("invoice_number");

-- CreateIndex
CREATE INDEX "invoice_tax_documents_booking_id_idx" ON "invoice_tax_documents"("booking_id");

-- CreateIndex
CREATE INDEX "invoice_tax_documents_customer_id_idx" ON "invoice_tax_documents"("customer_id");

-- CreateIndex
CREATE INDEX "invoice_tax_documents_status_idx" ON "invoice_tax_documents"("status");

-- CreateIndex
CREATE UNIQUE INDEX "fraud_abuse_cases_case_id_key" ON "fraud_abuse_cases"("case_id");

-- CreateIndex
CREATE INDEX "fraud_abuse_cases_status_idx" ON "fraud_abuse_cases"("status");

-- CreateIndex
CREATE INDEX "fraud_abuse_cases_entity_id_idx" ON "fraud_abuse_cases"("entity_id");

-- CreateIndex
CREATE UNIQUE INDEX "customer_feedback_intelligences_feedback_id_key" ON "customer_feedback_intelligences"("feedback_id");

-- CreateIndex
CREATE INDEX "customer_feedback_intelligences_service_category_idx" ON "customer_feedback_intelligences"("service_category");

-- CreateIndex
CREATE INDEX "customer_feedback_intelligences_city_idx" ON "customer_feedback_intelligences"("city");

-- CreateIndex
CREATE INDEX "customer_feedback_intelligences_status_idx" ON "customer_feedback_intelligences"("status");

-- CreateIndex
CREATE UNIQUE INDEX "platform_rule_definitions_rule_id_key" ON "platform_rule_definitions"("rule_id");

-- CreateIndex
CREATE INDEX "platform_rule_definitions_category_idx" ON "platform_rule_definitions"("category");

-- CreateIndex
CREATE INDEX "platform_rule_definitions_is_active_idx" ON "platform_rule_definitions"("is_active");

-- CreateIndex
CREATE INDEX "platform_service_availabilities_status_idx" ON "platform_service_availabilities"("status");

-- CreateIndex
CREATE INDEX "platform_service_availabilities_city_idx" ON "platform_service_availabilities"("city");

-- CreateIndex
CREATE UNIQUE INDEX "customer_consent_preferences_customer_id_key" ON "customer_consent_preferences"("customer_id");

-- CreateIndex
CREATE UNIQUE INDEX "data_subject_privacy_requests_request_id_key" ON "data_subject_privacy_requests"("request_id");

-- CreateIndex
CREATE INDEX "data_subject_privacy_requests_status_idx" ON "data_subject_privacy_requests"("status");

-- CreateIndex
CREATE INDEX "search_query_logs_query_text_idx" ON "search_query_logs"("query_text");

-- CreateIndex
CREATE INDEX "slot_calendar_capacities_city_service_category_idx" ON "slot_calendar_capacities"("city", "service_category");

-- CreateIndex
CREATE UNIQUE INDEX "service_bundle_packages_package_code_key" ON "service_bundle_packages"("package_code");

-- CreateIndex
CREATE UNIQUE INDEX "gift_card_vouchers_card_code_key" ON "gift_card_vouchers"("card_code");

-- CreateIndex
CREATE INDEX "service_waitlist_records_city_pincode_idx" ON "service_waitlist_records"("city", "pincode");

-- CreateIndex
CREATE INDEX "service_waitlist_records_status_idx" ON "service_waitlist_records"("status");

-- CreateIndex
CREATE INDEX "intelligent_dispatch_recommendations_booking_id_idx" ON "intelligent_dispatch_recommendations"("booking_id");

-- CreateIndex
CREATE INDEX "intelligent_dispatch_recommendations_status_idx" ON "intelligent_dispatch_recommendations"("status");

-- CreateIndex
CREATE UNIQUE INDEX "customer_sos_incidents_incident_id_key" ON "customer_sos_incidents"("incident_id");

-- CreateIndex
CREATE INDEX "customer_sos_incidents_status_idx" ON "customer_sos_incidents"("status");

-- CreateIndex
CREATE INDEX "customer_sos_incidents_escalation_level_idx" ON "customer_sos_incidents"("escalation_level");

-- CreateIndex
CREATE UNIQUE INDEX "omnichannel_message_records_message_id_key" ON "omnichannel_message_records"("message_id");

-- CreateIndex
CREATE INDEX "omnichannel_message_records_channel_idx" ON "omnichannel_message_records"("channel");

-- CreateIndex
CREATE INDEX "omnichannel_message_records_status_idx" ON "omnichannel_message_records"("status");

-- CreateIndex
CREATE UNIQUE INDEX "settlement_cycle_records_cycle_number_key" ON "settlement_cycle_records"("cycle_number");

-- CreateIndex
CREATE UNIQUE INDEX "enterprise_organizations_registration_number_key" ON "enterprise_organizations"("registration_number");

-- CreateIndex
CREATE INDEX "platform_operational_signals_signal_category_idx" ON "platform_operational_signals"("signal_category");

-- CreateIndex
CREATE UNIQUE INDEX "worker_asset_equipments_asset_tag_key" ON "worker_asset_equipments"("asset_tag");

-- CreateIndex
CREATE UNIQUE INDEX "feature_flags_key_key" ON "feature_flags"("key");

-- CreateIndex
CREATE UNIQUE INDEX "device_fcm_tokens_user_id_key" ON "device_fcm_tokens"("user_id");

-- CreateIndex
CREATE UNIQUE INDEX "webhook_event_logs_gateway_event_id_key" ON "webhook_event_logs"("gateway", "event_id");

-- CreateIndex
CREATE INDEX "worker_payouts_worker_id_idx" ON "worker_payouts"("worker_id");

-- CreateIndex
CREATE INDEX "worker_payouts_status_idx" ON "worker_payouts"("status");

-- CreateIndex
CREATE INDEX "worker_extra_work_quotes_booking_id_idx" ON "worker_extra_work_quotes"("booking_id");

-- CreateIndex
CREATE INDEX "worker_extra_work_quotes_worker_user_id_idx" ON "worker_extra_work_quotes"("worker_user_id");

-- CreateIndex
CREATE INDEX "worker_extra_work_quotes_status_idx" ON "worker_extra_work_quotes"("status");

-- CreateIndex
CREATE INDEX "worker_material_requests_booking_id_idx" ON "worker_material_requests"("booking_id");

-- CreateIndex
CREATE INDEX "worker_material_requests_worker_user_id_idx" ON "worker_material_requests"("worker_user_id");

-- CreateIndex
CREATE INDEX "worker_material_requests_status_idx" ON "worker_material_requests"("status");

-- CreateIndex
CREATE UNIQUE INDEX "customer_profiles_referral_code_key" ON "customer_profiles"("referral_code");

-- CreateIndex
CREATE UNIQUE INDEX "financial_ledger_entries_idempotency_key_key" ON "financial_ledger_entries"("idempotency_key");

-- CreateIndex
CREATE INDEX "gateway_settlement_uploads_status_idx" ON "gateway_settlement_uploads"("status");

-- CreateIndex
CREATE UNIQUE INDEX "payment_refunds_idempotency_key_key" ON "payment_refunds"("idempotency_key");

-- CreateIndex
CREATE INDEX "service_areas_city_id_idx" ON "service_areas"("city_id");

-- CreateIndex
CREATE UNIQUE INDEX "services_idempotency_key_key" ON "services"("idempotency_key");

-- AddForeignKey
ALTER TABLE "service_areas" ADD CONSTRAINT "service_areas_city_id_fkey" FOREIGN KEY ("city_id") REFERENCES "service_cities"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "referrals" ADD CONSTRAINT "referrals_referrer_profile_id_fkey" FOREIGN KEY ("referrer_profile_id") REFERENCES "customer_profiles"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "referrals" ADD CONSTRAINT "referrals_referred_profile_id_fkey" FOREIGN KEY ("referred_profile_id") REFERENCES "customer_profiles"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_job_expenses" ADD CONSTRAINT "worker_job_expenses_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_job_checklist_items" ADD CONSTRAINT "worker_job_checklist_items_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_job_proofs" ADD CONSTRAINT "worker_job_proofs_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_kyc_documents" ADD CONSTRAINT "worker_kyc_documents_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_service_area_records" ADD CONSTRAINT "worker_service_area_records_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_ratings" ADD CONSTRAINT "worker_ratings_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_ratings" ADD CONSTRAINT "worker_ratings_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_support_tickets" ADD CONSTRAINT "worker_support_tickets_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_support_messages" ADD CONSTRAINT "worker_support_messages_ticket_id_fkey" FOREIGN KEY ("ticket_id") REFERENCES "worker_support_tickets"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_support_messages" ADD CONSTRAINT "worker_support_messages_sender_id_fkey" FOREIGN KEY ("sender_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_referrals" ADD CONSTRAINT "worker_referrals_referrer_worker_id_fkey" FOREIGN KEY ("referrer_worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_referrals" ADD CONSTRAINT "worker_referrals_referred_worker_id_fkey" FOREIGN KEY ("referred_worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_incentive_records" ADD CONSTRAINT "worker_incentive_records_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_incentive_records" ADD CONSTRAINT "worker_incentive_records_campaign_id_fkey" FOREIGN KEY ("campaign_id") REFERENCES "worker_incentive_campaigns"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_deletion_requests" ADD CONSTRAINT "worker_deletion_requests_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_certificates" ADD CONSTRAINT "worker_certificates_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_weekly_schedules" ADD CONSTRAINT "worker_weekly_schedules_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_schedule_breaks" ADD CONSTRAINT "worker_schedule_breaks_schedule_id_fkey" FOREIGN KEY ("schedule_id") REFERENCES "worker_weekly_schedules"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_blocked_dates" ADD CONSTRAINT "worker_blocked_dates_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_custom_availabilities" ADD CONSTRAINT "worker_custom_availabilities_worker_id_fkey" FOREIGN KEY ("worker_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "payment_receipts" ADD CONSTRAINT "payment_receipts_payment_id_fkey" FOREIGN KEY ("payment_id") REFERENCES "payments"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "customer_payment_methods" ADD CONSTRAINT "customer_payment_methods_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "customer_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "payment_reconciliations" ADD CONSTRAINT "payment_reconciliations_payment_id_fkey" FOREIGN KEY ("payment_id") REFERENCES "payments"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "inventory_ledgers" ADD CONSTRAINT "inventory_ledgers_part_id_fkey" FOREIGN KEY ("part_id") REFERENCES "inventory_parts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "job_materials" ADD CONSTRAINT "job_materials_part_id_fkey" FOREIGN KEY ("part_id") REFERENCES "inventory_parts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "worker_attendances" ADD CONSTRAINT "worker_attendances_shift_id_fkey" FOREIGN KEY ("shift_id") REFERENCES "shift_definitions"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "contract_versions" ADD CONSTRAINT "contract_versions_contract_id_fkey" FOREIGN KEY ("contract_id") REFERENCES "contracts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "customer_amc_subscriptions" ADD CONSTRAINT "customer_amc_subscriptions_plan_id_fkey" FOREIGN KEY ("plan_id") REFERENCES "amc_service_plans"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "enterprise_branches" ADD CONSTRAINT "enterprise_branches_org_id_fkey" FOREIGN KEY ("org_id") REFERENCES "enterprise_organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "coupon_redemptions" ADD CONSTRAINT "coupon_redemptions_coupon_fkey" FOREIGN KEY ("coupon_id") REFERENCES "coupons"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "admin_setting_histories" ADD CONSTRAINT "admin_setting_histories_setting_id_fkey" FOREIGN KEY ("setting_id") REFERENCES "admin_settings"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "app_config_histories" ADD CONSTRAINT "app_config_histories_app_config_id_fkey" FOREIGN KEY ("app_config_id") REFERENCES "app_configs"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- RenameIndex
ALTER INDEX "financial_ledger_entries_transaction_group_idx" RENAME TO "financial_ledger_entries_transaction_group_id_idx";

-- RenameIndex
ALTER INDEX "invoice_credit_notes_number_unique" RENAME TO "invoice_credit_notes_credit_note_number_key";

-- RenameIndex
ALTER INDEX "money_hub_settings_key_unique" RENAME TO "money_hub_settings_setting_key_key";

-- RenameIndex
ALTER INDEX "money_idempotency_keys_key_unique" RENAME TO "money_idempotency_keys_idempotency_key_key";

-- RenameIndex
ALTER INDEX "number_sequences_name_year_unique" RENAME TO "number_sequences_sequence_name_year_key";

-- RenameIndex
ALTER INDEX "worker_adjustments_idempotency_key_unique" RENAME TO "worker_adjustments_idempotency_key_key";

