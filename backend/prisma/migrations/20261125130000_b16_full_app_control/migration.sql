-- B16 Full App Control (Customer App, Customer Web, Worker App, Platform)
-- Additive, idempotent, ASCII only. Seeds use ON CONFLICT DO NOTHING.

CREATE TABLE IF NOT EXISTS "app_control_versions" (
  "id" TEXT NOT NULL,
  "app_target" TEXT NOT NULL,
  "section_key" TEXT NOT NULL,
  "version" INT NOT NULL DEFAULT 1,
  "status" TEXT NOT NULL DEFAULT 'DRAFT',
  "config_json" JSONB NOT NULL DEFAULT '{}',
  "etag" TEXT NOT NULL,
  "reason" TEXT,
  "publish_at" TIMESTAMP(3),
  "approved_by" TEXT,
  "approved_at" TIMESTAMP(3),
  "created_by" TEXT,
  "published_by" TEXT,
  "published_at" TIMESTAMP(3),
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "app_control_versions_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "app_control_versions_target_sec_idx"
  ON "app_control_versions"("app_target", "section_key", "status");

CREATE TABLE IF NOT EXISTS "feature_flag_rules" (
  "id" TEXT NOT NULL,
  "flag_key" TEXT NOT NULL,
  "app_target" TEXT NOT NULL DEFAULT 'ALL',
  "is_enabled" BOOLEAN NOT NULL DEFAULT true,
  "rollout_pct" INT NOT NULL DEFAULT 100,
  "min_version" TEXT,
  "max_version" TEXT,
  "target_areas" JSONB NOT NULL DEFAULT '[]',
  "target_cohorts" JSONB NOT NULL DEFAULT '[]',
  "kill_switch_versions" JSONB NOT NULL DEFAULT '[]',
  "scheduled_on_at" TIMESTAMP(3),
  "scheduled_off_at" TIMESTAMP(3),
  "updated_by" TEXT,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "feature_flag_rules_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "feature_flag_rules_key_app_key"
  ON "feature_flag_rules"("flag_key", "app_target");

CREATE TABLE IF NOT EXISTS "in_app_messages" (
  "id" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "body" TEXT NOT NULL,
  "message_type" TEXT NOT NULL DEFAULT 'POPUP',
  "app_target" TEXT NOT NULL DEFAULT 'CUSTOMER_APP',
  "target_segment" TEXT,
  "target_area" TEXT,
  "target_version" TEXT,
  "frequency_cap" INT NOT NULL DEFAULT 1,
  "starts_at" TIMESTAMP(3),
  "ends_at" TIMESTAMP(3),
  "impressions_count" INT NOT NULL DEFAULT 0,
  "clicks_count" INT NOT NULL DEFAULT 0,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "is_deleted" BOOLEAN NOT NULL DEFAULT false,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "in_app_messages_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "cms_pages" (
  "id" TEXT NOT NULL,
  "slug" TEXT NOT NULL,
  "page_type" TEXT NOT NULL DEFAULT 'LANDING',
  "title" TEXT NOT NULL,
  "meta_description" TEXT,
  "canonical_url" TEXT,
  "city" TEXT,
  "service_id" TEXT,
  "content_markdown" TEXT NOT NULL DEFAULT '',
  "faq_schema_json" JSONB NOT NULL DEFAULT '[]',
  "status" TEXT NOT NULL DEFAULT 'DRAFT',
  "is_deleted" BOOLEAN NOT NULL DEFAULT false,
  "updated_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "cms_pages_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "cms_pages_slug_key" ON "cms_pages"("slug");

CREATE TABLE IF NOT EXISTS "cms_testimonials" (
  "id" TEXT NOT NULL,
  "customer_name" TEXT NOT NULL,
  "booking_id" TEXT NOT NULL,
  "verified" BOOLEAN NOT NULL DEFAULT false,
  "is_visible" BOOLEAN NOT NULL DEFAULT false,
  "rating" INT NOT NULL DEFAULT 5,
  "quote" TEXT NOT NULL,
  "city" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "cms_testimonials_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "damage_claims" (
  "id" TEXT NOT NULL,
  "booking_id" TEXT NOT NULL,
  "customer_id" TEXT NOT NULL,
  "worker_id" TEXT,
  "claim_amount_paise" BIGINT NOT NULL,
  "worker_liability_paise" BIGINT NOT NULL DEFAULT 0,
  "evidence_urls" JSONB NOT NULL DEFAULT '[]',
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "approved_by" TEXT,
  "ledger_entry_id" TEXT,
  "reason" TEXT NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "damage_claims_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "worker_conduct_strikes" (
  "id" TEXT NOT NULL,
  "worker_id" TEXT NOT NULL,
  "violation_code" TEXT NOT NULL,
  "reason" TEXT NOT NULL,
  "strike_points" INT NOT NULL DEFAULT 1,
  "action_taken" TEXT NOT NULL DEFAULT 'WARNING',
  "appeal_status" TEXT NOT NULL DEFAULT 'NONE',
  "appeal_reason" TEXT,
  "decided_by" TEXT,
  "decision_reason" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "worker_conduct_strikes_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "worker_conduct_strikes_worker_idx" ON "worker_conduct_strikes"("worker_id");

CREATE TABLE IF NOT EXISTS "worker_devices" (
  "id" TEXT NOT NULL,
  "worker_id" TEXT NOT NULL,
  "device_id" TEXT NOT NULL,
  "device_model" TEXT,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "is_rooted" BOOLEAN NOT NULL DEFAULT false,
  "multi_account_flag" BOOLEAN NOT NULL DEFAULT false,
  "last_seen_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "worker_devices_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "worker_devices_worker_device_key" ON "worker_devices"("worker_id", "device_id");

CREATE TABLE IF NOT EXISTS "app_events" (
  "id" TEXT NOT NULL,
  "event_name" TEXT NOT NULL,
  "app_target" TEXT NOT NULL,
  "app_version" TEXT NOT NULL DEFAULT '1.0.0',
  "user_id" TEXT,
  "session_id" TEXT,
  "properties" JSONB NOT NULL DEFAULT '{}',
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "app_events_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "app_events_name_ver_idx" ON "app_events"("event_name", "app_version");

CREATE TABLE IF NOT EXISTS "leakage_flags" (
  "id" TEXT NOT NULL,
  "booking_id" TEXT,
  "worker_id" TEXT,
  "customer_id" TEXT,
  "flag_type" TEXT NOT NULL,
  "matched_snippet" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'OPEN',
  "resolved_by" TEXT,
  "resolution_action" TEXT,
  "reason" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "leakage_flags_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "city_launch_configs" (
  "id" TEXT NOT NULL,
  "city_name" TEXT NOT NULL,
  "min_workers" INT NOT NULL DEFAULT 10,
  "enabled_service_ids" JSONB NOT NULL DEFAULT '[]',
  "pincodes" JSONB NOT NULL DEFAULT '[]',
  "support_phone" TEXT,
  "payment_methods" JSONB NOT NULL DEFAULT '["UPI","COD"]',
  "is_live" BOOLEAN NOT NULL DEFAULT false,
  "go_live_reason" TEXT,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "city_launch_configs_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "city_launch_configs_city_name_key" ON "city_launch_configs"("city_name");

CREATE TABLE IF NOT EXISTS "incident_banners" (
  "id" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "message" TEXT NOT NULL,
  "app_target" TEXT NOT NULL DEFAULT 'ALL',
  "area_pincode" TEXT,
  "severity" TEXT NOT NULL DEFAULT 'WARNING',
  "starts_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "expires_at" TIMESTAMP(3),
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "incident_banners_pkey" PRIMARY KEY ("id")
);

-- Default seeded published checkout & booking rules (never overwrite admin edits)
INSERT INTO "app_control_versions" ("id","app_target","section_key","version","status","config_json","etag","reason","published_at") VALUES
  ('acv_chk_cust','CUSTOMER_APP','checkout_rules',1,'PUBLISHED','{"enabledMethods":["UPI","CARD","NETBANKING","WALLET","COD","PAY_AFTER_SERVICE"],"codMinPaise":10000,"codMaxPaise":500000,"advancePaymentPct":0,"tipOptionsPaise":[2000,5000,10000],"maxPaymentRetries":3,"feeLabels":{"visitingFee":"Visiting Fee","expressFee":"Express Fee","gst":"GST (18%)"}}','etag_chk_v1','Initial seed',NOW()),
  ('acv_bkg_cust','CUSTOMER_APP','booking_rules',1,'PUBLISHED','{"leadTimeMinutes":60,"sameDayCutoffHour":18,"maxAdvanceDays":14,"maxBookingsPerDay":3,"minOrderPaise":19900,"slotLengthMinutes":60,"visibleSlotsCount":8,"serviceabilityMessage":"Serviceable in your area","maxReschedules":2}','etag_bkg_v1','Initial seed',NOW()),
  ('acv_wrk_off','WORKER_APP','job_offer_rules',1,'PUBLISHED','{"offerExpirySeconds":45,"dispatchMode":"SEQUENTIAL","rejectionPenaltyPoints":5,"minAcceptanceRatePct":75,"maxConcurrentJobs":2,"hardJobBonusPaise":5000,"rejectReasons":["TOO_FAR","BUSY","VEHICLE_ISSUE","PERSONAL"]}', 'etag_off_v1','Initial seed',NOW()),
  ('acv_wrk_saf','WORKER_APP','safety_rules',1,'PUBLISHED','{"geofenceRadiusMeters":200,"requireSelfieCheckIn":true,"blockMockLocation":true,"sosPhone":"1800-419-7700","liveLocationIntervalSec":15,"lateThresholdMinutes":15,"noShowThresholdMinutes":30}','etag_saf_v1','Initial seed',NOW())
ON CONFLICT DO NOTHING;
