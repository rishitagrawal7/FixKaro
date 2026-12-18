-- Bookings asked for from a browser wait here until the app confirms them. Additive only: one new table.
CREATE TABLE "web_booking_holds" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "payload" JSONB NOT NULL,
  "summary" JSONB NOT NULL,
  "status" VARCHAR(24) NOT NULL DEFAULT 'PENDING_APP_CONFIRM',
  "expires_at" TIMESTAMPTZ NOT NULL,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "resolved_at" TIMESTAMPTZ,
  CONSTRAINT "web_booking_holds_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "web_booking_holds_user_id_status_idx" ON "web_booking_holds"("user_id", "status");
CREATE INDEX "web_booking_holds_expires_at_idx" ON "web_booking_holds"("expires_at");
