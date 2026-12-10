-- 20261108200000_service_archive_totp_replay
-- Additive, idempotent: adds is_archived to services and last_used_counter to admin_totp

-- Service: soft-archive flag (never hard-delete)
ALTER TABLE "services" ADD COLUMN IF NOT EXISTS "is_archived" BOOLEAN NOT NULL DEFAULT false;
CREATE INDEX IF NOT EXISTS "services_is_archived_idx" ON "services"("is_archived");

-- AdminTotp: replay-prevention counter (NULL = no code accepted yet)
ALTER TABLE "admin_totp" ADD COLUMN IF NOT EXISTS "last_used_counter" INTEGER;
