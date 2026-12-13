-- Additive only.

-- Complaints the office logs after a phone call, WhatsApp message or visit
ALTER TABLE "customer_support_tickets"
  ADD COLUMN "source" VARCHAR(20) NOT NULL DEFAULT 'APP',
  ADD COLUMN "logged_by_id" UUID,
  ADD COLUMN "raised_by_role" VARCHAR(10) NOT NULL DEFAULT 'CUSTOMER';

-- Money to be handed back on a booking that was paid in cash
CREATE TABLE "cash_refunds" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "booking_id" UUID NOT NULL,
  "amount_paise" BIGINT NOT NULL,
  "reason" TEXT NOT NULL,
  "status" VARCHAR(10) NOT NULL DEFAULT 'OWED',
  "recorded_by_id" UUID NOT NULL,
  "paid_by_type" VARCHAR(10),
  "paid_at" TIMESTAMPTZ,
  "proof_note" TEXT,
  "marked_by_id" UUID,
  "reimburse_worker" BOOLEAN NOT NULL DEFAULT false,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT "cash_refunds_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "cash_refunds_booking_id_idx" ON "cash_refunds"("booking_id");
CREATE INDEX "cash_refunds_status_idx" ON "cash_refunds"("status");

-- A late-cancellation fee on a cash booking, collected with the customer's next booking
CREATE TABLE "customer_fee_dues" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "customer_id" UUID NOT NULL,
  "source_booking_id" UUID NOT NULL,
  "amount_paise" BIGINT NOT NULL,
  "applied_booking_id" UUID,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT "customer_fee_dues_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "customer_fee_dues_source_booking_id_key" ON "customer_fee_dues"("source_booking_id");
CREATE INDEX "customer_fee_dues_customer_id_idx" ON "customer_fee_dues"("customer_id");

ALTER TABLE "bookings"
  ADD COLUMN "carried_fee_paise" BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN "completed_at" TIMESTAMPTZ,
  ADD COLUMN "cancelled_at" TIMESTAMPTZ;

UPDATE "bookings" SET "completed_at" = "updated_at" WHERE "status" = 'COMPLETED';
UPDATE "bookings" SET "cancelled_at" = "updated_at" WHERE "status" = 'CANCELLED';

-- Stamped by the database, so no code path that finishes or cancels a booking can forget
CREATE FUNCTION "stamp_booking_end_times"() RETURNS trigger AS $$
BEGIN
  IF NEW."status" = 'COMPLETED' AND NEW."completed_at" IS NULL THEN NEW."completed_at" := now(); END IF;
  IF NEW."status" = 'CANCELLED' AND NEW."cancelled_at" IS NULL THEN NEW."cancelled_at" := now(); END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER "bookings_stamp_end_times" BEFORE INSERT OR UPDATE OF "status" ON "bookings"
  FOR EACH ROW EXECUTE FUNCTION "stamp_booking_end_times"();

-- A cancelled booking gives its carried fee back to "still due"
CREATE FUNCTION "release_carried_fee"() RETURNS trigger AS $$
BEGIN
  IF NEW."status" = 'CANCELLED' AND OLD."status" <> 'CANCELLED' THEN
    UPDATE "customer_fee_dues" SET "applied_booking_id" = NULL WHERE "applied_booking_id" = NEW."id";
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER "bookings_release_carried_fee" AFTER UPDATE OF "status" ON "bookings"
  FOR EACH ROW EXECUTE FUNCTION "release_carried_fee"();
