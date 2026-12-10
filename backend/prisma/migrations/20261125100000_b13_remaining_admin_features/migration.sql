-- B13 Remaining Admin Panel Features (Additive Idempotent Migration)
-- ASCII only, IF NOT EXISTS, ON CONFLICT DO NOTHING

CREATE TABLE IF NOT EXISTS "communication_templates" (
  "id" TEXT NOT NULL,
  "template_key" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "subject" TEXT,
  "body" TEXT NOT NULL,
  "variables" JSONB DEFAULT '[]'::jsonb,
  "push_enabled" BOOLEAN NOT NULL DEFAULT true,
  "sms_enabled" BOOLEAN NOT NULL DEFAULT true,
  "whatsapp_enabled" BOOLEAN NOT NULL DEFAULT false,
  "email_enabled" BOOLEAN NOT NULL DEFAULT false,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "updated_by" TEXT,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "communication_templates_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "communication_templates_template_key_key" ON "communication_templates"("template_key");

INSERT INTO "communication_templates" ("id", "template_key", "name", "subject", "body", "variables", "push_enabled", "sms_enabled", "whatsapp_enabled", "email_enabled", "is_active")
VALUES
  ('tpl_booking_confirmed', 'booking_confirmed', 'Booking Confirmed', 'Booking {{bookingRef}} Confirmed', 'Hi {{customerName}}, your booking {{bookingRef}} for {{serviceName}} on {{scheduledTime}} is confirmed.', '["customerName","bookingRef","serviceName","scheduledTime"]', true, true, true, false, true),
  ('tpl_worker_assigned', 'worker_assigned', 'Worker Assigned', 'Technician Assigned for {{bookingRef}}', 'Hi {{customerName}}, {{workerName}} has been assigned to your booking {{bookingRef}}.', '["customerName","bookingRef","workerName","workerPhone"]', true, true, true, false, true),
  ('tpl_worker_on_the_way', 'worker_on_the_way', 'Worker On The Way', '{{workerName}} is on the way', 'Hi {{customerName}}, {{workerName}} is on the way for {{bookingRef}}. ETA: {{etaMinutes}} mins.', '["customerName","bookingRef","workerName","etaMinutes"]', true, true, false, false, true),
  ('tpl_booking_completed', 'booking_completed', 'Booking Completed', 'Service Completed - {{bookingRef}}', 'Hi {{customerName}}, your booking {{bookingRef}} is complete. Total: Rs {{amountRs}}.', '["customerName","bookingRef","amountRs"]', true, true, true, true, true),
  ('tpl_booking_cancelled', 'booking_cancelled', 'Booking Cancelled', 'Booking {{bookingRef}} Cancelled', 'Hi {{customerName}}, booking {{bookingRef}} has been cancelled. Reason: {{reason}}.', '["customerName","bookingRef","reason"]', true, true, false, false, true),
  ('tpl_payment_failed', 'payment_failed', 'Payment Failed', 'Payment Failed for {{bookingRef}}', 'Hi {{customerName}}, payment of Rs {{amountRs}} for {{bookingRef}} failed. Please retry.', '["customerName","bookingRef","amountRs"]', true, true, false, false, true),
  ('tpl_refund_processed', 'refund_processed', 'Refund Processed', 'Refund of Rs {{amountRs}} Processed', 'Hi {{customerName}}, your refund of Rs {{amountRs}} for {{bookingRef}} has been processed.', '["customerName","bookingRef","amountRs"]', true, true, false, true, true),
  ('tpl_kyc_approved', 'kyc_approved', 'KYC Approved', 'Your FixKaro KYC is Approved', 'Congratulations {{workerName}}! Your KYC verification is approved. You can now accept jobs.', '["workerName"]', true, true, true, false, true),
  ('tpl_kyc_rejected', 'kyc_rejected', 'KYC Rejected', 'FixKaro KYC Action Required', 'Hi {{workerName}}, your KYC was rejected: {{reason}}. Please re-upload documents.', '["workerName","reason"]', true, true, false, false, true),
  ('tpl_payout_paid', 'payout_paid', 'Payout Paid', 'Payout of Rs {{amountRs}} Credited', 'Hi {{workerName}}, your payout of Rs {{amountRs}} (UTR: {{utrNumber}}) has been credited.', '["workerName","amountRs","utrNumber"]', true, true, true, false, true)
ON CONFLICT ("template_key") DO NOTHING;

CREATE TABLE IF NOT EXISTS "data_export_logs" (
  "id" TEXT NOT NULL,
  "actor_id" TEXT,
  "actor_name" TEXT,
  "module" TEXT NOT NULL,
  "report_type" TEXT NOT NULL,
  "row_count" INTEGER NOT NULL DEFAULT 0,
  "format" TEXT NOT NULL DEFAULT 'CSV',
  "filters_json" JSONB,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "data_export_logs_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "data_export_logs_created_at_idx" ON "data_export_logs"("created_at");

CREATE TABLE IF NOT EXISTS "scheduled_price_changes" (
  "id" TEXT NOT NULL,
  "service_id" TEXT NOT NULL,
  "new_price_paise" BIGINT NOT NULL,
  "effective_from" TIMESTAMP(3) NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'SCHEDULED',
  "reason" TEXT NOT NULL,
  "created_by" TEXT,
  "applied_at" TIMESTAMP(3),
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "scheduled_price_changes_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "scheduled_price_changes_effective_from_idx" ON "scheduled_price_changes"("effective_from");

ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "is_paused" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "service_areas" ADD COLUMN IF NOT EXISTS "pause_reason" TEXT;
