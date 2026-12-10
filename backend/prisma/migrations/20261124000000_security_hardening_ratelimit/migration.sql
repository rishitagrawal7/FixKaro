CREATE TABLE IF NOT EXISTS "rate_limit_records" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "key" VARCHAR(255) NOT NULL,
    "points" INTEGER NOT NULL DEFAULT 1,
    "expire_at" TIMESTAMPTZ NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "rate_limit_records_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "rate_limit_records_key_key" ON "rate_limit_records"("key");
CREATE INDEX IF NOT EXISTS "rate_limit_records_key_idx" ON "rate_limit_records"("key");
CREATE INDEX IF NOT EXISTS "rate_limit_records_expire_at_idx" ON "rate_limit_records"("expire_at");
