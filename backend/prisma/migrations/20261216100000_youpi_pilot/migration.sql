-- YouPI controlled pilot: the observer's last heartbeat and the bank statement used to reconcile. Additive only.
CREATE TABLE "youpi_observer_state" (
  "id" VARCHAR(20) NOT NULL,
  "last_seen_at" TIMESTAMPTZ NOT NULL,
  CONSTRAINT "youpi_observer_state_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "youpi_statement_lines" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "utr" VARCHAR(35) NOT NULL,
  "amount_paise" BIGINT NOT NULL,
  "txn_date" DATE NOT NULL,
  "description" TEXT,
  "payment_id" UUID,
  "uploaded_by_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "youpi_statement_lines_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "youpi_statement_lines_utr_key" ON "youpi_statement_lines"("utr");
CREATE UNIQUE INDEX "youpi_statement_lines_payment_id_key" ON "youpi_statement_lines"("payment_id");
