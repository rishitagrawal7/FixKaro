ALTER TABLE "bookings" ADD COLUMN IF NOT EXISTS "idempotency_key" VARCHAR(255);
CREATE UNIQUE INDEX IF NOT EXISTS "bookings_idempotency_key_key" ON "bookings"("idempotency_key");

ALTER TABLE "warranty_claims" ADD COLUMN IF NOT EXISTS "idempotency_key" VARCHAR(255);
CREATE UNIQUE INDEX IF NOT EXISTS "warranty_claims_idempotency_key_key" ON "warranty_claims"("idempotency_key");

CREATE TABLE IF NOT EXISTS "idempotency_records" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "key" VARCHAR(255) NOT NULL,
    "user_id" UUID,
    "endpoint" VARCHAR(255) NOT NULL,
    "status_code" INTEGER NOT NULL,
    "response_body" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expire_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "idempotency_records_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "idempotency_records_key_key" ON "idempotency_records"("key");
CREATE INDEX IF NOT EXISTS "idempotency_records_key_idx" ON "idempotency_records"("key");
CREATE INDEX IF NOT EXISTS "idempotency_records_expire_at_idx" ON "idempotency_records"("expire_at");
