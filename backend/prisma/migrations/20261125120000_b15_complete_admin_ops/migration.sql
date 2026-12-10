-- B15 Complete Admin Ops (additive, idempotent, ASCII only)

-- 1. Notification Reads
CREATE TABLE IF NOT EXISTS "admin_notification_reads" (
  "id" TEXT NOT NULL,
  "admin_user_id" TEXT NOT NULL,
  "alert_id" TEXT NOT NULL,
  "read_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "admin_notification_reads_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "admin_notification_reads_user_alert_key"
  ON "admin_notification_reads"("admin_user_id", "alert_id");

-- 2. Service Quality Config & Proof Review
CREATE TABLE IF NOT EXISTS "service_quality_configs" (
  "id" TEXT NOT NULL,
  "service_id" TEXT NOT NULL,
  "require_pre_photo" BOOLEAN NOT NULL DEFAULT true,
  "require_post_photo" BOOLEAN NOT NULL DEFAULT true,
  "require_customer_start_otp" BOOLEAN NOT NULL DEFAULT true,
  "require_customer_end_otp" BOOLEAN NOT NULL DEFAULT true,
  "checklist_items" JSONB NOT NULL DEFAULT '[]',
  "updated_by" TEXT,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "service_quality_configs_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "service_quality_configs_service_id_key"
  ON "service_quality_configs"("service_id");

CREATE TABLE IF NOT EXISTS "booking_proof_reviews" (
  "id" TEXT NOT NULL,
  "booking_id" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'PENDING',
  "reviewed_by" TEXT,
  "reviewed_by_name" TEXT,
  "reason" TEXT,
  "pre_photos" JSONB NOT NULL DEFAULT '[]',
  "post_photos" JSONB NOT NULL DEFAULT '[]',
  "checklist_results" JSONB NOT NULL DEFAULT '[]',
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "booking_proof_reviews_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "booking_proof_reviews_booking_id_key"
  ON "booking_proof_reviews"("booking_id");

-- 3. Cancellation & Reschedule Policy Engine
CREATE TABLE IF NOT EXISTS "cancellation_policies" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "service_id" TEXT,
  "min_hours_before_slot" INT NOT NULL DEFAULT 0,
  "max_hours_before_slot" INT,
  "customer_fee_pct" DECIMAL(5,2) NOT NULL DEFAULT 0,
  "worker_comp_pct" DECIMAL(5,2) NOT NULL DEFAULT 0,
  "free_window_minutes" INT NOT NULL DEFAULT 30,
  "reason_codes" JSONB NOT NULL DEFAULT '["CUSTOMER_UNAVAILABLE","FOUND_CHEAPER","WORKER_LATE","RESCHEDULE_NEEDED"]',
  "effective_from" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "is_deleted" BOOLEAN NOT NULL DEFAULT false,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "cancellation_policies_pkey" PRIMARY KEY ("id")
);
INSERT INTO "cancellation_policies" ("id","name","min_hours_before_slot","max_hours_before_slot","customer_fee_pct","worker_comp_pct","free_window_minutes") VALUES
  ('cp_free','Free Early Window (>24h)',24,NULL,0,0,30),
  ('cp_late','Late Cancellation (<2h)',0,2,25,15,15)
ON CONFLICT DO NOTHING;

-- 4. Service Area Operations extensions
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "surge_multiplier" DECIMAL(4,2) NOT NULL DEFAULT 1.00;
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "commission_override_pct" DECIMAL(5,2);
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "capacity_per_slot" INT NOT NULL DEFAULT 10;
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "polygon_json" JSONB;

-- 5. Pricing Tools extensions
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "competitor_notes" TEXT;
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "min_margin_pct" DECIMAL(5,2) NOT NULL DEFAULT 15.00;

CREATE TABLE IF NOT EXISTS "pricing_bulk_changes" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "adjustment_pct" DECIMAL(6,2) NOT NULL,
  "service_ids" JSONB NOT NULL DEFAULT '[]',
  "preview_data" JSONB NOT NULL DEFAULT '[]',
  "rollback_token" TEXT NOT NULL,
  "min_margin_pct" DECIMAL(5,2) NOT NULL DEFAULT 15.00,
  "status" TEXT NOT NULL DEFAULT 'PREVIEW',
  "reason" TEXT NOT NULL,
  "created_by" TEXT,
  "executed_at" TIMESTAMP(3),
  "rolled_back_at" TIMESTAMP(3),
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "pricing_bulk_changes_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "pricing_bulk_changes_rollback_token_key"
  ON "pricing_bulk_changes"("rollback_token");

-- 6. Worker Kit Issues (reuses existing inventory_parts table)
CREATE TABLE IF NOT EXISTS "worker_kit_issues" (
  "id" TEXT NOT NULL,
  "part_id" TEXT NOT NULL,
  "worker_id" TEXT NOT NULL,
  "qty" INT NOT NULL,
  "action" TEXT NOT NULL DEFAULT 'ISSUE',
  "booking_id" TEXT,
  "charged_paise" BIGINT NOT NULL DEFAULT 0,
  "notes" TEXT,
  "issued_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "worker_kit_issues_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "worker_kit_issues_worker_id_idx" ON "worker_kit_issues"("worker_id");

-- 7. Vendor / Partner Payments (light)
CREATE TABLE IF NOT EXISTS "vendor_partners" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "category" TEXT NOT NULL DEFAULT 'SUPPLIER',
  "phone" TEXT,
  "email" TEXT,
  "gstin" TEXT,
  "notes" TEXT,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "vendor_partners_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "vendor_bills" (
  "id" TEXT NOT NULL,
  "vendor_id" TEXT NOT NULL,
  "bill_number" TEXT NOT NULL,
  "amount_paise" BIGINT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'PENDING',
  "due_date" TIMESTAMP(3),
  "paid_at" TIMESTAMP(3),
  "notes" TEXT,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "vendor_bills_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "vendor_bills_vendor_id_idx" ON "vendor_bills"("vendor_id");

-- 8. Expense & Marketing Tracker (light)
CREATE TABLE IF NOT EXISTS "marketing_expenses" (
  "id" TEXT NOT NULL,
  "channel" TEXT NOT NULL,
  "campaign_name" TEXT NOT NULL,
  "spend_paise" BIGINT NOT NULL DEFAULT 0,
  "period_start" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "period_end" TIMESTAMP(3),
  "bookings_attributed" INT NOT NULL DEFAULT 0,
  "notes" TEXT,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "marketing_expenses_pkey" PRIMARY KEY ("id")
);

-- 9. B2B / Bulk Accounts (light)
CREATE TABLE IF NOT EXISTS "b2b_accounts" (
  "id" TEXT NOT NULL,
  "company_name" TEXT NOT NULL,
  "account_type" TEXT NOT NULL DEFAULT 'CORPORATE',
  "contact_name" TEXT NOT NULL,
  "contact_phone" TEXT NOT NULL,
  "contact_email" TEXT,
  "recurring_schedule" TEXT,
  "consolidated_invoice" BOOLEAN NOT NULL DEFAULT true,
  "status" TEXT NOT NULL DEFAULT 'ACTIVE',
  "notes" TEXT,
  "is_deleted" BOOLEAN NOT NULL DEFAULT false,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "b2b_accounts_pkey" PRIMARY KEY ("id")
);

-- 10. Audit & Safety Suspicious Activity Alerts
CREATE TABLE IF NOT EXISTS "suspicious_activity_alerts" (
  "id" TEXT NOT NULL,
  "actor_id" TEXT,
  "actor_name" TEXT,
  "alert_type" TEXT NOT NULL,
  "severity" TEXT NOT NULL DEFAULT 'HIGH',
  "details" JSONB NOT NULL DEFAULT '{}',
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "resolved_by" TEXT,
  "resolution_notes" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "resolved_at" TIMESTAMP(3),
  CONSTRAINT "suspicious_activity_alerts_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "suspicious_activity_alerts_status_idx" ON "suspicious_activity_alerts"("status");
