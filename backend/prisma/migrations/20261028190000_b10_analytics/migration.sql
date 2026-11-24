-- B10 ANALYTICS & SAVED REPORTS: additive migration (--create-only, never applied to live DB)
-- Models: SavedReport

CREATE TABLE IF NOT EXISTS "saved_reports" (
  "id"              UUID NOT NULL DEFAULT gen_random_uuid(),
  "name"            VARCHAR(150) NOT NULL,
  "type"            VARCHAR(50)  NOT NULL,
  "filters"         JSONB,
  "schedule"        VARCHAR(50),
  "created_by_id"   VARCHAR(255),
  "created_by_name" VARCHAR(150),
  "created_at"      TIMESTAMPTZ  NOT NULL DEFAULT now(),
  "updated_at"      TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "saved_reports_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "saved_reports_type_idx" ON "saved_reports"("type");
