-- Customer sessions, remembered devices and step-up proofs. Additive only: new nullable/defaulted columns and one new table.
ALTER TABLE "refresh_tokens"
  ADD COLUMN "session_id" UUID,
  ADD COLUMN "device_id" VARCHAR(100),
  ADD COLUMN "device_label" VARCHAR(120),
  ADD COLUMN "client_kind" VARCHAR(10) NOT NULL DEFAULT 'app',
  ADD COLUMN "verified_at" TIMESTAMPTZ,
  ADD COLUMN "last_used_at" TIMESTAMPTZ;
CREATE INDEX "refresh_tokens_session_id_idx" ON "refresh_tokens"("session_id");

CREATE TABLE "step_up_proofs" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "session_id" UUID NOT NULL,
  "purpose" VARCHAR(20) NOT NULL,
  "method" VARCHAR(12) NOT NULL,
  "token_hash" VARCHAR(64) NOT NULL,
  "expires_at" TIMESTAMPTZ NOT NULL,
  "consumed_at" TIMESTAMPTZ,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "step_up_proofs_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "step_up_proofs_token_hash_key" ON "step_up_proofs"("token_hash");
CREATE INDEX "step_up_proofs_user_id_session_id_idx" ON "step_up_proofs"("user_id", "session_id");
CREATE INDEX "step_up_proofs_expires_at_idx" ON "step_up_proofs"("expires_at");
