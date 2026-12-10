-- B14 Advanced Admin Features (additive, idempotent, ASCII only)
-- WorkerTierRule
CREATE TABLE IF NOT EXISTS "worker_tier_rules" (
  "id" TEXT NOT NULL,
  "tier" TEXT NOT NULL,
  "min_score" DECIMAL(4,2) NOT NULL DEFAULT 0,
  "max_score" DECIMAL(4,2),
  "min_jobs" INT NOT NULL DEFAULT 0,
  "auto_promote" BOOLEAN NOT NULL DEFAULT true,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "worker_tier_rules_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "worker_tier_rules_tier_key" ON "worker_tier_rules"("tier");
INSERT INTO "worker_tier_rules" ("id","tier","min_score","min_jobs") VALUES
  ('tr_bronze','BRONZE',0,0),
  ('tr_silver','SILVER',4.0,20),
  ('tr_gold','GOLD',4.5,50),
  ('tr_platinum','PLATINUM',4.8,100)
ON CONFLICT ("tier") DO NOTHING;

-- SlaPolicy
CREATE TABLE IF NOT EXISTS "sla_policies" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "category" TEXT NOT NULL DEFAULT 'SUPPORT',
  "first_response_hours" INT NOT NULL DEFAULT 4,
  "resolution_hours" INT NOT NULL DEFAULT 24,
  "escalation_hours" INT NOT NULL DEFAULT 48,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "sla_policies_pkey" PRIMARY KEY ("id")
);
INSERT INTO "sla_policies" ("id","name","category","first_response_hours","resolution_hours","escalation_hours") VALUES
  ('sla_default','Default Support SLA','SUPPORT',4,24,48),
  ('sla_urgent','Urgent Escalation SLA','ESCALATION',1,8,12)
ON CONFLICT DO NOTHING;

-- CsatResponse
CREATE TABLE IF NOT EXISTS "csat_responses" (
  "id" TEXT NOT NULL,
  "ticket_id" TEXT NOT NULL,
  "rating" INT NOT NULL,
  "comment" TEXT,
  "submitted_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "csat_responses_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "csat_responses_ticket_id_key" ON "csat_responses"("ticket_id");

-- NotificationPreference (per admin user)
CREATE TABLE IF NOT EXISTS "notification_preferences" (
  "id" TEXT NOT NULL,
  "admin_user_id" TEXT NOT NULL,
  "sla_breach" BOOLEAN NOT NULL DEFAULT true,
  "payment_failed" BOOLEAN NOT NULL DEFAULT true,
  "low_rating" BOOLEAN NOT NULL DEFAULT true,
  "cash_over_limit" BOOLEAN NOT NULL DEFAULT true,
  "kyc_pending" BOOLEAN NOT NULL DEFAULT true,
  "refund_pending" BOOLEAN NOT NULL DEFAULT true,
  "daily_digest" BOOLEAN NOT NULL DEFAULT false,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "notification_preferences_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "notification_preferences_admin_user_id_key" ON "notification_preferences"("admin_user_id");

-- DispatchAutoAssignRule
CREATE TABLE IF NOT EXISTS "dispatch_auto_assign_rules" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "radius_km" INT NOT NULL DEFAULT 10,
  "min_rating" DECIMAL(3,2) NOT NULL DEFAULT 0,
  "max_concurrent_jobs" INT NOT NULL DEFAULT 2,
  "skill_match_required" BOOLEAN NOT NULL DEFAULT true,
  "priority_customers_first" BOOLEAN NOT NULL DEFAULT false,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "dispatch_auto_assign_rules_pkey" PRIMARY KEY ("id")
);
INSERT INTO "dispatch_auto_assign_rules" ("id","name","radius_km","min_rating","max_concurrent_jobs") VALUES
  ('dar_default','Default Auto-Assign Rule',10,3.5,2)
ON CONFLICT DO NOTHING;

-- TicketAutoAssignRule
CREATE TABLE IF NOT EXISTS "ticket_auto_assign_rules" (
  "id" TEXT NOT NULL,
  "category" TEXT NOT NULL,
  "assigned_to_role" TEXT NOT NULL DEFAULT 'SUPPORT',
  "assigned_to_user_id" TEXT,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "ticket_auto_assign_rules_pkey" PRIMARY KEY ("id")
);

-- AdminChangelog
CREATE TABLE IF NOT EXISTS "admin_changelogs" (
  "id" TEXT NOT NULL,
  "version" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "body" TEXT NOT NULL,
  "published_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "admin_changelogs_pkey" PRIMARY KEY ("id")
);
INSERT INTO "admin_changelogs" ("id","version","title","body","published_at") VALUES
  ('cl_1','1.0.0','Admin Panel Launch','Initial admin panel with bookings, workers, customers, analytics, governance.',NOW()),
  ('cl_2','1.1.0','Advanced Modules','Wallet, AMC, Referrals, Warranty, Dispatch Intelligence, Tier Rules, Import Tools.',NOW())
ON CONFLICT DO NOTHING;

-- AdminFirstRunChecklist
CREATE TABLE IF NOT EXISTS "admin_first_run_checklist" (
  "id" TEXT NOT NULL,
  "admin_user_id" TEXT NOT NULL,
  "step" TEXT NOT NULL,
  "completed" BOOLEAN NOT NULL DEFAULT false,
  "completed_at" TIMESTAMP(3),
  CONSTRAINT "admin_first_run_checklist_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "admin_first_run_checklist_user_step_key" ON "admin_first_run_checklist"("admin_user_id","step");

-- Wallet ledger append-only idempotency
ALTER TABLE "customer_wallet_adjustments" ADD COLUMN IF NOT EXISTS "idempotency_key" TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS "customer_wallet_adjustments_idempotency_key_key"
  ON "customer_wallet_adjustments"("idempotency_key")
  WHERE "idempotency_key" IS NOT NULL;

-- DispatchManualOverrideLog
CREATE TABLE IF NOT EXISTS "dispatch_manual_override_logs" (
  "id" TEXT NOT NULL,
  "booking_id" TEXT NOT NULL,
  "worker_id" TEXT NOT NULL,
  "overridden_by" TEXT NOT NULL,
  "reason" TEXT NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "dispatch_manual_override_logs_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "dispatch_manual_override_logs_booking_id_idx" ON "dispatch_manual_override_logs"("booking_id");
