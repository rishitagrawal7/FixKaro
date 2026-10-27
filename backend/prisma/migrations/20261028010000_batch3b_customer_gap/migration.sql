-- AlterTable
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "inclusions" TEXT,
ADD COLUMN IF NOT EXISTS "exclusions" TEXT,
ADD COLUMN IF NOT EXISTS "visiting_policy" TEXT,
ADD COLUMN IF NOT EXISTS "faqs_json" TEXT;

-- CreateTable
CREATE TABLE IF NOT EXISTS "customer_favorites" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "customer_id" UUID NOT NULL,
    "service_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "customer_favorites_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX IF NOT EXISTS "customer_favorites_customer_id_idx" ON "customer_favorites"("customer_id");

-- CreateIndex
CREATE UNIQUE INDEX IF NOT EXISTS "customer_favorites_customer_id_service_id_key" ON "customer_favorites"("customer_id", "service_id");

-- AddForeignKey
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'customer_favorites_customer_id_fkey'
    ) THEN
        ALTER TABLE "customer_favorites" ADD CONSTRAINT "customer_favorites_customer_id_fkey" FOREIGN KEY ("customer_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
    END IF;
END $$;
