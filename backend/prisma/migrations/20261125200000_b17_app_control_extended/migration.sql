-- B17 App Control Extended: payment rules, booking rules, feature flags rollout,
-- trust display, job offer engine, earnings/withdrawals, worker safety,
-- worker content, integration health, scheduler, config lifecycle, discovery control, coverage map
-- Additive idempotent migration: IF NOT EXISTS, ON CONFLICT DO NOTHING, ASCII only

-- 1. PAYMENT & CHECKOUT RULES (per app, per area)
CREATE TABLE IF NOT EXISTS payment_rule (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  app_id TEXT NOT NULL DEFAULT 'CUSTOMER_APP',
  area_id TEXT,
  enabled_methods TEXT[] NOT NULL DEFAULT ARRAY['COD','UPI','CARD'],
  cod_min_amount INTEGER NOT NULL DEFAULT 0,
  cod_max_amount INTEGER NOT NULL DEFAULT 100000,
  advance_pct INTEGER NOT NULL DEFAULT 0,
  tip_options INTEGER[] NOT NULL DEFAULT ARRAY[0,10,20,50],
  fee_label TEXT NOT NULL DEFAULT 'Platform Fee',
  payment_retry_max INTEGER NOT NULL DEFAULT 3,
  pay_after_service_enabled BOOLEAN NOT NULL DEFAULT false,
  is_active BOOLEAN NOT NULL DEFAULT true,
  effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_by TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(app_id, area_id)
);

-- 2. BOOKING RULES (per app)
CREATE TABLE IF NOT EXISTS booking_rule (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  app_id TEXT NOT NULL DEFAULT 'CUSTOMER_APP',
  lead_time_minutes INTEGER NOT NULL DEFAULT 60,
  same_day_cutoff_time TEXT NOT NULL DEFAULT '14:00',
  max_advance_days INTEGER NOT NULL DEFAULT 30,
  max_bookings_per_customer_per_day INTEGER NOT NULL DEFAULT 3,
  min_order_value INTEGER NOT NULL DEFAULT 0,
  slot_length_minutes INTEGER NOT NULL DEFAULT 60,
  slot_visibility_hours INTEGER NOT NULL DEFAULT 24,
  serviceability_message TEXT NOT NULL DEFAULT 'Sorry, we do not serve this area yet.',
  reschedule_max INTEGER NOT NULL DEFAULT 2,
  is_active BOOLEAN NOT NULL DEFAULT true,
  effective_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_by TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(app_id)
);

-- 3. FEATURE FLAG ROLLOUT EXTENSION (extend existing FeatureFlagRule if exists, else new table)
CREATE TABLE IF NOT EXISTS feature_flag_rollout (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  flag_key TEXT NOT NULL,
  app_id TEXT NOT NULL DEFAULT 'CUSTOMER_APP',
  rollout_pct INTEGER NOT NULL DEFAULT 0,
  min_app_version TEXT,
  max_app_version TEXT,
  target_areas TEXT[],
  target_cohorts TEXT[],
  kill_switch_versions TEXT[],
  scheduled_on_at TIMESTAMPTZ,
  scheduled_off_at TIMESTAMPTZ,
  is_enabled BOOLEAN NOT NULL DEFAULT false,
  reason TEXT,
  created_by TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(flag_key, app_id)
);

-- 4. TRUST DISPLAY RULES
CREATE TABLE IF NOT EXISTS trust_display_rule (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  show_photo BOOLEAN NOT NULL DEFAULT true,
  show_rating BOOLEAN NOT NULL DEFAULT true,
  show_job_count BOOLEAN NOT NULL DEFAULT true,
  show_badges BOOLEAN NOT NULL DEFAULT true,
  show_kyc_verified BOOLEAN NOT NULL DEFAULT true,
  min_rating_to_display NUMERIC(3,2) NOT NULL DEFAULT 3.0,
  min_jobs_to_show_count INTEGER NOT NULL DEFAULT 5,
  badge_rules JSONB NOT NULL DEFAULT '{}',
  review_display_rules JSONB NOT NULL DEFAULT '{}',
  is_active BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO trust_display_rule (id, show_photo, show_rating, show_job_count, show_badges, show_kyc_verified, min_rating_to_display)
VALUES ('default', true, true, true, true, true, 3.0)
ON CONFLICT (id) DO NOTHING;

-- 5. JOB OFFER ENGINE CONFIG
CREATE TABLE IF NOT EXISTS job_offer_config (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  offer_expiry_seconds INTEGER NOT NULL DEFAULT 90,
  offer_mode TEXT NOT NULL DEFAULT 'SEQUENTIAL',
  max_concurrent_jobs INTEGER NOT NULL DEFAULT 2,
  rejection_penalty_points INTEGER NOT NULL DEFAULT 1,
  tier_visibility JSONB NOT NULL DEFAULT '{}',
  reason_catalog TEXT[] NOT NULL DEFAULT ARRAY['Too far','Already busy','Wrong service'],
  sequential_wait_seconds INTEGER NOT NULL DEFAULT 30,
  broadcast_radius_km NUMERIC(6,2) NOT NULL DEFAULT 5.0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO job_offer_config (id) VALUES ('default') ON CONFLICT (id) DO NOTHING;

-- 6. WITHDRAWAL QUEUE
CREATE TABLE IF NOT EXISTS withdrawal_request (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  worker_id TEXT NOT NULL,
  amount INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'PENDING',
  idempotency_key TEXT NOT NULL UNIQUE,
  reviewed_by TEXT,
  review_note TEXT,
  reviewed_at TIMESTAMPTZ,
  payout_schedule TEXT NOT NULL DEFAULT 'WEEKLY',
  min_payout INTEGER NOT NULL DEFAULT 100,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- PAYOUT SCHEDULE CONFIG
CREATE TABLE IF NOT EXISTS payout_schedule_config (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  schedule TEXT NOT NULL DEFAULT 'WEEKLY',
  min_payout INTEGER NOT NULL DEFAULT 100,
  bank_change_cooling_days INTEGER NOT NULL DEFAULT 7,
  is_active BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO payout_schedule_config (id) VALUES ('default') ON CONFLICT (id) DO NOTHING;

-- BANK CHANGE APPROVAL
CREATE TABLE IF NOT EXISTS bank_change_request (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  worker_id TEXT NOT NULL,
  old_bank_details JSONB,
  new_bank_details JSONB NOT NULL,
  status TEXT NOT NULL DEFAULT 'PENDING',
  reviewed_by TEXT,
  review_note TEXT,
  reviewed_at TIMESTAMPTZ,
  cooling_expires_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. WORKER SAFETY CONFIG
CREATE TABLE IF NOT EXISTS worker_safety_config (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  geofence_checkin_radius_meters INTEGER NOT NULL DEFAULT 300,
  selfie_checkin_required BOOLEAN NOT NULL DEFAULT false,
  mock_location_block BOOLEAN NOT NULL DEFAULT true,
  sos_numbers TEXT[] NOT NULL DEFAULT ARRAY['112'],
  sos_message TEXT NOT NULL DEFAULT 'SOS: Worker needs help',
  is_active BOOLEAN NOT NULL DEFAULT true,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO worker_safety_config (id) VALUES ('default') ON CONFLICT (id) DO NOTHING;

-- MOCK LOCATION FLAGS
CREATE TABLE IF NOT EXISTS worker_mock_location_flag (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  worker_id TEXT NOT NULL,
  booking_id TEXT,
  detected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved BOOLEAN NOT NULL DEFAULT false,
  resolved_by TEXT,
  resolved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. WORKER CONTENT
CREATE TABLE IF NOT EXISTS worker_announcement (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  target_tiers TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  target_areas TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  is_active BOOLEAN NOT NULL DEFAULT true,
  published_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ,
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS worker_training_video (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  title TEXT NOT NULL,
  url TEXT NOT NULL,
  thumbnail_url TEXT,
  service_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  required_before_first_job BOOLEAN NOT NULL DEFAULT false,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS worker_sop (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  title TEXT NOT NULL,
  content TEXT NOT NULL,
  service_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS worker_faq (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  question TEXT NOT NULL,
  answer TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'GENERAL',
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. INTEGRATION HEALTH
CREATE TABLE IF NOT EXISTS integration_health (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  integration_key TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT 'SMS',
  masked_key TEXT,
  last_success_at TIMESTAMPTZ,
  last_failure_at TIMESTAMPTZ,
  last_failure_reason TEXT,
  status TEXT NOT NULL DEFAULT 'UNKNOWN',
  test_send_last_at TIMESTAMPTZ,
  test_send_result TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO integration_health (id, integration_key, display_name, kind) VALUES
  ('int_sms', 'SMS', 'SMS Provider', 'SMS'),
  ('int_wa', 'WHATSAPP', 'WhatsApp Provider', 'WHATSAPP'),
  ('int_pg', 'PAYMENT_GATEWAY', 'Payment Gateway', 'PAYMENT'),
  ('int_maps', 'MAPS', 'Google Maps / Maps SDK', 'MAPS')
ON CONFLICT (integration_key) DO NOTHING;

-- 10. SCHEDULER JOBS
CREATE TABLE IF NOT EXISTS scheduler_job (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  name TEXT NOT NULL UNIQUE,
  cron_expression TEXT,
  last_run_at TIMESTAMPTZ,
  next_run_at TIMESTAMPTZ,
  last_status TEXT NOT NULL DEFAULT 'NEVER_RUN',
  last_failure_reason TEXT,
  failure_count INTEGER NOT NULL DEFAULT 0,
  is_enabled BOOLEAN NOT NULL DEFAULT true,
  dead_letter_count INTEGER NOT NULL DEFAULT 0,
  run_now_requested BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 11. CONFIG LIFECYCLE
CREATE TABLE IF NOT EXISTS config_lifecycle (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  config_key TEXT NOT NULL,
  entity_type TEXT NOT NULL DEFAULT 'GENERIC',
  draft_values JSONB,
  published_values JSONB,
  status TEXT NOT NULL DEFAULT 'DRAFT',
  publish_reason TEXT,
  approve_required BOOLEAN NOT NULL DEFAULT false,
  approved_by TEXT,
  approved_at TIMESTAMPTZ,
  scheduled_publish_at TIMESTAMPTZ,
  rollback_token TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  published_by TEXT,
  published_at TIMESTAMPTZ,
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(config_key)
);

CREATE TABLE IF NOT EXISTS config_lifecycle_history (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  config_key TEXT NOT NULL,
  version INTEGER NOT NULL,
  values_snapshot JSONB NOT NULL,
  published_by TEXT,
  publish_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. DISCOVERY CONTROL
CREATE TABLE IF NOT EXISTS discovery_control (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  popular_searches TEXT[] NOT NULL DEFAULT ARRAY['AC Service','Plumber','Electrician'],
  trending_searches TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  synonyms JSONB NOT NULL DEFAULT '{}',
  featured_service_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  recommended_service_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  sort_rules JSONB NOT NULL DEFAULT '{}',
  area_visibility JSONB NOT NULL DEFAULT '{}',
  category_order TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  updated_by TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO discovery_control (id) VALUES ('default') ON CONFLICT (id) DO NOTHING;

-- ROBOTS/SITEMAP CMS
CREATE TABLE IF NOT EXISTS cms_robots_config (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  robots_txt TEXT NOT NULL DEFAULT 'User-agent: *\nAllow: /',
  sitemap_xml TEXT NOT NULL DEFAULT '<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"></urlset>',
  updated_by TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
INSERT INTO cms_robots_config (id) VALUES ('default') ON CONFLICT (id) DO NOTHING;

-- 13. COVERAGE MAP TRACKING
CREATE TABLE IF NOT EXISTS app_coverage_item (
  id TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
  app_id TEXT NOT NULL,
  screen TEXT NOT NULL,
  field_name TEXT NOT NULL,
  field_type TEXT NOT NULL DEFAULT 'TEXT',
  status TEXT NOT NULL DEFAULT 'HARDCODED',
  admin_module TEXT,
  current_value TEXT,
  config_key TEXT,
  converted_at TIMESTAMPTZ,
  converted_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(app_id, screen, field_name)
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_payment_rule_app ON payment_rule(app_id);
CREATE INDEX IF NOT EXISTS idx_booking_rule_app ON booking_rule(app_id);
CREATE INDEX IF NOT EXISTS idx_withdrawal_worker ON withdrawal_request(worker_id);
CREATE INDEX IF NOT EXISTS idx_withdrawal_status ON withdrawal_request(status);
CREATE INDEX IF NOT EXISTS idx_bank_change_worker ON bank_change_request(worker_id);
CREATE INDEX IF NOT EXISTS idx_scheduler_job_name ON scheduler_job(name);
CREATE INDEX IF NOT EXISTS idx_config_lifecycle_key ON config_lifecycle(config_key);
CREATE INDEX IF NOT EXISTS idx_coverage_app ON app_coverage_item(app_id, status);
CREATE INDEX IF NOT EXISTS idx_integration_key ON integration_health(integration_key);
CREATE INDEX IF NOT EXISTS idx_worker_announcement_active ON worker_announcement(is_active);
CREATE INDEX IF NOT EXISTS idx_mock_flag_worker ON worker_mock_location_flag(worker_id);
CREATE INDEX IF NOT EXISTS idx_ffr_key ON feature_flag_rollout(flag_key, app_id);
