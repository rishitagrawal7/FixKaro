-- QR web login pairings. Additive only: one new table, hashes only.
CREATE TABLE "web_login_pairings" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "id_hash" VARCHAR(64) NOT NULL,
  "secret_hash" VARCHAR(64) NOT NULL,
  "poll_hash" VARCHAR(64) NOT NULL,
  "code_hash" VARCHAR(64) NOT NULL,
  "creator_ip_hash" VARCHAR(64) NOT NULL,
  "status" VARCHAR(10) NOT NULL DEFAULT 'PENDING',
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "browser_label" VARCHAR(120) NOT NULL,
  "location_label" VARCHAR(120) NOT NULL,
  "expires_at" TIMESTAMPTZ NOT NULL,
  "approved_by_user_id" UUID,
  "approved_at" TIMESTAMPTZ,
  "consumed_at" TIMESTAMPTZ,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "web_login_pairings_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "web_login_pairings_id_hash_key" ON "web_login_pairings"("id_hash");
CREATE INDEX "web_login_pairings_expires_at_idx" ON "web_login_pairings"("expires_at");
CREATE INDEX "web_login_pairings_status_expires_at_idx" ON "web_login_pairings"("status", "expires_at");
CREATE INDEX "web_login_pairings_creator_ip_hash_status_idx" ON "web_login_pairings"("creator_ip_hash", "status");
