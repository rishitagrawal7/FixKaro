ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "idempotency_key" VARCHAR(255);
CREATE UNIQUE INDEX IF NOT EXISTS "services_idempotency_key_key" ON "services"("idempotency_key");
